# PRD — Tenure: a Uniswap v4 hook where LP managers earn AUM

**Version:** 1.0 · 17 Oct 2026 · derived from `analysis.md`
**Target:** UHI11 Hookathon (16 Nov – 3 Dec 2026), Demo Day 11 Dec 2026
**Owner:** Shreyas (solo builder) · **Status:** approved for build

> One-liner: **"A prop firm for liquidity providers, enforced by a Uniswap v4 hook."** Strategies prove themselves on live order flow in Shadow mode with exact, oracle-free counterfactual accounting; the hook promotes the ones that beat a passive LP benchmark, lets depositors follow them, pays managers only for alpha, and demotes and slashes them when they stop delivering.

---

## Table of contents

1. Product overview
2. Goals, non-goals, success metrics
3. Personas and user stories
4. Product definition (concepts, ladder, rules, parameters)
5. Functional requirements — Must-have (P0), Should-have (P1), Optional (P2)
6. Technical architecture
7. Specifications (math, accounting, scoring, fees, intents, reshaping, gating)
8. Off-chain components (agent, keeper, flow simulator, replay harness, front end)
9. Chain, deployment, environments
10. Testing and verification plan
11. Security and threat model
12. Timeline and milestones
13. Demo script, README, submission checklist
14. What NOT to build
15. Decision log and open questions
16. Glossary

---

## 1. Product overview

### 1.1 Problem

Curated liquidity today allocates capital by trust. LP managers (Arrakis, Gamma, Steer, independent strategists, AI agents) report fee APRs that ignore impermanent loss and ignore what a passive LP would have earned in the same pool. Fees are charged on beta. Nobody is slashed for underperformance. Copy-LP products mirror a leader with lag and no accountability. After the November 2025 curator blow-ups, the market wants curation that is rules-bounded, verifiable, and carries manager downside — and no LP product delivers all three.

### 1.2 Solution

Tenure is a v4 hook that owns a pool's liquidity on behalf of depositors and runs a three-stage ladder for liquidity strategies:

| Stage | Capital | What happens |
|---|---|---|
| **Shadow** | Virtual (none) | Strategy sets target ranges; the hook measures the exact counterfactual P&L on real flow using 1‑wei sensor positions and the pool's own `feeGrowthInside`. |
| **Seeded** | Manager's bond (real) | Manager posts a bond that is deployed as the strategy's live seed capital. Same accounting, real money. |
| **Funded** | Depositors' capital | Depositors follow the strategy directly or via the pool's reputation-weighted League index. Manager earns alpha-only performance fees. Auto-freeze on drawdown breach; bond slashed on severe breach. |

Everything is benchmark-relative: each strategy is compared every epoch to a passive full-range LP of identical starting capital, computed exactly on-chain. Rebalances are swap-free. Migration between strategies is a zero-swap ledger move.

### 1.3 Positioning

Tenure is **not another vault**. It is the allocation and accountability layer that vaults, strategists, and agents compete inside. Existing managers can register as strategies. It is complementary to Uniswap Labs' pool-level hooks (StablePair, VolatilePair, DualPool).

---

## 2. Goals, non-goals, success metrics

### 2.1 Goals

G1. Win the UHI11 theme prize: deliver the most original, deeply executed, demonstrably working hook in the "Active Management & Curation" theme.
G2. A fully working end-to-end system on Ethereum Sepolia: contracts, agent/keeper, front end, tests, replay evidence.
G3. Zero infrastructure cost.
G4. Rigor that survives researcher judges: exact accounting, bounded gas, invariant tests, real-data replay.

### 2.2 Non-goals

- Mainnet deployment, audits, token, governance, upgradeability.
- A custom AMM curve or LDF framework (we use native concentrated liquidity).
- Cross-chain, FHE/ZK, MEV auctions (an am‑AMM seat auction is a P2 idea only).
- Supporting fee-on-transfer/rebasing tokens or native ETH as a pool currency (use WETH).
- A general-purpose indexer. The front end works from on-chain reads alone.

### 2.3 Success metrics (for Demo Day)

- M1. ≥ 3 strategies promoted from Shadow → Seeded → Funded on testnet with visible score histories.
- M2. ≥ 1 strategy auto-frozen and slashed after a drawdown breach, visible in UI and events.
- M3. Alpha-only fee crystallization shown: an epoch where the strategy gains but earns no fee (below HWM or below benchmark) and one where it does.
- M4. Replay harness over ≥ 20,000 real mainnet swaps with a results table in README (fees, alpha, promotions, gas).
- M5. Test suite: ≥ 120 tests, ≥ 8 invariants, fuzzing enabled, CI green.
- M6. Front end live on Vercel against Ethereum Sepolia; every user story executable from the UI.

---

## 3. Personas and user stories

### 3.1 Personas

