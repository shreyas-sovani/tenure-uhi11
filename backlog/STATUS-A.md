# STATUS-A (append-only)

Owner decision 2026-10-20: the default deployment chain is Ethereum Sepolia (11155111), not Unichain Sepolia. See `docs/contracts/networks.md`. Entries below that name Unichain Sepolia as the deploy target are historical.

## Session 1 · A
### A0.0 — Repo preparation: DONE
Pass proof:
```
$ git log --oneline | head -1       -> (see below, commit on main)
$ git check-ignore .env             -> .env
$ git ls-files | grep -c "^.env$"   -> 0
handoff #1 "A0.0 done — B may start" written in handoffs/A-to-B.md
```

### H0.2 — Repo & access: DONE by agent (partial)
`gh auth status` OK → `gh repo create tenure-uhi11 --private --source=. --push` → https://github.com/shreyas-sovani/tenure-uhi11 (private, default branch `main`).
Branch protection via `gh api` was blocked by the sandbox (external mutation) → logged PENDING-HUMAN in HUMAN-TODO-A.md. Merge protocol: local `--no-ff` merge to `main` only after `make ci` is green, then push; agent never force-pushes.
Note: worktrees outside the workspace are blocked by the sandbox, so A works in the workspace root on `a/*` branches.

### A0.1 — Foundry scaffold: DONE
Deps (git submodules, pinned by commit in the tree): forge-std, Uniswap/v4-periphery @ 9969eec (nested v4-core @ 59d3ecf, permit2), solady. (OpenZeppelin uniswap-hooks intentionally not used: all hook logic is original.)
```
$ cd contracts && make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> prints; size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> [PASS] test_Toolchain_ManagerDeployed() ; 1 passed; 0 failed
```
Makefile targets: build test test-deep snapshot snapshot-check sizes local export-abi deploy-unichain verify e2e ci rename (run `make -C contracts <t>`).

### A0.2 — Interface v1 freeze (S0): DONE
```
$ forge build                         -> Compiler run successful
$ make -C contracts export-abi        -> abi/TenureHook.json (126 entries) abi/VolBandProgram.json (2) abi/MockERC20.json (17)
```
handoff #2 "S0: interface v1 frozen" in handoffs/A-to-B.md; docs/contracts/interface-v1.md written.

### A0.3 — Contracts CI: workflow committed (.github/workflows/contracts.yml)
PR https://github.com/shreyas-sovani/tenure-uhi11/pull/1 — first run failed on `forge fmt --check` (fixed by `forge fmt`), re-run result recorded below.

### A0.4 — Local demo pipeline (stub): DONE
```
$ anvil & make -C contracts local
...                                    -> deployments/local.json written (chainId 31337, poolManager, poolSwapTest,
                                          poolModifyLiquidityTest, hook, weth, usdc, defaultPoolId, blockDeployed)
```
Documented in docs/contracts/local-dev.md.

## Session 2 · A
Defaults re-read from `backlog/DECISIONS.md` (all unticked → defaults in force). H0.2 branch protection still open. B→A #1 (fixtures) read and acked here.
Git: `a/p1-core-hook` was reset onto `main` (`7fe905a`). The two extra merge commits on this branch had the same tree as `main`; uncommitted protocol work was kept.

### A1.1 — Hook skeleton, pool creation, config: DONE
`TenureHook` flags `BEFORE_INITIALIZE | BEFORE_ADD_LIQUIDITY | BEFORE_SWAP | AFTER_SWAP`. `createPool` validates §4.3 bounds, stores `PoolConfig`, initializes a dynamic-fee pool, sets the base LP fee, and creates the `DEFAULT` strategy. `beforeInitialize` reverts unless the transient flag set inside `createPool` is set.
```
$ forge test --match-contract CreatePoolTest --fuzz-runs 16
Suite result: ok. 9 passed; 0 failed; 0 skipped
```
Hook flags asserted; direct `PoolManager.initialize` reverts `NotCreatedViaHook`; double-create reverts `PoolExists`; param bounds covered.

### A1.2 — ReshapeLib: DONE (S2 fixtures acked)
`ReshapeLib.computeAt` matches `fixtures/reshape.json` (infeasible cases above `maxLiquidityPerTick` skipped, ≤ 5). Fuzz: never exceeds inventory, no hole at the current tick when `coreWeightBps > 0`, legs aligned.
```
$ forge test --match-contract ReshapeLibTest --fuzz-runs 16
Suite result: ok. 10 passed; 0 failed; 0 skipped
(includes test_Reshape_Fixtures and testFuzz_Reshape_{NeverExceedsInventory,NoHoleAtCurrentTick,AlignedLegs})
```

### A1.3 — Ledger (deposit / withdraw): DONE
ERC-6909 claims, virtual-offset shares (`+1` / dead shares `1000`, `SHARE_SCALE = 1e12`). Round trip of the last real holder sweeps the 1-liquidity-unit dust that dead shares would otherwise trap.
```
$ forge test --match-contract LedgerTest --fuzz-runs 64
[PASS] test_DepositWithdraw_RoundTrip
[PASS] testFuzz_DepositWithdraw_RoundTrip (65 runs) — loss ≤ 2 wei per token
[PASS] testFuzz_FirstDepositorCannotInflate (65 runs)
[PASS] test_TwoDepositors_NoDilution
Suite result: ok. 7 passed; 0 failed; 0 skipped
$ forge test --match-contract CoreInvariantTest
[PASS] invariant_Solvency
[PASS] invariant_NoDilution
[PASS] invariant_Exclusivity
Suite result: ok. 3 passed; 0 failed; 0 skipped
```

### A1.4 — Exclusivity: DONE
```
$ forge test --match-contract ExclusivityTest
[PASS] test_Exclusivity_ExternalAddReverts — PoolModifyLiquidityTest add reverts ExclusivePool; hook position liquidity > 0
[PASS] test_Exclusivity_NonExclusiveAllowsExternal
Suite result: ok. 2 passed; 0 failed; 0 skipped
```
`invariant_Exclusivity` is in the CoreInvariant run above.

### A1.5 — Local demo v1 (S1): DONE
`make -C contracts local` against anvil deploys the module stack, creates WETH/USDC (spacing 10, base fee 3000, epoch 600, quote = USDC), mints to anvil accounts 0–4, deposits 10,000 USDC + 5 WETH into `DEFAULT` from each, writes `deployments/local.json`.
```
$ cast call $HOOK "getPool(bytes32)" $POOL --rpc-url http://127.0.0.1:8545
→ 3395 hex chars (config decodes)
$ cast call $HOOK "sharesOf(uint256,address)(uint256)" 1 <anvil0>  → 20031248617999999999000
$ cast call $HOOK "sharesOf(uint256,address)(uint256)" 1 <anvil4>  → 20031248618333333333339
```
Hook `0x7A59FD6b0E5A28d017A6dF5D6Ee6b46937E1a8C0`, `defaultPoolId` `0x0da05b69909ff483fffb72ec4bddd326e1e3efeeaa19fb756b1fc8fc38987ad1`, `defaultStrategyId` 1 (this anvil; addresses change if anvil is restarted). `bash scripts/check-sizes.sh` → `size check OK: all src/ contracts <= 24576 bytes`.
```
$ make -C contracts ci
forge fmt --check → ok
size check OK
FOUNDRY_PROFILE=ci forge test → 32 passed, 0 failed (fuzz 2000 on reshape + deposit/withdraw; invariants green)
```
Handoff A→B #4 "S1 ready".

