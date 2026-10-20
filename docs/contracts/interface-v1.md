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
| `S` (per-share value) | WAD: `nav * 1e18 * 1e12 / totalShares` (shares are scaled by `SHARE_SCALE = 1e12`) |
| Shares | bootstrap mints `1e12` shares per quote-wei (`SHARE_SCALE`) so round trips lose ≲ 2 wei per token for any decimals; 1000 dead shares at bootstrap. Shadow registration (not linked yet) will use `totalShares = shadowV0 * 1e12` |
| Ticks | v4 `int24`; all targets aligned to the pool's `tickSpacing` |
| `sigmaTicksWad` | WAD ticks/block, `uint128` (`sqrt(ewmaVarWad * WAD)`) |

Quote currency: `PoolConfig.quoteIsCurrency0 ? currency0 : currency1`.

## Entry points (`ITenureHook`)

| Function | Caller | Effect |
|---|---|---|
| `createPool(CreateParams) → poolId` | anyone (becomes curator) | validates global bounds, initializes the v4 pool (dynamic fee) through the hook, pulls `sensorReserve*` and optional `seed*` from the creator, creates the DEFAULT strategy (always Funded, program = VolBand) |
| `registerStrategy(RegisterParams) → id` | manager (`msg.sender == p.manager`) | charges `ladder.bondReg` in quote token, stage = Shadow, builds the virtual ledger at `shadowV0`, mints sensors |
| `topUpSensorReserve(pool, a0, a1)` | anyone | adds claims to the sensor reserve |
| `submitTarget(id, Target, nonce, deadline, sig)` | anyone | EIP-712 signature by manager/operator (ERC-1271 for contract signers); policy-checked; `nonce == strategy.nonce + 1` |
| `poke(id)` | anyone | program strategies: `computeTarget` (gas-capped view, failures are no-ops) → policy clamp → apply |
| `settle(id)` | anyone | once per epoch per Seeded/Funded strategy: accrue, benchmark, observation, stats. Ladder transitions and Funded fee crystallization are specified and not applied yet |
| `roll(pool)` | anyone | `epoch++` if due (O(1)); also lazy in `afterSwap` |
| `postBond(id, a0, a1) → bondShares` | manager | Shadow → Seeded when eligible (or fast-tracked); converts virtual to real |
| `reapply(id)` | manager | Frozen → Seeded after cooldown; stats reset |
| `unbond(id)` | manager | releases bonded shares after Frozen/Retired + cooldown |
| `retire(id)` | manager | Shadow/Frozen/Seeded exit per PRD §7.7 and §7.9 (10% of `bondReg` burned). Not linked yet; see the status table |
| `fastTrack(id)` | curator | marks a Shadow strategy eligible for `postBond` without evidence thresholds |
| `deposit(id, a0, a1, minShares) → shares` | anyone | Funded, not frozen, gate ok, not paused; priced conservatively (min of spot and valuation) |
| `withdraw(id, shares, min0, min1) → (a0, a1)` | holder | pro-rata, always allowed (bonded shares locked) |
| `switchStrategy(from, to, shares, minOut) → out` | holder | zero-swap move of pro-rata inventory |
| `depositLeague / withdrawLeague / rebalanceLeague` | holder / holder / anyone | League index |
| `setOperator / setFee / setGate` | manager | `setFee`: lower immediate, raise applies next epoch; `setGate` Shadow only |
| `pauseDeposits(pool, bool)` | curator | blocks new deposits, never withdrawals |

## Views

