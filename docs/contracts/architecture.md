# Tenure hook architecture (as of A6.7)

The hook is one address and one ABI (`ITenureHook`). Hook callbacks, epoch roll, and the PoolManager unlock
router live in `TenureHook`. Every other entry point `delegatecall`s a module that shares `TenureBase` storage.
Calling a module directly reverts `NotDelegated`.

```
TenureHook          callbacks, roll, settle, unlock router
  ├── LedgerModule     createPool, sensor reserve, deposit, withdraw, previews, registry, keeper bounty
  ├── EngineModule     reshape, accrue, depositCore, withdrawCore, seedShadow, cacheSkew
  ├── StrategyModule   submitTarget, queueTarget, reapply, poke, postBond, fastTrack, unbond, setReputationSink, performance fee, ladder, slash
  ├── ViewModule       pool, strategy, NAV, valuation, volatility, shares, history, ladder progress, bounty
  └── LeagueModule     depositLeague, withdrawLeague, rebalanceLeague, switchStrategy, getLeague
```

`EngineModule` exists so reshape and share math are compiled once. `LedgerModule` and `LeagueModule` reach it
with `EngineClient` (`ENGINE.delegatecall`). A deposit accrues, mints shares, and reshapes as separate
delegatecalls so via-IR can compile each frame.

## Storage

All inventory is the hook's ERC-6909 claims on the PoolManager. `Strategy.idle0/idle1` is bookkeeping.
`_flush` mints or burns claims to match the transient currency delta at the end of every unlock. Real legs are
hook-owned positions salted with `bytes32((strategyId << 8) | legIndex)`.

Per-strategy shares use an ERC-6909-style mapping (`strategyId => holder => amount`). `address(0)` holds the
1000 dead shares minted on the first deposit. `SHARE_SCALE` is `1e12` shares per quote-wei at bootstrap.

`PriceMemoryLib` keeps a ring of the last `kTwap` block-open ticks. The valuation tick is the round-half-up mean of that ring (`floor((2·Σ + K) / (2·K))`). `VolLib` keeps an EWMA of squared changes between consecutive block-open ticks (`λ = 0.97` WAD, `ewma' = λ·ewma/WAD + (WAD−λ)·d²`). `beforeSwap` pushes the slot0 tick once per block and remembers the previous tick in transient storage. `afterSwap` writes the EWMA step, so `getVolatility` observed after the swap transaction includes that block. Ledger paths (deposit, withdraw, checkpoint) write the EWMA immediately because they have no `afterSwap`.

## Callbacks

| Callback | Behavior |
|---|---|
| `beforeInitialize` | reverts `NotCreatedViaHook` unless `createPool` set the transient `tenure.creating` flag |
| `beforeAddLiquidity` | reverts `ExclusivePool` when `PoolConfig.exclusive` is true. The hook's own `modifyLiquidity` does not hit this callback (`noSelfCall`) |
| `beforeSwap` | records the block-open tick (pre-swap slot0), applies at most one queued target under an 800_000 gas stipend, then returns the cached directional LP fee when `dirFeeMaxBps` is non-zero. With an empty queue this callback stays within 25k |
| `afterSwap` | writes the realized-vol EWMA step for the tick `beforeSwap` just pushed, then calls `_roll` when `block.timestamp >= epochStart + epochLength`. That lazy roll does not pay a keeper bounty |

`roll` is permissionless and O(1): it advances `epoch` by one (several elapsed epoch lengths still count as one epoch) and snaps `epochStart` onto the epoch grid. Gas does not grow with the strategy list.