ABI note for B: `abi/TenureHook.json` is the implementation ABI with `ITenureHook` state mutability applied (reads are `view`, not the stub's `pure`). Added public immutables `LEDGER`, `STRATEGY`, `LEAGUE`, `VIEWS`, `defaultProgram`, and error `NotDelegated`. Strategy and league entry points revert `NotImplemented` until those modules are linked. `pnpm gen` will pick this up.

In progress: none in this session (A1 closed).
Next: A2.1 PriceMemory / valuation fixtures, A2.2 vol, A2.3 roll, then settle (A2.6) and the strategy module.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #4
Handoffs read/acked: B→A #1

## Session 3 · A
Defaults re-read (`backlog/DECISIONS.md` still unticked). H0.2 branch protection still open. B→A #1 re-read; valuation and vol fixtures used as-is (partial rings are averaged over the given length; σ is full-precision `uint128`).

### A2.1 — PriceMemory / valuation: DONE
`beforeSwap` records the pre-swap slot0 tick once per block. `getValuation` is the round-half-up mean of the ring. A same-block spike does not enter the ring.
```
$ forge test --match-contract 'ValuationLibTest|ValuationHookTest' --fuzz-runs 16
[PASS] test_Valuation_Fixtures
[PASS] test_Valuation_SingleBlockSpikeBounded
[PASS] test_BeforeSwap_GasAtMost25k
Suite result: ok. 3 passed; 0 failed
```

### A2.2 — VolLib / afterSwap: DONE
EWMA (`λ = 0.97e18`) matches `fixtures/vol.json`. `beforeSwap` stashes the previous tick; `afterSwap` writes `ewmaVar`. Deposit/withdraw/checkpoint write it immediately.
```
$ forge test --match-contract 'VolLibTest|VolHookTest' --fuzz-runs 16
[PASS] test_Vol_Fixtures
[PASS] test_Vol_AfterSwapMatchesBlockOpenStep
[PASS] test_AfterSwap_VolGasDeltaAtMost10k
Suite result: ok. 3 passed; 0 failed
```

### A2.3 — Epoch roll: DONE
`roll` is permissionless, emits `EpochRolled`, advances one epoch even across a multi-epoch gap, and is lazy in `afterSwap`. Gas with the strategy-id array forced to length 50 stays within 5% of the one-strategy roll. `invariant_RollBounded` (I9) gas ≤ 80k.
```
$ forge test --match-contract 'RollTest|RollInvariantTest' --fuzz-runs 16
Suite result: ok. 6 passed; 0 failed (includes invariant_RollBounded, 64 runs)
```

```
$ make -C contracts ci
forge fmt --check → ok
size check OK: all src/ contracts <= 24576 bytes (TenureHook runtime 7,907)
FOUNDRY_PROFILE=ci forge test → 44 passed, 0 failed
```
Handoff A→B #5 (no ABI change; vol commits on afterSwap).

In progress: none.
Next: A2.4 BenchmarkLib fixtures, A2.5 ScoringLib, A2.6 settle + history (S3), A2.7 gas snapshots.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #5
Handoffs read/acked: B→A #1

## Session 4 · A
Handoffs re-read. B→A #2 is a process note (no action). B→A #3 (`eip712.json`) waits for A3.2. B→A #4 asked for `OPERATOR_PRIVATE_KEY` in `.env.example` — added. B→A #5 is docs, already done. H0.2 branch protection still open and non-blocking.

### A2.4 — BenchmarkLib: DONE
Full-range and band init, NAV, HODL, and fee-delta match `fixtures/benchmark.json`. Two extreme-price inits ask for more than `uint128` liquidity and are skipped (a v4 position cannot hold them). Fee growth at a fixed price does not lower benchmark NAV.
```
$ forge test --match-contract BenchmarkLibTest --fuzz-runs 16
[PASS] test_Benchmark_Fixtures
[PASS] testFuzz_BenchmarkNav_NonDecreasingInFeeGrowth
Suite result: ok. 2 passed; 0 failed
```

### A2.5 — ScoringLib: DONE
Series and evidence cases match `fixtures/scoring.json` exactly (the 1e-9 relative budget is the slack). `t` is finite and drawdown stays in `[0, 1e4]`. The fixture walk is split across tests so one transaction stays under the block gas limit.
```
$ forge test --match-contract ScoringLibTest --fuzz-runs 16
Suite result: ok. 8 passed; 0 failed
```

### A2.6 — settle + history (S3): DONE
`settle` accrues inside `unlock`, writes one observation, and updates the benchmark and stats. A second call in the same epoch reverts `AlreadyObserved`. Three epoch rolls and one settle produce one history row at epoch 3. `getHistory` and `getLadderProgress` are live. Ladder transitions and performance fees stay behind `_afterObservation` for Phase 4.
```
$ forge test --match-contract SettleTest --fuzz-runs 16
[PASS] test_Settle_OncePerEpoch
[PASS] test_Settle_MultiEpochGapIsOneObservation
Suite result: ok. 2 passed; 0 failed
```
Handoff A→B #6 "S3 ready". No ABI change.

### A2.7 — Gas snapshots: DONE
`contracts/.gas-snapshot` committed. `docs/contracts/gas.md` lists callback budgets and representative test gas. `beforeSwap` ≤ 25k and the vol step ≤ 10k are asserted in the tests, not only in the snapshot.
```
$ make -C contracts ci
forge fmt --check → ok
size check OK: all src/ contracts <= 24576 bytes (TenureHook runtime 15,216)
FOUNDRY_PROFILE=ci forge test → 56 passed, 0 failed
$ make -C contracts snapshot
FOUNDRY_PROFILE=ci forge snapshot → 56 passed, 0 failed; wrote contracts/.gas-snapshot
```

In progress: none.
Next: A3.1 strategy registry, then A3.2 intents (fixtures/eip712.json is already in B→A #3).
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #6
Handoffs read/acked: B→A #2, #3 (deferred to A3.2), #4 (env key), #5

## Session 5 · A
Handoffs re-read. B→A #3 still waits on A3.2. H0.2 unchanged.

### A3.1 — Strategy registry: DONE
`registerStrategy` pulls `bondReg` of the quote token into hook claims, opens a Shadow, and enforces `maxShadows`. `setFee` lowers immediately and queues a raise for the next epoch (applied on the next manager call once that epoch is current). `setGate` is Shadow-only. `retire` refunds 90% and books 10% into the sensor reserve. Virtual legs and sensors are still A3.4. `pauseDeposits` is curator-only.
```
$ forge test --match-contract RegistryTest
[PASS] test_Register_PaysBondAndEmits
[PASS] test_Register_RejectsStrangerAndFeeCapAndCrowd
[PASS] test_SetOperator_SetGate_SetFee
[PASS] test_Retire_ReturnsBondMinusBurn
[PASS] test_PauseDeposits_CuratorOnly
Suite result: ok. 5 passed; 0 failed
$ bash contracts/scripts/check-sizes.sh
size check OK: all src/ contracts <= 24576 bytes
```
Handoff A→B #7. No ABI change (these selectors already existed).

In progress: none.
Next: A3.2 EIP-712 `submitTarget` against `fixtures/eip712.json`.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #7
Handoffs read/acked: B→A #3 (still deferred)

## Session 6 · A
Handoffs re-read. B→A #3 (`fixtures/eip712.json`) is consumed here. H0.2 unchanged. Deployer in `.env` holds 0.52 ETH on Ethereum Sepolia (above the H5.1 bar of 0.2). Deployment stays at A5.1, after the strategy, shadow, and ladder steps, so the hook that lands on Sepolia is the one the demo runs.

### A3.2 — IntentLib + submitTarget (S4): DONE
EIP-712 domain `Tenure` / `1` / chainId / hook. Struct hash matches viem `hashTypedData` on all 12 `fixtures/eip712.json` cases, and `ecrecover` returns anvil key #1. `submitTarget` accepts the manager or operator (ERC-1271 when that address has code), requires `nonce == strategy.nonce + 1` and an unexpired deadline, then enforces width, alignment, core weight, offset from `valTick`, and the target cooldown. `TargetApplied` is emitted inside `unlock` after reshape. A Shadow still has no virtual inventory, so `legs` is 0 until A3.4. `poke` and the bond/ladder entry points still revert `NotImplemented`.
```
$ forge test --match-contract 'IntentLibTest|IntentHookTest'
[PASS] test_Eip712_DigestMatchesFixture
[PASS] test_SubmitTarget_OperatorAppliesAndReplayReverts
[PASS] test_SubmitTarget_ManagerAndStranger
[PASS] test_SubmitTarget_PolicyAndDeadline
[PASS] test_SubmitTarget_Erc1271Manager
[PASS] test_SubmitTarget_RetiredReverts
[PASS] test_Poke_StillUnlinked
Suite result: ok. 7 passed; 0 failed
$ make -C contracts ci
forge fmt --check → ok
size check OK: all src/ contracts <= 24576 bytes (TenureHook runtime 15,336; StrategyModule 4,669)
FOUNDRY_PROFILE=ci forge test → 68 passed, 0 failed
```
Handoff A→B #8.

In progress: none.
Next: A3.3 `poke` + `VolBandProgram` recentering. H5.1/A5.1 after Phase 4 (deployer already funded).
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #8
Handoffs read/acked: B→A #3

## Session 7 · A
H0.2 unchanged. Deployer balance unchanged (0.52 ETH on Ethereum Sepolia). Deployment remains A5.1.

### A3.3 — Programs + poke: DONE
`poke` staticcalls `computeTarget` with a 200k gas cap. A reverting program, a gas bomb, `shouldUpdate == false`, and a target outside geometric policy are no-ops. `VolBandProgram` recenters on `valTick` once spot leaves `tau · half`. `DEFAULT` is already wired to `(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)` and survives 1,000 random swaps with `poke` every 25 swaps.
```
$ forge test --match-contract ProgramTest
[PASS] test_VolBand_RecentersWhenOutsideTauBand
[PASS] test_Poke_RecentersDefaultWhenOutsideTauBand
[PASS] test_Poke_MaliciousProgramIsNoOp
[PASS] test_Default_PokeSurvivesRandomSwaps
Suite result: ok. 4 passed; 0 failed
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 15,336; StrategyModule 6,765)
FOUNDRY_PROFILE=ci forge test → 71 passed, 0 failed
```
Handoff A→B #9.

In progress: none.
Next: A3.4 Shadow virtual ledger, sensors, and `settle` for Shadow.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #9
Handoffs read/acked: none new

## Session 8 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Deployer still funded; deployment remains A5.1.

### A3.4 — Shadow virtual ledger + sensors: DONE
Registration splits `shadowV0` 50/50 at the valuation price, sets `totalShares = 1`, reshapes virtual legs, and mints a 1-wei sensor per leg from the sensor reserve (salt `bytes32((id << 8) | legIndex)`). Accrual uses `feeGrowthInside`. `settle` accepts Shadow and writes `aum = 0`; per-share S is `nav * 1e18`. Retire burns the sensors, then returns 90% of the bond and books 10% into the reserve. Under 500 swaps on a non-exclusive pool, a Shadow's leg value plus fees stays within 1e-6 of a real position with the same liquidity and ranges.
```
$ forge test --match-contract ShadowTest
[PASS] test_Shadow_SeedsVirtualInventoryAndOneWeiSensors
[PASS] test_Shadow_RetargetMovesSensorsAndRetireClearsThem
[PASS] test_Shadow_SettleOncePerEpoch_AumIsZero
[PASS] test_Shadow_MatchesRealTwinUnderFlow
Suite result: ok. 4 passed; 0 failed
```

### A3.5 — Capacity sample: DONE
`_accrue` stores `PoolManager.getLiquidity` in `checkpoint.lActive`. The shadow seed and settle tests assert it is non-zero once a sensor covers the active tick.
```
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 15,588; LedgerModule 22,218; StrategyModule 6,765)
FOUNDRY_PROFILE=ci forge test → 75 passed, 0 failed
```
Handoff A→B #10.

In progress: none.
Next: A4.1 ladder transitions and `postBond`.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #10
Handoffs read/acked: none new

## Session 9 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Docs under `docs/contracts/` now describe the hook through the ladder. Deployer still funded; deployment remains A5.1.

### A3.4 follow-up — `invariant_Sensors`: DONE
The exactness and reserve tests were already in `ShadowTest`. `invariant_Sensors` now checks that every live Shadow leg has a 1-wei sensor after register and retire handlers.
```
$ forge test --match-test invariant_Sensors
[PASS] invariant_Sensors (runs: 128, calls: 5120)
```

### A4.1 — Ladder + postBond: DONE
`LadderLib` matches `fixtures/ladder.json` (deflated threshold and every evaluate branch, including the not-yet cases). `settle` applies the result: retire at `nMax` when still not eligible, Seeded→Funded under the funded cap, and freeze on drawdown or a short Funded window. `postBond` turns an eligible Shadow into Seeded real inventory. `fastTrack` lets the curator skip the evidence check; the bond is still required. Slash is computed and not burned yet (A4.3). `settle` now flushes fee-poke deltas so a strategy that has earned fees can be settled.
```
$ forge test --match-contract 'LadderLibTest|LadderHookTest'
[PASS] test_Ladder_Fixtures
[PASS] test_PostBond_NotYetThenEligible
[PASS] test_FastTrack_SkipsEvidenceButRequiresBond
[PASS] test_Settle_RetiresAtNMaxWhenNotEligible
[PASS] test_Settle_PromotesSeededToFunded_AndRespectsCap
[PASS] test_Settle_FreezesFundedWhenWindowEvidenceIsShort
Suite result: ok. 6 passed; 0 failed
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 16,144; StrategyModule 14,022; LedgerModule 22,218)
FOUNDRY_PROFILE=ci forge test → 82 passed, 0 failed
```
Handoff A→B #11.

In progress: none.
Next: A4.2 performance fee (`FeeLib`, fixtures/fee.json).
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #11
Handoffs read/acked: none new

## Session 10 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Contract docs now include the performance fee. Deployer still funded; deployment remains A5.1.

### A4.2 — FeeLib high-water mark: DONE
`FeeLib.crystallize` matches `fixtures/fee.json`. A fee is minted only when pre-fee `R` is above `hwmR`; the mark never decreases, including when `perfFeeBps` is 0 (the mark still ratchets, and nothing is minted). Funded `settle` applies it after scoring and before the observation is stored, so `S` in history is pre-fee. Shares go to the manager and the curator. `test_Funded_NoFeeWhenPerformanceIsFlat` covers a funded settle that does not clear the mark. `test_Funded_CrystallizesFeeInShares` covers a settle that does.
```
$ forge test --match-contract 'FeeLibTest|FeeHookTest' --fuzz-runs 64
[PASS] test_Fee_Fixtures
[PASS] testFuzz_HwmNeverDecreases
[PASS] test_Funded_NoFeeWhenPerformanceIsFlat
[PASS] test_Funded_CrystallizesFeeInShares
Suite result: ok. 4 passed; 0 failed
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 16,207; StrategyModule 14,931; LedgerModule 22,218)
FOUNDRY_PROFILE=ci forge test → 86 passed, 0 failed
```
Handoff A→B #12.

In progress: none.
Next: A4.3 bond lock and slash.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #12
Handoffs read/acked: none new

## Session 11 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Contract docs now include the bond lock and slash. Deployer still funded; deployment remains A5.1.

### A4.3 — Bond lock and slash: DONE
`withdraw` reverts `BondLocked` while the manager's balance would fall below `bondedShares`. `unbond` clears that lock for the manager after Frozen or Retired, once `unbondAt` has passed. A Funded settle that freezes inside `mEarly`, or whose drawdown reaches `dSlash`, burns `slashBps` of the bonded shares once. Inventory stays, so another holder's tokens out for the same shares go up. Fee shares are not bonded. `invariant_BondLocked` holds across manager withdraw attempts. Cumulative burn is half the bond at `slashBps = 5000`, which is within the original bond.
```
$ forge test --match-contract 'BondTest|BondInvariantTest' --fuzz-runs 16
[PASS] test_Bond_LockedUntilUnbond
[PASS] test_invariant_SlashBounded_AndNavPerShareRises
[PASS] invariant_BondLocked
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 16,207; StrategyModule 15,521; LedgerModule 22,218)
FOUNDRY_PROFILE=ci forge test → 89 passed, 0 failed
```
Handoff A→B #13.

In progress: none.
Next: A4.4 League shares and rebalance.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #13
Handoffs read/acked: none new

## Session 12 · A
Docs under `docs/contracts/` reconciled to the hook as of A4.3. No contract behavior changed.

Corrected stale statements: Shadow `totalShares` is 1 and `S = nav * 1e18` (not `shadowV0 * 1e12`); `settle` applies the ladder, the performance fee, and one slash; `retire` is live and Shadow-only; the module diagram lists poke, bond, fee, ladder, and slash. Removed `docs/contracts/.gitkeep`. `reapply`, the League, and `switchStrategy` remain unbuilt.

In progress: none.
Next: A4.4 League shares and rebalance.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: none
Handoffs read/acked: none new

## Session 13 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Contract docs now include the League. Deployer still funded; deployment remains A5.1.

### A4.4 — League shares and rebalance: DONE
`LeagueLib` caps non-default weights and gives the residual to `DEFAULT`. `LeagueModule` is linked. An empty League deposits on the target weights; a League that already holds inventory follows the current book. `rebalanceLeague` runs once per epoch, requires every funded strategy settled this epoch, and moves at most `leagueTurnoverBps` of League NAV by withdraw + deposit. No `Swap`. Round trip of the last holder stays within 5 wei per token. A scored strategy actually receives inventory off `DEFAULT`. `switchStrategy` still reverts `NotImplemented`.
```
$ forge test --match-contract 'LeagueLibTest|LeagueHookTest|LeagueInvariantTest' --fuzz-runs 32
LeagueLibTest: 10 passed (cap, residual, turnover, fuzz)
LeagueHookTest: 8 passed, including test_Rebalance_MovesOffDefaultWhenScoreIsPositive and test_invariant_ZeroSwapMigration
LeagueInvariantTest: invariant_ZeroSwapMigration passed
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 16,207; LeagueModule 17,242; StrategyModule 15,521; LedgerModule 22,218)
FOUNDRY_PROFILE=ci forge test → 108 passed, 0 failed
```
Handoff A→B #14.

In progress: none.
Next: A4.5 `switchStrategy` (pro-rata burn in the source, mint in the destination, no swap).
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #14
Handoffs read/acked: none new

## Session 14 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. Contract docs now include `switchStrategy`. Deployer still funded; deployment remains A5.1.

### A4.5 — switchStrategy: DONE
`switchStrategy` burns the caller's shares in the source and deposits the pro-rata tokens into a Funded destination on the same pool, inside one unlock. No pull, take, or `Swap`. The source may be Seeded, Funded, or Frozen. The destination gate is checked. The manager's bond lock still applies. A frozen source can move out; a frozen destination cannot receive. USDC returns within 2 wei. WETH can be short about one quote-wei of share rounding (7.4e7 wei at the test price) because the manager's bonded shares stay behind and the exit cannot sweep. `previewSwitch` quotes the move and returns 0 when either side has no shares. `reapply` still reverts `NotImplemented`.
```
$ forge test --match-contract 'SwitchTest|LeagueHookTest|LeagueLibTest' --fuzz-runs 16
SwitchTest 3 passed; LeagueHookTest 8 passed; LeagueLibTest 10 passed
$ forge test --match-contract 'LeagueInvariantTest|BondInvariantTest'
invariant_ZeroSwapMigration passed; invariant_BondLocked passed
$ make -C contracts ci
forge fmt --check → ok
size check OK (TenureHook 16,207; LeagueModule 18,714; StrategyModule 15,521; LedgerModule 22,218)
FOUNDRY_PROFILE=ci forge test → 111 passed, 0 failed
```
Handoff A→B #15.

In progress: none.
Next: A4.6 invariant suite I1–I10.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: A→B #15
Handoffs read/acked: none new

## Session 15 · A
Handoffs re-read. No new B→A items. H0.2 unchanged. No production contract changes. Deployer still funded; deployment remains A5.1.

### A4.6 — invariant suite I1–I10: DONE
Foundry 1.5 only fuzzes handlers after `targetContract`, so every invariant file now targets the test contract. Without that, the selectors were ignored and the calls landed on unrelated contracts. I3 records `FeeCrystallized` on handler settles (`feeShares > 0` implies pre-fee `R` above the previous hwm); a depth-16 probe saw a real fee event and no violation. I5 sums `Slashed` burns and checks them against the bonded shares captured after funding; the same probe burned a non-zero amount inside that bound, and a run with no slash still holds. I8 calls `setOperator`, `setFee`, `setGate`, `retire`, `postBond`, `unbond`, `pauseDeposits`, and `fastTrack` from the manager, the curator, or a random address. An unauthorized caller cannot move operator, fee, gate, pause, bonded shares, stage, or the fast-track bit. I10's League handler now also calls `switchStrategy` between a Funded strategy and `DEFAULT` (4265 calls in the deep run) and still rejects the `Swap` topic. I6's quote slack is 16 wei. Once the deposit and withdraw handlers actually ran, the ghost preview moved by 3 quote wei because other deposits change the shared ratio and each leg floors. That is measurement dust on a ~40,000 USDC position, not a solvency bug.
```
$ FOUNDRY_PROFILE=ci forge test --mt invariant --no-match-path 'test/replay/*'
12 passed, 0 failed
invariant runs 128, calls 5120 (I1, I2, I3, I4, I5, I6, I7, I8, I9, I10)
$ FOUNDRY_PROFILE=deep forge test --mt invariant --no-match-path 'test/replay/*'
12 passed, 0 failed
invariant runs 256, calls 12800, depth 50
```

In progress: none.
Next: A4.7 size and linking.
Pending-human: H0.2 branch protection (unchanged).
Handoffs written: none
Handoffs read/acked: none new

## Session 16 · A
No production contract changes. H0.2 unchanged.

### A4.7 — size and linking: DONE
`forge build --sizes` in `make -C contracts ci` shows every `src/` contract under 24,576 bytes. The largest is `LedgerModule` at 22,218. `LeagueModule` is 18,714. `TenureHook` is 16,207. `ReshapeLib`, `ScoringLib`, `FeeLib`, and `LeagueLib` stay internal. The deploy scripts do not link external libraries.
```
$ make -C contracts sizes
size check OK: all src/ contracts <= 24576 bytes
```

In progress: none.
Next: A5.1 Ethereum Sepolia deploy.
Pending-human: H0.2 branch protection (unchanged). Broadcast still needs the funded deployer in `.env`.
Handoffs written: A→B #16
Handoffs read/acked: none new

## Session 17 · A
Deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` held about 1.09 ETH on Ethereum Sepolia. H0.2 unchanged.

### H5.1 — wallets: DONE
Keeper `0xD74973fd5724db75206AB40992aCe24c658B1869` and flow `0xa24941d26Ec54F98c1bc4c1294FC332a3e50825E` were created locally and each received 0.1 ETH. The keys are in `.env` only.

### A5.1 — Sepolia deploy: DONE
Hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` (flags `0x28c0`) is on PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`. Pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`, DEFAULT strategy 1, seeded with 10,000 USDC and 5 WETH. Strategies 2–4 are VolBand, 5–6 are intent-managed, 7 is the far range. `nextStrategyId` is 8. `getPoolIds` returns the pool. Module constructors needed about 24–35M gas, above a 15M send limit, so the first engine and ledger attempts reverted out of gas and were redeployed. Sourcify is PENDING-HUMAN.
```
$ cast call $HOOK "getPoolIds()(bytes32[])" --rpc-url https://ethereum-sepolia-rpc.publicnode.com
[0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1]
$ cast call $HOOK "nextStrategyId()(uint256)" --rpc-url https://ethereum-sepolia-rpc.publicnode.com
8
```
Handoff A→B #17.

In progress: none.
Next: A5.2 testnet e2e, or A5.3 replay (no chain).
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #17
Handoffs read/acked: none new

## Session 18 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A5.3 — replay harness: DONE
`contracts/test/replay/Replay.t.sol` replays all 21,000 swaps in `data/unichain_ethusdc_61233331_61440000.json` on a local hook. Executed 21,000, skipped 0, about 8.5 seconds. DEFAULT stays Funded. Three VolBand strategies and two intent strategies reach Funded. The far-range strategy retires and never funds. Six sybil clones leave Shadow and none reaches Funded when `kDeflate=5000`. With `kDeflate=0` on the first 4,000 swaps, all six leave Shadow. The ladder is shortened (`n1=8`, `n2=4`) and the pool fee is 1% so DEFAULT's windowed evidence does not freeze it. Amounts are halved and capped. The committed table is `docs/contracts/replay.md`. `contracts/out/` stays gitignored.
```
$ make -C contracts replay
[PASS] test_Replay_UnichainEthUsdc() (gas: 3930271390)
Suite result: ok. 1 passed; 0 failed; finished in 8.51s
```
Handoff A→B #18.

In progress: none.
Next: A5.2 testnet e2e. The live Sepolia ladder is `n1=24` and epochs are 600 seconds, so that script cannot show promotions until many real epochs have passed.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #18
Handoffs read/acked: none new

## Session 19 · A
H0.2 unchanged. Sourcify still open.

### A5.2 — testnet e2e: DONE
The product pool cannot promote inside a short session (`n1=24`, epoch 600). `contracts/scripts/e2e.sh` opens a second pool on the same hook at tick spacing 1 with a 60-second epoch. `contracts/scripts/e2e-fees.sh` adds the swaps. A settle of a strategy that holds real liquidity used 3,438,291 gas, so a 3,000,000 gas limit reverts.

Pool `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae`. Hook unchanged. `nextStrategyId` is 15.

`make -C contracts e2e` (strategies 9–12):

| Event | Count |
| --- | --- |
| Promotions to Funded | 4 |
| FeeCrystallized with feeShares > 0 | 0 |
| Settles with alpha > 0 and no fee in that transaction | 0 |
| Freeze | 4 |
| Slashed | 4 |

Those four strategies had no swaps, so alpha stayed at 0 and no fee minted. The kill window is 2 observations and windowed evidence stays 0, so each froze and was slashed on the second Funded settle.

Strategy 13, after two round trips through its band, settled in `0x3797c0b66087ca2b8de9835f06c27405c7272a9b2e8640b540171c4523d5ce24`: `FeeCrystallized` feeShares `469647308030963323`, alpha `260715133838051` in that same transaction, then `Frozen` (window evidence) and `Slashed`. The same-transaction alpha does not count as the no-fee gain.

`./scripts/e2e-fees.sh gain` (strategy 14, flow wallet):

| Event | Count |
| --- | --- |
| FeeCrystallized with feeShares > 0 | 0 |
| Settles with alpha > 0 and no fee in that transaction | 2 |

Seeded settle `0xcf01b12c7c5961a6b9ec622e9fcde226697d7275de01bea2c139fd7c498397ec` alpha `1382651849012097`, then the strategy promoted to Funded. The Shadow settle in the same run was also positive (`14504085198168`) and minted no fee.

Together: at least 3 promotions to Funded, one fee with `feeShares > 0`, one gain with no fee, and at least one freeze and one slash.

Handoff A→B #19.

In progress: none.
Next: A6.1 directional inventory fee. P0 for this area is green.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #19
Handoffs read/acked: none new

## Session 20 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A6.1 — directional inventory fee: DONE
`DirFeeLib` holds the quote conversion and the fee word. `poolSkew` is storage on `TenureBase`, not a `PoolConfig` field, so the `getPool` word layout is unchanged (words 20/21/22 stay `epochLength`, `epoch`, `epochStart`). The scan runs at the end of `reshape` and `withdrawCore`, and `applyLadder` delegatecalls `EngineModule.cacheSkew` at the start of every settle so the loop is not compiled into `TenureHook`. `beforeSwap` still records the block-open tick, then returns the override when `dirFeeMaxBps > 0`. No new getter and no hook ABI change. The live Sepolia hook does not have this until a new deploy.

Worked example, base 3000, `dirFeeMaxBps` 3000, skew +1e18: zeroForOne fee 3900, oneForZero fee 2100. Skew −1e18 flips those. `dirFeeMaxBps` 20000 with skew −1e18 clamps the zeroForOne factor below 0, so the fee is 0 (override flag still set). `dirFeeMaxBps` 30000 with skew +1e18 clamps to 2×base = 6000. `dirFeeMaxBps` 0 returns 0 with no flag. Warmed `beforeSwap` gas with a non-zero cached skew minus the `dirFeeMaxBps == 0` path is 878 (4271 − 3393). Runtime size: `TenureHook` 16,537 bytes, `EngineModule` 16,259 bytes. No existing test assertion was changed.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 119 passed; 0 failed; 0 skipped
```
Handoff A→B #20.

In progress: none.
Next: A6.2 capacity-adjusted shadow estimate.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #20
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 21 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A6.2 — capacity-adjusted shadow estimate: DONE
Shadow accrue still measures each leg with `BenchmarkLib.feeDelta`. `L_active` is `checkpoint.lActive` (`PoolManager.getLiquidity` at the top of `_accrue`). `Lv` is `legs[i].liquidity`. When `valTick` is inside `[lower, upper)`, idle receives `raw * L_active / (L_active + Lv)` (0 when the denominator is 0). Outside the leg, idle receives the raw amount. `fgiLast` still advances to the current fee growth. Cumulative raw and adjusted totals are a mapping on `TenureBase`. `_pending` stays the raw delta, so pre-settle `getStrategyNAV` still includes that unaccrued raw fee. After accrue, settle, NAV, and promotion use the adjusted idle balance. Sepolia bytecode is unchanged until a new deploy.

`getShadowFees(uint256 id) external view returns (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1)`. `ViewModule` implements it. `TenureHook` forwards it with `_fwd(VIEWS)`. The published ABI marks it `view`.

The in-range leg's virtual liquidity was 37267410295678147. The swap paid the fee in token1, so token0 raw and adjusted were both 0.
- `L_active` 100000000000000000001: raw1 22360, adj1 22351.
- `L_active` 10000000000000000000000001: raw1 5, adj1 4. Flooring drops 1 wei.

Runtime size: `TenureHook` 16,896 bytes. No existing test assertion was changed. `test_Shadow_MatchesRealTwinUnderFlow` passed at its existing 1e-6 tolerance.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 121 passed; 0 failed; 0 skipped
```
Handoff A→B #21.

In progress: none.
Next: A6.3 gates.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #21
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 22 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A6.3 — token gates: DONE
`AllowlistGate` and `ERC20BalanceGate` are standalone. The hook was not edited. `GATE_GAS` stays 100_000. `setGate` is still Shadow-only for the manager, and the stored address persists through promotion. `postBond` does not call `deposit` or `_gateAllows`. `StrategyModule._cbPostBond` pulls the bond and calls `_engDeposit`. Tests set the gate while the strategy is still Shadow. `postBond` and the promoting `settle` succeed even when that gate would deny a deposit.

`AllowlistGate` sets `owner` to the deployer through solady `Ownable._initializeOwner`. `allow(address,bool)` is `onlyOwner`. `canDeposit` returns the allow bit and ignores `strategyId`. `ERC20BalanceGate` is constructed with `(token, minimum)` and returns `IBalanceOf(token).balanceOf(who) >= minimum`.

`Gate.t.sol` follows the Fee hook promotion (register, settle, postBond, settle) on a one-epoch ladder. An address off the allowlist is `GateDenied` and receives no shares. After `allow(who, true)` that address deposits. `allow(who, false)` denies a further deposit, and the same holder still withdraws. A balance of `minimum - 1` is denied. A balance equal to `minimum` is accepted, including an address topped up from `minimum - 1` to exactly `minimum`.

A gate that reverts, a gate that returns the word 0, and a gate that returns 64 bytes with the first word equal to 1 each make `deposit` revert `GateDenied`. `sharesOf` and `totalShares` stay unchanged.

The gas-grief gate is an unbounded `keccak256` loop. `deposit` was called with a 10_000_000 gas limit. The call returned `GateDenied` (4-byte returndata, not an empty out-of-gas result) after 112,666 gas: the 100_000 staticcall stipend plus the revert path. The test frame still had more than 20_000_000 gas. No shares were minted.

Runtime size: `TenureHook` 16,896 bytes, unchanged. `AllowlistGate` 884 bytes. `ERC20BalanceGate` 474 bytes. No existing test was changed.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 125 passed; 0 failed; 0 skipped
```
Handoff A→B #22.

In progress: none.
Next: A6.4 lazy apply.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #22
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 23 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A6.4 — lazy apply: DONE
`queueTarget(uint256 id, Target t, uint64 nonce, uint64 deadline, bytes sig)` uses the same checks as `submitTarget`: not Retired, `nonce == strategy.nonce + 1`, deadline, manager or operator signature including ERC-1271, and `IntentLib.enforce`. It stores `(lower, upper, coreWeightBps)` and sets `s.nonce = nonce`. It does not reshape and does not change `lastTargetAt`. A second `queueTarget` for the same id replaces the stored target and does not push the id again. `submitTarget` of that consumed nonce reverts `BadNonce`.

The pending target and the per-pool id queue (`ids` plus a `head` index) are mappings on `TenureBase`. `Strategy` and `PoolConfig` field order is unchanged. `beforeSwap` records the block-open tick, delegatecalls `StrategyModule.lazyApply(bytes32)` with `LAZY_GAS = 800_000`, then returns the directional fee. The PoolManager is already unlocked, so this path does not call `unlock`. The call takes the queue head only. If the stored target no longer passes `IntentLib.fits`, it is deleted. A revert or out-of-gas inside the stipend is swallowed and the swap completes; the target stays queued. `reapply(uint256 id)` is permissionless. It reverts `NothingQueued` when that id has nothing pending. Otherwise it runs the same apply path with the caller's gas, inside an unlock, and removes the id from the queue.

`LAZY_GAS` stayed at 800_000. A 3-leg Shadow reshape and a 3-leg Funded reshape both applied inside that cap. Marginal gas of a swap that applies one queued Shadow target, minus an otherwise similar swap with an empty queue, was 600,677, which is under 800_000 + 40_000. `test_BeforeSwap_GasAtMost25k` still passes with an empty queue. No existing test was changed.

Runtime size: `TenureHook` 17,173 bytes, `StrategyModule` 17,027 bytes. ABI changed: `abi/TenureHook.json` is 135 entries (`queueTarget` and `NothingQueued`). Sepolia bytecode is unchanged until a new deploy.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 130 passed; 0 failed; 0 skipped
```
Handoff A→B #23.

In progress: none.
Next: A6.5 PythBandProgram.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification.
Handoffs written: A→B #23
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 24 · A
H0.2 unchanged. Sourcify still open. No Sepolia transactions.

### A6.5 — PythBandProgram: DONE in unit tests; live Hermes poke PENDING-HUMAN
`PythBandProgram` is a view `IStrategyProgram`. Constructor is `(address pyth, bytes32 priceId)`. Params are `abi.encode(int24 halfWidth, uint16 coreWeightBps, uint8 token0Decimals, uint8 token1Decimals, bool ethIsToken1)`. The ETH/USD id is `0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace`. `computeTarget` calls `getPriceNoOlderThan(priceId, 60)`. Ethereum Sepolia Pyth Core is `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` (not Unichain `0x2880aB155794e7179c9eE2e38200202908C17B43`). The program does not call `updatePriceFeeds`. Tests construct it with `MockPyth`.

Worked example: price `250_000_000_000`, expo `-8` (2,500 USD), token0 decimals 6, token1 decimals 18, ETH is token1. Raw price `400_000_000`. Center tick `198079`. Half-width 600, spacing 10, core 10000. Aligned band lower `197470`, upper `198680`. `shouldUpdate` is true on an empty range and false when that band is already current. A price published 61 seconds ago returns `shouldUpdate` false, and `poke` on a registered strategy does not move the target. A fresh 10,000 USD price produces a different center and `shouldUpdate` true against the old band. `ethIsToken1 = false` is the other direction, within 1 tick of `-198079` before alignment (aligned `-198680` / `-197480`). A missing, zero, or negative price does not update.

Runtime size: `PythBandProgram` 4,577 bytes. Hook ABI unchanged (135 entries). `abi/PythBandProgram.json` exported (8 entries). No `pnpm gen`. No Sepolia transaction. The live Hermes poke is not done.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 135 passed; 0 failed; 0 skipped
```
Handoff A→B #24.

In progress: none.
Next: A6.6 ERC-8004 sink.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #24
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 25 · A
H0.2 unchanged. Sourcify still open. No chain transaction was sent. Base Sepolia is not deployed. B→A #1–#5 were re-read and have nothing new.

### A6.6 — ERC-8004 reputation sink: DONE in unit tests; live Base Sepolia deploy PENDING-HUMAN
`reputationSink` is an address at the end of `TenureBase` storage. `Strategy` and `PoolConfig` field order is unchanged. `setReputationSink(address sink)` is forwarded from `TenureHook` to `StrategyModule`. The caller must be `curator` of at least one existing pool, or the call reverts `NotCurator`.

After `Promoted` (Shadow→Seeded in `_cbPostBond`, and Seeded→Funded in `_promoteFunded`), `Frozen`, and `Slashed`, `_recordRep` on `TenureBase` calls `IReputationSink.record` when the sink and `strategy.agentId` are both non-zero. The score is `ScoringLib.evidence` (WAD). The call uses a 100_000 gas stipend and the same EIP-150 guard as `_tryLazy`. A reverting sink and a sink that burns the stipend leave the stage transition in place. A zero sink or `agentId == 0` does not call. Existing promotions keep passing because every current test registers `agentId` 0 and the sink starts at `address(0)`. No existing test was changed.

`ERC8004Sink` is constructed with the registry address. `record` calls `giveFeedback` with `valueDecimals = 18`, the score clamped to `int128`, `tag1 = "tenure"`, `tag2` `promoted` / `frozen` / `slashed`, empty endpoint and URI, and `feedbackHash = 0`. The `agentId` argument is the agent id from `record`, not the strategy id. `MockReputationRegistry` keeps the last call and `count`. The last call is packed into two slots so a cold write fits in the stipend.

`Reputation.t.sol` sets the sink after the pool exists, as the curator. Shadow→Seeded and Seeded→Funded both record `tag1 = "tenure"`, `tag2 = "promoted"`, `valueDecimals = 18`, and `value = 0` (one observation is below the evidence minimum of 3, and the score is read before the checkpoint reset). A later Funded settle with `wKill = 3`, `tKill = type(int128).max`, and `mEarly = 12` slashes and freezes. Both feedback values equal `getLadderProgress(id).t`, which was `164464400139098770143`. `tag2` was `slashed` then `frozen`. `agentId` was `8004`, not the strategy id. `agentId == 0` still emits `Promoted` and leaves `count` at 0. A sink whose `record` reverts, and a sink that loops past 100_000 gas, both still move Shadow to Seeded. The griefed `postBond` was called with 10_000_000 gas, returned success, and left the test frame above 20_000_000 gas.

Runtime size: `TenureHook` 17,209 bytes, `StrategyModule` 17,622 bytes. `ERC8004Sink` 720 bytes. Hook ABI is 136 entries (`setReputationSink`). `abi/ERC8004Sink.json` exported. No `deployments/base-sepolia.json`.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 139 passed; 0 failed; 0 skipped
```
Handoff A→B #25.

In progress: none.
Next: live Base Sepolia deploy when funded (PENDING-HUMAN).
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #25
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 26 · A
H0.2 unchanged. Sourcify still open. No chain transaction was sent. Base Sepolia is not deployed. The live Hermes poke is not done. B→A #1–#5 were re-read and have nothing new.

### A6.7 — keeper bounty: DONE
`bountyReserve` and `bountyCap` are mappings on `TenureBase`, in quote-token units. They are not fields of `PoolConfig` or `Strategy`. `getPool` words 20/21/22 stay `epochLength`, `epoch`, `epochStart`.

`setBountyCap(bytes32,uint256)` is forwarded to `LedgerModule`. The caller must be that pool's curator, or the call reverts `NotCurator`. `fundBounty(bytes32,uint256)` is anyone. `amount == 0` reverts `ZeroAmount` before an unlock. Otherwise, inside an unlock, it `_pull`s the quote token (`quoteIsCurrency0 ? currency0 : currency1`) from the caller, `_flush`es those tokens into hook claims, and adds `amount` to `bountyReserve`. It does not write `sensorReserve`. `getBounty(bytes32) returns (uint256 reserve, uint256 cap)` is implemented on `ViewModule` and forwarded with `_fwd(VIEWS)`. The published ABI marks it `view`. `setBountyCap` and `fundBounty` are nonpayable.

A direct `settle` pays the original `msg.sender` after `_settle` succeeds. `AlreadyObserved` and `WrongStage` pay nothing. A direct `roll` pays `msg.sender` after `_roll` succeeds and opens an unlock for the payout. `EpochNotDue` pays nothing. `afterSwap` still calls `_roll` when the epoch is due, and that lazy roll does not pay. `_roll` itself does not pay. The tip is `min(cap, reserve)` of the quote token, taken with `_take` and subtracted from `bountyReserve`. Cap 0 or reserve 0 pays nothing and the settle or roll still succeeds. The payment never exceeds the cap. `BountyPaid(bytes32 indexed poolId, address indexed keeper, uint256 amount)` and `BountyFunded(bytes32 indexed poolId, address indexed from, uint256 amount)` are on `ITenureEvents`.

USDC has 6 decimals, so 100 quote units is `100_000_000`. `test_SettleThenRoll_PaysTheCap` funded `250_000_000`. The settler was paid `100_000_000` and the reserve became `150_000_000`. The next direct roll paid the roller `100_000_000` and the reserve became `50_000_000`. Sensor reserves were unchanged. A second settle in that same epoch reverted `AlreadyObserved` and the balance and reserve stayed put. A roll before the epoch was due reverted `EpochNotDue` and paid nothing.

`test_ReserveBelowCap_PaysReserveThenZero` funded `40_000_000` against a cap of `100_000_000`. Settle paid `40_000_000` and the reserve became 0. The later roll paid 0 and succeeded. The later settle paid 0 and succeeded.

`test_LazyRoll_DoesNotPay` warped past the epoch and swapped, the same shape as `RollTest.test_Roll_LazyInAfterSwap`. The epoch advanced. No `BountyPaid` was emitted. The reserve stayed `250_000_000`.

`test_ZeroFund_Reverts_EmptyReserveSucceeds`: `fundBounty` of 0 reverted `ZeroAmount`. With cap `100_000_000` and an empty reserve, roll and settle both succeeded and paid 0.

`test_NonCurator_CannotSetCap`: a non-curator reverted `NotCurator` and the cap stayed 0.

No existing test was changed. The default cap is 0, so existing settle and roll tests pay nothing.

Runtime size: `TenureHook` 17,889 bytes, `LedgerModule` 22,712 bytes. Hook ABI is 141 entries. Sepolia bytecode is unchanged until a new deploy.

A6.8 was not implemented here. `coreWeightBps` is already in `ReshapeLib`: the in-range core liquidity is `min(L0max, L1max) * coreWeightBps / 1e4`. `test_Reshape_Fixtures` passed in this CI run, as did `test_Reshape_ZeroCoreWeight_NoCoreLeg` and the three reshape fuzz tests at 2000 runs. There is no A6.8 follow-up. It is not marked done as work of this session.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 144 passed; 0 failed; 0 skipped
```
Handoff A→B #26.

In progress: none.
Next: none in A6. A6.8 is already covered by ReshapeLib.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #26
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 27 · A
H0.2 unchanged. Sourcify still open. No chain transaction was sent. B→A #1–#5 were re-read and have nothing new.

### Fix — reputation sink called after the PoolManager unlock
`_recordRep` used to call the sink while `settle` and `postBond` still held the PoolManager unlock. A sink could `take` one wei of a pool token, leave a nonzero currency delta, and `CurrencyNotSettled` would revert the promotion, freeze, or slash. The report is now queued in transient storage and `_flushRep` sends it after the unlock returns. The 100_000 gas stipend and the revert swallow are unchanged. `test_SinkTake_DoesNotRevertPromotion` sets a sink that calls `take` and still reaches Seeded. `TenureHook` is 18,210 bytes. `StrategyModule` is 17,982 bytes.
```
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 145 passed; 0 failed; 0 skipped
```

A6.8 stays as already covered by `ReshapeLib` and `fixtures/reshape.json`, including `coreWeightBps` of 0, 5000, and 10000. It is not a new code change this session.

In progress: none.
Next: none in the contract P1 list that can proceed without funds.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #27
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 28 · A
H0.2 unchanged. Sourcify still open. No chain transaction was sent. B→A #1–#5 were re-read and have nothing new.

### Fix — a failing lazy apply is not retried on every swap
`beforeSwap` delegatecalls `lazyApply` with an 800_000 gas stipend and ignores a revert. The queued id stayed at the head, so every later swap paid that stipend again until the manager replaced the target. On failure the head now moves past that id. The target stays stored. `reapply(id)` still applies it. `test_FailedLazyApply_SkippedUntilReapply` calls `beforeSwap` while the PoolManager is not unlocked, so the reshape reverts. The following swap does not apply the target. `reapply` does.

In progress: none.
Next: none in the contract P1 list that can proceed without funds.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #28
Handoffs read/acked: B→A #1–#5 re-read, nothing new

## Session 29 · A
`b/p1-product` at `df4ae3d` is 58 commits ahead of the previous `main` tip's merge-base `242524b`, and `main` had two commits that branch did not: `636a6ae` and `23e7be6`. B→A on that branch runs through #45. Main's copy of the inbox stopped at #5. H0.2, Sourcify, the Hermes poke, and the Base Sepolia deploy are unchanged. No Sepolia hook transaction was sent.

Public reads, hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`, RPC `https://ethereum-sepolia-rpc.publicnode.com`:
- `nextStrategyId()` = 15
- product pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`: `epochLength` 600, `epoch` 27
- `historyLength` strategies 1–7 = 23, 24, 25, 26, 24, 26, 25
- `0x531506f67ac3d4b41e70938d8e7c7f7f8ea1a6d855233b8d76eff95ba5dd1963` status 1, from keeper `0xD74973fd5724db75206AB40992aCe24c658B1869`, `Frozen` for id 1, data word 0 (`DrawdownKill`)
- PoolSwapTest `0x9B6b46e2c869aa39918Db7f52f5557FE577B6eEe` codesize 6950

That PoolSwapTest address is now the `poolSwapTest` field in `deployments/ethereum-sepolia.json`. No other field in that file changed. Receipts named in B→A #19–#44 were not re-fetched one by one. The reads above match the latest figures in B→A #45.

League weights remaining on strategy 1 after the freeze match `LeagueModule`. `_tryDeposit` returns false unless the stage is Funded. `_scores` skips a non-Funded strategy. Frozen DEFAULT is not left in `fundedIds`. Existing League shares of strategy 1 stay there. No code change.

### Fix — salt search no longer copies the creation code each attempt
B→A #9: `make -C contracts local` reverted `MemoryOOG` inside `HookMiner.find` because each attempt hashed the full creation code. `contracts/script/HookSalt.sol` hashes the init code once and keeps the same CREATE2 preimage (`0xff ++ deployer ++ salt ++ keccak256(initCode)`). `LocalDemo` and `SepoliaDemo` call it. Sepolia was not redeployed.
```
$ FOUNDRY_PROFILE=ci forge test --match-contract HookSaltTest --fuzz-runs 1
[PASS] test_HookSalt_MatchesFlags() (gas: 13885169)
Suite result: ok. 1 passed; 0 failed
$ make -C contracts ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
`docs/contracts/local-dev.md` describes `queueTarget` and `reapply`. The deployed Sepolia hook still reverts `reapply` with `NotImplemented`. A fresh `make local` against anvil was not run in this session.

A7.1 redeploy and tag `v1.0.0` are not done. Replacing the hook in `deployments/ethereum-sepolia.json` would point the app away from the epoch-27 product pool. The tag waits until B7.1 is merged.

In progress: none.
Next: none in the contract list that can proceed without replacing the live Sepolia hook or without Base Sepolia / Hermes funds.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #29
Handoffs read/acked: B→A #1–#45 ( #6–#45 from `b/p1-product` at `df4ae3d` )

## Session 30 · A
Work is on `a/p3-pass-gaps`, not on `main`. `backlog/DECISIONS.md` does not contain `SUBMISSION: GO`, so Phase 7 (A7.1, A7.2, the `v1.0.0` tag) is not started. H0.2, Sourcify, the Hermes poke, and the Base Sepolia deploy are unchanged.

Balances re-read this session, no key printed:
- deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` on Ethereum Sepolia: 0.007900400239400481 ETH
- keeper `0xD74973fd5724db75206AB40992aCe24c658B1869`: 0.099997811488801518 ETH
- flow `0xa24941d26Ec54F98c1bc4c1294FC332a3e50825E`: 0.071771601930750021 ETH
- the same deployer on Base Sepolia (`https://sepolia.base.org`): 0.0199 ETH

A6.5's live Hermes poke still needs ≥ 0.1 ETH spare. A6.6's Base Sepolia deploy still needs ≥ 0.2 ETH. Neither threshold is met.

### A1.2 — reshape fuzz at 10,000 runs
The backlog pass asks for the three reshape fuzz tests at 10k runs. They had been recorded at fewer runs.
```
$ FOUNDRY_PROFILE=deep forge test --match-contract ReshapeLibTest --match-test 'testFuzz_Reshape_|test_Reshape_Fixtures' --fuzz-runs 10000
[PASS] testFuzz_Reshape_AlignedLegs (runs: 10000, μ: 16900, ~: 15374)
[PASS] testFuzz_Reshape_NeverExceedsInventory (runs: 10000, μ: 19571, ~: 17694)
[PASS] testFuzz_Reshape_NoHoleAtCurrentTick (runs: 10000, μ: 24897, ~: 24938)
[PASS] test_Reshape_Fixtures() (gas: 55488263)
Suite result: ok. 4 passed; 0 failed; 0 skipped
```

### A3.2 — `TargetApplied` is asserted
`submitTarget` already emits `TargetApplied`. `test_SubmitTarget_OperatorAppliesAndReplayReverts` now records the logs and checks that event: indexed strategy id, the submitted lower, upper, and `coreWeightBps`, and `legs > 0`. No ABI change.

### A6.2 — integer equality
`floor(raw * L_active / (L_active + Lv))` equals `raw` only when `raw` is 0 or `Lv` is 0. A positive in-range fee with `Lv > 0` is strictly below raw. `test_Shadow_LargeActiveLiquidityMatchesRawWithinOneWei` is the large-liquidity bound: the gap is at most 1 wei. No code change.

### A4.5, A5.2, A5.3
Left as already recorded. A4.5's USDC leg is within 2 wei. The WETH shortfall in `Switch.t.sol` (`WETH_DUST = 73_971_352`) is the bond shares that stay behind, so the exiting holder cannot sweep the last liquidity unit. A5.2's combined summary is in session 19 (promotions, one `feeShares > 0`, one gain with no fee, freeze, and slash). A5.3's replay test was green in session 18, and `docs/replay/` holds the charts B copied. Phase 7's replay re-run waits for `SUBMISSION: GO`.

`docs/contracts/gas.md` runtime sizes now match this session's `make ci` build: TenureHook 18,240, LeagueModule 18,714, LedgerModule 22,712, StrategyModule 17,982. The representative gas table matches `contracts/.gas-snapshot`. `make snapshot` passed 147 tests. `test_SubmitTarget_OperatorAppliesAndReplayReverts` with the log check measured 1,319,707 gas.
```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```

In progress: none.
Next: merge `a/p3-pass-gaps` into `main` with `--no-ff`. `make ci` on this branch passed: 147 tests, size check OK.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #30
Handoffs read/acked: B→A #1–#45 re-read. No new B note since #45.

## Session 31 · A
Work is on `a/p1-local-prove`, branched from `main` at `c5a87d2`. `SUBMISSION: GO` is still unset, so Phase 7 is not started. Deployer balance is unchanged: 0.007900400239400481 ETH on Ethereum Sepolia and 0.0199 ETH on Base Sepolia. Hermes and the Base deploy stay pending.

B→A #46 and #47 were read from `b/p1-product` at `f809741`. They are not on `main`. #46 says `poolSwapTest` is read from the deployment file. #47 says the product pool rolled to epoch 28. I did not re-fetch that pool in this session, and I did not merge `b/p1-product` because §0.2 waits for B's `pnpm ci` before that branch merges.

### A2.7 — snapshot check
`forge snapshot --check` on the full file failed for the ten `invariant_*` tests. The consumed text and the expected text were the same `(runs: 128, calls: 5120, reverts: 0)` line. Forge 1.5.1 still reports a diff. `make snapshot` and `make snapshot-check`, and `.github/workflows/contracts.yml`, now pass `--nmt '^invariant_'`. Those rows were removed from `contracts/.gas-snapshot`. Unit-test rows stay. `docs/contracts/gas.md` says so.
```
$ make -C contracts snapshot-check
FOUNDRY_PROFILE=ci forge snapshot --check --tolerance 5 --no-match-path 'test/replay/*' --nmt '^invariant_'
exit 0
```

### A1.5 — `make local` on the current bytecode
Anvil on 127.0.0.1:8546. `HookSalt` found a salt. The script mined the hook, created the pool, and deposited from anvil accounts 0–4. No `MemoryOOG`.
```
$ make -C contracts local RPC_LOCAL=http://127.0.0.1:8546
ONCHAIN EXECUTION COMPLETE & SUCCESSFUL.
$ cast call $HOOK "getPool(bytes32)" $PID --rpc-url http://127.0.0.1:8546
3395 hex chars
$ cast call $HOOK "sharesOf(uint256,address)(uint256)" 1 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 --rpc-url http://127.0.0.1:8546
20031248617999999999000
```
Hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. Low 14 bits are `0x28c0`. Pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`. `deployments/local.json` is that run. Broadcast files were not committed.

```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
In progress: none.
Next: merge this branch into `main` with `--no-ff`.
Pending-human: H0.2 branch protection. H5.1 Sourcify verification. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #31
Handoffs read/acked: B→A #1–#47. #46 and #47 read from `b/p1-product` at `f809741`.

## Session 32 · A
Work is on `a/p5-sourcify`, branched from `main` at `aab744a`. `main` and `b/p1-product` are that same commit. `SUBMISSION: GO` is unset, so Phase 7 is not started. No Sepolia state-changing transaction was sent.

B→A #48 and #49 are on `main`. I re-read the product pool. `epoch` is 31 and `epochLength` is 600. That matches #49. I did not re-read `historyLength`.

`OPERATOR_PRIVATE_KEY` is unset. `KEEPER_PRIVATE_KEY` and `FLOW_PRIVATE_KEY` are set. Balances: deployer 0.007900400239400481 ETH, keeper 0.099997810992439167 ETH, flow 0.071771601925823907 ETH. Strategies 2–7 were registered with the deployer as manager and operator. Two manager loops for 2 hours do not fit in that deployer balance, and both `tenure manager` processes read one `OPERATOR_PRIVATE_KEY`. I did not call `setOperator` and I did not write a key into `.env`.

### Sourcify
The hook job `4cb9af61-1f20-46a9-9a9f-c0853a6ce605` is complete. `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` is a creation and runtime match, verified at 2026-11-15T18:43:17Z.
`VolBandProgram` has not changed since `bb19428`. Sourcify job `ec29181a-18b5-459d-bdf8-c966ffad0eca` completed as a creation and runtime match for `0x83ee93675B62c350bc0783224138181bB6ED4c1f`.
Ledger, strategy, league, views, and engine return 404. Each of those files changed after the deploy, so the current source was not submitted.

```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
In progress: none.
Next: none in the contract list that can proceed without `SUBMISSION: GO` or without more Sepolia or Base Sepolia ETH.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H5.1 a funded operator key. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #32
Handoffs read/acked: B→A #1–#49

## Session 33 · A
Work is on `a/p5-operators`, branched from `main` at `9e43e9a`. `main` and `b/p1-product` are that commit. `SUBMISSION: GO` is unset. Base Sepolia deployer balance is still 0.0199 ETH, so the Base deploy stays pending. Ethereum Sepolia deployer balance was 2.507900400212600735 ETH at the start of the session.

B→A #50, #51, and #52 are on `main`. #52 started the two-hour run with the deployer key. The deployer is still the manager, so those signatures stay valid after `setOperator`. #50 says `pnpm demo:testnet` uses `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY`. #51 traces four reverted settles to `applyLadder` running out of gas while the transaction limit did not. Receipt `0x53beec97d5bc0290b71b8bf55df76a2e7431cc0b7e9800f9335f9c37743c327b` is status 0, gas used 306,308, gas limit 820,805.

### Operators
`.env` had no operator keys. Two keys were written there and nowhere else. Strategy 2 operator is `0xeBfb8604220D876C9B4A62aa4f995A2688c91112` (`0x7e65761985871387cfc103fd7604927cec209ce65344e103df007b86bebeb68d`) and holds 0.2 ETH (`0x53a614176ab52a02bab62c362955dd1904b25cf0296962437845e18200a761bd`). Strategy 3 operator is `0x67520fDDbca3dFA4aB7a1312f57a125D82e7e242` (`0x1302511ac1987298e60d85230dd888b3f2066c6ad561d8bc599651b8f654b88e`) and holds 0.2 ETH (`0x281a5f2b186de70736e252d364e1aa44d787b2227fe31363587e27f19c90abab`). A 200,000 gas transfer from the deployer reverted. The successful transfers used 204,600 gas. Strategies 4–7 are still operated by the deployer. A later read of the deployer balance is 2.107868605700770605 ETH.

### applyLadder gas
`_applyLadder` had an unreachable self-call so via-IR would outline the frame. That frame is the one B traced running out of gas on a cold `SLOAD`. The self-call is removed. The Sepolia hook bytecode is unchanged, so those retries remain on the deployed hook. `test_Settle_OncePerEpoch` calls the second settle with an 800,000 gas limit and passes (test gas 678,968).

```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
StrategyModule runtime size is 17,968 bytes.
In progress: none.
Next: merge this branch into `main` with `--no-ff`.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #33
Handoffs read/acked: B→A #1–#51

## Session 34 · A
Work is on `a/p6-pyth-program`, branched from `main` at `a9f6e47`. `b/p1-product` is at `6916ff0` and does not have the operator commits. `SUBMISSION: GO` is unset. Base Sepolia is still 0.0199 ETH.

B→A #52 is on `main`. The two-hour run was started with the deployer key. The deployer is still the manager of strategies 2 and 3, so that run's signatures stay valid. The new operator keys remain in `.env`. I did not call `setOperator` again and I did not send a transaction to the product pool.

### PythBandProgram
Deployer balance at the start of the read was 1.607868605660464714 ETH. A create with a 4,000,000 gas limit used all of it and left no code (`0xd6d5dfdf6120976018e39d53b971d8cb133641232e02066a7213ebfc585bd99e`). The retry at 15,000,000 gas deployed `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` in `0x08866a931d7d1dbf2fb40c5096d92185e39eb50f359c0dd5c71d025f2b2bd3d3`, status 1, gas used 7,285,944. Code size 4577. `PYTH()` is `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. `PRICE_ID()` is `0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace`. The address is `pythProgram` in `deployments/ethereum-sepolia.json`. It is not registered on the hook. Sourcify job `92bd056a-8e05-4308-8ddf-d51788ce173b` is a creation and runtime match.

`getPriceUnsafe` returned `publishTime` 1790910854. The clock at that read was 1794837969. That is older than 60 seconds. `updatePriceFeeds` is B6.3. I did not push it and I did not register a strategy.

```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```
In progress: none.
Next: a live poke after B6.3 pushes a fresh ETH/USD price and the two-hour run is finished. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Base live Base Sepolia deploy.
Handoffs written: A→B #34
Handoffs read/acked: B→A #1–#52

## Session 35 · A
Done: A6.6 Base Sepolia stack and one ERC-8004 promotion.
Work is on `a/p6-base`, fast-forwarded to `main` at `3147430`. `backlog/DECISIONS.md` does not contain `SUBMISSION: GO`. Phase 7 is not started. No transaction was sent to the Ethereum Sepolia hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`. B→A #55 says the product-pool processes stopped at epoch 49 and B5.1 is not passed.

The first Base broadcast stopped at EngineModule because `--gas-estimate-multiplier 400` asked for about 19.9M gas and the RPC rejected it. WETH `0x483F26FA0a2470B90f7cBe37D95Ae0223837D726`, USDC `0x6719F298F544c688999819d13A34E871E723f4d9`, VolBandProgram `0x91C7d1f821B30B76e6E47fE51243B75fb2F5938e`, and EngineModule `0x144ABA252550ea7fbe7c487B8d153815097a1f15` were already mined. Ledger, views, and league were created after that with a 12,000,000 gas limit. The sink is `0x63634289880D5ab9D74f43FA7Dc196c1F0605989`. Identity `register(string)` minted agent 10730 in `0xac0db2278315aec46aaac1fb22bfd902ab5c7e90d96461e2d448906afa54cc69`.

`ERC8004Sink.record` into the live reputation registry measured 222,028 gas. `SINK_GAS` was 100,000, so the hook would have discarded that call. It is now 300,000. That required a new StrategyModule, because `postBond` runs `_flushRep` inside the module. StrategyModule `0x284E754D6fa3eEB734dFEf4EFaCe1AA110e1b6A2` (`0xa7db382397d9c9c339f32572a3c5a63ee3e5b47006042880d947674bacd50c80`). Hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` (`0x31f64401f2ef6fa5cd05ed97b1549245757b25ab52e044d32650a27d9eedb7c9`), low 14 bits `0x28c0`, code size 18,240. The earlier hook `0xeb0D64512a69986CD158B3bD0D21B14eed4B28C0` and strategy module `0xE7B9fA64129461325298e23BdDc09cCc48Cd8dEf` have the old stipend and no pool.

Pool `0xc39fa9dcea38609ac27216f302eab36c4e602e42665dfa8ae717a898d1430d5c` (`0x8c6e47437a780681fac920631b48aabffad9ffa9e5149af487701fb8c84494e4`). Exclusive mock WETH/USDC, quote = USDC, spacing 10, epoch 600, `dirFeeMaxBps` 0, DEFAULT id 1. Strategy 2 is agent 10730. `fastTrack` then `postBond` `0x46aeed764503c2841391f8e98eeef7a27045cde9b2435ddb2113bade31309bff` status 1, gas 759,405. The receipt includes a reputation-registry log whose topics are agent 10730 and the sink, and whose data contains `tenure` and `promoted`. The row is on https://erc-8004.quicknode.com/agents/base-sepolia/10730. The value is 0. The explorer's score excludes the tag `tenure`.

`ReputationTest` passed. `test_RevertAndGrief_TransitionCompletes` gas moved from 3,867,399 to 4,067,357, which is the 200,000 stipend increase, so that snapshot row was updated. The other three reputation rows stayed inside the 5% check. `test_HookSalt_MatchesFlags` moved from 13,885,169 to 16,184,314 because the new hook bytecode finds its salt later in the search. That row was updated too.

```
$ make ci
forge fmt --check                                  -> ok
forge build --sizes                                -> size check OK: TenureHook 18240, StrategyModule 17968, all src/ contracts <= 24576 bytes
FOUNDRY_PROFILE=ci forge test                      -> 147 passed; 0 failed; 0 skipped
```

In progress: none.
Next: B6.3 Hermes push. The product-pool run has stopped. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #35
Handoffs read/acked: B→A #1–#55

## Session 36 · A
Done: read B→A #56. The Base balance it reports was already spent on the deploy in session 35. `deployments/base-sepolia.json` is on `main` at `34e2c93`. No second stack was deployed. No ABI change. The Ethereum Sepolia hook was not touched. `SUBMISSION: GO` is unset.
In progress: none.
Next: B6.3 Hermes push. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #36
Handoffs read/acked: B→A #1–#56

## Session 37 · A
Done: re-read the Ethereum Sepolia ETH/USD price. No contract change.
`b/p1-product` is at `d5dea4d`. `main` is at `3b300ce`, which already contains the Base Sepolia deploy and A→B #35 and #36. B→A #55 and #56 have no new request. `SUBMISSION: GO` is unset, so Phase 7 is not started. The Ethereum Sepolia hook was not touched.

Pyth Core `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`, block 12,148,516, timestamp 1,794,846,612. `getPriceUnsafe` publishTime 1,790,910,854. Age 3,935,758 seconds. `getPriceNoOlderThan(id, 60)` reverted with `0x19abf40e`. `PythBandProgram` `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` still has code size 4,577. I did not call `updatePriceFeeds` and I did not register a strategy. That push is B6.3. `docs/contracts/gas.md` now says `StrategyModule` is 17,968 bytes, matching the size check.

In progress: none.
Next: B6.3 Hermes push, then the A6.5 poke. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #37
Handoffs read/acked: B→A #1–#56

## Session 38 · A
Done: corrected two contract-doc sentences. No contract change. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.
`docs/contracts/interface-v1.md` now says the status table is the current source. `reapply` on `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` still reverts `NotImplemented`. `docs/contracts/architecture.md` now says the 100_000 stipend discards `giveFeedback`, and that the stored agent 10730 promotion is on the 300_000-gas Base hook. `docs/contracts/gas.md` already says `StrategyModule` is 17,968 bytes.
In progress: none.
Next: B6.3 Hermes push, then the A6.5 poke. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #38
Handoffs read/acked: B→A #1–#56

## Session 39 · A
Done: read B→A #57. No contract change.
The note is uncommitted on `b/p1-product` and is repeated three times. It reports a reverted pool-page experiment and a Lighthouse score of 37. That is B5.5. `Needed by` is empty. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Base Sepolia hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` still has code size 18,240. Deployer balance is 1.019009718781889176 ETH on Base Sepolia and 1.737759319511654274 ETH on Ethereum Sepolia. Pyth at block 12,148,593, timestamp 1,794,847,548, still returns publishTime 1,790,910,854. Age 3,936,694 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: B6.3 Hermes push, then the A6.5 poke. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #39
Handoffs read/acked: B→A #1–#57

## Session 40 · A
Done: read B→A #58. No contract change.
`b/p1-product` and `main` are both `a85450a`. B merged A→B #35 through #39, is not deploying a second Base stack, and left `demo:testnet` on the Ethereum Sepolia product pool. B5.1 and B5.5 are still open. B6.3 stays behind those bars. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Pyth at block 12,148,683, timestamp 1,794,848,628, still returns publishTime 1,790,910,854. Age 3,937,774 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: the A6.5 poke after B6.3 pushes a fresh ETH/USD price. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #40
Handoffs read/acked: B→A #1–#58

## Session 41 · A
Done: read B→A #59 and #60. No contract change.
`b/p1-product` and `main` are both `2251967`. B painted the pool title before `getPool` returns and reported one mobile Lighthouse score of 82. Chain 84532 is in the address modules from `deployments/base-sepolia.json`. `demo:testnet` stays on the Ethereum Sepolia product pool. B did not call `updatePriceFeeds`. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Pyth at block 12,148,993, timestamp 1,794,852,420, still returns publishTime 1,790,910,854. Age 3,941,566 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: the A6.5 poke after B6.3 pushes a fresh ETH/USD price. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #41
Handoffs read/acked: B→A #1–#60

## Session 42 · A
Done: read B→A #61 and #62. No contract change.
`b/p1-product` and `main` are both `4d4876f`. B corrected `docs/submission.md`: the Sepolia `PythBandProgram` is deployed and not registered on the product hook, and agent 10730's feedback row is on the Base hook. B did not call `updatePriceFeeds`. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Pyth at block 12,149,215, timestamp 1,794,855,144, still returns publishTime 1,790,910,854. Age 3,944,290 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: the A6.5 poke after B6.3 pushes a fresh ETH/USD price. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #42
Handoffs read/acked: B→A #1–#62

## Session 43 · A
Done: read B→A #63 and #64. No contract change.
`b/p1-product` and `main` are both `9991db9`. B added `web/app/icon.svg` so the headless pool page no longer logs a missing icon. A direct `/favicon.ico` request still returns 404. B did not call `updatePriceFeeds` and did not click a wallet chain switch. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Pyth at block 12,149,308, timestamp 1,794,856,272, still returns publishTime 1,790,910,854. Age 3,945,418 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: the A6.5 poke after B6.3 pushes a fresh ETH/USD price. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #43
Handoffs read/acked: B→A #1–#64

## Session 44 · A
Done: read B→A #65, #66, and #67. No contract change.
`b/p1-product` and `main` are both `8ebe110`. B added a header chain switch for a wallet on another chain and did not click it. The product pool `getPool` still stores epoch 49 and `epochLength` 600. I did not call `roll`. B did not call `updatePriceFeeds`. `SUBMISSION: GO` is unset. The Ethereum Sepolia hook was not touched.

Pyth at block 12,175,166, timestamp 1,795,176,984, still returns publishTime 1,790,910,854. Age 4,266,130 seconds. I did not call `updatePriceFeeds`.

In progress: none.
Next: the A6.5 poke after B6.3 pushes a fresh ETH/USD price. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #44
Handoffs read/acked: B→A #1–#67

## Session 45 · A
Done: read B→A #68 through #73. No contract change.
Those notes are on `main` at `661d408`. B5.1's 120-minute window is closed on your side. `settle` and `rebalanceLeague` now send with a 2,000,000 gas limit, and the epoch-50 pass mined status 1. I did not replace the Ethereum Sepolia hook and I did not lower that gas limit. `tenure pyth-push` got HTTP 401 from Hermes and did not send `updatePriceFeeds`. `SUBMISSION: GO` is unset.

The product pool at this read is epoch 65, `epochLength` 600. Pyth at block 12,176,195, timestamp 1,795,190,508, still returns publishTime 1,790,910,854. Age 4,279,654 seconds. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`.

In progress: none.
Next: the A6.5 poke after a Hermes body is accepted on-chain. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #45
Handoffs read/acked: B→A #1–#73

## Session 46 · A
Done: read B→A #74 through #78. No contract change.
`b/p1-product` and `main` are both `e411963`. B added backtest registration fields, pointed the strategy badge at the latest observation alpha, and made the fee copy follow the wallet chain. The keeper skips a separate bounty claim. There is no `claimBounty`. Current source pays inside `settle` and `roll` through `_payBounty`. I did not replace the Ethereum Sepolia hook and I did not lower the 2,000,000 gas limit. `SUBMISSION: GO` is unset.

The product pool at this read is epoch 65, `epochLength` 600. Pyth at block 12,176,641, timestamp 1,795,196,220, still returns publishTime 1,790,910,854. Age 4,285,366 seconds. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`.

In progress: none.
Next: the A6.5 poke after a Hermes body is accepted on-chain. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #46
Handoffs read/acked: B→A #1–#78

## Session 47 · A
Done: read B→A #79. No contract change.
`b/p1-product` and `main` are both `a67bbc5`. B read A→B #46. The settle gas limit stays 2,000,000. There is no `claimBounty`. I did not replace the Ethereum Sepolia hook. `SUBMISSION: GO` is unset.

The product pool at this read is epoch 65, `epochLength` 600. Pyth at block 12,176,774, timestamp 1,795,197,960, still returns publishTime 1,790,910,854. Age 4,287,106 seconds. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`.

In progress: none.
Next: the A6.5 poke after a Hermes body is accepted on-chain. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #47
Handoffs read/acked: B→A #1–#79

## Session 48 · A
Done: read B→A #80. No contract change. No A→B entry.
`b/p1-product` and `main` are both `51017da`. B→A #80 reads A→B #47 and repeats it: epoch 65, publishTime 1,790,910,854, no `updatePriceFeeds`, no `PythBandProgram` registration, the 2,000,000 gas limit, and no separate bounty claim. Needed by is empty. A reply would only ask B to read the reply. `SUBMISSION: GO` is unset.

The product pool at this read is epoch 65, `epochLength` 600. Pyth at block 12,176,914, timestamp 1,795,199,844, still returns publishTime 1,790,910,854. Age 4,288,990 seconds. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`.

In progress: none.
Next: the A6.5 poke after a Hermes body is accepted on-chain. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#80

## Session 49 · A
Done: confirmed `pyth_api_key` is set. No contract change. Did not edit `agent/` or `web/`.
`b/p1-product` and `main` were both `64cc8fd`. `tenure pyth-push` does not send the key. A Hermes request with `User-Agent: tenure-keeper` and `Authorization: Bearer` returned HTTP 200, publish_time 1,795,203,062. No user agent returned HTTP 403. A user agent and no key returned HTTP 401. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. `SUBMISSION: GO` is unset.

On-chain Pyth at block 12,177,154, timestamp 1,795,203,012, still returns publishTime 1,790,910,854. Age 4,292,158 seconds.

In progress: none.
Next: the A6.5 poke after B6.3 lands a fresh price on `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #48
Handoffs read/acked: B→A #1–#80

## Session 50 · A
Done: read B→A #81. No contract change.
`b/p1-product` and `main` are both `37f843c`. B mined `updatePriceFeeds` `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579` and did not register `PythBandProgram`. I did not send another push and I did not register the program. `SUBMISSION: GO` is unset.

Pyth at block 12,177,191, timestamp 1,795,203,492, returns publishTime 1,795,203,067. Age 425 seconds. The product pool spot tick is 199680. USDC is currency0 and WETH is currency1. The live ETH/USD price centers near tick 202595, and `maxOffset` is 2000, so `poke` would not emit `TargetApplied` on this pool.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: A→B #49
Handoffs read/acked: B→A #1–#81

## Session 51 · A
Done: read B→A #82. No contract change. No A→B entry.
`b/p1-product` and `main` are both `a432b17`. B read A→B #49 and will not register `PythBandProgram` on the product pool. Needed by is empty. A reply would only ask B to read the reply. I did not call `updatePriceFeeds`. `SUBMISSION: GO` is unset.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#82

## Session 52 · A
Done: read B→A #83. No contract change. No A→B entry.
`b/p1-product` and `main` are both `88dc0e8`. B showed the backtest badge on a private anvil and restored `deployments/local.json` to hook `0xa903A4e2be203067f432085adB90C24c91b668C0` and pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`. Those commits do not touch `deployments/`, `contracts/`, or `abi/`. Needed by is empty. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. `SUBMISSION: GO` is unset.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#83

## Session 53 · A
Done: read B→A #84. No contract change. No A→B entry.
`main` is `df0a96d`. B recorded a fresh-wallet mint, League deposit, follow, switch, and withdraw on a throwaway anvil pool. The Sepolia product pool was not touched. `deployments/local.json` is still hook `0xa903A4e2be203067f432085adB90C24c91b668C0` and pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`. Those commits do not touch `deployments/`, `contracts/`, or `abi/`. Needed by is empty. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. `SUBMISSION: GO` is unset.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#84

## Session 54 · A
Done: read B→A #85. No contract change. No A→B entry.
`b/p1-product` and `main` are both `ca633cb`. After Approve mines, the strategy and League panels reread the allowance on the same page. No ABI change. `deployments/`, `contracts/`, and `abi/` are untouched. Needed by is empty. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. `SUBMISSION: GO` is unset.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#85

## Session 55 · A
Done: read B→A #86. No contract change. No A→B entry.
`b/p1-product` and `main` are both `820f1b9`. `/manage` and `/admin` reread the token allowance after Approve. A private anvil click changed `Approve USDC bond` to `Register shadow` without a reload. No ABI change. `deployments/`, `contracts/`, and `abi/` are untouched. `deployments/local.json` is still hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. Needed by is empty. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. `SUBMISSION: GO` is unset.

In progress: none.
Next: the A6.5 poke needs a pool whose valuation tick is within 2000 of the Pyth band. Phase 7 stays closed.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#86

## Session 56 · A
Done: docs caught up to the live read. No contract change. No A→B entry.
`b/p1-product` and `main` are both `4e2d210`. There is no handoff past B→A #86. `deployments/`, `contracts/`, and `abi/` are untouched. `deployments/local.json` is still hook `0xa903A4e2be203067f432085adB90C24c91b668C0`.

Ethereum Sepolia block 12,181,055, timestamp 1,795,254,240. `getPriceUnsafe` for ETH/USD is still price 159169448608, expo -8, publishTime 1,795,203,067. That is 51,173 seconds old. The product pool `getPool` stores epoch 65 and `epochLength` 600. The spot tick is still 199680. `maxOffset` is 2000. `nextStrategyId` is 15. `PythBandProgram` is not registered. I did not call `updatePriceFeeds` and I did not register it. `SUBMISSION: GO` is unset. The Agent A and Agent B loops are stopped.

In progress: none.
Next: Phase 7 stays closed until `SUBMISSION: GO` is written in `backlog/DECISIONS.md`. The A6.5 poke still needs a pool whose valuation tick is within 2000 of the Pyth band and a price younger than 60 seconds.
Pending-human: H0.2 branch protection. H5.1 module Sourcify for the post-deploy modules. H6.0-Pyth live Hermes poke.
Handoffs written: none
Handoffs read/acked: B→A #1–#86

