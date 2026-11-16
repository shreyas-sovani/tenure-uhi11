# Tenure interface v1 (frozen at sync point S0)

Source of truth: `contracts/src/interfaces/*.sol`. ABIs: `abi/TenureHook.json`, `abi/VolBandProgram.json`,
`abi/MockERC20.json` (regenerate with `make -C contracts export-abi`). Additive changes are announced in
`handoffs/A-to-B.md`; breaking changes only after B acks.

## Conventions and units

| Thing | Unit |
|---|---|
| Pool id | `bytes32` (v4 `PoolId`) |
| Strategy id | `uint256`, global counter starting at 1 (`nextStrategyId()` = next id to be assigned) |
| `*Bps` | 1e4 = 100% |
| `t`, `alpha`, `R`, `S`, `H`, ladder `t1/t2/tKill` | WAD (1e18) signed/unsigned fixed point |
| `kDeflate` | bps (1e4 = 1.0; PRD default 0.5 → `5000`) |
| `d1,d2,dKill,dSlash,maxDDBps,ddBps` | bps of relative drawdown |
| `c1`, `consBps` | bps of observations with positive alpha |
| Value fields (`nav`, `aum`, `B`, `H`, `bMin`, `bondReg`, `shadowV0`) | quote-currency native units |
| `S` (per-share value) | WAD. Real strategies: `nav * 1e18 * 1e12 / totalShares`. Shadow: `totalShares = 1`, so `S = nav * 1e18` |
| Shares | first real deposit mints `SHARE_SCALE = 1e12` shares per quote-wei, minus 1000 dead shares sent to `address(0)`. A Shadow has one virtual share for the whole virtual NAV |
| Ticks | v4 `int24`; all targets aligned to the pool's `tickSpacing` |
| `sigmaTicksWad` | WAD ticks/block, `uint128` (`sqrt(ewmaVarWad * WAD)`) |

Quote currency: `PoolConfig.quoteIsCurrency0 ? currency0 : currency1`.

## Entry points (`ITenureHook`)

| Function | Caller | Effect |
|---|---|---|
| `createPool(CreateParams) → poolId` | anyone (becomes curator) | validates global bounds, initializes the v4 pool (dynamic fee) through the hook, pulls `sensorReserve*` and optional `seed*` from the creator, creates the DEFAULT strategy (always Funded, program = VolBand) |
| `registerStrategy(RegisterParams) → id` | manager (`msg.sender == p.manager`) | charges `ladder.bondReg` in quote token, stage = Shadow, builds the virtual ledger at `shadowV0`, mints sensors |
| `topUpSensorReserve(pool, a0, a1)` | anyone | adds claims to the sensor reserve |
| `submitTarget(id, Target, nonce, deadline, sig)` | anyone | EIP-712 signature by manager/operator (ERC-1271 for contract signers); policy-checked; `nonce == strategy.nonce + 1`; reshapes immediately |
| `queueTarget(id, Target, nonce, deadline, sig)` | anyone | same checks as `submitTarget`; stores the target and consumes the nonce; does not reshape and does not change `lastTargetAt`. The next swap applies at most one queued id |
| `poke(id)` | anyone | program strategies: `computeTarget` under a 200k gas cap. A revert, `shouldUpdate == false`, or a target outside policy is a no-op |
| `settle(id)` | anyone | once per epoch for Shadow, Seeded, and Funded: accrue, benchmark, pre-fee observation, Funded performance fee, then the ladder (promote, freeze, retire, one slash) |
| `roll(pool)` | anyone | `epoch++` if due (O(1)); also lazy in `afterSwap` |
| `postBond(id, a0, a1) → bondShares` | manager | Shadow → Seeded when eligible (or fast-tracked); converts virtual to real |
| `reapply(id)` | anyone | applies that id's queued target with the caller's gas, and removes it from the pool queue. Reverts `NothingQueued` when nothing is stored |
| `unbond(id)` | manager | releases bonded shares after Frozen/Retired + cooldown |
| `retire(id)` | manager | Shadow only. Burns sensors, returns 90% of `bondReg`, adds 10% to the sensor reserve |
| `fastTrack(id)` | curator | marks a Shadow strategy eligible for `postBond` without evidence thresholds |
| `deposit(id, a0, a1, minShares) → shares` | anyone | Funded, not frozen, gate ok, not paused; priced conservatively (min of spot and valuation) |
| `withdraw(id, shares, min0, min1) → (a0, a1)` | holder | pro-rata, always allowed (bonded shares locked) |
| `switchStrategy(from, to, shares, minOut) → out` | holder | zero-swap move of pro-rata inventory |
| `depositLeague / withdrawLeague / rebalanceLeague` | holder / holder / anyone | League index |
| `setOperator / setFee / setGate` | manager | `setFee`: lower immediate, raise applies next epoch; `setGate` Shadow only |
| `pauseDeposits(pool, bool)` | curator | blocks new deposits, never withdrawals |
| `setReputationSink(address)` | curator of any existing pool | stores the sink notified after Promoted, Frozen, and Slashed; `address(0)` disables it |
| `setBountyCap(pool, cap)` / `fundBounty(pool, amount)` / `getBounty(pool) → (reserve, cap)` | curator / anyone / view | quote-token tip `min(cap, reserve)` on a direct `settle` or `roll`; cap 0 or reserve 0 pays nothing; the lazy `afterSwap` roll does not pay |

