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
