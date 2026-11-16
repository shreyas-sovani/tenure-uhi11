// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

import {TenureBase} from "./TenureBase.sol";
import {DirFeeLib} from "./libraries/DirFeeLib.sol";
import {
    PoolConfig,
    CreateParams,
    RegisterParams,
    Target,
    Strategy,
    Observation,
    LadderProgress,
    LeagueView
} from "./interfaces/ITenureTypes.sol";

/// @title Tenure: a Uniswap v4 hook where LP strategies earn AUM
/// @notice Owns a pool's liquidity on behalf of depositors and runs the Shadow -> Seeded -> Funded ladder.
/// @dev The hook is the single address. Clients bind `ITenureHook` (`scripts/export-abi.sh` copies that ABI and
///      corrects `view` mutability). Forwarders are non-view because a `view` function cannot `delegatecall`.
/// @dev Hook callbacks, epoch roll and the unlock router live here; every other entry point is forwarded by
///      `delegatecall` to a module sharing `TenureBase` storage. Unlinked modules revert `NotImplemented`.
contract TenureHook is TenureBase, IHooks, IUnlockCallback {
    address public immutable LEDGER;
    address public immutable STRATEGY;
    address public immutable LEAGUE;
    address public immutable VIEWS;

    constructor(IPoolManager pm, address program, address ledger, address strategy, address league, address views)
        TenureBase(pm, program)
    {
        LEDGER = ledger;
        STRATEGY = strategy;
        LEAGUE = league;
        VIEWS = views;
        Hooks.validateHookPermissions(
            IHooks(address(this)),
            Hooks.Permissions({
                beforeInitialize: true,
                afterInitialize: false,
                beforeAddLiquidity: true,
                afterAddLiquidity: false,
                beforeRemoveLiquidity: false,
                afterRemoveLiquidity: false,
                beforeSwap: true,
                afterSwap: true,
                beforeDonate: false,
                afterDonate: false,
                beforeSwapReturnDelta: false,
                afterSwapReturnDelta: false,
                afterAddLiquidityReturnDelta: false,
                afterRemoveLiquidityReturnDelta: false
            })
        );
    }

    modifier onlyPoolManager() {
        if (msg.sender != address(manager)) revert NotPoolManager();
        _;
    }

    // ===================================================================================================
    //  Hook callbacks
    // ===================================================================================================

    function beforeInitialize(address sender, PoolKey calldata, uint160)
        external
        view
        onlyPoolManager
        returns (bytes4)
    {
        if (sender != address(this) || _tload(CREATING_SLOT) != 1) revert NotCreatedViaHook();
        return IHooks.beforeInitialize.selector;
    }

    function beforeAddLiquidity(address, PoolKey calldata key, ModifyLiquidityParams calldata, bytes calldata)
        external
        view
        onlyPoolManager
        returns (bytes4)
    {
        // The hook's own modifyLiquidity calls skip this callback (v4 `noSelfCall`); anyone else is rejected.
        if (pools[_cdPoolId(key)].exclusive) revert ExclusivePool();
        return IHooks.beforeAddLiquidity.selector;
    }

    function beforeSwap(address, PoolKey calldata key, SwapParams calldata params, bytes calldata)
        external
        onlyPoolManager
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        bytes32 pid = _cdPoolId(key);
        _observeSwap(pid);
        _tryLazy(pid);
        PoolConfig storage p = pools[pid];
        // `dirFeeMaxBps == 0` leaves the stored dynamic fee (no override flag). The holdings scan is not here.
        uint24 fee = p.dirFeeMaxBps == 0
            ? 0
            : DirFeeLib.overrideFee(p.baseFee, p.dirFeeMaxBps, poolSkew[pid], params.zeroForOne);
        return (IHooks.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, fee);
    }

    function afterSwap(address, PoolKey calldata key, SwapParams calldata, BalanceDelta, bytes calldata)
        external
        onlyPoolManager
        returns (bytes4, int128)
    {
        bytes32 pid = _cdPoolId(key);
        _commitSwapVol(pid);
        PoolConfig storage p = pools[pid];
        // Lazy roll is not a keeper call. `_roll` does not pay; only the external `roll` does.
        if (block.timestamp >= uint256(p.epochStart) + p.epochLength) _roll(pid, p);
        return (IHooks.afterSwap.selector, 0);
    }

    /// @dev One queued target, under `LAZY_GAS`. The PoolManager unlock is already open, so this does not unlock.
    ///      A revert or an out-of-gas stipend is discarded; the swap still returns its fee.
    function _tryLazy(bytes32 pid) private {
        LazyQueue storage q = lazyQueue[pid];
        if (q.head >= q.ids.length || STRATEGY == address(0)) return;
        bytes memory data = abi.encodeWithSignature("lazyApply(bytes32)", pid);
        uint256 cap = LAZY_GAS;
        // EIP-150: a child that asks for `cap` and then runs out of gas also reverts the parent unless
        // `gasleft` covers `cap + cap/63`. The extra 2_000 is the gap between this check and the call.
        if (gasleft() < cap + cap / 63 + 2000) return;
        address module = STRATEGY;
        bool ok;
        assembly ("memory-safe") {
            ok := delegatecall(cap, module, add(data, 0x20), mload(data), 0, 0)
        }
        // A reverting apply stays queued for `reapply`, but it must not be retried on every later swap.
        if (!ok) q.head = q.head + 1;
    }

    function _cdPoolId(PoolKey calldata key) private pure returns (bytes32 pid) {
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            calldatacopy(ptr, key, 0xa0)
            pid := keccak256(ptr, 0xa0)
        }
    }

    // callbacks this hook does not use (flags are not set, the PoolManager never calls them)
    function afterInitialize(address, PoolKey calldata, uint160, int24) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function afterAddLiquidity(
        address,
        PoolKey calldata,
        ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external pure returns (bytes4, BalanceDelta) {
        revert NotImplemented();
    }

    function beforeRemoveLiquidity(address, PoolKey calldata, ModifyLiquidityParams calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        revert NotImplemented();
    }

    function afterRemoveLiquidity(
        address,
        PoolKey calldata,
        ModifyLiquidityParams calldata,
        BalanceDelta,
        BalanceDelta,
        bytes calldata
    ) external pure returns (bytes4, BalanceDelta) {
        revert NotImplemented();
    }

    function beforeDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        revert NotImplemented();
    }

    function afterDonate(address, PoolKey calldata, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        revert NotImplemented();
    }

    // ===================================================================================================
    //  Epoch roll (permissionless, O(1))
    // ===================================================================================================

    function _crystallize(uint256 id) internal override {
        _strategyCall(abi.encodeWithSignature("crystallizeFee(uint256)", id));
    }

    /// @dev Ladder transitions run in the strategy module so this contract stays under the size limit.
    function _afterObservation(uint256 id) internal override {
        _strategyCall(abi.encodeWithSignature("applyLadder(uint256)", id));
    }

    function _strategyCall(bytes memory data) private {
        if (STRATEGY == address(0)) return;
        (bool ok, bytes memory ret) = STRATEGY.delegatecall(data);
        if (!ok) {
            assembly ("memory-safe") {
                revert(add(ret, 0x20), mload(ret))
            }
        }
    }

    /// @dev Pays `msg.sender` after a successful roll. `EpochNotDue` returns before `_roll` and pays nothing.
    function roll(bytes32 poolId) external {
        PoolConfig storage p = _poolOf(poolId);
        if (block.timestamp < uint256(p.epochStart) + p.epochLength) revert EpochNotDue();
        _roll(poolId, p);
        if (bountyCap[poolId] != 0 && bountyReserve[poolId] != 0) {
            _unlockAction(Action.PayBounty, abi.encode(poolId));
        }
    }

    function poolManager() external view returns (address) {
        return address(manager);
    }

    // ===================================================================================================
    //  Unlock router
    // ===================================================================================================

    function unlockCallback(bytes calldata data) external onlyPoolManager returns (bytes memory) {
        if (_tload(LOCK_SLOT) != 1) revert Reentrancy();
        (Action a, address who, bytes memory args) = abi.decode(data, (Action, address, bytes));
        if (a == Action.Settle) {
            uint256 id = abi.decode(args, (uint256));
            _settle(id);
            _payBounty(strategies[id].pool, who);
            return "";
        }
        if (a == Action.PayBounty) {
            _payBounty(abi.decode(args, (bytes32)), who);
            return "";
        }
        address m = _moduleFor(a);
        (bool ok, bytes memory ret) =
            m.delegatecall(abi.encodeWithSignature("executeAction(uint8,address,bytes)", uint8(a), who, args));
        if (!ok) {
            assembly ("memory-safe") {
                revert(add(ret, 0x20), mload(ret))
            }
        }
        return abi.decode(ret, (bytes));
    }

    function _moduleFor(Action a) internal view returns (address m) {
        // `FundBounty` sits past `DepositLeague`, so the league range check would steal it.
        if (a == Action.FundBounty) m = LEDGER;
        else if (a == Action.Reapply) m = STRATEGY;
        else if (a <= Action.Withdraw || a == Action.Retire) m = LEDGER;
        else if (a == Action.Switch || a >= Action.DepositLeague) m = LEAGUE;
        else m = STRATEGY;
        if (m == address(0)) revert NotImplemented();
    }

    /// @dev Inside an open unlock. Pays `min(cap, reserve)` of the quote token out of bounty claims.
    ///      A zero cap or reserve pays nothing. Does not read or write `sensorReserve`.
    function _payBounty(bytes32 pid, address keeper) private {
        uint256 cap = bountyCap[pid];
        if (cap == 0) return;
        uint256 reserve = bountyReserve[pid];
        uint256 amt = cap < reserve ? cap : reserve;
        if (amt == 0) return;
        PoolConfig storage p = pools[pid];
        _take(p.quoteIsCurrency0 ? p.key.currency0 : p.key.currency1, keeper, amt);
        _flush(p);
        bountyReserve[pid] = reserve - amt;
        emit BountyPaid(pid, keeper, amt);
    }

    // ===================================================================================================
    //  Forwarders (delegatecall into modules; the module's return / revert data is passed through)
    // ===================================================================================================

    function _fwd(address m) private {
        if (m == address(0)) revert NotImplemented();
        assembly ("memory-safe") {
            calldatacopy(0, 0, calldatasize())
            let ok := delegatecall(gas(), m, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch ok
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    // ---- ledger
    function createPool(CreateParams calldata) external returns (bytes32) {
        _fwd(LEDGER);
    }

    function topUpSensorReserve(bytes32, uint256, uint256) external {
        _fwd(LEDGER);
    }

    function deposit(uint256, uint256, uint256, uint256) external returns (uint256) {
        _fwd(LEDGER);
    }

    function withdraw(uint256, uint256, uint256, uint256) external returns (uint256, uint256) {
        _fwd(LEDGER);
    }

    function previewDeposit(uint256, uint256, uint256) external returns (uint256) {
        _fwd(LEDGER);
    }

    function previewWithdraw(uint256, uint256) external returns (uint256, uint256) {
        _fwd(LEDGER);
    }

    // ---- strategy (module lands in a later step; selector is frozen)
    function registerStrategy(RegisterParams calldata) external returns (uint256) {
        _fwd(LEDGER);
    }

    function submitTarget(uint256, Target calldata, uint64, uint64, bytes calldata) external {
        _fwd(STRATEGY);
    }

    function queueTarget(uint256, Target calldata, uint64, uint64, bytes calldata) external {
        _fwd(STRATEGY);
    }

    function poke(uint256) external {
        _fwd(STRATEGY);
    }

    function settle(uint256 id) external {
        _unlockAction(Action.Settle, abi.encode(id));
        _flushRep();
    }

    function postBond(uint256, uint256, uint256) external returns (uint256) {
        _fwd(STRATEGY);
    }

    function reapply(uint256) external {
        _fwd(STRATEGY);
    }

    function unbond(uint256) external {
        _fwd(STRATEGY);
    }

    function retire(uint256) external {
        _fwd(LEDGER);
    }

    function fastTrack(uint256) external {
        _fwd(STRATEGY);
    }

    function setOperator(uint256, address) external {
        _fwd(LEDGER);
    }

    function setFee(uint256, uint16) external {
        _fwd(LEDGER);
    }

    function setGate(uint256, address) external {
        _fwd(LEDGER);
    }

    function pauseDeposits(bytes32, bool) external {
        _fwd(LEDGER);
    }

    function setBountyCap(bytes32, uint256) external {
        _fwd(LEDGER);
    }

    function fundBounty(bytes32, uint256) external {
        _fwd(LEDGER);
    }

    function setReputationSink(address) external {
        _fwd(STRATEGY);
    }

    // ---- league
    function switchStrategy(uint256, uint256, uint256, uint256) external returns (uint256) {
        _fwd(LEAGUE);
    }

    function depositLeague(bytes32, uint256, uint256, uint256) external returns (uint256) {
        _fwd(LEAGUE);
    }

    function withdrawLeague(bytes32, uint256, uint256, uint256) external returns (uint256, uint256) {
        _fwd(LEAGUE);
    }

    function rebalanceLeague(bytes32) external {
        _fwd(LEAGUE);
    }

    function previewSwitch(uint256, uint256, uint256) external returns (uint256) {
        _fwd(LEAGUE);
    }

    function previewDepositLeague(bytes32, uint256, uint256) external returns (uint256) {
        _fwd(LEAGUE);
    }

    function leagueSharesOf(bytes32, address) external returns (uint256) {
        _fwd(LEAGUE);
    }

    function getLeague(bytes32) external returns (LeagueView memory) {
        _fwd(LEAGUE);
    }

    // ---- views
    function nextStrategyId() external returns (uint256) {
        _fwd(VIEWS);
    }

    function getPoolIds() external returns (bytes32[] memory) {
        _fwd(VIEWS);
    }

    function getPoolStrategies(bytes32) external returns (uint256[] memory) {
        _fwd(VIEWS);
    }

    function getPool(bytes32) external returns (PoolConfig memory) {
        _fwd(VIEWS);
    }

    function getBounty(bytes32) external returns (uint256, uint256) {
        _fwd(VIEWS);
    }

    function getStrategy(uint256) external returns (Strategy memory) {
        _fwd(VIEWS);
    }

    function getStrategyNAV(uint256) external returns (uint256, uint256, uint256, uint256) {
        _fwd(VIEWS);
    }

    function getShadowFees(uint256) external returns (uint256, uint256, uint256, uint256) {
        _fwd(VIEWS);
    }

    function getLadderProgress(uint256) external returns (LadderProgress memory) {
        _fwd(VIEWS);
    }

    function getHistory(uint256, uint256, uint256) external returns (Observation[] memory) {
        _fwd(VIEWS);
    }

    function historyLength(uint256) external returns (uint256) {
        _fwd(VIEWS);
    }

    function getValuation(bytes32) external returns (int24, uint160) {
        _fwd(VIEWS);
    }

    function getVolatility(bytes32) external returns (uint128) {
        _fwd(VIEWS);
    }

    function sharesOf(uint256, address) external returns (uint256) {
        _fwd(VIEWS);
    }

    function isFastTracked(uint256) external returns (bool) {
        _fwd(VIEWS);
    }

    function DOMAIN_SEPARATOR() external returns (bytes32) {
        _fwd(STRATEGY);
    }

    function intentDigest(uint256, Target calldata, uint64, uint64) external returns (bytes32) {
        _fwd(STRATEGY);
    }
}
