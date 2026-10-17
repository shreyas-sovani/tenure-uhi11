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
| Shares | bootstrap mints `1e12` shares per quote-wei (`SHARE_SCALE`) so round trips lose ≲ 2 wei per token for any decimals; 1000 dead shares at bootstrap; `totalShares` of a Shadow strategy = `shadowV0 * 1e12` (virtual) |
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
| `settle(id)` | anyone | once per epoch per strategy: accrue, observation, stats, ladder transition, fee crystallization (Funded) |
| `roll(pool)` | anyone | `epoch++` if due (O(1)); also lazy in `afterSwap` |
| `postBond(id, a0, a1) → bondShares` | manager | Shadow → Seeded when eligible (or fast-tracked); converts virtual to real |
| `reapply(id)` | manager | Frozen → Seeded after cooldown; stats reset |
| `unbond(id)` | manager | releases bonded shares after Frozen/Retired + cooldown |
| `retire(id)` | manager | Shadow/Frozen/Seeded exit rules (see `docs/contracts/architecture.md`) |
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

See `ITenureErrors.sol`. `NotImplemented` is still raised for unused v4 callbacks and for any entry point whose module is unset. `NotDelegated` reverts if a module is called directly instead of through the hook.

## Struct reference

`ITenureTypes.sol` is the reference for `PoolConfig, Ladder, Policy, Target, Leg, Checkpoint, Stats, FeeState,
Strategy, Observation, CreateParams, RegisterParams, ProgramCtx, LadderProgress, LeagueView`. Deviations from the PRD
§6.3 sketch (additions only): `PoolConfig` gained the PRD §4.3 pool parameters (`maxFundedStrategies, leagueCapBps,
leagueTurnoverBps, perfFeeCapBps, curatorCutBps, shadowV0, lastLeagueEpoch`); `Checkpoint.lActive`;
`Stats.winSumA/winSumA2` (windowed evidence for the Funded freeze rule); `FeeState.pendingFeeBps/pendingFeeEpoch`;
`ProgramCtx.tickSpacing`; `Observation` carries `valTick, H, R, nav, aum`.

## Implementation status

Interface v1 is frozen. As of A1 on `main`, the hook links `LEDGER` and `VIEWS`. These work: `createPool` (and `beforeInitialize` only through it), exclusive `beforeAddLiquidity`, `beforeSwap` / `afterSwap`, `roll`, `deposit`, `withdraw`, `previewDeposit`, `previewWithdraw`, `topUpSensorReserve`, and the views `getPool`, `getPoolIds`, `getPoolStrategies`, `getStrategy`, `getStrategyNAV`, `getHistory`, `historyLength`, `getValuation`, `getVolatility`, `sharesOf`, `nextStrategyId`, `isFastTracked`.

`STRATEGY` and `LEAGUE` are not linked, so these revert `NotImplemented`: `registerStrategy`, `submitTarget`, `poke`, `settle`, `postBond`, `reapply`, `unbond`, `retire`, `fastTrack`, `setOperator`, `setFee`, `setGate`, `pauseDeposits`, `DOMAIN_SEPARATOR`, `intentDigest`, `switchStrategy`, `depositLeague`, `withdrawLeague`, `rebalanceLeague`, `previewSwitch`, `previewDepositLeague`, `leagueSharesOf`, `getLeague`. `getLadderProgress` is forwarded to an unset module and reverts the same way.

Immutables on the hook: `LEDGER`, `STRATEGY`, `LEAGUE`, `VIEWS`, `defaultProgram`. Share math in the contract uses `SHARE_SCALE = 1e12` (`S = nav * 1e18 * SHARE_SCALE / totalShares`). The TypeScript fixtures still follow the PRD form `S = nav * 1e18 / totalShares`. `docs/contracts/local-dev.md` is the local pipeline.