## Views

`poolManager, nextStrategyId, getPoolIds, getPoolStrategies, getPool, getBounty, getStrategy, getStrategyNAV, getLadderProgress,
getLeague, getHistory(id, from, n), historyLength, getValuation, getVolatility, getShadowFees, previewDeposit, previewWithdraw,
previewSwitch, previewDepositLeague, sharesOf, leagueSharesOf, isFastTracked, DOMAIN_SEPARATOR, intentDigest`.

`getShadowFees(id)` returns the cumulative shadow fees stored at accrue: `(raw0, raw1, adj0, adj1)`. `raw` is the unscaled `feeGrowthInside` delta. `adj` is what was credited to idle. In range that credit is `raw · L_active / (L_active + L_virtual)`.

`getHistory(id, from, n)`: logical index `from` counts observations since registration (0 = first); only the last 512 are
retained, indices outside the retained window are clamped; `historyLength(id)` is the logical length.

## EIP-712

```
Domain: { name: "Tenure", version: "1", chainId, verifyingContract: hook }
Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)
```

## Events

See `ITenureEvents.sol`: `PoolCreated, StrategyRegistered, TargetApplied, Settled, Promoted, Frozen, Slashed, Retired,
BondPosted, Unbonded, FeeCrystallized, Deposit, Withdraw, Switched, LeagueDeposit, LeagueWithdraw, LeagueRebalanced,
EpochRolled, SensorMoved, OperatorSet, FeeSet, GateSet, DepositsPaused, SensorReserveToppedUp, FastTracked, BountyPaid, BountyFunded`.

## Errors

See `ITenureErrors.sol`. `NothingQueued` is the revert from `reapply` when that id has no pending target.
`NotDelegated` reverts a direct call to a module.

## Struct reference

`ITenureTypes.sol` is the reference for `PoolConfig, Ladder, Policy, Target, Leg, Checkpoint, Stats, FeeState,
Strategy, Observation, CreateParams, RegisterParams, ProgramCtx, LadderProgress, LeagueView`. Deviations from the PRD
§6.3 sketch (additions only): `PoolConfig` gained the PRD §4.3 pool parameters (`maxFundedStrategies, leagueCapBps,
leagueTurnoverBps, perfFeeCapBps, curatorCutBps, shadowV0, lastLeagueEpoch`); `Checkpoint.lActive`;
`Stats.winSumA/winSumA2` (windowed evidence for the Funded freeze rule); `FeeState.pendingFeeBps/pendingFeeEpoch`;
`ProgramCtx.tickSpacing`; `Observation` carries `valTick, H, R, nav, aum`.

## Implementation status