Funded inventory skew is cached off the swap path in `poolSkew` (not a `PoolConfig` field, so `getPool`'s word layout is unchanged). `skew_pool = Σ(v0 − v1) / Σ NAV` in WAD, clamped to [−1e18, 1e18]. `v0` and `v1` are quote-valued legs plus idle, including pending fees, converted at the spot price with `ValueLib`. The sum includes `defaultStrategyId` when that strategy is Funded and each Funded `fundedIds` entry once. Empty NAV caches 0. Reshape and withdraw refresh the cache, and `applyLadder` refreshes it at the start of every settle. When `dirFeeMaxBps > 0`, `beforeSwap` returns `OVERRIDE_FEE_FLAG` with `baseFee · (1 ± skew · dirFeeMaxBps / 10000)` (plus when the pool gains token0), clamped to `[0, min(2 · baseFee, MAX_LP_FEE)]`. `dirFeeMaxBps == 0` returns fee 0 and leaves the stored dynamic fee. The hook on Ethereum Sepolia does not include this until a new deploy.

## Settlement

`settle(id)` is permissionless for Shadow, Seeded, and Funded strategies, and it runs inside `unlock` so the fee poke can call `modifyLiquidity`. It reverts `AlreadyObserved` when `pool.epoch <= checkpoint.epoch`, so a gap of several epochs is still one observation. The body accrues trading fees, marks the benchmark, updates `ScoringLib` from the pre-fee per-share value, crystallizes the performance fee for Funded strategies, pushes one `Observation`, then applies the ladder. Currency deltas from the fee poke are flushed before the unlock ends. `getHistory` reads the 512-slot ring. Shadow observations store `aum = 0`.

## Keeper bounty

A pool pays the caller of a successful direct `settle` or direct `roll` a quote-token tip of `min(bountyCap[poolId], bountyReserve[poolId])`. Cap 0 or reserve 0 pays nothing and the call still succeeds, and the payment never exceeds the cap. Both values are mappings on `TenureBase`, not fields of `PoolConfig` or `Strategy`, so `getPool` words 20/21/22 stay `epochLength`, `epoch`, `epochStart`. The quote token is `quoteIsCurrency0 ? currency0 : currency1`. `setBountyCap` is that pool's curator (`NotCurator` otherwise). `fundBounty` is anyone: inside an unlock it pulls the quote token from the caller, flushes those tokens into hook claims, and adds `amount` to `bountyReserve`. It does not touch `sensorReserve`. Direct `settle` pays the original caller after `_settle` succeeds; `AlreadyObserved` and `WrongStage` pay nothing. Direct `roll` pays `msg.sender` after `_roll` succeeds and opens an unlock for that payout; `EpochNotDue` pays nothing. `afterSwap` still calls `_roll` when the epoch is due, and that lazy roll does not pay. `_roll` itself does not pay. Sepolia bytecode is unchanged until a new deploy.

## `createPool`

Validates PRD §4.3 bounds (currency order, spacing in `{1,10,60}`, fee ≤ 1e6, epoch length in `[60s, 7d]`,
`kTwap` in `[4, 64]`, full-range benchmark only for now, funded cap ≤ 16, fee and league bps caps, ladder and
policy alignment). Stores `PoolConfig`, initializes the pool with the dynamic-fee flag, sets the base LP fee,
seeds the price ring with the initial tick, pulls sensor-reserve and optional seed tokens inside `unlock`, and
creates the `DEFAULT` strategy: stage Funded, manager `address(0)`, program `VolBandProgram`, params
`(k=3e18, horizon=3600, tau=0.5e18, minHalf=600, maxHalf=6000, coreWeightBps=10000)`. A non-zero `seed0/seed1`
is the creator's first deposit into `DEFAULT`.

## Registry

`registerStrategy` pulls `ladder.bondReg` of the quote token into hook claims and opens a Shadow strategy.
`shadowsByManager` stops at `ladder.maxShadows`. `setFee` lowers immediately; a raise is stored and applied
on the next manager call once `pool.epoch` reaches `pendingFeeEpoch`. `setGate` is Shadow-only. `retire`
returns 90% of the bond to the manager and adds the other 10% to the sensor reserve, and burns the
strategy's sensors first.

## Gates

`AllowlistGate` (an owner `allow` bit) and `ERC20BalanceGate` (`balanceOf(who) >= minimum`) implement `IGate`.
Both ignore `strategyId`, so one gate can be shared. `deposit` and a `switchStrategy` destination `staticcall`
`canDeposit` with a 100_000 gas cap. A revert, or any return other than exactly 32 bytes equal to 1, denies
the call (`GateDenied`). Withdrawals are not gated. `setGate` succeeds only in Shadow, only for the manager,
and the address persists through promotion. The contracts are standalone; Sepolia bytecode is unchanged until
a new deploy.

## Intents

`submitTarget(id, target, nonce, deadline, sig)` is permissionless to relay. `IntentLib` builds the EIP-712
digest for domain `{name: "Tenure", version: "1", chainId, verifyingContract: hook}` and type
`Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)`.
The recovered signer must be the manager or the operator. If that address is a contract, ERC-1271
(`isValidSignature`) is accepted instead. `nonce` must equal `strategy.nonce + 1`. `deadline` must be at
least `block.timestamp`. Policy checks are width, tick alignment, `coreWeightBps ≤ 10_000`,
`|mid − valTick| ≤ maxOffset` (mid is the integer midpoint of the range), and
`block.timestamp − lastTargetAt ≥ minTargetInterval` (the first target, `lastTargetAt == 0`, skips the
cooldown). A passing call stores the target, bumps the nonce, reshapes inside `unlock`, and emits
`TargetApplied`. A Shadow's reshape burns the old 1-wei sensors, rebuilds the virtual legs, and
mints a new sensor on each leg.

`DOMAIN_SEPARATOR()` and `intentDigest(id, target, nonce, deadline)` are live.

`queueTarget(id, target, nonce, deadline, sig)` runs those same checks, stores the target, and sets
`strategy.nonce` to the signed nonce. It does not reshape and does not change `lastTargetAt`. A second
`queueTarget` for the same id replaces the stored target and does not push the id again. The pending target
and the per-pool id queue (a head index, so removal is O(1)) are mappings on `TenureBase`, not `Strategy`
fields. `beforeSwap` records the block-open tick, delegatecalls `lazyApply(poolId)` with an 800_000 gas
stipend, then returns the directional fee. The PoolManager is already unlocked, so that call does not
`unlock`. It applies at most one queued id. A target that no longer passes `IntentLib.fits` is deleted. A
revert or out-of-gas inside the stipend is ignored and the swap still completes. That id is skipped on later swaps so a failing target does not tax every swap, and it stays queued for `reapply`.
`reapply(id)` is permissionless and applies that pending target with the caller's gas, or reverts
`NothingQueued`. A 3-leg reshape fits in the stipend: the marginal gas of a swap that applies one queued
Shadow target, against an otherwise similar swap with an empty queue, was 600_677. Sepolia bytecode is
unchanged until a new deploy.

## Programs

`poke(id)` is permissionless. It `staticcall`s `IStrategyProgram.computeTarget` with a 200_000 gas cap.
A revert, a short return, or an out-of-gas program is a no-op. So is `shouldUpdate == false`, a retired
strategy, an intent strategy (`program == address(0)`), and a target that fails geometric policy
(alignment, width, core weight, offset from `valTick`). A passing target is stored and reshaped inside
`unlock`, and `TargetApplied` is emitted. `poke` does not use the intent cooldown or the intent nonce.

`VolBandProgram` reads `(k, horizon, tau, minHalf, maxHalf, coreWeightBps)`. Half-width is
`clamp(k · σ · √horizon, minHalf, maxHalf)` and the center is `valTick`. It asks for an update on the
first target and whenever `|spot − currentCenter| > tau · currentHalf`. `DEFAULT` is created with
`(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)`.

`PythBandProgram` is constructed with `(pyth, priceId)`. The ETH/USD id is
`0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace`. `computeTarget` calls
`getPriceNoOlderThan(priceId, 60)` and centers the band on that price. A stale, missing, or non-positive
price returns `shouldUpdate = false` and does not revert. Ethereum Sepolia Pyth Core is
`0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. The program is view-only. The keeper pushes
`updatePriceFeeds`; the program does not. The deployed program is not registered on the Ethereum Sepolia product hook. At block 12,181,055 the stored `publishTime` is 51,173 seconds old, the product spot tick is 199680, and `maxOffset` is 2000, so a band centered near tick 202595 would not apply.

## Shadow ledger

Registration seeds virtual inventory from `shadowV0`, split 50/50 by value at the valuation price
(`idle_quote = V0/2`, the other token is `(V0/2)/P`). `totalShares` is 1, so per-share S is the whole
NAV scaled by WAD. `ReshapeLib` turns that inventory into virtual legs. Each leg also gets a 1-wei
sensor minted from `sensorReserve`, at salt `bytes32((strategyId << 8) | legIndex)` — the same salt real
legs use. The sensor keeps the ticks initialized so `feeGrowthInside` is exact. Sensor liquidity is not
part of NAV. `settle` accepts Shadow, writes one observation, and stores real AUM as 0. Retire burns the sensors
back into the reserve and discards the virtual balances.

Shadow accrue measures each leg's raw fee as `L_virtual · (feeGrowthInside_now − feeGrowthInside_last) / 2^128`
and books the capacity-adjusted amount into virtual idle. `L_active` is `PoolManager.getLiquidity`, sampled
into `checkpoint.lActive`. `L_virtual` is that leg's virtual liquidity, not the 1-wei sensor. When `valTick`
is inside `[lower, upper)`, the credit is `raw · L_active / (L_active + L_virtual)` (0 when the denominator
is 0). Outside that leg the raw fee is credited in full. Cumulative raw and adjusted totals are
`getShadowFees(uint256) → (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1)`. Pre-settle
`getStrategyNAV` still includes the raw unaccrued delta through `_pending`. After accrue, settle, NAV, and
promotion use the adjusted idle balance. Sepolia bytecode is unchanged until a new deploy.

## Ladder

`settle` ends by calling `LadderLib.evaluate`. A Shadow that is eligible stays a Shadow until the manager
calls `postBond`. `postBond` checks the quote value of the deposit against `bMin` (skipped only for the
evidence check when the curator has `fastTrack`ed the id), burns the sensors, discards the virtual
balances, mints real bonded shares, reshapes, and resets the checkpoint. Stage becomes Seeded.

A Shadow with `n >= nMax` that is still not eligible is retired on `settle`: sensors burned, 90% of the
registration bond returned, 10% added to the sensor reserve. A Seeded strategy that clears `n2`, `t2`, and
`d2` becomes Funded and is pushed onto `fundedIds`, unless that list is already at `maxFundedStrategies`.
Drawdown at `dKill`, or a Funded window whose evidence is below `tKill`, freezes the strategy: the target
becomes the pool `DEFAULT` target, the operator is cleared, `unbondAt` is set, and the id leaves
`fundedIds`. When that same settle also sets the slash flag (`maxDD >= dSlash`, or a freeze inside the
first `mEarly` Funded observations), `slashBps` of the bonded shares are burned first. The inventory
stays in the strategy, so every other holder's claim on it rises. Fee shares are not bonded, so they
are not burned. A strategy is slashed at most once.

## Reputation

`reputationSink` is an address on `TenureBase`, not a field of `Strategy` or `PoolConfig`.
`setReputationSink(address)` reverts `NotCurator` unless the caller curates at least one pool. After each
`Promoted`, `Frozen`, and `Slashed`, a non-zero sink and a non-zero `agentId` make an external
`IReputationSink.record(strategyId, agentId, kind, score)` after the PoolManager unlock returns, with a
300_000 gas stipend. One `giveFeedback` on the Base Sepolia reputation registry used 222_028 gas, so a
100_000 stipend is discarded. Hook `0xeb0D64512a69986CD158B3bD0D21B14eed4B28C0` and strategy module
`0xE7B9fA64129461325298e23BdDc09cCc48Cd8dEf` still have that stipend and no pool. The live Base hook
forwards 300_000 gas, and the agent 10730 promotion is stored. The call is not made while the manager
is unlocked, so the sink cannot `take` tokens
inside that unlock. `score` is `ScoringLib.evidence` in WAD, read before a promotion resets the checkpoint.
A revert or an out-of-gas sink is ignored, with the same EIP-150 guard as `lazyApply`, so the ladder
transition still finishes. A zero sink or `agentId == 0` does nothing.
`ERC8004Sink` forwards that call to `IReputationRegistry.giveFeedback` with `valueDecimals = 18`, the score
clamped to `int128`, `tag1 = "tenure"`, and `tag2` `promoted`, `frozen`, or `slashed`. The registry agent id
is the strategy's `agentId`. The Base Sepolia addresses and the one recorded promotion are in
`docs/contracts/networks.md`.

## Performance fee

On a Funded `settle`, after `R` is updated from the pre-fee per-share value, `FeeLib.crystallize` runs.
If `R <= hwmR` nothing is minted and the mark stays. If `R` is above the mark, the fee is
`totalShares · (R − hwmR) / R · perfFeeBps / 1e4` new shares, split by `curatorCutBps`. The manager's
shares (or the curator's, when the strategy has no manager) and the curator's shares are minted, `R` is
diluted by the new supply, and `hwmR` ratchets to that post-fee `R`. A zero performance fee still ratchets
the mark, so the same outperformance is not charged later. `FeeCrystallized` is emitted only when
`feeShares > 0`, and that implies the pre-fee `R` was above the previous mark. The observation's `S` stays
the pre-fee per-share value. No liquidity is removed.

## Bond

`postBond` records the minted shares as `bondedShares`. While that number is positive, the manager's
withdrawal cannot reduce their balance below it. `unbond` is the manager, and only once the strategy is
Frozen or Retired and `block.timestamp >= unbondAt`. It clears `bondedShares` and emits `Unbonded`. The
shares themselves stay in the strategy until a normal `withdraw`.

## League

`LeagueModule` is linked as `LEAGUE`. One League per pool. Its shares live in `leagues[poolId]`; the strategy
shares it owns are `shares[strategyId][hook]`. `NAV_L` is the sum of those holdings times each strategy's
per-share value at the valuation price.

`depositLeague` pulls both tokens and mints League shares on the increase in `NAV_L`. The first mint uses the
same `SHARE_SCALE` and 1000 dead shares as a strategy. An empty League allocates with the target weights.
A League that already holds inventory follows the current NAV weights, so a deposit does not jump the book.
Paused deposits revert `DepositsPausedError`. Gates are not applied here (PRD §7.16 checks `deposit` and
`switchStrategy` only).

Target weights use `score = max(0, t) · (1 − maxDD)`. `t` is `ScoringLib.evidence` and `maxDD` is
`stats.maxDDBps`. Each non-default weight is capped at `leagueCapBps`. Whatever cannot be placed without
breaking the cap, including rounding, is given to `DEFAULT`, which may sit above the cap. A zero score, or a
strategy that is not Funded, gets nothing. Weights are in bps and sum to 10_000.

`rebalanceLeague` is permissionless and runs at most once per pool epoch (`LeagueAlreadyRebalanced`). Every
id in `fundedIds` must be Funded and settled this epoch (`cp.epoch == pool.epoch`), or it reverts
`LeagueNotReady`. `DEFAULT` is held to the same rule once it has a checkpoint. A `DEFAULT` that has never
taken capital does not block the call. The move from the current book toward the target is scaled so the
quote value that changes strategy is at most `leagueTurnoverBps` of `NAV_L`. Inventory moves by
`withdrawCore` into `depositCore` and a reshape. No `Swap` is emitted. `LeagueRebalanced` carries the target
weights, which the book reaches only when the turnover budget covers the whole gap. `PoolConfig.lastLeagueEpoch`
is that epoch.

`withdrawLeague` burns League shares and pulls the same fraction from every strategy the League holds. The
last real holder also takes the dead-share dust. Withdrawals stay open while deposits are paused.

`getLeague` returns ids (index 0 is `DEFAULT`), hook holdings, NAV weights, total shares, NAV, and the last
rebalance epoch (`0` before the first rebalance, including a rebalance in epoch 0). `leagueSharesOf` and
`previewDepositLeague` are live. `previewDepositLeague` prices the deposit at the worse of spot and
valuation; the mint uses the measured NAV increase, so the preview is a ceiling, not a wei match.

## Switch

`switchStrategy(from, to, shares, minSharesOut)` burns the caller's shares in `from` and deposits the
pro-rata tokens into `to` inside one unlock. It does not pull, take, or swap. `from` may be Seeded, Funded,
or Frozen. `to` must be Funded, on the same pool, and must pass its gate. The same id, a Shadow or Retired
source, a non-Funded destination, a different pool, paused deposits, a failed gate, a share count that would
break the manager's bond lock, or `sharesOut < minSharesOut` revert. `Switched` is the event.
`previewSwitch` quotes the same withdraw and the destination's share price. It does not check the gate, and
it returns 0 when either strategy has no shares.

A depositor who is not the last holder leaves the manager's bonded shares behind, so the exit cannot sweep
the last liquidity unit. USDC comes back within 2 wei. WETH can be short about one quote-wei of that
rounding (about 7.4e7 wei at the test price). The wallet balance does not change during the switch itself.

## Invariants

`contracts/test/invariant/` covers PRD §10.3. `CoreInvariant.t.sol` is I1 solvency, I2 exclusivity, and I6 no dilution. `FeeInvariant.t.sol` is I3 (`FeeCrystallized` with `feeShares > 0` implies pre-fee `R` above the previous high-water mark). `BondInvariant.t.sol` is I4. `SlashInvariant.t.sol` is I5 (cumulative burn stays within the original bonded shares). `SensorInvariant.t.sol` is I7. `PolicyInvariant.t.sol` is I8 (a non-authorized caller cannot change operator, fee, gate, pause, or bonded shares). `RollInvariant.t.sol` is I9. `LeagueInvariant.t.sol` is I10 for `depositLeague`, `withdrawLeague`, `rebalanceLeague`, and `switchStrategy` (no `Swap` topic).

## Libraries

`BenchmarkLib`, `ScoringLib`, and `FeeLib` run inside `settle`. Fixture tests cover
`fixtures/{reshape,valuation,vol,benchmark,scoring,eip712,ladder,fee}.json`. League weights have no fixture
file; `LeagueLib` is tested directly. Gas: `docs/contracts/gas.md`.
