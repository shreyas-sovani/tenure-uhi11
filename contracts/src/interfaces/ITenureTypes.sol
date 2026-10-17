// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

/// @title Tenure shared types (interface v1)
/// @notice Units: `*Bps` = 1e4 basis points; `t`, `alpha`, `R`, `S`, `B`, `H` are WAD (1e18) fixed point;
///         `Stats` / ladder thresholds `t1,t2,tKill` are WAD; `d*` / `maxDDBps` / `cons` are bps; `kDeflate` is bps
///         (1e4 = 1.0, PRD default 0.5 = 5000). All "value" fields are denominated in the pool's quote currency's
///         native units (e.g. USDC 6-decimals).

enum Stage {
    None,
    Shadow,
    Seeded,
    Funded,
    Frozen,
    Retired
}

enum BenchmarkType {
    FullRange,
    Band
}

/// @dev Reason codes carried by `Frozen(id, reason)`.
enum FreezeReason {
    DrawdownKill,
    WindowEvidence
}

/// @dev Kinds passed to the reputation sink (P1).
enum RepEvent {
    Promoted,
    Frozen,
    Slashed
}

struct Ladder {
    uint32 n1; // min observations Shadow -> Seeded
    uint32 n2; // min observations Seeded -> Funded
    int128 t1; // evidence threshold Shadow -> Seeded (WAD), before Sybil deflation
    int128 t2; // evidence threshold Seeded -> Funded (WAD)
    uint32 d1; // max relative drawdown Shadow -> Seeded (bps)
    uint32 d2; // max relative drawdown Seeded -> Funded (bps)
    uint16 c1; // min consistency (share of positive-alpha observations) Shadow -> Seeded (bps)
    uint32 dKill; // freeze drawdown (bps)
    uint32 wKill; // freeze evidence window (observations)
    int128 tKill; // freeze when windowed evidence < tKill (WAD)
    uint32 dSlash; // slash drawdown (bps)
    uint16 slashBps; // portion of bonded shares burned on slash (bps)
    uint32 mEarly; // early-kill window: freeze within this many Funded observations => slash
    uint256 bMin; // minimum bond, quote units
    uint256 bondReg; // Shadow registration bond, quote units (10% burned on retire)
    uint8 maxShadows; // Sybil cap: max concurrent Shadow strategies per manager
    uint16 kDeflate; // threshold inflation per log2(shadows by manager), bps
    uint32 nMax; // Shadow retired after this many observations without promotion
    uint32 bondCooldown; // seconds between Freeze/Retire and unbond
}

struct Policy {
    int24 minWidth;
    int24 maxWidth;
    int24 maxOffset;
    uint32 minTargetInterval;
}

struct Target {
    int24 lower;
    int24 upper;
    uint16 coreWeightBps;
}

/// @dev `kind`: 0 core, 1 lower wing (token1), 2 upper wing (token0).
struct Leg {
    int24 lower;
    int24 upper;
    uint128 liquidity;
    uint8 kind;
}

struct Checkpoint {
    uint64 ts;
    uint32 epoch;
    uint160 sqrtPriceVal;
    uint256 fgg0; // feeGrowthGlobal0X128 (FullRange benchmark) or feeGrowthInside0 of the band (Band benchmark)
    uint256 fgg1;
    uint256 navS; // per-share strategy value S (WAD) at checkpoint (post performance-fee)
    uint256 navB; // benchmark NAV (quote units) at checkpoint
    uint128 lB; // benchmark liquidity
    uint256 bFees0; // accumulated benchmark fees (not compounded)
    uint256 bFees1;
    uint128 lActive; // pool active liquidity sample at last accrue (capacity hook for S2)
}

struct Stats {
    uint32 n;
    uint32 nPos;
    int256 sumA; // WAD
    int256 sumA2; // WAD
    uint256 R; // relative index, WAD
    uint256 peakR;
    uint32 maxDDBps;
    uint256 s0; // strategy per-share value at stage start (WAD)
    uint256 b0; // benchmark NAV at stage start
    uint32 windowStart;
    int256 winSumA; // windowed sums over the last `wKill` observations (Funded freeze rule)
    int256 winSumA2;
}

struct FeeState {
    uint16 perfFeeBps;
    uint16 pendingFeeBps; // raises take effect when `pendingFeeEpoch` is reached
    uint32 pendingFeeEpoch;
    uint256 hwmR;
}