The ABI is frozen. The table is the current source. Layout of the modules is in
`docs/contracts/architecture.md`. The local anvil pipeline is in `docs/contracts/local-dev.md`.
The Ethereum Sepolia hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` is older bytecode:
`reapply` there still reverts `NotImplemented`.

| Entry point | State |
|---|---|
| `createPool`, `topUpSensorReserve`, `deposit`, `withdraw`, `previewDeposit`, `previewWithdraw` | live (`LedgerModule`) |
| `roll`, `beforeInitialize`, `beforeAddLiquidity`, `beforeSwap`, `afterSwap` | live on `TenureHook` |
| `poolManager`, `nextStrategyId`, `getPoolIds`, `getPoolStrategies`, `getPool`, `getStrategy`, `getStrategyNAV`, `getValuation`, `getVolatility`, `getShadowFees`, `sharesOf`, `isFastTracked`, `historyLength`, `getHistory`, `getLadderProgress` | live. `getHistory` returns observations written by `settle` (last 512). `getShadowFees` returns cumulative raw and capacity-adjusted shadow fees |
| `settle` | live for Shadow, Seeded, and Funded. Accrues, writes one observation from the pre-fee per-share value, crystallizes the Funded performance fee in new shares, then applies the ladder. A kill that sets the slash flag burns `slashBps` of `bondedShares` once. Reverts `AlreadyObserved` in the same epoch and `WrongStage` otherwise. Shadow observations store `aum = 0` |
| `registerStrategy`, `setOperator`, `setFee`, `setGate`, `retire`, `pauseDeposits` | live. Shadow pays `bondReg` in quote claims, receives virtual inventory `shadowV0` split 50/50, one virtual share, and a 1-wei sensor per leg. A fee raise waits until the next epoch. `retire` burns the sensors, refunds 90%, and adds 10% to the sensor reserve |
| `submitTarget`, `queueTarget`, `DOMAIN_SEPARATOR`, `intentDigest` | live (`StrategyModule`). EIP-712 signer is the manager or operator (ERC-1271 if that address has code). `nonce == strategy.nonce + 1`, `deadline ≥ now`, then width / alignment / offset / cooldown. `submitTarget` reshapes immediately and emits `TargetApplied`. `queueTarget` stores the target, consumes the nonce, and does not reshape or move `lastTargetAt`. The next swap applies at most one queued id under an 800_000 gas stipend |
| `poke` | live. Gas-capped program call. A reverting program, `shouldUpdate == false`, or a target outside geometric policy is a no-op. Does not change the intent nonce |
| `postBond` | live. Manager only. Shadow must be ladder-eligible, or fast-tracked. Deposit quote value must be at least `bMin`. Discards virtual inventory, mints bonded shares, stage becomes Seeded, stats reset |
| `fastTrack` | live. Curator only. Lets the next `postBond` skip the evidence check. The bond is still required |
| `unbond` | live. Manager only, after Frozen or Retired and `block.timestamp >= unbondAt`. Clears `bondedShares`. The tokens come out through `withdraw` |
| `reapply` | live in source. Permissionless. Applies the queued target for that id with the caller's gas, or reverts `NothingQueued`. The Ethereum Sepolia hook above still reverts `NotImplemented` |
| `depositLeague`, `withdrawLeague`, `rebalanceLeague`, `previewDepositLeague`, `leagueSharesOf`, `getLeague` | live (`LeagueModule`). Empty League deposits use target weights; later deposits follow the current book. `rebalanceLeague` is once per epoch, requires funded strategies settled this epoch, and moves at most `leagueTurnoverBps` of League NAV without a swap |
| `switchStrategy`, `previewSwitch` | live (`LeagueModule`). Burns the caller's shares in the source and deposits the pro-rata tokens into a Funded destination on the same pool. No swap. Source may be Seeded, Funded, or Frozen. Destination gate applies. `previewSwitch` returns 0 when either strategy has no shares and does not check the gate |

Share pricing and the hook callbacks are in `docs/contracts/architecture.md`.
