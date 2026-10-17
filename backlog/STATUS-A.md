# STATUS-A (append-only)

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