struct Strategy {
    bytes32 pool;
    address manager;
    address operator;
    address program;
    bytes programParams;
    Stage stage;
    uint64 stageSince;
    uint64 lastTargetAt;
    uint64 nonce;
    address gate;
    Target target;
    Leg[3] legs;
    uint8 legCount;
    uint256 idle0; // real claims (Seeded/Funded/Frozen) or virtual (Shadow)
    uint256 idle1;
    uint256 totalShares;
    uint256 bondedShares;
    uint64 unbondAt;
    Checkpoint cp;
    Stats stats;
    FeeState fee;
    bytes32 backtestHash; // P1
    int32 claimedAlphaBps; // P1
    uint32 claimedDDBps; // P1
    uint256 agentId; // P1 (ERC-8004)
}

struct PoolConfig {
    PoolKey key;
    address curator;
    bool exclusive;
    bool quoteIsCurrency0;
    bool depositsPaused;
    uint8 kTwap;
    uint8 maxFundedStrategies;
    uint16 dirFeeMaxBps;
    uint16 leagueCapBps;
    uint16 leagueTurnoverBps;
    uint16 perfFeeCapBps;
    uint16 curatorCutBps;
    uint24 baseFee;
    int24 bandWidth;
    BenchmarkType benchmark;
    uint32 epochLength;
    uint32 epoch;
    uint64 epochStart;
    uint32 lastLeagueEpoch;
    uint256 shadowV0; // virtual starting capital of Shadow strategies (quote units)
    Ladder ladder;
    Policy policy;
    uint256 defaultStrategyId;
    uint256[] fundedIds;
    uint256 sensorReserve0;
    uint256 sensorReserve1;
}

struct Observation {
    uint32 epoch;
    uint64 ts;
    int24 valTick;
    int24 lower;
    int24 upper;
    uint32 ddBps;
    uint128 S; // per-share strategy value (WAD)
    uint128 B; // benchmark NAV (quote units)
    uint128 H; // HODL NAV of the benchmark's initial inventory (quote units)
    uint128 R; // relative index (WAD)
    int128 alpha; // per-observation alpha (WAD)
    int128 t; // evidence score (WAD)
    uint128 nav; // strategy NAV (quote units; virtual for Shadow)
    uint128 aum; // real AUM (0 for Shadow)
}

struct CreateParams {
    address currency0;
    address currency1;
    int24 tickSpacing;
    uint24 baseFee;
    uint160 sqrtPriceX96;
    bool exclusive;
    bool quoteIsCurrency0;
    uint32 epochLength;
    uint8 kTwap;
    BenchmarkType benchmark;
    int24 bandWidth;
    uint16 dirFeeMaxBps;
    uint8 maxFundedStrategies;
    uint16 leagueCapBps;
    uint16 leagueTurnoverBps;
    uint16 perfFeeCapBps;
    uint16 curatorCutBps;
    uint256 shadowV0;
    Ladder ladder;
    Policy policy;
    uint256 sensorReserve0; // pulled from the creator into the pool's sensor reserve
    uint256 sensorReserve1;
    uint256 seed0; // optional DEFAULT-strategy seed pulled from the creator (bootstraps shares)
    uint256 seed1;
}

struct RegisterParams {
    bytes32 pool;
    address manager;
    address operator;
    address program; // address(0) => intent-managed strategy
    bytes programParams;
    Target initialTarget;
    uint16 perfFeeBps;
    address gate;
    bytes32 backtestHash;
    int32 claimedAlphaBps;
    uint32 claimedDDBps;
    uint256 agentId;
}

struct ProgramCtx {
    int24 tick;
    int24 valTick;
    uint128 sigmaTicksWad;
    int24 curLower;
    int24 curUpper;
    uint64 lastTargetAt;
    uint32 epochLength;
    int24 tickSpacing;
}

struct LadderProgress {
    Stage stage;
    uint32 n;
    uint32 nRequired;
    uint32 nMax;
    int256 t;
    int256 tRequired; // deflated T1 (Shadow) / T2 (Seeded); tKill for Funded
    int256 tWindow;
    uint32 maxDDBps;
    uint32 ddLimitBps; // d1 / d2 for promotion
    uint32 killDDBps;
    uint32 slashDDBps;
    uint16 consBps;
    uint16 consRequiredBps;
    uint256 bondRequired;
    uint64 unbondAt;
    bool eligible; // promotion conditions currently satisfied
}

struct LeagueView {
    uint256 totalShares;
    uint256 nav; // quote units
    uint256[] ids;
    uint256[] holdings; // strategy shares held by the League
    uint256[] weightsBps; // current NAV weights
    uint32 lastRebalanceEpoch;
}