- **Dana — Depositor.** Holds ETH/USDC, wants LP yield without picking ranges, wants to know her manager is actually good and pays only for outperformance.
- **Marco — Human manager.** Runs an off-chain model (volatility bands, order-flow signals). Wants a verifiable track record and a permissionless path to AUM.
- **Ava — Agent manager.** An autonomous bot (optionally ERC‑8004 registered) that signs targets from a model. Needs a machine-friendly API and reputation portability.
- **Priya — Pool curator.** Deploys a Tenure pool for a token pair, sets ladder rules and policy bounds, can fast-track known managers, cannot touch funds.
- **Kai — Keeper.** Any address that pokes `settle/roll/rebalanceLeague` for a small gas-reimbursing bounty (or the agent's cron).
- **Judge / analyst.** Needs to verify claims from the UI, the events, and the test suite in minutes.

### 3.2 User stories with acceptance criteria

**Depositor**

- D1. *As Dana, I can deposit ETH and USDC into a Funded strategy and receive shares.*
  AC: `deposit(strategyId, amt0, amt1, minShares)` mints shares at the current NAV/share; UI shows preview; gate (if any) is respected; deposit reverts if the strategy is not Funded or is frozen.
- D2. *As Dana, I can deposit into the League and have capital spread across top strategies automatically.*
  AC: League shares minted; allocation matches current League weights; UI shows the breakdown.
- D3. *As Dana, I can withdraw any time, pro-rata, including accrued fees.*
  AC: `withdraw(strategyId, shares, min0, min1)` burns shares and transfers both tokens; works while frozen; no lock-ups except the manager's bond.
- D4. *As Dana, I can switch from strategy A to strategy B in one transaction without any swap.*
  AC: `switchStrategy(from, to, shares, minSharesOut)` moves my pro-rata inventory from A's legs to B's legs through the hook's internal ledger; no `swap` call occurs (asserted in tests).
- D5. *As Dana, I can see for each strategy: stage, tenure (epochs), alpha vs passive LP and vs HODL, evidence score, max relative drawdown, AUM, fee, bond, gate, and range history over price.*
- D6. *As Dana, I pay performance fees only when the strategy beats the passive benchmark above its high-water mark.*
  AC: Fee crystallization event shows `R`, `HWM`, `feeShares`; tests prove zero fee when `R ≤ HWM`.

**Manager (human or agent)**

- M1. *As Marco, I can register a Shadow strategy with a refundable bond and a declared policy (fee bps, optional gate).*
- M2. *As Marco, I can set a target (range + core weight) by signing an EIP‑712 intent that anyone can submit.*
  AC: Signature by manager or delegated operator; nonce/deadline; policy bounds enforced; `TargetApplied` emitted; sensors moved.
- M3. *As Ava, I can delegate signing to an operator key and (optionally) link an ERC‑8004 agent id.*
- M4. *As Marco, I can see my strategy's ladder progress: observations, evidence score vs the deflated threshold, drawdown vs limit, consistency, epochs remaining.*
- M5. *As Marco, I can post the Seeded bond when eligible and get promoted; later get promoted to Funded automatically when thresholds are met.*
- M6. *As Marco, I earn performance fee shares only on alpha above HWM; I can withdraw unbonded fee shares anytime.*
- M7. *As Marco, I understand I will be frozen if relative drawdown breaches the kill limit and slashed on the slash limit; I can unbond after the cooldown.*
- M8. *As Marco, I can run a strategy as an on-chain program (no signer) by registering a program address and params.*
- M9. *As Marco, I can declare a backtest hash and metrics at registration, and the UI shows live-vs-declared divergence.* (P1)

**Curator**

- C1. *As Priya, I can create a Tenure pool for a pair with ladder parameters, policy bounds, benchmark type, epoch length, base fee, exclusivity flag, quote currency.*
- C2. *As Priya, I can fast-track a manager to Seeded (skip Shadow) and pause new deposits (never withdrawals).*
- C3. *As Priya, I cannot move funds, change fees retroactively, or expand hook permissions.*
  AC: No function allows curator to transfer user assets; parameters have bounds and change delays where they affect depositors.

**Keeper**

- K1. *As Kai, I can call `settle(strategyId)`, `roll(poolId)`, `rebalanceLeague(poolId)`, `poke(strategyId)` permissionlessly; the hook also rolls lazily in `afterSwap`.*

**Judge**

- J1. *As a judge, I can open the README, run `forge test`, see the replay results, open the live UI, and watch a strategy get promoted and another slashed within the demo video.*

---

## 4. Product definition

### 4.1 Core concepts

| Concept | Definition |
|---|---|
| **Pool** | A v4 pool initialized through the hook with dynamic-fee flag; liquidity is hook-owned (exclusive by default). |
| **Strategy** | A registered entity with a manager (signer/operator or program), a stage, a target, legs (positions), inventory, shares, stats, and fee state. |
| **Target** | `(tickLower, tickUpper, coreWeightBps)` — the desired range and how much of the limiting token is reserved for the in-range core bucket. |
| **Legs** | Up to 3 hook-owned positions realizing a target without swaps: core, lower wing (token1), upper wing (token0). |
| **Sensor** | A 1‑wei-liquidity position at a Shadow leg's range that keeps its ticks initialized so `feeGrowthInside` is exact. |
| **Epoch** | Fixed-length interval (`epochLength`). Observations are taken at most once per epoch per strategy. |
| **Observation** | A settlement of a strategy: computes return since last checkpoint, benchmark return, alpha, updates stats. |
| **Benchmark** | A virtual passive full-range LP initialized with the same quote-value as the strategy at stage start (configurable: `BAND(width)`). |
| **Alpha** | Per-observation `r_strategy − r_benchmark`. |
| **Evidence score** | `t = mean(α) · √n / std(α)` over the current stage's observations. |
| **Relative index R** | `(S/S0) / (B/B0)`; peak-to-trough on R gives relative drawdown. |
| **Tenure** | Number of observations in the current stage. |
| **Bond** | Manager's own capital deposited at Seeded; represented as locked ("bonded") shares; slashable by burning. |
| **League** | Per-pool index share that holds Funded strategies' shares at reputation-weighted weights. |
| **DEFAULT strategy** | Pool-owned on-chain program (wide volatility band), always Funded, no fee; the League's fallback and the frozen-strategy shape. |

### 4.2 The ladder

```mermaid
stateDiagram-v2
    [*] --> Shadow: register(bond_reg)
    Shadow --> Seeded: n>=N1 && t>=T1(k) && DD<=D1 && cons>=C1 && bond>=B_min
    Shadow --> Retired: n>=N_max || retire()
    Seeded --> Funded: n>=N2 && t>=T2 && DD<=D2
    Seeded --> Frozen: DD>=D_kill
    Funded --> Frozen: DD>=D_kill || t_window<T_kill
    Frozen --> Seeded: manager re-applies after cooldown (stats reset)
    Frozen --> Retired: unbond after cooldown
    Retired --> [*]
```

- Promotion checks run inside `settle()`; they are automatic (no admin).
- `Frozen`: management rights revoked; legs reshaped to the DEFAULT shape; deposits disabled; withdrawals and switches enabled; League reallocates away at the next rebalance.
- Slash: on `DD ≥ D_slash` (or kill within the first `M_early` Funded observations), `slashBps` of bonded shares are burned.

### 4.3 Parameters (per pool, set at creation within global bounds)

| Param | Default (demo) | Bounds | Meaning |
|---|---|---|---|
| `epochLength` | 600 s (demo) / 3600 s | [60 s, 7 d] | Observation cadence |
| `K_twap` | 16 | [4, 64] | Block-open ticks averaged for valuation |
| `benchmark` | `FULL_RANGE` | `FULL_RANGE`, `BAND(w)` | Passive benchmark |
| `N1, T1, D1, C1` | 24, 2.0, 3%, 55% | — | Shadow→Seeded: min obs, evidence, max rel. DD, consistency |
| `k_deflate` | 0.5 | [0, 2] | Threshold inflation per log2(shadows by manager) |
| `N2, T2, D2` | 12, 1.5, 4% | — | Seeded→Funded |
| `D_kill, W_kill, T_kill` | 6%, 24 obs, 0.0 | — | Freeze rule |
| `D_slash, slashBps, M_early` | 10%, 5000, 12 | — | Slash rule |
| `B_min` | 1,000 quote units | — | Minimum bond (quote-valued at post time) |
| `bond_reg` | 25 quote units | — | Shadow registration bond (10% burned on retire) |
| `maxShadowsPerManager` | 8 | — | Sybil cap |
| `perfFeeCapBps` | 3000 | — | Max manager performance fee |
| `curatorCutBps` | 1000 | ≤ 2000 | Share of perf fees to curator |
| `policy.minWidth/maxWidth` | 20 / 4000 ticks | aligned to spacing | Range width bounds |
| `policy.maxOffset` | 2000 ticks | — | Max |mid − twapTick| |
| `policy.minTargetInterval` | 60 s | — | Target cooldown |
| `baseFee` | 3000 (0.30%) | ≤ 1e6 | Pool base LP fee |
| `dirFeeMaxBps` | 30% of base | ≤ 50% | Max directional adjustment |
| `maxFundedStrategies` | 8 | ≤ 16 | League loop bound |
| `leagueCap` | 40% | — | Max weight per strategy |
| `leagueTurnover` | 25% NAV | — | Max moved per rebalance |
| `bondCooldown` | 7 d (demo: 1 h) | — | Unbond delay after freeze |

---

## 5. Functional requirements

Priority: **P0 = must ship for submission**, **P1 = should ship (strong differentiators, build after P0 is green)**, **P2 = optional if time remains**.

### 5.1 P0 — Must-have

| ID | Requirement | Acceptance criteria |
|---|---|---|
| F1 | **Pool creation through the hook** with config; `beforeInitialize` rejects pools not created via `createPool`. | Pool key uses `0x800000` dynamic fee; `tickSpacing ∈ {1,10,60}`; config stored; `PoolCreated` emitted; direct `PoolManager.initialize` with this hook reverts. |
| F2 | **Exclusive hook-owned liquidity**: `beforeAddLiquidity` reverts for everyone when `exclusive=true`. | Test: PositionManager mint reverts; hook's own `modifyLiquidity` succeeds (self-call skip). |
| F3 | **Deposits/withdrawals** per strategy with two-asset proportional shares (ERC‑6909 ids inside the hook) and ERC‑4626-style virtual-offset anti-inflation. | Round-trip fuzz loses ≤ 2 wei per token; first depositor cannot grief; dead shares minted at bootstrap. |
| F4 | **Swap-free reshape** into ≤ 3 legs from any inventory and target. | Never reverts for valid targets; no hole at current tick; uses ≤ balances; legs aligned; tests cover price below/inside/above range. |
| F5 | **Targets via EIP‑712 intents** (manager/operator) with policy bounds, nonce, deadline. | Invalid sig/nonce/deadline/policy revert with typed errors; `TargetApplied` event. |
| F6 | **On-chain programs** interface + `VolBandProgram` (τ‑reset volatility band) + pool `DEFAULT` strategy. | `poke()` applies when `shouldUpdate`; realized-vol estimator updated in `afterSwap`. |
| F7 | **Shadow stage** with virtual ledger and sensor positions; exact counterfactual fees from `feeGrowthInside`. | Test: shadow NAV equals a real position's NAV (± rounding) under identical flow when pool liquidity is dominated by others; sensors are 1 wei; sensors move with targets. |
| F8 | **Oracle-free valuation**: block-open tick ring buffer in `beforeSwap`; valuation = mean tick of last K. | Manipulation test: single-block price spike changes valuation by < 1/K of the spike. |
| F9 | **Benchmark**: virtual full-range passive LP with same starting NAV; fees via `feeGrowthGlobal`. | Unit test vs closed-form; benchmark NAV monotone in fee growth. |
| F10 | **Settlement & scoring**: `settle()` ≤ once per epoch per strategy; alpha, R, peak, DD, n, sums, consistency; evidence score. | Tests with synthetic alpha series match an off-chain reference within 1e-9. |
| F11 | **Ladder transitions** automatic in `settle()`: Shadow→Seeded (on `postBond`), Seeded→Funded, Freeze, Slash, Retire. | State machine tests for every edge; events for each transition. |
| F12 | **Alpha-only performance fee** with HWM on R, minted as shares to manager (+ curator cut). | Property: `feeShares == 0` whenever `R ≤ HWM`; HWM ratchets; fee never exceeds `perfFeeBps × outperformance`. |
| F13 | **Bond** = Seeded deposit as bonded shares; locked while stage ≥ Seeded and `bondCooldown` after freeze; **slash** by burning. | Withdraw of bonded shares reverts; slash burns exactly `slashBps`; NAV/share of others increases. |
| F14 | **League** index: deposit/withdraw; weights ∝ `max(0,t)` with cap; rebalance at most once per epoch; fallback to DEFAULT. | Rebalance moves ≤ turnover; no swaps; weights sum to 1; League NAV conserved ± rounding. |
| F15 | **Zero-swap `switchStrategy`** and League reallocation. | Assert no `Swap` event during switch; NAV conserved ± rounding. |
| F16 | **Epoch roll** permissionless + lazy in `afterSwap`; O(1). | Gas of roll < 60k; `afterSwap` overhead < 25k when no roll. |
| F17 | **Views & history** for the UI: strategy, pool, League, ladder progress, per-observation ring buffer (512). | Front end needs no indexer. |
| F18 | **Deployment** to Ethereum Sepolia canonical PoolManager with HookMiner; verified source on Etherscan. | Addresses in README; `forge script` reproducible. |
| F19 | **Agent/keeper** CLI: manager mode (VolBand brain signs intents), keeper mode (settle/roll/rebalance/poke), flow mode (replays real swaps). | Runs from one `.env`; documented. |
| F20 | **Front end**: Pools, League board, Strategy page, Deposit/Withdraw/Switch, Manager console, Ladder rules. | All user stories D1–D6, M1–M8, C1–C2 executable from UI on Ethereum Sepolia. |
| F21 | **Tests**: unit, fuzz, invariants (≥ 8), gas report; **replay harness** on ≥ 20k real swaps. | CI green; README results table. |
| F22 | **README** with architecture, math, prior art/credits, partner-integration statement, addresses, how to run. | Meets binary gates. |

### 5.2 P1 — Should-have

| ID | Requirement |
|---|---|
| S1 | **Inventory-aware directional fee** in `beforeSwap`: discount swaps that reduce pool-level skew, surcharge those that worsen it, bounded by `dirFeeMaxBps`. |
| S2 | **Capacity-adjusted shadow estimate**: at checkpoints, scale shadow fees by `L_active/(L_active+Lv)` using `getLiquidity()`; show both raw and adjusted in UI; promotion uses adjusted. |
| S3 | **Token gating** via `IGate` with `AllowlistGate` and `ERC20BalanceGate`. |
| S4 | **Declared backtest**: manager stores `(hash, claimedAlphaBps, claimedDD)` at registration; UI shows live-vs-declared divergence badge. |
| S5 | **Lazy apply**: pending target applied in `beforeSwap` (≤ 1 per swap, gas-capped) so rebalances ride on swaps. |
| S6 | **`PythBandProgram`**: center band on Pyth ETH/USD (Ethereum Sepolia) with keeper-pushed updates; staleness guard. |
| S7 | **ERC‑8004 reputation sink** (Base Sepolia deployment): hook calls `giveFeedback(agentId, score, …)` at promotions/freezes with tag `tenure`. |
| S8 | **Keeper bounty**: small quote-token tip from pool fee reserve for successful `settle/roll`. |
| S9 | **Shape param** `coreWeightBps` fully supported (reserve part of limiting token for wings). |

### 5.3 P2 — Optional

| ID | Requirement |
|---|---|
| O1 | am‑AMM-style **seat auction** for one extra Funded slot (rent to League depositors). |
| O2 | **Halmos** symbolic proofs for F12 (no fee without alpha) and F13 (slash ≤ bond). |
| O3 | **Self-swap with slippage cap** for Funded strategies to fix extreme inventory skew. |
| O4 | **ERC‑20 wrappers** for strategy/League shares; **zap-in** from a single asset. |
| O5 | **Chainlink Automation** upkeep on a Base Sepolia deployment. |
| O6 | Multi-pool manager reputation aggregation page. |

---

## 6. Technical architecture

### 6.1 System diagram

```mermaid
flowchart LR
    subgraph OffChain[Off-chain]
        A[Manager Agent<br/>signs EIP-712 targets]
        Kp[Keeper<br/>settle / roll / rebalance / poke]
        Fl[Flow simulator<br/>replays real swaps]
        UI[Next.js front end]
    end
    subgraph Chain[Ethereum Sepolia]
        PM[(PoolManager)]
        H[TenureHook<br/>callbacks + entry points]
        L1[ReshapeLib]
        L2[LedgerLib]
        L3[ShadowLib]
        L4[ScoringLib]
        L5[LadderLib]
        L6[LeagueLib]
        P1[VolBandProgram]
        P2[PythBandProgram P1]
        G1[Gates P1]
        S1[ERC8004Sink P1]
        PY[Pyth]
    end
    A -->|submitTarget| H
    Kp --> H
    Fl -->|swaps via PoolSwapTest/UniversalRouter| PM
    UI -->|reads + txs| H
    H <-->|modifyLiquidity / mint / burn claims / extsload| PM
    PM -->|beforeSwap / afterSwap / beforeAddLiquidity / beforeInitialize| H
    H --> L1 & L2 & L3 & L4 & L5 & L6
    H -->|computeTarget| P1 & P2
    H -->|canDeposit| G1
    H -->|giveFeedback| S1
    P2 --> PY
```

### 6.2 Contracts

```
src/
  TenureHook.sol              # IHooks + IUnlockCallback; external entry points; storage
  libraries/
    ReshapeLib.sol            # inventory -> legs (swap-free), tick alignment
    LedgerLib.sol             # shares, NAV, deposits/withdrawals, claims settlement
    ShadowLib.sol             # virtual ledger, sensors, counterfactual fees
    BenchmarkLib.sol          # passive full-range / band benchmark
    ScoringLib.sol            # alpha, evidence score, drawdown, consistency
    LadderLib.sol             # stage transitions, thresholds, slash/freeze
    FeeLib.sol                # HWM alpha-only fee crystallization
    LeagueLib.sol             # weights, rebalance, league shares
    IntentLib.sol             # EIP-712 hashing/verification, policy checks
    PriceMemoryLib.sol        # block-open tick ring, valuation tick
    VolLib.sol                # EWMA realized vol from block-open ticks
    Fixed.sol                 # WAD/Q128 helpers, sqrt, log2
  programs/
    IStrategyProgram.sol
    VolBandProgram.sol
    PythBandProgram.sol       # P1
  gates/
    IGate.sol, AllowlistGate.sol, ERC20BalanceGate.sol   # P1
  sinks/
    IReputationSink.sol, ERC8004Sink.sol                 # P1
  interfaces/ITenureHook.sol, ITenureEvents.sol, ITenureErrors.sol
script/
  00_DeployLibs.s.sol, 01_DeployHook.s.sol (HookMiner), 02_CreatePool.s.sol,
  03_SeedDemo.s.sol, 04_RegisterStrategies.s.sol
test/
  unit/*, fuzz/*, invariant/*, replay/Replay.t.sol, utils/*
```

Hook permission flags: `BEFORE_INITIALIZE | BEFORE_ADD_LIQUIDITY | BEFORE_SWAP | AFTER_SWAP`. (`beforeSwapReturnDelta` not needed; fee override is via the returned `lpFeeOverride` with `OVERRIDE_FEE_FLAG`.)

Large libraries (`ReshapeLib`, `ShadowLib`, `ScoringLib`, `LeagueLib`) are deployed as **external linked libraries** to stay under the 24 KB limit. Compile with `via_ir = true`, `optimizer_runs = 200`.

### 6.3 Storage model

```solidity
enum Stage { None, Shadow, Seeded, Funded, Frozen, Retired }
enum BenchmarkType { FullRange, Band }

struct PoolConfig {
    PoolKey key; address curator; bool exclusive; bool quoteIsCurrency0;
    uint32 epochLength; uint32 epoch; uint64 epochStart;
    uint24 baseFee; uint16 dirFeeMaxBps; BenchmarkType benchmark; int24 bandWidth;
    Ladder ladder; Policy policy; uint8 kTwap;
    uint256 defaultStrategyId; uint256[] fundedIds;        // bounded by maxFundedStrategies
    uint256 sensorReserve0; uint256 sensorReserve1;        // claims for 1-wei sensors
    bool depositsPaused;
}
struct Ladder { uint32 n1; uint32 n2; int128 t1; int128 t2; uint32 d1; uint32 d2; uint16 c1;
                uint32 dKill; uint32 wKill; int128 tKill; uint32 dSlash; uint16 slashBps; uint32 mEarly;
                uint256 bMin; uint256 bondReg; uint8 maxShadows; uint16 kDeflate; uint32 nMax; uint32 bondCooldown; }
struct Policy { int24 minWidth; int24 maxWidth; int24 maxOffset; uint32 minTargetInterval; }
struct Target { int24 lower; int24 upper; uint16 coreWeightBps; }
struct Leg { int24 lower; int24 upper; uint128 liquidity; uint8 kind; } // 0 core,1 lowerWing,2 upperWing
struct Checkpoint { uint64 ts; uint32 epoch; uint160 sqrtPriceVal; uint256 fgg0; uint256 fgg1;
                    uint256 navS; uint256 navB; uint128 lB; uint256 bFees0; uint256 bFees1; }
struct Stats { uint32 n; uint32 nPos; int256 sumA; int256 sumA2; uint256 R; uint256 peakR; uint32 maxDDBps;
               uint256 s0; uint256 b0; uint32 windowStart; }
struct FeeState { uint16 perfFeeBps; uint256 hwmR; }
struct Strategy {
    PoolId pool; address manager; address operator; address program; bytes programParams;
    Stage stage; uint64 stageSince; uint64 lastTargetAt; uint64 nonce; address gate;
    Target target; Leg[3] legs; uint8 legCount;
    uint256 idle0; uint256 idle1;             // real claims (Seeded/Funded) or virtual (Shadow)
    uint256 totalShares; uint256 bondedShares; uint64 unbondAt;
    Checkpoint cp; Stats stats; FeeState fee;
    bytes32 backtestHash; int32 claimedAlphaBps; uint32 claimedDDBps;   // P1
    uint256 agentId;                                                   // P1 (ERC-8004)
}
mapping(uint256 => Strategy) strategies;           // id => strategy
mapping(PoolId => PoolConfig) pools;
mapping(uint256 => mapping(address => uint256)) shares;   // strategyId => holder => shares (ERC-6909 semantics)
mapping(PoolId => League) leagues;                  // league shares + holdings per strategy
mapping(uint256 => Observation[512]) history; mapping(uint256 => uint16) historyHead;
mapping(address => uint8) shadowsByManager;
// transient: block-open ring per pool, reentrancy/JIT lock, pending lazy-apply
```

### 6.4 Callback and entry-point flows

```mermaid
sequenceDiagram
    participant U as Depositor
    participant H as TenureHook
    participant PM as PoolManager
    U->>H: deposit(strategyId, amt0, amt1, minShares)
    H->>H: checks: stage==Funded, !frozen, gate, !paused
    H->>PM: unlock(Action.Deposit, ...)
    PM-->>H: unlockCallback
    H->>PM: sync(c0); transferFrom(U, PM); settle(); sync(c1); transferFrom; settle()
    H->>PM: mint(hook, c0, amt0); mint(hook, c1, amt1)   // ERC-6909 claims
    H->>H: accrue(strategy) ; shares = f(NAV before, amounts) ; mint shares
    H->>H: ReshapeLib: legs = compute(idle0+amt0, idle1+amt1, target, tick)
    H->>PM: modifyLiquidity(leg_i) x legCount  (self-call: callbacks skipped)
    H->>PM: burn(hook, c, owed) to settle negative deltas
    PM-->>H: return
    H-->>U: Deposit event
```

```mermaid
sequenceDiagram
    participant R as Router/Swapper
    participant PM as PoolManager
    participant H as TenureHook
    R->>PM: swap(key, params)
    PM->>H: beforeSwap(sender, key, params)
    H->>H: PriceMemory.observe(): if new block push slot0.tick
    H->>H: (P1) lazyApply: apply ≤1 pending target under gas cap
    H->>H: (P1) fee = base ± dirFee(skew, direction)
    H-->>PM: (selector, ZERO_DELTA, fee | OVERRIDE_FLAG)
    PM->>PM: execute swap against hook-owned legs
    PM->>H: afterSwap(sender, key, params, delta)
    H->>H: VolLib.update(tick)
    H->>H: if now >= epochStart+epochLength: roll() (O(1))
    H-->>PM: (selector, 0)
```

Entry points (all enforce policy themselves — never rely on callbacks because of `noSelfCall`):

| Function | Who | Effect |
|---|---|---|
| `createPool(CreateParams)` | anyone (becomes curator) | stores config, `PoolManager.initialize`, creates DEFAULT strategy, seeds sensor reserve |
| `registerStrategy(RegisterParams)` | manager | pays `bondReg` (quote), stage=Shadow, initial target, sensors, checkpoint |
| `submitTarget(id, Target, sig)` | anyone | verifies EIP‑712 by manager/operator; policy; accrue; reshape; move sensors/legs |
| `poke(id)` | anyone | program strategies: computeTarget → policy → reshape |
| `settle(id)` | anyone | observation + stats + ladder transition + fee crystallization (Funded) |
| `roll(poolId)` | anyone | epoch++ if due |
| `postBond(id, amt0, amt1)` | manager | Shadow→Seeded if eligible: deposits bond as bonded shares; stats reset for stage |
| `deposit / withdraw / switchStrategy` | depositor | ledger ops (Funded only for deposits) |
| `depositLeague / withdrawLeague / rebalanceLeague` | depositor / anyone | League ops |
| `setOperator(id, addr)`, `setFee(id, bps)` (only lower, or raise with 1-epoch delay), `setGate(id, addr)` (only at Shadow) | manager | config |
| `retire(id)`, `unbond(id)` | manager | exits with cooldown rules |
| `fastTrack(id)`, `pauseDeposits(poolId, bool)` | curator | limited powers |

`unlockCallback` dispatches on a typed `Action` enum and reverts on unknown actions; `msg.sender == poolManager` enforced; action-specific authorization is checked **before** `unlock` and re-checked inside the callback.

---

## 7. Specifications

Notation: `WAD = 1e18`; prices as `sqrtPriceX96`; `Q128 = 2^128`; `P` = token1 per token0; quote currency `q ∈ {0,1}` (default 1). All "value" is in quote units.

### 7.1 Valuation price (oracle-free)

- In `beforeSwap`, if `block.number > lastBlock[pool]`: push `slot0.tick` into ring `ticks[pool][K]`; `lastBlock = block.number`.
- `valTick = round(Σ ring / K)`; `sqrtPriceVal = TickMath.getSqrtPriceAtTick(valTick)`; `P_val = sqrtPriceVal² / 2^192`.
- Rationale: block-open prices are set by the previous block's last trade and cannot be changed by the current transaction; averaging K blocks bounds single-block manipulation to ~1/K of the move.

### 7.2 Position value

For a leg `(L, a, b)` at `sqrtP`: `(x, y) = LiquidityAmounts.getAmountsForLiquidity(sqrtP, sqrtP_a, sqrtP_b, L)`.
`value = y + x·P` if `q = 1`, else `x + y / P`. Use `FullMath.mulDiv` with `sqrtP²` to avoid precision loss: `x·P = mulDiv(mulDiv(x, sqrtP, 2^96), sqrtP, 2^96)`.

### 7.3 Strategy NAV

`NAV_s = Σ_legs value(leg, sqrtPriceVal) + idle_q + idle_{¬q}·P + unaccruedFees`.
`accrue(id)` is called before any change to legs: for Seeded/Funded, fees are realized by the PoolManager when liquidity is modified (poke with `liquidityDelta = 0` at settle); for Shadow, `fees_i += Lv_leg × (feeGrowthInside_i(now) − feeGrowthInside_i(last)) / Q128` per leg, then `idle_i += fees_i`.

### 7.4 Shadow virtual ledger and sensors

- At registration the virtual inventory is `V0` quote units (default `V0 = 10,000`, WAD-scaled) split 50/50 by value at `sqrtPriceVal`: `idle_q = V0/2`, `idle_{¬q} = (V0/2)/P`. This is the same starting composition as the benchmark, so inception alpha is exactly zero.
- Legs are computed by `ReshapeLib` from virtual balances exactly as for real strategies; **no `modifyLiquidity` for virtual liquidity**. For each leg, a **sensor** position `(lower, upper, liquidity = 1, salt = keccak(id, legIndex))` is minted from the pool's `sensorReserve` claims; old sensors are burned on target change. Sensor liquidity never counts toward the strategy's NAV (dust, ignored).
- `feeGrowthInside` per leg is read with `StateLibrary.getFeeGrowthInside(pm, poolId, lower, upper)` at `accrue` time and stored per leg as `fgiLast0/1`.
- Correctness condition: both ticks are initialized from the moment the sensor is minted; the checkpoint is taken at that moment, so deltas are exact afterwards.
- Capacity adjustment (P1): `adj = L_active / (L_active + Lv)` sampled at accrue when `valTick ∈ [lower, upper)`; store raw and adjusted fees; promotion uses adjusted.

### 7.5 Benchmark

- Initialized at stage start with `NAV_b0 = NAV_s0`, split 50/50 by value at `sqrtPriceVal`: `y_b = NAV_b0/2`, `x_b = (NAV_b0/2)/P`.
- `FullRange`: `L_b = LiquidityAmounts.getLiquidityForAmounts(sqrtPriceVal, sqrtP_min, sqrtP_max, x_b, y_b)`; store `fgg0, fgg1` at checkpoint.
- Fees since checkpoint: `bFees_i += L_b × (fgg_i(now) − fgg_i(cp)) / Q128` (benchmark does not compound).
- `NAV_b = value((L_b, minTick, maxTick), sqrtPriceVal) + bFees_q + bFees_{¬q}·P`.
- `Band(w)`: same but range `[valTick0 − w, valTick0 + w]` and a sensor at that range (uses `feeGrowthInside`).
- HODL (display only): `NAV_h = y_b + x_b·P`.

### 7.6 Observation and statistics

At `settle(id)` (requires `pool.epoch > cp.epoch`):

```
accrue(id)
S_t = NAV_s / max(totalShares, 1)        // for Shadow, totalShares = 1 (virtual)
B_t = NAV_b                               // benchmark is per unit (no shares)
rS = S_t·WAD / S_{t-1} − WAD ; rB = B_t·WAD / B_{t-1} − WAD
α  = rS − rB                              // int256 WAD
n += 1 ; sumA += α ; sumA2 += α²/WAD ; nPos += (α > 0)
R  = R · (WAD + rS) / (WAD + rB)          // relative index
peakR = max(peakR, R) ; DD = (peakR − R)·1e4 / peakR  (bps) ; maxDD = max(maxDD, DD)
mean = sumA / n ; var = sumA2 / n − mean²/WAD ; std = sqrtWad(max(var, ε))
t = mean · sqrt(n) / std                  // WAD; sqrt(n) via sqrt(n·WAD²)
cons = nPos·1e4 / n
checkpoint ← (now, epoch, sqrtPriceVal, fgg, NAV_s, NAV_b, L_b, bFees)
push history Observation{epoch, ts, S_t, B_t, α, t, DD, lower, upper, nav, aum}
```

- Multi-epoch gaps (keeper missed epochs) are a single observation (conservative).
- `ε = 1e-12·WAD` prevents division by zero; if `n < 3`, `t = 0`.
- Stats reset at each stage transition (`s0, b0, R = WAD, peakR = WAD`), but the full history remains.

### 7.7 Ladder rules (evaluated in `settle`)

```
deflatedT1 = t1 + kDeflate · log2(shadowsByManager[manager])   // log2 as integer bit-length−1, WAD-scaled
Shadow:  eligibleSeeded = n ≥ n1 && t ≥ deflatedT1 && maxDD ≤ d1 && cons ≥ c1
         if n ≥ nMax && !eligibleSeeded → Retired (bondReg − 10% returned)
Seeded:  if maxDD ≥ dKill → Frozen
         else if n ≥ n2 && t ≥ t2 && maxDD ≤ d2 → Funded (fundedIds.push, requires < maxFunded)
Funded:  if maxDD ≥ dKill || (n ≥ wKill && tWindow < tKill) → Frozen
         if maxDD ≥ dSlash || (Frozen && n < mEarly) → slash(slashBps)
```

`postBond(id)` is the manager's action that completes Shadow→Seeded when `eligibleSeeded`: it deposits real tokens with quote value ≥ `bMin`, converts the strategy from virtual to real ledger (virtual balances discarded; real legs minted from the bond), marks shares as bonded, resets stats.

Freeze: `stage = Frozen`; `target = DEFAULT.target` (reshape); `operator = 0`; `fundedIds.remove(id)`; `unbondAt = now + bondCooldown`.

### 7.8 Performance fee (Funded only)

At the end of `settle` for Funded strategies, **before** computing `S_t` for the observation use pre-fee NAV; then:

```
if R > hwmR:
    outperf = (R − hwmR)·WAD / R                       // fraction of NAV that is "alpha above HWM"
    feeShares = totalShares · outperf / WAD · perfFeeBps / 1e4
    curatorShares = feeShares · curatorCutBps / 1e4 ; managerShares = feeShares − curatorShares
    mint(manager, managerShares) ; mint(curator, curatorShares) ; totalShares += feeShares
    R = R · totalSharesBefore / totalShares              // dilution lowers NAV/share, so the index moves down
    hwmR = R                                             // ratchet to the post-fee index
    peakR = max(peakR, R)                                // drawdown is measured from the post-fee peak
```

Properties (tested): no fee when `R ≤ hwmR`; HWM never decreases; the same outperformance is never charged twice; fee is paid in shares so no liquidity is removed; manager fee shares are unbonded and withdrawable.

### 7.9 Bond and slashing

- `bondedShares` = shares minted by `postBond` (and any manager top-ups flagged as bond).
- Locked while `stage ∈ {Seeded, Funded}` and until `unbondAt` after Frozen/Retired.
- `slash(bps)`: `burn = bondedShares · bps / 1e4`; `bondedShares −= burn`; `totalShares −= burn`; NAV unchanged → NAV/share rises for remaining holders. Emit `Slashed(id, burn)`.
- Fee shares are never slashed (only bonded shares), keeping incentives clean.

### 7.10 Swap-free reshape (`ReshapeLib.compute`)

Inputs: `b0, b1` (inventory), target `(a, b, coreWeightBps)`, `tick` (slot0), `spacing`. Output: ≤ 3 legs with liquidity, plus leftover `idle0, idle1`.

```
tf = floorToSpacing(tick) ; tcu = tf + spacing
require a < b, aligned, (b − a) ∈ [minWidth, maxWidth]
if tick < a:            // entirely above price: only token0 can be placed
    L = liquidityForAmount0(sqrt(a), sqrt(b), b0) ; legs = [(a,b,L,upper)] ; idle1 = b1
elif tick ≥ b:          // entirely below: only token1
    L = liquidityForAmount1(sqrt(a), sqrt(b), b1) ; legs = [(a,b,L,lower)] ; idle0 = b0
else:
    // core bucket [tf, tcu] takes both tokens; limiting side scaled by coreWeight
    L0max = liquidityForAmount0(sqrtP, sqrt(tcu), b0)
    L1max = liquidityForAmount1(sqrt(tf), sqrtP, b1)
    Lcore = min(L0max, L1max) · coreWeightBps / 1e4
    (c0, c1) = amountsForLiquidity(sqrtP, sqrt(tf), sqrt(tcu), Lcore)   // round up
    r0 = b0 − c0 ; r1 = b1 − c1
    legs = [(tf, tcu, Lcore, core)]
    if tcu < b && r0 > 0: legs += (tcu, b, liquidityForAmount0(sqrt(tcu), sqrt(b), r0), upper)
    if a < tf && r1 > 0:  legs += (a, tf, liquidityForAmount1(sqrt(a), sqrt(tf), r1), lower)
    idle = whatever cannot be placed (e.g., a == tf)
```

Guarantees: no swap; no liquidity hole at the current tick when `coreWeightBps > 0`; amounts never exceed inventory (round liquidity down, amounts up, then clamp); legs aligned to spacing; deterministic.

Applying a target for a real strategy: `accrue` → burn all legs (`modifyLiquidity(−L)`, collects fees into claims) → `compute` → mint legs → settle deltas via claims. For a Shadow strategy: same but legs are virtual and sensors are burned/minted.

### 7.11 Directional inventory fee (P1)

```
skew_s = (v0 − v1) / (v0 + v1) per Funded strategy (quote-valued legs + idle), WAD in [−1, 1]
skew_pool = Σ NAV_s · skew_s / Σ NAV_s
if zeroForOne (sells token0 to pool → pool gains token0):   fee = base · (1 + dirFeeMax · skew_pool)
else (buys token0 from pool → pool sheds token0):            fee = base · (1 − dirFeeMax · skew_pool)
clamp fee to [0, 2·base]; return with OVERRIDE_FEE_FLAG
```
`skew_pool` is cached at `settle`/`reshape` time (not recomputed per swap) to keep `beforeSwap` cheap.

### 7.12 Realized volatility (`VolLib`)

In `afterSwap`, when a new block is observed: `d = tick_now − tick_prevBlockOpen`; `ewmaVar = (λ·ewmaVar + (1−λ)·d²)`, `λ = 0.97` (WAD). `σ_ticks = sqrt(ewmaVar)` per block. Exposed in `ProgramCtx`.

### 7.13 Programs

```solidity
struct ProgramCtx { int24 tick; int24 valTick; uint64 sigmaTicksWad; int24 curLower; int24 curUpper; uint64 lastTargetAt; uint32 epochLength; }
interface IStrategyProgram {
  function computeTarget(PoolId pool, ProgramCtx calldata ctx, bytes calldata params)
    external view returns (Target memory t, bool shouldUpdate);
}
```
`VolBandProgram` params `(k, horizonBlocks, tau, minW, maxW, coreWeightBps)`:
`half = clamp(k·σ·√horizon, minW, maxW)`; `center = valTick`; `shouldUpdate = |tick − curCenter| > tau·curHalf || first`. Output aligned to spacing. The pool `DEFAULT` strategy uses `(k=3, horizon=3600, tau=0.5, minW=600, maxW=6000, core=10000)`.

### 7.14 Intents (EIP‑712)

```
Domain: name="Tenure", version="1", chainId, verifyingContract=hook
Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)
```
`submitTarget(id, t, nonce, deadline, sig)`: recover signer; require `signer ∈ {manager, operator}` (ERC‑1271 supported for contract managers); `nonce == strategy.nonce + 1`; `deadline ≥ now`; policy: width bounds, `|mid − valTick| ≤ maxOffset`, `now − lastTargetAt ≥ minTargetInterval`, aligned ticks. Then apply.

### 7.15 League

- `league.shares[holder]`, `league.totalShares`, `league.holdings[strategyId]` (strategy shares held by the League).
- `NAV_L = Σ holdings_i · S_i`.
- `depositLeague(amt0, amt1, minShares)`: mint League shares at `NAV_L/totalShares`; tokens are deposited into strategies according to current weights (mint strategy shares to League).
- `rebalanceLeague(pool)` (≤ once per epoch; requires all `fundedIds` settled this epoch):
  `score_i = max(0, t_i) · (1 − maxDD_i)`; `w_i = min(cap, score_i / Σ score)`; renormalize; residual → DEFAULT. Move from over-weight to under-weight strategies via internal `switch` moves with total ≤ `leagueTurnover · NAV_L`.
- `withdrawLeague(shares)`: pro-rata burn across holdings → tokens out.

### 7.16 Gating (P1)

`IGate.canDeposit(address who, uint256 strategyId) view returns (bool)`. Checked in `deposit`/`switchStrategy` (destination) only; withdrawals never gated.

### 7.17 Events

`PoolCreated, StrategyRegistered, TargetApplied(id, lower, upper, core, legs), Settled(id, epoch, S, B, alpha, t, ddBps, navS, navB), Promoted(id, from, to), Frozen(id, reason), Slashed(id, burned), Retired(id), FeeCrystallized(id, R, hwm, feeShares), Deposit(id, who, a0, a1, shares), Withdraw(...), Switched(from, to, who, shares, sharesOut), LeagueDeposit/Withdraw/Rebalanced(pool, ids, weights), EpochRolled(pool, epoch, valTick), SensorMoved(id, leg, lower, upper)`.

---

## 8. Off-chain components

### 8.1 Agent / keeper CLI (`agent/`, TypeScript, viem)

- `tenure manager --strategy <id> --brain volband|pyth|csv` — computes a target every N seconds; signs EIP‑712 with the operator key; submits `submitTarget` (or writes a pending intent for lazy apply, P1).
- `tenure keeper --pool <id>` — loop: `roll` when due → `settle` every strategy with `cp.epoch < epoch` → `rebalanceLeague` → `poke` program strategies.
- `tenure flow --pool <id> --dataset data/unichain_ethusdc_*.json --scale 0.01 --speed 20x` — replays real swap sequences through `PoolSwapTest`/`UniversalRouter` so the testnet pool has realistic flow during the demo.
- `tenure fetch-swaps --chain unichain --pool <poolId> --from <block> --to <block>` — pulls `Swap` logs from a public RPC into JSON (used once, committed to `data/`).
- Config via `.env`: RPC, keys (operator, keeper), addresses (`deployments/ethereum-sepolia.json`).

### 8.2 Replay harness (`test/replay/Replay.t.sol`)

- Loads `data/*.json` via `vm.readFile` + `vm.parseJson`; deploys PoolManager + hook locally; creates pool; registers a bundle of strategies (DEFAULT, 3 VolBand variants, 2 scripted-intent strategies, 1 deliberately bad "far range" strategy, 1 Sybil cluster of 6 random bands); replays ≥ 20k swaps with time warps to produce epochs; keeper logic in-test.
- Outputs `out/replay_results.json` (per strategy: n, α mean, t, maxDD, promotions, fee shares, gas per op) and a Markdown table for the README; a small TS script renders PNG charts (NAV vs benchmark; range vs price).
- Asserts: DEFAULT never freezes; the bad strategy never promotes; at least one VolBand promotes; Sybil cluster promotions ≤ 1 with deflation on vs ≥ 2 with deflation off (demonstrates the mechanism).

### 8.3 Front end (`web/`, Next.js 15 App Router, wagmi v2 + viem, RainbowKit, Tailwind, shadcn/ui, recharts)

Pages:
1. **/pools** — pools with AUM, epoch, valuation price, base fee, #strategies per stage.
2. **/pool/[id]** (League board) — table: strategy, stage badge, tenure, α (cum, vs passive / vs HODL), evidence score vs threshold, max DD, AUM, fee bps, gate; League weights donut; "Deposit to League".
3. **/strategy/[id]** — NAV vs benchmark vs HODL chart; range-over-price ribbon chart (legs vs price history); observations table; ladder progress bars; manager/operator/agent; declared-backtest divergence badge (P1); Deposit / Withdraw / Switch panel.
4. **/manage** — register strategy (intent or program), bond, fee, gate; set target (sign & submit) with policy preview; program params; stage progress; unbond/retire.
5. **/rules** — ladder parameters and formulas rendered from on-chain config (no hardcoding).
6. **/admin** (curator) — create pool, fast-track, pause deposits, flow simulator controls for the demo.

Data: multicall reads (`getPool`, `getStrategy`, `getHistory(id, from, n)`, `previewDeposit`, `getLeague`); events via `viem.getLogs` with block-range chunking for charts; no server. Wallet: Ethereum Sepolia chain config; faucet link.

UX requirements: all amounts shown in quote currency with token breakdown; every transaction button disabled with a reason when preconditions fail (stage, gate, cooldown); explicit "this is testnet" banner; dark theme; mobile-usable tables.

---

## 9. Chain, deployment, environments

- **Primary:** Ethereum Sepolia (11155111). PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`; PositionManager `0x429ba70129df741B2Ca2a85BC3A2a3328e5c09b4`; StateView `0xe1dd9c3fa50edb962e442f60dfbc432e24537e4c`; Quoter `0x61b3f2011a92d183c7dbadbda940a7555ccf9227`; UniversalRouter `0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b`; PoolSwapTest `0x9b6b46e2c869aa39918db7f52f5557fe577b6eee`; PoolModifyLiquidityTest `0x0c478023803a644c94c4ce1c1e7b9a087e411b0a`; Permit2 `0x000000000022D473030F116dDEE9F6B43aC78BA3`; RPC `https://ethereum-sepolia-rpc.publicnode.com`; explorer `sepolia.etherscan.io`. Re-verify on `developers.uniswap.org/docs/protocols/v4/deployments` before deploying.
- **Secondary (P1, for ERC‑8004 sink):** Base Sepolia (84532). PoolManager `0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408`; PositionManager `0x4b2c77d209d3405f41a037ec6c77f7f5b8e2ca80`; ERC‑8004 Identity `0x8004A818BFB912233c491871b3d84c89A494BD9e`, Reputation `0x8004B663056A597Dffe9eCcC1965A193B7388713`.
- **Tokens:** deploy `MockWETH`/`MockUSDC` (mintable, faucet function) for the demo pool to avoid dependence on third-party testnet tokens; also support any ERC‑20 pair.
- **Pyth (P1):** ETH/USD id `0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace` (chain-independent); Hermes `https://hermes.pyth.network`. Read the Ethereum Sepolia price-feed contract from Pyth's EVM address list before deploying `PythBandProgram`. The Unichain Sepolia contract `0x2880aB155794e7179c9eE2e38200202908C17B43` is not the deployment-chain contract.
- **Hook address mining:** `HookMiner.find(CREATE2_DEPLOYER 0x4e59b44847b379578588920cA78FbF26c0B4956C, flags, creationCode, args)`; deploy via CREATE2; assert `address(hook)` flags.
- **Toolchain:** Foundry (stable), Solidity `0.8.26`, `v4-core`/`v4-periphery` pinned to the versions in `uniswapfoundation/v4-template`, OpenZeppelin `uniswap-hooks` (optional base), Solady (`FixedPointMathLib`, `SafeTransferLib`). Node 20, pnpm.
- **Environments:** `local` (anvil, replay), `ethereum-sepolia` (demo), `base-sepolia` (P1). `deployments/*.json` consumed by agent and web.
- **Cost:** $0. Faucets: QuickNode (12 h), Circle, thirdweb. Keep 3 funded EOAs (deployer, keeper, flow bot) with ≥ 0.5 ETH each before Demo Day.

---

## 10. Testing and verification plan

### 10.1 Unit (Foundry)

- `ReshapeLib`: below/inside/above price; `coreWeight` 0/50/100%; spacing 1/10/60; extreme ticks; inventory one-sided; no hole; amounts ≤ inventory.
- `LedgerLib`: deposit/withdraw/switch; share math with virtual offset; first-deposit; dust.
- `ShadowLib`: sensor lifecycle; exactness test (shadow vs real position under identical flow); fee accrual across target changes.
- `BenchmarkLib`: closed-form full-range value; fee growth accounting; band variant.
- `ScoringLib`: alpha series → (mean, std, t, DD, cons) vs TypeScript reference (fixtures).
- `LadderLib`: every transition and every "not yet" branch; deflation; nMax retire; early-kill slash.
- `FeeLib`: zero fee cases; HWM ratchet; curator cut; dilution math.
- `IntentLib`: EIP‑712 digest vs viem `hashTypedData`; ERC‑1271; nonce; deadline; policy violations.
- `LeagueLib`: weights with cap/renormalize; turnover cap; fallback to DEFAULT.
- Hook callbacks: `beforeInitialize` rejection; exclusivity; price ring; vol EWMA; lazy roll; fee override bounds.

### 10.2 Fuzz

- Deposit/withdraw round trips (amounts, prices, targets) → loss ≤ 2 wei/token.
- Reshape never reverts for valid inputs; invariants on legs.
- Fee crystallization: random `R, hwm, perfBps` → properties hold.
- Scoring: random alpha series → `t` finite, `DD ∈ [0, 1e4]`.

### 10.3 Invariants (handler-based, `forge test --mt invariant`)

| ID | Invariant |
|---|---|
| I1 | **Solvency:** Σ over strategies (leg amounts at any price + idle claims) ≤ hook's claims + positions; no address can withdraw more than its pro-rata NAV. |
| I2 | **Exclusivity:** in exclusive pools, all pool liquidity is owned by the hook. |
| I3 | **No fee without alpha:** `FeeCrystallized.feeShares > 0 ⇒ R_pre > hwm_pre`. |
| I4 | **Bond lock:** bonded shares cannot be transferred/withdrawn while locked. |
| I5 | **Slash bound:** cumulative burned ≤ initial bonded shares. |
| I6 | **No dilution attack:** NAV/share for a holder never decreases due to others' deposits/withdrawals (beyond rounding bound). |
| I7 | **Sensors:** every active Shadow leg has exactly one 1‑wei sensor at its range; no orphan sensors. |
| I8 | **Policy everywhere:** every state-changing entry point enforces its authorization even when invoked through `unlock` paths (handler tries all paths). |
| I9 | **Roll O(1):** gas of `roll` bounded regardless of #strategies. |
| I10 | **Zero-swap migration:** `switchStrategy`/`rebalanceLeague` emit no `Swap`. |

### 10.4 Symbolic (P2)

Halmos on `FeeLib.crystallize` (I3) and `LadderLib.slash` (I5).

### 10.5 Replay and testnet e2e

- Replay harness per §8.2 with thresholds asserted.
- `script/e2e.sh`: deploy → create pool → seed → register 6 strategies → run flow 30 min → keeper → assert promotions/fees/freeze via `cast` → print summary. Run before recording the demo.

### 10.6 CI

GitHub Actions: `forge fmt --check`, `forge build --sizes` (fail if > 24 KB), `forge test -vvv`, `forge snapshot --check` (gas regressions), web `pnpm build`, agent `pnpm test`.

---

## 11. Security and threat model

| Threat | Control |
|---|---|
| Callback-skip bypass (`noSelfCall`) | Authorization in entry points and `unlockCallback`; typed actions; I8. |
| Reentrancy via PoolManager callbacks during our own `unlock` | Transient reentrancy guard; JIT-style lock during reshape; no external calls to untrusted contracts inside callbacks except `IGate`/programs which are `view` and gas-capped. |
| Rounding/inflation (Bunni failure mode) | Virtual-share offset, dead shares, round against user, I1/I6, fuzz. |
| Valuation manipulation | Block-open K-block mean; same price for strategy and benchmark; target cooldown. |
| Sybil/multiple comparisons | Registration bond with burn, per-manager cap, deflated threshold, consistency rule, `nMax`. |
| Malicious program/gate contracts | `view` calls with explicit gas limit (`gas: 200k`), try/catch → treat failure as "no update"/"deny". |
| Curator abuse | No fund access; parameter bounds; fee changes only downward or delayed; deposits pause but never withdrawals. |
| Manager abuse | Policy bounds on targets; bond; freeze; slash; fee cap. |
| Griefing settle/roll | Permissionless and idempotent; bounded gas; no dependence on a specific keeper. |
| Sensor reserve exhaustion | Reserve top-up by anyone; registration requires reserve ≥ threshold. |
| Front-running intents | Documented; lazy apply option; production note on private RPC/flashblocks. |
| Token edge cases | Reject fee-on-transfer/rebasing at pool creation (balance-check on first deposit); WETH only. |

Out of scope on testnet but documented: oracle risk in `PythBandProgram` (staleness guard), L2 sequencer downtime, governance.

---

## 12. Timeline and milestones

Today is 17 Oct 2026. Production code must be written during the Hookathon (16 Nov – 3 Dec). The pre-period is for design, spikes (throwaway), data, and UI mockups. Confirm the exact pre-work rule with Atrium in Discord during week 1 and keep that message.

### 12.1 Pre-Hookathon (17 Oct – 15 Nov)

| Week | Work |
|---|---|
| Oct 17–25 | Follow curriculum; finalize this PRD; sketch storage layout; write TypeScript reference implementations of scoring/fee/reshape math (used later as test fixtures). |
| Oct 26–Nov 1 | Throwaway spikes in a scratch repo (not submitted): (a) sensor + `getFeeGrowthInside` exactness, (b) claims-based settlement inside `unlock`, (c) HookMiner + Ethereum Sepolia deploy, (d) `vm.parseJson` replay loop performance. |
| Nov 2–8 | Fetch and clean swap datasets (Unichain mainnet ETH/USDC; Base ETH/USDC) → `data/*.json`; Figma/low-fi UI mockups; README skeleton; set up faucet wallets, Vercel project, GitHub Actions template. |
| Nov 9–15 | Dry-run the demo narrative; write the test plan as empty test names; prepare pitch deck outline; rest. |

### 12.2 Hookathon

| Days | Deliverable | Exit criteria |
|---|---|---|
| Nov 16–18 | Repo init (public), hook skeleton, pool creation, exclusivity, claims ledger, deposit/withdraw, `ReshapeLib` | F1–F4 unit tests green; deployed to Ethereum Sepolia |
| Nov 19–21 | Price memory, vol, epoch roll, benchmark, settle + scoring, history views | F8–F10, F16, F17 green; TS fixtures match |
| Nov 22–24 | Strategies: registry, intents, programs (VolBand, DEFAULT), Shadow + sensors | F5–F7 green; exactness test passes |
| Nov 25–26 | Ladder, bond/slash, fees, League, switch | F11–F15 green; invariants I1–I10 running |
| Nov 27–28 | Agent/keeper/flow CLI; e2e script on testnet; front end pages 1–4 | F19, F20 core; e2e summary OK |
| Nov 29–30 | Replay harness + README results; front end pages 5–6; polish; P1 items in order S1, S2, S3, S4 | F21; UI complete |
| Dec 1 | Freeze features; full regression; redeploy final; README/credits/partner statement; record demo video | F22; video ≤ 5 min |
| Dec 2 | Buffer; fix; tag `v1.0.0`; submit | Submission form complete |
| Dec 3 | Deadline (do not touch `main` after submission except README typos) | — |
| Dec 4–10 | Demo Day prep: pitch, Q&A rehearsal (see §13.4) | — |

Scope rule: if by Nov 26 any P0 item is red, drop P1 entirely; if by Nov 29 F14 (League) is red, ship direct-follow only and describe League as planned (do **not** list it as built).

---

## 13. Demo script, README, submission checklist

### 13.1 Demo video (≤ 5 min, human voice)

0:00 Problem (20 s): curated liquidity allocates by trust; fees on beta; no manager downside; Nov 2025 reckoning.
0:20 Idea (30 s): "Tenure is a prop firm for LPs inside a Uniswap v4 hook." Ladder graphic.
0:50 Live: League board with Shadow strategies racing on real flow; open one; show sensors, counterfactual NAV vs passive benchmark; evidence score climbing.
1:40 Live: `settle` → promotion to Seeded (bond) → Funded. Dana deposits into the League; weights update.
2:30 Live: epoch with gains but no fee (below HWM); next epoch with alpha → fee shares minted to manager; show event.
3:10 Live: drawdown breach → Frozen → slash; depositors' NAV/share ticks up; switch to another strategy with no swap.
3:50 Evidence: replay table on 20k+ real swaps; invariant tests; gas.
4:30 Why a hook; what's next (one slide). End.

### 13.2 README must contain

Title + one-liner; architecture diagram; ladder rules; math (links to §7); addresses (Ethereum Sepolia, Base Sepolia if used); how to run (contracts, agent, web, e2e); test summary + replay results table + charts; **Partner integrations** section listing exactly what is in code (e.g., "Ethereum Sepolia deployment; Pyth price feeds in `src/programs/PythBandProgram.sol`; ERC‑8004 Reputation Registry in `src/sinks/ERC8004Sink.sol` (Base Sepolia)" or "No partner integrations"); **Prior art and credits** (OpenZeppelin uniswap-hooks, Uniswap v4-template/v4-core/periphery, Solady, τ‑reset paper, prop-firm analogy AlphaGrid/PropFi/Overlay, directional fees Arrakis/VolatilePair, HWM fee mechanics); known limitations (shadow dilution, testnet flow); license (MIT); video link; team.

### 13.3 Submission checklist

- [ ] Public repo, `main` is the submission branch, tagged `v1.0.0`
- [ ] Video ≤ 5 min, human voice, link in README and form
- [ ] Hook deployed on canonical Ethereum Sepolia PoolManager; addresses verified on Etherscan
- [ ] `forge test` green in CI; replay results committed
- [ ] Front end live on Vercel, works with a fresh wallet (faucet + mock token faucet in UI)
- [ ] README partner statement accurate; credits complete
- [ ] All code written in the Hookathon window; no reuse of previously judged code
- [ ] Hook Directory / Atrium submission form fields prepared (name, tagline, description, links)

### 13.4 Judge Q&A prep (answers in `docs/faq.md`)

Why a hook · Shadow dilution · benchmark choice · Sybil shadows · valuation manipulation · how is this different from Arrakis/Gamma/Bunni/AlphaGrid · what happens on demotion · gas · what breaks in production · path to mainnet and who the first managers are.

---

## 14. What NOT to build

- No mainnet deploy, no audit claims, no token, no governance, no proxies/upgradeability.
- No custom curve / LDF interpreter / Bunni code.
- No cross-chain, FHE, ZK, TEE, MEV auction (except the optional P2 seat auction).
- No general indexer or backend; the UI must work from RPC reads alone.
- No native ETH pools; no fee-on-transfer or rebasing tokens.
- No multi-range "shape designer" beyond the 3-leg reshape (`coreWeightBps` only).
- No manager-side swaps in P0 (swap-free by design); self-swap only as P2 with slippage cap.
- No lock-ups for depositors; no admin ability to touch funds.
- No AI model training or ML in-scope beyond a simple agent brain; the pitch is about verification, not AI.
- Do not mention integrations that are not in code.

---

## 15. Decision log and open questions

| # | Decision | Status |
|---|---|---|
| D1 | Name: **Tenure** (alternates: Proving Ground, Callup) | Chosen; owner may rename before repo init |
| D2 | Primary chain: Ethereum Sepolia; Base Sepolia only for ERC‑8004 adapter (P1) | Chosen by the Owner on 2026-10-20 |
| D3 | Benchmark default: full-range passive LP; band optional | Chosen |
| D4 | Shares: ERC‑6909-style ids inside hook; no ERC‑4626 | Chosen |
| D5 | Fees: alpha-only HWM on relative index; paid in shares | Chosen |
| D6 | Demotion = freeze (no forced exit for followers) | Chosen |
| D7 | Rebalancing: swap-free reshape; directional fee nudge (P1) | Chosen |
| D8 | Settlement: per-strategy lazy; epoch roll O(1) | Chosen |
| D9 | Epoch length demo 600 s; `K_twap` 16 | Tunable |
| Q1 | Confirm with Atrium: amount of pre-Hookathon code allowed; alumni-track status of the owner | Ask in week 1 |
| Q2 | UHI11 sponsor list — enable Pyth/ERC‑8004/Chainlink adapters only if a matching partner prize exists and time allows | Watch Discord |
| Q3 | Whether to run a second demo pool with `exclusive=false` to show shadows measuring against external LPs | Decide Nov 27 |

---

## 16. Glossary

- **Alpha (α):** strategy return minus benchmark return per observation.
- **Block-open tick:** the pool tick at the first swap of a block (set by the prior block).
- **Bond:** manager's own capital, represented as locked shares; slashable.
- **Claims:** ERC‑6909 balances inside the PoolManager used to hold inventory without ERC‑20 transfers.
- **DEFAULT strategy:** pool-owned wide volatility band; League fallback and frozen shape.
- **Evidence score (t):** mean alpha scaled by its standard error.
- **Freeze:** revoke management, reshape to DEFAULT, stop deposits.
- **League:** reputation-weighted index of Funded strategies.
- **Leg:** a hook-owned position; core, lower wing, upper wing.
- **Relative drawdown:** peak-to-trough decline of the relative index R.
- **Sensor:** 1‑wei-liquidity position keeping a Shadow range's ticks initialized.
- **Shadow:** stage with virtual capital and exact counterfactual accounting.
- **Target:** desired range and core weight; set by intents or programs.
