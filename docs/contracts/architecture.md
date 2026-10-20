# Tenure hook architecture (as of A4.1)

The hook is one address and one ABI (`ITenureHook`). Hook callbacks, epoch roll, and the PoolManager unlock
router live in `TenureHook`. Every other entry point `delegatecall`s a module that shares `TenureBase` storage.
Calling a module directly reverts `NotDelegated`.

```
TenureHook
  ├── LedgerModule     createPool, topUpSensorReserve, deposit, withdraw, previews, registry
  ├── EngineModule     reshape / accrue / depositCore / withdrawCore (called via EngineClient delegatecall)
  ├── StrategyModule   submitTarget, DOMAIN_SEPARATOR, intentDigest
  ├── ViewModule       getPool, getStrategy, getStrategyNAV, valuation, volatility, shares, history, ladder progress
  └── LEAGUE           address(0) until the league module is linked — those calls revert NotImplemented
```

`EngineModule` exists so reshape and share math are compiled once. `LedgerModule` reaches it with
`EngineClient` (`ENGINE.delegatecall`). A deposit accrues, mints shares, and reshapes as separate delegatecalls
so via-IR can compile each frame.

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
| `beforeSwap` | records the block-open tick (pre-swap slot0). Fee override is not applied yet (returns fee `0`). Gas for this callback alone is within 25k |
| `afterSwap` | writes the realized-vol EWMA step for the tick `beforeSwap` just pushed, then calls `roll` when `block.timestamp >= epochStart + epochLength` |

`roll` is permissionless and O(1): it advances `epoch` by one (several elapsed epoch lengths still count as one epoch) and snaps `epochStart` onto the epoch grid. Gas does not grow with the strategy list.

## Settlement

`settle(id)` is permissionless for Seeded and Funded strategies, and it runs inside `unlock` so the fee poke can call `modifyLiquidity`. It reverts `AlreadyObserved` when `pool.epoch <= checkpoint.epoch`, so a gap of several epochs is still one observation. The body accrues fees, marks the benchmark (full-range or band, fees not compounded), updates `ScoringLib`, and pushes one `Observation` onto a 512-slot ring. `getHistory(id, from, n)` reads that ring. `getLadderProgress` reports the current stats. Ladder transitions and performance fees are left for Phase 4 (`_afterObservation`).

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

`DOMAIN_SEPARATOR()` and `intentDigest(id, target, nonce, deadline)` are live. `reapply` and
`unbond` still revert `NotImplemented`.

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

## Shadow ledger

Registration seeds virtual inventory from `shadowV0`, split 50/50 by value at the valuation price
(`idle_quote = V0/2`, the other token is `(V0/2)/P`). `totalShares` is 1, so per-share S is the whole
NAV scaled by WAD. `ReshapeLib` turns that inventory into virtual legs. Each leg also gets a 1-wei
sensor minted from `sensorReserve`, at salt `bytes32((strategyId << 8) | legIndex)` — the same salt real
legs use. The sensor keeps the ticks initialized so `feeGrowthInside` is exact. Sensor liquidity is not
part of NAV. Accrual adds `L_virtual · (feeGrowthInside_now − feeGrowthInside_last) / 2^128` into virtual
idle. `settle` accepts Shadow, writes one observation, and stores real AUM as 0. Retire burns the sensors
back into the reserve and discards the virtual balances.

Every accrue samples `PoolManager.getLiquidity` into `checkpoint.lActive` for the later capacity adjustment.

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
`fundedIds`. The slash flag is computed with the fixture rules and is not yet applied (A4.3).

`settle` flushes currency deltas after the fee poke, so a strategy that has earned fees can be settled.

## What is not built yet

Performance fees, the slash burn, unbonding, the League, and `switchStrategy` still revert `NotImplemented`
or are not wired. `BenchmarkLib` and `ScoringLib` run inside `settle`. `FeeLib` is fixture-ready and not
yet called from an entry point. Fixture tests cover
`fixtures/{reshape,valuation,vol,benchmark,scoring,eip712,ladder}.json`. Gas: `docs/contracts/gas.md`.
