// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {ECDSA} from "solady/utils/ECDSA.sol";
import {SignatureCheckerLib} from "solady/utils/SignatureCheckerLib.sol";

import {EngineClient} from "./EngineClient.sol";
import {Stage, Strategy, PoolConfig, Target, FreezeReason, RepEvent} from "../interfaces/ITenureTypes.sol";
import {FeeLib} from "../libraries/FeeLib.sol";
import {IntentLib} from "../libraries/IntentLib.sol";
import {LadderLib} from "../libraries/LadderLib.sol";
import {PriceMemoryLib} from "../libraries/PriceMemoryLib.sol";
import {ScoringLib} from "../libraries/ScoringLib.sol";
import {ValueLib} from "../libraries/ValueLib.sol";

/// @title Strategy module: intents, poke, the ladder, the performance fee, and the bond.
contract StrategyModule is EngineClient {
    constructor(IPoolManager pm, address program, address engine) EngineClient(pm, program, engine) {}

    function _execute(Action a, address who, bytes calldata args) internal override returns (bytes memory) {
        if (a == Action.SubmitTarget) return _cbSubmit(args);
        if (a == Action.Poke) return _cbPoke(args);
        if (a == Action.PostBond) return _cbPostBond(who, args);
        if (a == Action.Reapply) return _cbReapply(args);
        revert UnknownAction();
    }

    /// @dev Anyone may relay. The signer must be the manager or the operator (ECDSA, or ERC-1271 if that address is a contract).
    function submitTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig)
        external
        onlyDelegated
    {
        _authorizeTarget(id, t, nonce, deadline, sig);
        _unlockAction(Action.SubmitTarget, abi.encode(id, t, nonce));
    }

    /// @dev Same checks as `submitTarget`, then store the target and consume `nonce`. No reshape, and `lastTargetAt` stays.
    ///      A second call for the same id replaces the stored target and does not push the id again.
    function queueTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig)
        external
        onlyDelegated
    {
        Strategy storage s = _authorizeTarget(id, t, nonce, deadline, sig);
        PendingTarget storage pend = pendingTargets[id];
        pend.lower = t.lower;
        pend.upper = t.upper;
        pend.coreWeightBps = t.coreWeightBps;
        s.nonce = nonce;
        if (pend.queued) return;
        pend.queued = true;
        LazyQueue storage q = lazyQueue[s.pool];
        lazyPos[id] = q.ids.length;
        q.ids.push(id);
    }

    /// @dev Head of this pool's queue only. Called from `beforeSwap` while the PoolManager is already unlocked.
    ///      A target that no longer fits is dropped. Otherwise the same apply path as `submitTarget`.
    function lazyApply(bytes32 poolId) external onlyDelegated {
        LazyQueue storage q = lazyQueue[poolId];
        uint256 head = q.head;
        if (head >= q.ids.length) return;
        uint256 id = q.ids[head];
        if (!pendingTargets[id].queued) {
            q.head = head + 1;
            return;
        }
        _applyQueued(id);
    }

    function DOMAIN_SEPARATOR() external view onlyDelegated returns (bytes32) {
        return IntentLib.domainSeparator(block.chainid, address(this));
    }

    function intentDigest(uint256 id, Target calldata t, uint64 nonce, uint64 deadline)
        external
        view
        onlyDelegated
        returns (bytes32)
    {
        _strategy(id);
        return _digest(id, t, nonce, deadline);
    }

    /// @dev Asks the strategy program for a target. A reverting or out-of-gas program, a target the program
    ///      does not want applied, or a target outside pool policy is a no-op. The program call is capped at 200k gas.
    function poke(uint256 id) external onlyDelegated {
        Strategy storage s = _strategy(id);
        if (s.stage == Stage.Retired || s.program == address(0)) return;
        PoolConfig storage p = pools[s.pool];
        (, int24 tick) = _spot(s.pool);
        int24 valTick = PriceMemoryLib.valTick(headers[s.pool]);
        (Target memory t, bool ok, bool should) = _callProgram(s, s.pool, p, tick, valTick);
        if (!ok || !should || !IntentLib.fits(t, p.key.tickSpacing, p.policy, valTick)) return;
        _unlockAction(Action.Poke, abi.encode(id, t));
    }

    /// @dev Shadow → Seeded. Evidence must already be eligible, unless the curator fast-tracked the strategy.
    ///      Virtual inventory is discarded; the deposit becomes real bonded shares.
    function postBond(uint256 id, uint256 amt0, uint256 amt1) external onlyDelegated returns (uint256 sh) {
        Strategy storage s = _strategy(id);
        if (msg.sender != s.manager) revert NotManager();
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        if (!fastTracked[id] && !_eligibleSeeded(s)) revert NotEligible();
        sh = abi.decode(_unlockAction(Action.PostBond, abi.encode(id, amt0, amt1)), (uint256));
        _flushRep();
    }

    /// @dev Curator override: the next `postBond` may skip the evidence check. The bond is still required.
    function fastTrack(uint256 id) external onlyDelegated {
        Strategy storage s = _strategy(id);
        if (msg.sender != pools[s.pool].curator) revert NotCurator();
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        fastTracked[id] = true;
        emit FastTracked(id, msg.sender);
    }

    /// @dev Curator of any existing pool. `address(0)` disables later notifications.
    function setReputationSink(address sink) external onlyDelegated {
        address who = msg.sender;
        uint256 n = poolIdList.length;
        for (uint256 i; i < n; ++i) {
            if (pools[poolIdList[i]].curator != who) continue;
            reputationSink = sink;
            return;
        }
        revert NotCurator();
    }

    /// @dev Permissionless. Applies the pending target with the caller's gas, or reverts when nothing is queued.
    ///      Opens an unlock: unlike `lazyApply`, the caller is not already inside `beforeSwap`.
    function reapply(uint256 id) external onlyDelegated {
        if (!pendingTargets[id].queued) revert NothingQueued();
        _unlockAction(Action.Reapply, abi.encode(id));
    }

    /// @dev After Freeze or Retire, once `unbondAt` has passed, the manager's shares are no longer locked.
    function unbond(uint256 id) external onlyDelegated {
        Strategy storage s = _strategy(id);
        if (msg.sender != s.manager) revert NotManager();
        if (s.stage != Stage.Frozen && s.stage != Stage.Retired) revert NotFrozen();
        if (block.timestamp < s.unbondAt) revert CooldownActive(s.unbondAt);
        uint256 sh = s.bondedShares;
        if (sh == 0) return;
        s.bondedShares = 0;
        emit Unbonded(id, msg.sender, sh);
    }

    /// @dev Shared by `submitTarget` and `queueTarget`. Does not write storage.
    function _authorizeTarget(uint256 id, Target calldata t, uint64 nonce, uint64 deadline, bytes calldata sig)
        internal
        view
        returns (Strategy storage s)
    {
        s = _strategy(id);
        if (s.stage == Stage.Retired) revert WrongStage(s.stage);
        if (nonce != s.nonce + 1) revert BadNonce(s.nonce + 1, nonce);
        if (deadline < block.timestamp) revert Expired(deadline);
        if (!_signedBy(s.manager, s.operator, _digest(id, t, nonce, deadline), sig)) revert InvalidSignature();
        IntentLib.enforce(
            t,
            pools[s.pool].key.tickSpacing,
            pools[s.pool].policy,
            PriceMemoryLib.valTick(headers[s.pool]),
            s.lastTargetAt,
            block.timestamp
        );
    }

    function _cbReapply(bytes calldata args) internal returns (bytes memory) {
        _applyQueued(abi.decode(args, (uint256)));
        return "";
    }

    /// @dev Drops the queued id, then reshapes when the target still fits. A failing reshape reverts this whole frame,
    ///      so the queue entry is restored for `reapply`.
    function _applyQueued(uint256 id) internal {
        PendingTarget memory pend = pendingTargets[id];
        if (!pend.queued) revert NothingQueued();
        Target memory t = Target({lower: pend.lower, upper: pend.upper, coreWeightBps: pend.coreWeightBps});
        bytes32 poolId = strategies[id].pool;
        _unlink(poolId, id);
        delete pendingTargets[id];
        PoolConfig storage p = pools[poolId];
        if (!IntentLib.fits(t, p.key.tickSpacing, p.policy, PriceMemoryLib.valTick(headers[poolId]))) return;
        _apply(id, t, strategies[id].nonce);
    }

    /// @dev O(1). The head advances. Any other live index is swapped with the last live id and popped.
    function _unlink(bytes32 poolId, uint256 id) internal {
        LazyQueue storage q = lazyQueue[poolId];
        uint256 n = q.ids.length;
        if (n == 0) return;
        uint256 idx = lazyPos[id];
        if (idx >= n || q.ids[idx] != id) return;
        uint256 last = n - 1;
        if (idx == q.head) {
            q.head = idx + 1;
        } else {
            uint256 moved = q.ids[last];
            q.ids[idx] = moved;
            if (moved != id) lazyPos[moved] = idx;
            q.ids.pop();
        }
        delete lazyPos[id];
    }

    function _digest(uint256 id, Target calldata t, uint64 nonce, uint64 deadline) internal view returns (bytes32) {
        return IntentLib.digest(block.chainid, address(this), id, t.lower, t.upper, t.coreWeightBps, nonce, deadline);
    }

    function _signedBy(address manager_, address operator_, bytes32 dig, bytes calldata sig)
        internal
        view
        returns (bool)
    {
        address recovered = ECDSA.tryRecoverCalldata(dig, sig);
        if (recovered != address(0) && (recovered == manager_ || recovered == operator_)) return true;
        if (manager_.code.length != 0 && SignatureCheckerLib.isValidERC1271SignatureNowCalldata(manager_, dig, sig)) {
            return true;
        }
        if (operator_.code.length != 0 && SignatureCheckerLib.isValidERC1271SignatureNowCalldata(operator_, dig, sig)) {
            return true;
        }
        return false;
    }

    /// @dev Stores the target, then reshapes. Shadow virtual capital and sensors are A3.4, so a Shadow with
    ///      empty inventory records the target and emits `legs = 0`.
    function _cbSubmit(bytes calldata args) internal returns (bytes memory) {
        (uint256 id, Target memory t, uint64 nonce) = abi.decode(args, (uint256, Target, uint64));
        _apply(id, t, nonce);
        return "";
    }

    function _cbPoke(bytes calldata args) internal returns (bytes memory) {
        (uint256 id, Target memory t) = abi.decode(args, (uint256, Target));
        _apply(id, t, strategies[id].nonce);
        return "";
    }

    function _apply(uint256 id, Target memory t, uint64 nonce) internal {
        Strategy storage s = strategies[id];
        s.target = t;
        s.nonce = nonce;
        s.lastTargetAt = uint64(block.timestamp);
        _engReshape(id);
        emit TargetApplied(id, t.lower, t.upper, t.coreWeightBps, s.legCount);
        _flush(pools[s.pool]);
    }

    /// @dev Funded only. Mints share-paid fees when `R` is above the high-water mark, then ratchets the mark.
    ///      No shares are minted when `R` has not beaten the mark, so a fee never appears without alpha.
    function crystallizeFee(uint256 id) external onlyDelegated {
        Strategy storage s = strategies[id];
        if (s.stage != Stage.Funded || s.totalShares == 0) return;
        uint256 rPre = s.stats.R;
        uint256 hwmPre = s.fee.hwmR;
        FeeLib.Result memory f = FeeLib.crystallize(
            s.totalShares, rPre, hwmPre, s.stats.peakR, s.fee.perfFeeBps, pools[s.pool].curatorCutBps
        );
        s.totalShares = f.totalShares;
        s.stats.R = f.R;
        s.stats.peakR = f.peakR;
        s.fee.hwmR = f.hwmR;
        if (f.feeShares == 0) return;
        address mgr = s.manager == address(0) ? pools[s.pool].curator : s.manager;
        if (f.managerShares != 0) shares[id][mgr] += f.managerShares;
        if (f.curatorShares != 0) shares[id][pools[s.pool].curator] += f.curatorShares;
        emit FeeCrystallized(id, rPre, hwmPre, f.feeShares);
    }

    /// @dev Called from `settle` while the PoolManager unlock is already open.
    ///      The skew scan is a delegatecall into the engine so it is not inlined into the hook.
    function applyLadder(uint256 id) external onlyDelegated {
        _engCacheSkew(strategies[id].pool);
        _applyLadder(id);
    }

    function _applyLadder(uint256 id) internal {
        // Do not outline this with an unreachable self-call. via-IR then calls that frame with a gas
        // budget that is short of a cold SLOAD, and the settle reverts while the transaction still has gas.
        Strategy storage s = strategies[id];
        if (s.stage != Stage.Shadow && s.stage != Stage.Seeded && s.stage != Stage.Funded) return;
        PoolConfig storage p = pools[s.pool];
        LadderLib.Result memory r = _eval(s, p);
        if (r.retired) {
            _retireAtCap(id, s, p);
            return;
        }
        if (r.slash) _slash(id, s, p);
        if (r.frozen) {
            _freeze(id, s, p);
            return;
        }
        if (s.stage == Stage.Seeded && r.next == Stage.Funded) _promoteFunded(id, s, p);
    }

    function _cbPostBond(address who, bytes calldata args) internal returns (bytes memory) {
        (uint256 id, uint256 a0, uint256 a1) = abi.decode(args, (uint256, uint256, uint256));
        Strategy storage s = strategies[id];
        if (who != s.manager) revert NotManager();
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        PoolConfig storage p = pools[s.pool];
        _observe(s.pool);
        (, uint160 sqrtVal) = _val(s.pool);
        uint256 quoted = ValueLib.toQuote(a0, a1, sqrtVal, p.quoteIsCurrency0);
        if (quoted < p.ladder.bMin) revert BelowMinBond(quoted, p.ladder.bMin);
        _engSensorBurn(id);
        s.idle0 = 0;
        s.idle1 = 0;
        s.totalShares = 0;
        s.stage = Stage.Seeded;
        s.stageSince = uint64(block.timestamp);
        if (shadowsByManager[s.pool][who] != 0) shadowsByManager[s.pool][who] -= 1;
        _pull(p.key.currency0, who, a0);
        _pull(p.key.currency1, who, a1);
        uint256 sh = _engDeposit(id, who, a0, a1);
        s.bondedShares = sh;
        _recordRep(id, s, RepEvent.Promoted);
        _engInitCheckpoint(id);
        _flush(p);
        emit Promoted(id, Stage.Shadow, Stage.Seeded);
        emit BondPosted(id, who, sh, quoted);
        return abi.encode(sh);
    }

    function _eligibleSeeded(Strategy storage s) internal view returns (bool) {
        return _eval(s, pools[s.pool]).eligibleSeeded;
    }

    function _eval(Strategy storage s, PoolConfig storage p) internal view returns (LadderLib.Result memory) {
        return LadderLib.evaluate(
            LadderLib.Input({
                stage: s.stage,
                n: s.stats.n,
                t: ScoringLib.evidence(s.stats.sumA, s.stats.sumA2, s.stats.n),
                tWindow: ScoringLib.windowEvidence(s.stats, p.ladder.wKill),
                maxDDBps: s.stats.maxDDBps,
                consBps: ScoringLib.consistencyBps(s.stats.nPos, s.stats.n),
                shadowsByManager: shadowsByManager[s.pool][s.manager],
                fundedCount: p.fundedIds.length,
                maxFunded: p.maxFundedStrategies
            }),
            p.ladder
        );
    }

    function _retireAtCap(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        address mgr = s.manager;
        _engSensorBurn(id);
        s.idle0 = 0;
        s.idle1 = 0;
        s.totalShares = 0;
        uint256 bond = regBond[id];
        uint256 burn = bond * REG_BURN_BPS / BPS;
        Currency q = p.quoteIsCurrency0 ? p.key.currency0 : p.key.currency1;
        _take(q, mgr, bond - burn);
        if (p.quoteIsCurrency0) p.sensorReserve0 += burn;
        else p.sensorReserve1 += burn;
        _flush(p);
        regBond[id] = 0;
        if (shadowsByManager[s.pool][mgr] != 0) shadowsByManager[s.pool][mgr] -= 1;
        s.stage = Stage.Retired;
        s.stageSince = uint64(block.timestamp);
        emit Retired(id);
    }

    /// @dev Burns `slashBps` of the bonded shares. Inventory stays, so every other holder's claim rises.
    ///      Fee shares are not part of `bondedShares`, so they are not burned.
    function _slash(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        if (slashedOnce[id] || s.bondedShares == 0) return;
        uint256 burn = s.bondedShares * p.ladder.slashBps / BPS;
        uint256 bal = shares[id][s.manager];
        if (burn > bal) burn = bal;
        if (burn > s.totalShares) burn = s.totalShares;
        if (burn == 0) return;
        shares[id][s.manager] = bal - burn;
        s.totalShares -= burn;
        s.bondedShares -= burn;
        slashedOnce[id] = true;
        emit Slashed(id, burn);
        _recordRep(id, s, RepEvent.Slashed);
    }

    function _freeze(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        FreezeReason reason =
            s.stats.maxDDBps >= p.ladder.dKill ? FreezeReason.DrawdownKill : FreezeReason.WindowEvidence;
        _removeFunded(p, id);
        s.target = strategies[p.defaultStrategyId].target;
        s.operator = address(0);
        s.unbondAt = uint64(block.timestamp) + p.ladder.bondCooldown;
        s.stage = Stage.Frozen;
        s.stageSince = uint64(block.timestamp);
        _engReshape(id);
        _flush(p);
        emit Frozen(id, reason);
        _recordRep(id, s, RepEvent.Frozen);
    }

    function _promoteFunded(uint256 id, Strategy storage s, PoolConfig storage p) internal {
        p.fundedIds.push(id);
        s.stage = Stage.Funded;
        s.stageSince = uint64(block.timestamp);
        _recordRep(id, s, RepEvent.Promoted);
        _engInitCheckpoint(id);
        emit Promoted(id, Stage.Seeded, Stage.Funded);
    }

    function _removeFunded(PoolConfig storage p, uint256 id) internal {
        uint256 n = p.fundedIds.length;
        for (uint256 i; i < n; ++i) {
            if (p.fundedIds[i] != id) continue;
            p.fundedIds[i] = p.fundedIds[n - 1];
            p.fundedIds.pop();
            return;
        }
    }
}
