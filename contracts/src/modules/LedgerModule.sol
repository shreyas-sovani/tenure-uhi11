// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";

import {EngineClient} from "./EngineClient.sol";
import {
    Stage,
    PoolConfig,
    Strategy,
    CreateParams,
    RegisterParams,
    Target,
    BenchmarkType,
    Ladder,
    Policy
} from "../interfaces/ITenureTypes.sol";
import {PriceMemoryLib} from "../libraries/PriceMemoryLib.sol";
import {ScoringLib} from "../libraries/ScoringLib.sol";
import {ValueLib} from "../libraries/ValueLib.sol";
import {Fixed} from "../libraries/Fixed.sol";

/// @title Ledger module: pool creation, sensor reserve, deposit / withdraw, previews, keeper bounty
contract LedgerModule is EngineClient {
    using PoolIdLibrary for PoolKey;

    bytes internal constant DEFAULT_PARAMS =
        abi.encode(uint256(3e18), uint256(3600), uint256(0.5e18), int24(600), int24(6000), uint16(10_000));

    constructor(IPoolManager pm, address program, address engine) EngineClient(pm, program, engine) {}

    function _execute(Action a, address who, bytes calldata args) internal override returns (bytes memory) {
        if (a == Action.CreatePool) return _cbCreate(who, args);
        if (a == Action.TopUp) return _cbTopUp(who, args);
        if (a == Action.Deposit) return _cbDeposit(who, args);
        if (a == Action.Withdraw) return _cbWithdraw(who, args);
        if (a == Action.Register) return _cbRegister(who, args);
        if (a == Action.Retire) return _cbRetire(who, args);
        if (a == Action.FundBounty) return _cbFundBounty(who, args);
        revert UnknownAction();
    }

    // ===================================================================================================
    //  Pool creation
    // ===================================================================================================

    function createPool(CreateParams calldata c) external onlyDelegated returns (bytes32 pid) {
        _validate(c);
        PoolKey memory key = PoolKey({
            currency0: Currency.wrap(c.currency0),
            currency1: Currency.wrap(c.currency1),
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: c.tickSpacing,
            hooks: IHooks(address(this))
        });
        pid = PoolId.unwrap(key.toId());
        PoolConfig storage p = pools[pid];
        if (p.key.tickSpacing != 0) revert PoolExists();
        _storePool(p, key, c);
        poolIdList.push(pid);

        _tstore(CREATING_SLOT, 1);
        int24 tick = manager.initialize(key, c.sqrtPriceX96);
        _tstore(CREATING_SLOT, 0);
        manager.updateDynamicLPFee(key, c.baseFee);
        PriceMemoryLib.init(headers[pid], rings[pid], c.kTwap, tick);

        bytes memory ret =
            _unlockAction(Action.CreatePool, abi.encode(pid, c.sensorReserve0, c.sensorReserve1, c.seed0, c.seed1));
        uint256 defaultId = abi.decode(ret, (uint256));
        emit PoolCreated(pid, msg.sender, c.currency0, c.currency1, c.tickSpacing, c.baseFee, c.exclusive, defaultId);
    }

    function _validate(CreateParams calldata c) internal pure {
        if (c.currency0 >= c.currency1) revert ParamOutOfBounds("currencyOrder");
        if (c.tickSpacing != 1 && c.tickSpacing != 10 && c.tickSpacing != 60) revert ParamOutOfBounds("tickSpacing");
        if (c.baseFee > LPFeeLibrary.MAX_LP_FEE) revert ParamOutOfBounds("baseFee");
        if (c.epochLength < 60 || c.epochLength > 7 days) revert ParamOutOfBounds("epochLength");
        if (c.kTwap < 4 || c.kTwap > 64) revert ParamOutOfBounds("kTwap");
        if (c.benchmark != BenchmarkType.FullRange) revert ParamOutOfBounds("benchmark");
        if (c.dirFeeMaxBps > 5000) revert ParamOutOfBounds("dirFeeMaxBps");
        if (c.maxFundedStrategies == 0 || c.maxFundedStrategies > 16) revert ParamOutOfBounds("maxFunded");
        if (c.leagueCapBps == 0 || c.leagueCapBps > 10_000) revert ParamOutOfBounds("leagueCap");
        if (c.leagueTurnoverBps == 0 || c.leagueTurnoverBps > 10_000) revert ParamOutOfBounds("leagueTurnover");
        if (c.perfFeeCapBps > 5000) revert ParamOutOfBounds("perfFeeCap");
        if (c.curatorCutBps > 2000) revert ParamOutOfBounds("curatorCut");
        if (c.shadowV0 == 0) revert ParamOutOfBounds("shadowV0");
        Ladder calldata l = c.ladder;
        if (l.n1 == 0 || l.n2 == 0 || l.nMax < l.n1) revert ParamOutOfBounds("ladderN");
        if (l.wKill == 0 || l.wKill > 256) revert ParamOutOfBounds("wKill");
        if (l.d1 > 10_000 || l.d2 > 10_000 || l.dKill == 0 || l.dKill > 10_000 || l.dSlash > 10_000) {
            revert ParamOutOfBounds("ladderDD");
        }
        if (l.c1 > 10_000 || l.slashBps > 10_000 || l.kDeflate > 20_000) revert ParamOutOfBounds("ladderBps");
        if (l.bMin == 0 || l.maxShadows == 0) revert ParamOutOfBounds("ladderBond");
        Policy calldata po = c.policy;
        int24 sp = c.tickSpacing;
        if (po.minWidth <= 0 || po.maxWidth < po.minWidth || po.minWidth % sp != 0 || po.maxWidth % sp != 0) {
            revert ParamOutOfBounds("policyWidth");
        }
        if (po.maxOffset < 0) revert ParamOutOfBounds("policyOffset");
    }

    function _storePool(PoolConfig storage p, PoolKey memory key, CreateParams calldata c) internal {
        p.key = key;
        p.curator = msg.sender;
        p.exclusive = c.exclusive;
        p.quoteIsCurrency0 = c.quoteIsCurrency0;
        p.kTwap = c.kTwap;
        p.maxFundedStrategies = c.maxFundedStrategies;
        p.dirFeeMaxBps = c.dirFeeMaxBps;
        p.leagueCapBps = c.leagueCapBps;
        p.leagueTurnoverBps = c.leagueTurnoverBps;
        p.perfFeeCapBps = c.perfFeeCapBps;
        p.curatorCutBps = c.curatorCutBps;
        p.baseFee = c.baseFee;
        p.bandWidth = c.bandWidth;
        p.benchmark = c.benchmark;
        p.epochLength = c.epochLength;
        p.epochStart = uint64(block.timestamp);
        p.shadowV0 = c.shadowV0;
        p.ladder = c.ladder;
        p.policy = c.policy;
    }

    function _cbCreate(address who, bytes calldata args) internal returns (bytes memory) {
        (bytes32 pid, uint256 sr0, uint256 sr1, uint256 seed0, uint256 seed1) =
            abi.decode(args, (bytes32, uint256, uint256, uint256, uint256));
        PoolConfig storage p = pools[pid];
        _pull(p.key.currency0, who, sr0 + seed0);
        _pull(p.key.currency1, who, sr1 + seed1);
        p.sensorReserve0 = sr0;
        p.sensorReserve1 = sr1;
        uint256 id = _newDefault(pid, p);
        p.defaultStrategyId = id;
        if (seed0 + seed1 > 0) _engDeposit(id, who, seed0, seed1);
        _flush(p);
        return abi.encode(id);
    }

    function _newDefault(bytes32 pid, PoolConfig storage p) internal returns (uint256 id) {
        id = _nextStrategyId++;
        Strategy storage s = strategies[id];
        s.pool = pid;
        s.program = defaultProgram;
        s.programParams = DEFAULT_PARAMS;
        s.stage = Stage.Funded;
        s.stageSince = uint64(block.timestamp);
        poolStrategyIds[pid].push(id);
        _observe(pid);
        (, int24 tick) = _spot(pid);
        (Target memory t, bool ok,) = _callProgram(s, pid, p, tick, PriceMemoryLib.valTick(headers[pid]));
        if (ok) s.target = t;
        ScoringLib.reset(s.stats, WAD, 0);
        s.fee.hwmR = WAD;
        s.cp.epoch = p.epoch;
        emit StrategyRegistered(id, pid, address(0), defaultProgram, 0);
    }

    // ===================================================================================================
    //  Sensor reserve
    // ===================================================================================================

    function topUpSensorReserve(bytes32 poolId, uint256 a0, uint256 a1) external onlyDelegated {
        _poolOf(poolId);
        _unlockAction(Action.TopUp, abi.encode(poolId, a0, a1));
        emit SensorReserveToppedUp(poolId, msg.sender, a0, a1);
    }

    function _cbTopUp(address who, bytes calldata args) internal returns (bytes memory) {
        (bytes32 pid, uint256 a0, uint256 a1) = abi.decode(args, (bytes32, uint256, uint256));
        PoolConfig storage p = pools[pid];
        _pull(p.key.currency0, who, a0);
        _pull(p.key.currency1, who, a1);
        p.sensorReserve0 += a0;
        p.sensorReserve1 += a1;
        _flush(p);
        return "";
    }

    // ===================================================================================================
    //  Deposit / withdraw
    // ===================================================================================================

    function deposit(uint256 id, uint256 amt0, uint256 amt1, uint256 minShares)
        external
        onlyDelegated
        returns (uint256 sh)
    {
        Strategy storage s = _strategy(id);
        if (s.stage != Stage.Funded) revert WrongStage(s.stage);
        if (pools[s.pool].depositsPaused) revert DepositsPausedError();
        if (amt0 == 0 && amt1 == 0) revert ZeroAmount();
        sh = abi.decode(_unlockAction(Action.Deposit, abi.encode(id, amt0, amt1, minShares)), (uint256));
    }

    function _cbDeposit(address who, bytes calldata args) internal returns (bytes memory) {
        (uint256 id, uint256 a0, uint256 a1, uint256 minShares) = abi.decode(args, (uint256, uint256, uint256, uint256));
        Strategy storage s = _strategy(id);
        PoolConfig storage p = pools[s.pool];
        if (s.stage != Stage.Funded) revert WrongStage(s.stage);
        if (p.depositsPaused) revert DepositsPausedError();
        if (!_gateAllows(s, who, id)) revert GateDenied();
        _pull(p.key.currency0, who, a0);
        _pull(p.key.currency1, who, a1);
        uint256 sh = _engDeposit(id, who, a0, a1);
        if (sh < minShares) revert SlippageShares(sh, minShares);
        _flush(p);
        emit Deposit(id, who, a0, a1, sh);
        return abi.encode(sh);
    }

    function withdraw(uint256 id, uint256 sh, uint256 min0, uint256 min1)
        external
        onlyDelegated
        returns (uint256 a0, uint256 a1)
    {
        _strategy(id);
        (a0, a1) = abi.decode(_unlockAction(Action.Withdraw, abi.encode(id, sh, min0, min1)), (uint256, uint256));
    }

    function _cbWithdraw(address who, bytes calldata args) internal returns (bytes memory) {
        (uint256 id, uint256 sh, uint256 min0, uint256 min1) = abi.decode(args, (uint256, uint256, uint256, uint256));
        Strategy storage s = _strategy(id);
        PoolConfig storage p = pools[s.pool];
        if (s.stage == Stage.Shadow) revert WrongStage(s.stage);
        _observe(s.pool);
        (uint256 o0, uint256 o1) = _engWithdraw(id, who, sh);
        if (o0 < min0) revert SlippageOut(o0, min0);
        if (o1 < min1) revert SlippageOut(o1, min1);
        _take(p.key.currency0, who, o0);
        _take(p.key.currency1, who, o1);
        _flush(p);
        emit Withdraw(id, who, sh, o0, o1);
        return abi.encode(o0, o1);
    }

    // ===================================================================================================
    //  Previews
    // ===================================================================================================

    function previewDeposit(uint256 id, uint256 amt0, uint256 amt1) external view onlyDelegated returns (uint256) {
        Strategy storage s = _strategy(id);
        PoolConfig storage p = pools[s.pool];
        Px memory px;
        (px.sqrtP,) = _spot(s.pool);
        (, px.sqrtVal) = _valWithCurrent(s.pool);
        return _quoteShares(id, s, p, amt0, amt1, px);
    }

    function previewWithdraw(uint256 id, uint256 sh) external view onlyDelegated returns (uint256, uint256) {
        return _previewWithdraw(id, strategies[id], sh);
    }

    // ===================================================================================================
    //  Strategy registry (A3.1). Virtual legs and sensors land in A3.4.
    // ===================================================================================================

    function registerStrategy(RegisterParams calldata r) external onlyDelegated returns (uint256 id) {
        id = abi.decode(_unlockAction(Action.Register, abi.encode(r)), (uint256));
    }

    function setOperator(uint256 id, address operator) external onlyDelegated {
        Strategy storage s = _managed(id);
        if (s.stage == Stage.Retired) revert WrongStage(s.stage);
        _syncFee(s);
        s.operator = operator;
        emit OperatorSet(id, operator);
    }

    function setFee(uint256 id, uint16 bps) external onlyDelegated {
        Strategy storage s = _managed(id);
        PoolConfig storage p = pools[s.pool];
        if (bps > p.perfFeeCapBps) revert FeeAboveCap(bps);
        _syncFee(s);
        uint32 effective = p.epoch;
        if (bps <= s.fee.perfFeeBps) {
            s.fee.perfFeeBps = bps;
            s.fee.pendingFeeBps = 0;
            s.fee.pendingFeeEpoch = 0;
        } else {
            s.fee.pendingFeeBps = bps;
            s.fee.pendingFeeEpoch = p.epoch + 1;
            effective = p.epoch + 1;
        }
        emit FeeSet(id, bps, effective);
    }

    function setGate(uint256 id, address gate) external onlyDelegated {
        Strategy storage s = _managed(id);
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        s.gate = gate;
        emit GateSet(id, gate);
    }

    function retire(uint256 id) external onlyDelegated {
        Strategy storage s = _strategy(id);
        if (msg.sender != s.manager) revert NotManager();
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        _unlockAction(Action.Retire, abi.encode(id));
    }

    function pauseDeposits(bytes32 poolId, bool paused) external onlyDelegated {
        PoolConfig storage p = _poolOf(poolId);
        if (msg.sender != p.curator) revert NotCurator();
        p.depositsPaused = paused;
        emit DepositsPaused(poolId, paused);
    }

    /// @dev Curator of this pool. `cap` is quote-token units. Zero disables the tip.
    function setBountyCap(bytes32 poolId, uint256 cap) external onlyDelegated {
        PoolConfig storage p = _poolOf(poolId);
        if (msg.sender != p.curator) revert NotCurator();
        bountyCap[poolId] = cap;
    }

    /// @dev Anyone. Pulls the quote token into hook claims, then credits `bountyReserve`.
    function fundBounty(bytes32 poolId, uint256 amount) external onlyDelegated {
        if (amount == 0) revert ZeroAmount();
        _poolOf(poolId);
        _unlockAction(Action.FundBounty, abi.encode(poolId, amount));
        emit BountyFunded(poolId, msg.sender, amount);
    }

    function _cbFundBounty(address who, bytes calldata args) internal returns (bytes memory) {
        (bytes32 pid, uint256 amount) = abi.decode(args, (bytes32, uint256));
        PoolConfig storage p = pools[pid];
        _pull(_quote(p), who, amount);
        _flush(p);
        bountyReserve[pid] += amount;
        return "";
    }

    function _cbRegister(address who, bytes calldata args) internal returns (bytes memory) {
        RegisterParams memory r = abi.decode(args, (RegisterParams));
        if (who == address(0) || who != r.manager) revert NotManager();
        PoolConfig storage p = _poolOf(r.pool);
        if (r.perfFeeBps > p.perfFeeCapBps) revert FeeAboveCap(r.perfFeeBps);
        if (shadowsByManager[r.pool][who] >= p.ladder.maxShadows) revert TooManyShadows();
        _checkTarget(p, r.initialTarget);

        uint256 bond = p.ladder.bondReg;
        Currency q = _quote(p);
        _pull(q, who, bond);

        uint256 id = _nextStrategyId++;
        Strategy storage s = strategies[id];
        s.pool = r.pool;
        s.manager = who;
        s.operator = r.operator;
        s.program = r.program;
        s.programParams = r.programParams;
        s.stage = Stage.Shadow;
        s.stageSince = uint64(block.timestamp);
        s.gate = r.gate;
        s.target = r.initialTarget;
        s.fee.perfFeeBps = r.perfFeeBps;
        s.fee.hwmR = WAD;
        s.backtestHash = r.backtestHash;
        s.claimedAlphaBps = r.claimedAlphaBps;
        s.claimedDDBps = r.claimedDDBps;
        s.agentId = r.agentId;
        s.cp.epoch = p.epoch;
        regBond[id] = bond;
        _engSeedShadow(id);
        shadowsByManager[r.pool][who] += 1;
        poolStrategyIds[r.pool].push(id);
        _flush(p);
        emit StrategyRegistered(id, r.pool, who, r.program, r.perfFeeBps);
        return abi.encode(id);
    }

    function _cbRetire(address who, bytes calldata args) internal returns (bytes memory) {
        uint256 id = abi.decode(args, (uint256));
        Strategy storage s = _strategy(id);
        if (who != s.manager) revert NotManager();
        if (s.stage != Stage.Shadow) revert WrongStage(s.stage);
        _engSensorBurn(id);
        s.idle0 = 0;
        s.idle1 = 0;
        s.totalShares = 0;
        PoolConfig storage p = pools[s.pool];
        uint256 bond = regBond[id];
        uint256 burn = bond * REG_BURN_BPS / BPS;
        _take(_quote(p), who, bond - burn);
        if (p.quoteIsCurrency0) p.sensorReserve0 += burn;
        else p.sensorReserve1 += burn;
        _flush(p);
        regBond[id] = 0;
        if (shadowsByManager[s.pool][who] != 0) shadowsByManager[s.pool][who] -= 1;
        s.stage = Stage.Retired;
        s.stageSince = uint64(block.timestamp);
        emit Retired(id);
        return "";
    }

    function _managed(uint256 id) internal view returns (Strategy storage s) {
        s = _strategy(id);
        if (msg.sender != s.manager) revert NotManager();
    }

    /// @dev A queued fee raise takes effect once the pool epoch has reached it.
    function _syncFee(Strategy storage s) internal {
        PoolConfig storage p = pools[s.pool];
        if (s.fee.pendingFeeEpoch != 0 && p.epoch >= s.fee.pendingFeeEpoch) {
            s.fee.perfFeeBps = s.fee.pendingFeeBps;
            s.fee.pendingFeeBps = 0;
            s.fee.pendingFeeEpoch = 0;
        }
    }

    function _quote(PoolConfig storage p) internal view returns (Currency) {
        return p.quoteIsCurrency0 ? p.key.currency0 : p.key.currency1;
    }

    function _checkTarget(PoolConfig storage p, Target memory t) internal view {
        if (t.lower == 0 && t.upper == 0) return;
        int24 sp = p.key.tickSpacing;
        if (t.lower >= t.upper || t.lower % sp != 0 || t.upper % sp != 0) revert MisalignedTicks();
        int24 w = t.upper - t.lower;
        if (w < p.policy.minWidth || w > p.policy.maxWidth) revert PolicyWidth(w);
        if (t.coreWeightBps > 10_000) revert InvalidTarget();
    }
}