`poolManager, nextStrategyId, getPoolIds, getPoolStrategies, getPool, getStrategy, getStrategyNAV, getLadderProgress,
getLeague, getHistory(id, from, n), historyLength, getValuation, getVolatility, previewDeposit, previewWithdraw,
previewSwitch, previewDepositLeague, sharesOf, leagueSharesOf, isFastTracked, DOMAIN_SEPARATOR, intentDigest`.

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
EpochRolled, SensorMoved, OperatorSet, FeeSet, GateSet, DepositsPaused, SensorReserveToppedUp, FastTracked`.

## Errors

See `ITenureErrors.sol`. `NotImplemented` is the revert for an entry point whose module is not linked yet
(`LEAGUE` is `address(0)` on the local demo; `reapply` on `StrategyModule` also reverts it until that
step lands). `NotDelegated` reverts a direct call to a module.

## Struct reference

`ITenureTypes.sol` is the reference for `PoolConfig, Ladder, Policy, Target, Leg, Checkpoint, Stats, FeeState,
Strategy, Observation, CreateParams, RegisterParams, ProgramCtx, LadderProgress, LeagueView`. Deviations from the PRD
§6.3 sketch (additions only): `PoolConfig` gained the PRD §4.3 pool parameters (`maxFundedStrategies, leagueCapBps,
leagueTurnoverBps, perfFeeCapBps, curatorCutBps, shadowV0, lastLeagueEpoch`); `Checkpoint.lActive`;
`Stats.winSumA/winSumA2` (windowed evidence for the Funded freeze rule); `FeeState.pendingFeeBps/pendingFeeEpoch`;
`ProgramCtx.tickSpacing`; `Observation` carries `valTick, H, R, nav, aum`.

## Implementation status (as of A4.3)

The ABI is frozen. Behavior below is what the deployed hook does today. Layout of the modules is in
`docs/contracts/architecture.md`. The local anvil pipeline is in `docs/contracts/local-dev.md`.

| Entry point | State |
|---|---|
| `createPool`, `topUpSensorReserve`, `deposit`, `withdraw`, `previewDeposit`, `previewWithdraw` | live (`LedgerModule`) |
| `roll`, `beforeInitialize`, `beforeAddLiquidity`, `beforeSwap`, `afterSwap` | live on `TenureHook` |
| `poolManager`, `nextStrategyId`, `getPoolIds`, `getPoolStrategies`, `getPool`, `getStrategy`, `getStrategyNAV`, `getValuation`, `getVolatility`, `sharesOf`, `isFastTracked`, `historyLength`, `getHistory`, `getLadderProgress` | live. `getHistory` returns observations written by `settle` (last 512) |
| `settle` | live for Shadow, Seeded, and Funded. Accrues, writes one observation from the pre-fee per-share value, crystallizes the Funded performance fee in new shares, then applies the ladder. A kill that sets the slash flag burns `slashBps` of `bondedShares` once. Reverts `AlreadyObserved` in the same epoch and `WrongStage` otherwise. Shadow observations store `aum = 0` |
| `registerStrategy`, `setOperator`, `setFee`, `setGate`, `retire`, `pauseDeposits` | live. Shadow pays `bondReg` in quote claims, receives virtual inventory `shadowV0` split 50/50, one virtual share, and a 1-wei sensor per leg. A fee raise waits until the next epoch. `retire` burns the sensors, refunds 90%, and adds 10% to the sensor reserve |
| `submitTarget`, `DOMAIN_SEPARATOR`, `intentDigest` | live (`StrategyModule`). EIP-712 signer is the manager or operator (ERC-1271 if that address has code). `nonce == strategy.nonce + 1`, `deadline ≥ now`, then width / alignment / offset / cooldown. Emits `TargetApplied` and moves Shadow sensors with the new legs |
| `poke` | live. Gas-capped program call. A reverting program, `shouldUpdate == false`, or a target outside geometric policy is a no-op. Does not change the intent nonce |
| `postBond` | live. Manager only. Shadow must be ladder-eligible, or fast-tracked. Deposit quote value must be at least `bMin`. Discards virtual inventory, mints bonded shares, stage becomes Seeded, stats reset |
| `fastTrack` | live. Curator only. Lets the next `postBond` skip the evidence check. The bond is still required |
| `unbond` | live. Manager only, after Frozen or Retired and `block.timestamp >= unbondAt`. Clears `bondedShares`. The tokens come out through `withdraw` |
| `reapply` | reverts `NotImplemented` |
| `switchStrategy`, `depositLeague`, `withdrawLeague`, `rebalanceLeague`, `previewSwitch`, `previewDepositLeague`, `leagueSharesOf`, `getLeague` | revert `NotImplemented` (league module not linked) |

`deposit` requires `stage == Funded`, deposits not paused, and a passing gate (no gate is set on `DEFAULT`). The quote value of the deposit is the minimum of spot and valuation; the NAV used for the share price is the maximum of the two. The first deposit into a strategy mints `1000` dead shares to `address(0)` and `depMin * 1e12 - 1000` shares to the depositor (`SHARE_SCALE = 1e12`). A later deposit uses `mulDiv(depMin, totalShares + 1, navMax + 1)`. Withdrawing the last real holder's entire balance burns any leftover 1-liquidity-unit dust so a round trip loses at most 2 wei per token. `beforeAddLiquidity` reverts `ExclusivePool` when `PoolConfig.exclusive` is true; the hook's own `modifyLiquidity` skips that callback. `beforeSwap` records the block-open tick (the pre-swap slot0, once per block). `afterSwap` commits the realized-vol EWMA step (`VolLib`, λ = 0.97) for that tick and rolls the epoch when it is due. A one-block price spike therefore changes `getValuation` by less than `1/kTwap` of the spike. `roll` is permissionless and O(1): it advances `epoch` by one even if several epoch lengths have elapsed, and snaps `epochStart` onto the epoch grid.
