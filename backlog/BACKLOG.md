# Tenure — Execution Backlog for Coding Agents

**Owner review 2026-11-21:** Agent A (session 56) and Agent B (session 88) are stopped. `main` matched `origin/main` at `dc71a0e` before this note. Production app: https://tenure-chi-five.vercel.app. Blocking human steps left are H7.1 (record the demo) and H7.2 (make the repo public and submit). `SUBMISSION: GO` is not set, so Phase 7 has not started. Detail is in `backlog/DECISIONS.md`.

**Source of truth:** `prd.md` (spec) and `analysis.md` (why). This backlog turns them into ordered, verifiable work for **two coding agents working in parallel**: **Agent A (Protocol)** and **Agent B (Product)**. A human (the Owner) is pulled in only at steps marked **`[HUMAN NEEDED]`** — and the agents **do not wait** for those: they apply the documented default, log the item as `PENDING-HUMAN` in `backlog/HUMAN-TODO-*.md`, and keep building (§0.4a). Only recording the video (H7.1) and pressing submit (H7.2) are truly blocking.

Read §0 (operating rules) completely before doing anything.

---

## 0. Operating rules (both agents)

### 0.1 Ownership boundaries (hard rule — never write outside your area)

| Path | Owner | Notes |
|---|---|---|
| `contracts/**` | **A** | Foundry project: `src/`, `test/`, `script/`, `foundry.toml`, `remappings.txt`, `lib/` |
| `abi/**` | **A** (generated) | Exported ABIs; B reads only |
| `deployments/**` | **A** (generated) | `local.json`, `ethereum-sepolia.json`, `base-sepolia.json`; B reads only |
| `docs/contracts/**` | **A** | Contract docs that B includes in README |
| `.github/workflows/contracts.yml` | **A** | |
| `handoffs/A-to-B.md`, `backlog/STATUS-A.md` | **A** | Append-only logs |
| `web/**` | **B** | Next.js app |
| `agent/**` | **B** | TypeScript CLI (manager / keeper / flow / fetch-swaps) + math reference |
| `data/**` | **B** | Swap datasets (JSON); A reads in replay tests |
| `fixtures/**` | **B** (generated) | Math fixtures; A reads in unit tests |
| `docs/**` (except `docs/contracts`) | **B** | FAQ, math, charts, README sources |
| `README.md`, `package.json`, `pnpm-workspace.yaml`, `.nvmrc`, `.prettierrc`, `.github/workflows/web.yml` | **B** | |
| `handoffs/B-to-A.md`, `backlog/STATUS-B.md` | **B** | Append-only logs |
| `backlog/HUMAN-TODO-A.md` / `backlog/HUMAN-TODO-B.md` | **A** / **B** | Pending-human checklists (Owner ticks boxes; agents re-check each session) |
| `backlog/DECISIONS.md` | **Owner** (A creates it with defaults in A0.0) | Agents read only |
| `.gitignore`, `LICENSE`, `backlog/BACKLOG.md`, `.env.example` | created by A in A0.0; afterwards edit only your own marked section of `.gitignore` | `.env` itself is never committed |

If you need something in the other agent's area, **append a request to your handoff file** (`handoffs/A-to-B.md` or `handoffs/B-to-A.md`) with: ID, what, why, exact interface, and which of your steps depends on it. Never edit the other's files.

### 0.2 Git protocol (local-first; remote when available)

- The workspace root is already a git repo. Agent A renames `master` → `main` in A0.0 and creates the directory skeleton. **Secrets:** `.env` at the root contains `priv_key` (the Owner's testnet key). It is git-ignored; never commit it, never print its value, never copy it into another file. Read it from the environment only.
- **No remote yet:** each agent works in its own worktree on its own branch (`git worktree add ../<repo>-a a/<phase>-<slug>` / `../<repo>-b b/...`). Merge into local `main` with `git merge --no-ff` only after the local CI script passes (`make ci` for A, `pnpm ci` for B). Never rebase or force-push `main`.
- **When a remote exists** (H0.2 done by Owner, or created by Agent A via `gh` — see H0.2): add it, push `main` and branches, and switch to the PR protocol: PRs only, CI green required, no force-push.
- Branches: `a/<phase>-<slug>` for A, `b/<phase>-<slug>` for B.
- Start of every session: sync `main` (`git fetch && git rebase origin/main` if a remote exists, else `git rebase main`); read the other agent's `STATUS-*.md`, `HUMAN-TODO-*.md`, and your handoff inbox.
- End of every session: update your `STATUS-*.md` (done / in progress / pending-human / next), merge or open a PR.
- Commit prefix: `A:` or `B:`. Small, frequent commits.
- After submission (Phase 7) nothing is merged to `main` except README typo fixes approved by the Owner.

### 0.3 Interface contract (sync point S0)

Agent A freezes **interface v1** in Phase 0 (`contracts/src/interfaces/*.sol` + exported ABI in `abi/`). Agent B builds against that ABI with a local anvil deployment.
- **Additive** changes (new view, new event field appended, new function): A may ship them with an ABI re-export + handoff note; B adapts.
- **Breaking** changes (renamed/removed function, changed struct layout): A writes a handoff with the migration; B acks in its handoff file; A ships only after the ack (or, if no ack is present when A's next dependent step starts, ships while keeping the old symbol as a deprecated alias until B acks). Log it in `HUMAN-TODO-A.md` as an FYI — the Owner is informed, not blocking.
- **Semantic** changes to PRD §4 rules or §7 formulas are not made by agents. If an agent believes one is necessary, it implements the PRD version, documents the proposal in `HUMAN-TODO-*.md`, and moves on.

### 0.4 Agent intelligence — what you may decide yourself

You may: choose libraries and internal designs, refactor inside your area, add tests/scripts/tooling, optimize gas, improve UX copy and layouts, add defensive checks, pick parameter values within PRD bounds, write documentation.
You may not: change ladder rules (PRD §4.2–4.3), formulas (§7), storage semantics (§6.3, additions are fine), the P0 feature list (§5.1), chain choice (§9), or anything in §14 "What NOT to build" — without a handoff + Owner approval.
When a decision only the Owner can make comes up, **do not stop: apply the documented default (see §0.4a), record the decision as `PENDING-HUMAN` in your `HUMAN-TODO-*.md` with the exact question, the default you applied, and what to re-run if the Owner chooses differently — then keep going.**

### 0.4a Human gates are non-blocking

Every `[HUMAN NEEDED]` step has a **Default** (what the agent assumes) and a **Meanwhile** (what the agent does instead of waiting). The agent:
1. Attempts the step itself if it has the means (e.g., `gh` / `vercel` CLI already authenticated, a funded key in `.env`).
2. Otherwise applies the Default, appends an entry to `backlog/HUMAN-TODO-A.md` (Agent A) or `backlog/HUMAN-TODO-B.md` (Agent B) using the template in Appendix C2, and continues with the Meanwhile work and the next steps.
3. Re-checks its HUMAN-TODO list at the start of every session; when the Owner has ticked an item (`- [x]`), runs the listed "After completion" command and updates STATUS.

Only two things truly wait for a human: recording the demo video (H7.1) and pressing submit (H7.2). Everything else has a default.

### 0.5 Definition of Done (every step)

1. Code + tests merged to `main` with CI green.
2. Pass criteria below met and the exact command/output pasted into your STATUS entry.
3. Docs updated in your area (NatSpec/README section/CLI help).
4. If the step changes anything the other agent consumes: handoff note written.

### 0.6 Sync points (both agents must reach before dependent work)

| Sync | Produced by | Consumed by | Artifact |
|---|---|---|---|
| S0 | A0.2 | B0.3 | `abi/*.json`, `docs/contracts/interface-v1.md` |
| S1 | A1.5 | B1.1–B1.3 | `deployments/local.json` + `make local` working |
| S2 | B0.5/B1.4 | A1.2, A2.4–A2.6, A4.2 | `fixtures/*.json` |
| S3 | A2.6 | B2.1 | history/view functions live locally |
| S4 | A3.2 ↔ B3.1 | both | `fixtures/eip712.json` (B) ↔ A's digest test |
| S5 | A5.1 | B5.1, B5.3 | `deployments/ethereum-sepolia.json` |
| S6 | A5.3 | B5.2, B5.3 | `contracts/out/replay_results.json` + `.md` table |

### 0.7 Human gates summary (all non-blocking except H7.1/H7.2)

| Gate | Default the agents apply | Owner action (tracked in `HUMAN-TODO-*.md`) |
|---|---|---|
| H0.1 decisions | name `Tenure`; chain Ethereum Sepolia; start now; build 100% new code; P1 order S1,S2,S3,S4,S5,S9,S6,S7,S8 | Confirm or change in `backlog/DECISIONS.md` |
| H0.2 repo | A: if `gh auth status` OK → create **private** repo, push, add B; else local worktrees | Create repo / flip to public before submission |
| H5.1 wallets | A: use `priv_key` from `.env` as deployer if its Ethereum Sepolia balance ≥ 0.2 ETH; generate keeper/flow keys; sweep 0.1 ETH each from deployer if funded | Fund addresses printed in HUMAN-TODO via faucets |
| H5.2 Vercel | B: if `vercel whoami` OK → deploy; else local `pnpm start` + `docs/deploy-vercel.md` | Create Vercel project / set env |
| H5.3 smoke test | B: self-run with a fresh key funded from the flow wallet using browser automation; log results | Optional human repeat |
| H6.0 P1 decisions | default order above; Pyth/ERC‑8004 only if testnet funds allow | Reorder/skip |
| Etherscan verify | A: `forge verify-contract --verifier sourcify` first; Etherscan-style key optional | Provide key if Sourcify fails |
| H7.1 video | B prepares script, shot list, and silent screen recordings (B-roll) | **Record and upload** |
| H7.2 submit | B prepares `docs/submission.md` with all form fields | **Submit** |

### 0.8 Scope guards (priority-based, no schedule)

There is no pace or calendar in this backlog; work proceeds step by step until the Owner decides to submit. Priority rules replace dates:

- **P0 before P1:** no agent starts a Phase 6 (P1) step while any P0 step in its own area is not green. If the other agent's P0 is red and yours is green, help by writing tests/fixtures/docs that the red step needs (via handoff), then continue with your P1.
- **League fallback:** if the Owner calls for submission while **A4.4 (League)** is not green → ship direct-follow only; B removes League UI from navigation; README must not claim League.
- **Freeze on the Owner's call:** when the Owner writes `SUBMISSION: GO` in `backlog/DECISIONS.md`, both agents stop feature work, run Phase 7, and merge only fixes.
- **Never claim unmerged work** in README, docs, or the submission text.

---

## Phase 0 — Kickoff & bootstrap

### A0.0 Repo preparation (first task of Agent A; the only step B waits for)
**What:** In the workspace root: `git branch -m master main`; create directory skeleton (`contracts/ abi/ deployments/ agent/ web/ data/ fixtures/ docs/contracts docs/ handoffs/ backlog/`) with `.gitkeep`; move `backlog.md` → `backlog/BACKLOG.md` (keep `prd.md`, `analysis.md` at root); verify `.gitignore` ignores `.env` (`git check-ignore .env` must print `.env`); add `.env.example` with variable names only (`priv_key=`, `ETH_SEPOLIA_RPC=https://ethereum-sepolia-rpc.publicnode.com`, `KEEPER_PRIVATE_KEY=`, `FLOW_PRIVATE_KEY=`, `WALLETCONNECT_PROJECT_ID=`); add `LICENSE` (MIT, Owner's name from `git config user.name`); create `backlog/DECISIONS.md` pre-filled with the H0.1 defaults and `- [ ]` confirm boxes; create empty `handoffs/*.md`, `backlog/STATUS-*.md`, `backlog/HUMAN-TODO-*.md`; initial commit.
**Pass:** `git log --oneline | head -1` shows the commit on `main`; `git check-ignore .env` → `.env`; `git ls-files | grep -c "^.env$"` → `0`; handoff "A0.0 done — B may start" written.

### H0.1 `[HUMAN NEEDED — non-blocking]` Kickoff decisions
**What:** Owner confirms (1) whether production code may begin now under Atrium's pre-work rule, (2) alumni/returning status, (3) final project name, (4) primary chain, (5) P1 integration list.
**Default:** name `Tenure` (kept in one constant per area: `contracts/src/Constants.sol:PROJECT_NAME`, `web/lib/brand.ts`, `agent/src/brand.ts` so a rename is a 3-line change); chain Ethereum Sepolia (11155111); start now; treat every line as new code; P1 order S1,S2,S3,S4,S5,S9,S6,S7,S8.
**Meanwhile:** Agents proceed on defaults. If the Owner later changes the name, A and B each run their rename step (`make rename NAME=…` / `pnpm rename --name …`) — both scripts are created in A0.1/B0.1.
**Pass (Owner):** boxes ticked in `backlog/DECISIONS.md`. **Pass (agents):** DECISIONS.md read and defaults logged in STATUS.

### H0.2 `[HUMAN NEEDED — non-blocking]` Repository & access
**What:** A GitHub repo, default branch `main`, branch protection, both agents with push access.
**Default / Meanwhile:** Agent A runs `gh auth status`; if authenticated, `gh repo create <name> --private --source=. --push` (private now; public is flipped at H7.2 by the Owner or by A on the Owner's tick), enables branch protection via `gh api`, and logs it as done-by-agent in HUMAN-TODO-A. If not authenticated, both agents use local worktrees (§0.2) and A logs the exact `gh repo create` command for the Owner; CI is emulated by `make ci` / `pnpm ci` locally until a remote exists.
**Pass:** Either a remote `origin` exists and both agents can push, or local worktree workflow is documented in STATUS-A and working.

### A0.1 Foundry project scaffold
**What:** `contracts/` from `uniswapfoundation/v4-template` layout; pinned deps: `v4-core`, `v4-periphery`, `forge-std`, `solady`, optionally `OpenZeppelin/uniswap-hooks`. `foundry.toml`: `solc 0.8.26`, `evm_version = "cancun"`, `via_ir = true`, `optimizer_runs = 200`, `fs_permissions` read `../data`, `../fixtures`, write `./out`; profiles `default`, `ci` (fuzz runs 2000), `deep` (fuzz 20000, invariant depth 50).
**How:** `forge init --template` or manual; `remappings.txt`; `Makefile` targets: `build test test-deep snapshot sizes local export-abi deploy-sepolia verify e2e ci rename` (`ci` = fmt-check + build --sizes + test; `rename NAME=…` rewrites `PROJECT_NAME` and NatSpec titles).
**Pass:** `forge build` and `forge test` (sample test) green; `forge build --sizes` prints.

### A0.2 Interface v1 freeze (S0)
**What:** `src/interfaces/ITenureTypes.sol` (enums/structs from PRD §6.3: `Stage, BenchmarkType, PoolConfig, Ladder, Policy, Target, Leg, Checkpoint, Stats, FeeState, Strategy, Observation, CreateParams, RegisterParams, ProgramCtx`), `ITenureHook.sol` (every entry point in PRD §6.4 table + views: `getPool, getStrategy, getStrategyNAV, getLadderProgress, getLeague, getHistory(id, from, n), previewDeposit, previewWithdraw, previewSwitch, getValuation(pool)`), `ITenureEvents.sol` (PRD §7.17), `ITenureErrors.sol` (typed errors), `IStrategyProgram.sol`, `IGate.sol`, `IReputationSink.sol`.
**How:** Compile a stub hook implementing the interface with `revert NotImplemented()` so ABI can be exported. `scripts/export-abi.sh` → `abi/TenureHook.json`, `abi/VolBandProgram.json`, `abi/MockERC20.json`. Write `docs/contracts/interface-v1.md` (function list, param meanings, events, error meanings).
**Pass:** `forge build` green; `abi/*.json` committed; handoff note "S0: interface v1 frozen" in `handoffs/A-to-B.md`.

### A0.3 Contracts CI
**What:** `.github/workflows/contracts.yml`: `forge fmt --check`, `forge build --sizes` (fail if any contract > 24,576 bytes), `forge test` (profile ci), `forge snapshot --check --tolerance 5`.
**Pass:** Workflow green on a PR.

### A0.4 Local demo pipeline (stub)
**What:** `script/LocalDemo.s.sol` + `make local`: starts against anvil, deploys `MockWETH`, `MockUSDC` (mintable with public `faucet(uint256)`), PoolManager + periphery test routers (from v4-core/periphery test utils), stub hook; writes `deployments/local.json` `{chainId, poolManager, poolSwapTest, poolModifyLiquidityTest, hook, weth, usdc, defaultPoolId, blockDeployed}`.
**Pass:** `anvil & make local` yields a valid JSON; documented in `docs/contracts/local-dev.md`.

### B0.1 Monorepo & tooling
**What:** Root `package.json` (pnpm workspaces `agent`, `web`; scripts `ci` = lint + typecheck + test + build, `rename --name …` rewrites `web/lib/brand.ts` and `agent/src/brand.ts`, `gen`, `gen:readme`, `demo:local`), `.nvmrc` (20), shared prettier/eslint; B appends only to the `# --- B ---` section of the root `.gitignore`.
**Pass:** `pnpm i && pnpm ci` green on empty scaffolds.

### B0.2 App scaffolds
**What:** `web/`: Next.js 15 App Router, TypeScript strict, Tailwind, shadcn/ui, wagmi v2 + viem, RainbowKit, recharts; chains: anvil (31337), Ethereum Sepolia (11155111, RPC `https://ethereum-sepolia-rpc.publicnode.com`, explorer `https://sepolia.etherscan.io`), Base Sepolia (84532). `agent/`: TS, `commander`, `viem`, `zod` env, `vitest`; commands stubbed: `manager`, `keeper`, `flow`, `fetch-swaps`, `gen`.
**Pass:** `pnpm --filter web dev` shows a page with wallet connect on Ethereum Sepolia; `pnpm --filter agent tenure --help` lists commands.

### B0.3 ABI/deployment consumption (needs S0)
**What:** `pnpm gen` copies `abi/*.json` → `web/lib/abi/*.ts` and `agent/src/abi/*.ts` as `as const`; `deployments/*.json` → typed `addresses.ts`; a `useTenure()` hook and an `agent/src/contracts.ts` factory.
**Pass:** `pnpm -r typecheck` green with interface v1 ABI; a sample read (`getPool`) compiles.

### B0.4 Web/agent CI
**What:** `.github/workflows/web.yml`: `pnpm i --frozen-lockfile`, lint, typecheck, `pnpm --filter agent test`, `pnpm --filter web build`.
**Pass:** Green on a PR.

### B0.5 Math reference library + fixtures (S2, part 1)
**What:** `agent/src/math/`: `wad.ts`, `tick.ts` (sqrt price ↔ tick, from `@uniswap/v4-sdk`/`v3-sdk` or own with tests), `liquidity.ts` (amounts ↔ liquidity, mirrors `LiquidityAmounts`), `reshape.ts` (PRD §7.10 exactly), `benchmark.ts` (§7.5), `scoring.ts` (§7.6), `fee.ts` (§7.8), `ladder.ts` (§7.7). `pnpm --filter agent fixtures` writes `fixtures/reshape.json`, `fixtures/benchmark.json`, `fixtures/scoring.json`, `fixtures/fee.json`, `fixtures/ladder.json` (≥ 50 cases each, including edge cases; all integers as decimal strings).
**Pass:** Vitest ≥ 95% line coverage on `agent/src/math`; fixtures committed; schema documented in `docs/fixtures.md`.

### B0.6 Swap datasets
**What:** `tenure fetch-swaps --chain unichain|base --pool <poolId> --from <block> --to <block> --out data/<name>.json`. Pull v4 `Swap(PoolId indexed, address sender, int128 amount0, int128 amount1, uint160 sqrtPriceX96, uint128 liquidity, int24 tick, uint24 fee)` logs from public RPCs with chunked `eth_getLogs`; find the ETH/USDC pool id on Unichain mainnet (PoolManager `0x1f98400000000000000000000000000000000004`) via `Initialize` events or the Uniswap explorer. Output schema: `{meta:{chain,poolId,fromBlock,toBlock,tickSpacing,fee}, swaps:[{block, ts, zeroForOne, amountSpecified, sqrtPriceAfter, tickAfter}]}`. Derive `amountSpecified` as exact-input of the input token (abs of the negative delta).
**Pass:** `data/unichain_ethusdc_*.json` with ≥ 20,000 swaps and `data/base_ethusdc_*.json` with ≥ 10,000; `tenure validate-data` passes (monotone blocks, non-zero amounts).

---

## Phase 1 — Core hook (A) · Product foundations (B)

### A1.1 Hook skeleton, pool creation, config
**What:** `TenureHook` with flags `BEFORE_INITIALIZE | BEFORE_ADD_LIQUIDITY | BEFORE_SWAP | AFTER_SWAP`; `createPool(CreateParams)` validates params within global bounds (PRD §4.3), stores `PoolConfig`, calls `poolManager.initialize` (dynamic fee key), sets base LP fee via `updateDynamicLPFee`, creates the `DEFAULT` strategy placeholder (target = wide band around initial tick), seeds `sensorReserve` from the creator; `beforeInitialize` reverts for any caller path not going through `createPool` (use a transient flag set inside `createPool`).
**How:** Deploy in tests with `HookMiner` + CREATE2; use `Deployers` from v4-core tests.
**Pass:** `forge test --mt test_CreatePool` (happy path, param bounds, double-create revert, direct-initialize revert) green; hook flags asserted.

### A1.2 `ReshapeLib` (uses S2 fixtures)
**What:** `compute(b0,b1,target,tick,spacing) → (Leg[3], legCount, idle0, idle1)` per PRD §7.10; pure.
**How:** Round liquidity down, amounts up, clamp to inventory; align `tf`; handle `a == tf`, `tcu == b`, zero inventories, extreme ticks (`minUsableTick/maxUsableTick`).
**Pass:** Fixture test over `fixtures/reshape.json` (exact match); fuzz `testFuzz_Reshape_NeverExceedsInventory`, `testFuzz_Reshape_NoHoleAtCurrentTick` (when `coreWeightBps>0`), `testFuzz_Reshape_AlignedLegs` with 10k runs green.

### A1.3 `LedgerLib` — claims, shares, deposit/withdraw
**What:** `unlockCallback` dispatcher (typed `Action` enum); deposit path (sync/transferFrom/settle/mint claims → accrue → mint shares → reshape → mint legs → burn claims); withdraw path (burn pro-rata liquidity across legs incl. fees → take to user; strategy idle updated); share math with virtual offset (`+1e3` shares / `+1` assets style) and dead shares on bootstrap; `previewDeposit/previewWithdraw`.
**How:** Keep inventory in ERC‑6909 claims only; per-strategy `idle0/idle1` tracked in storage; use `BalanceDelta` from `modifyLiquidity` to update claims; reentrancy guard (transient).
**Pass:** `test_DepositWithdraw_RoundTrip` loss ≤ 2 wei/token; `testFuzz_FirstDepositorCannotInflate`; `invariant_Solvency` (I1) and `invariant_NoDilution` (I6) initial handlers green (`forge test --mt invariant` profile ci).

### A1.4 Exclusivity
**What:** `beforeAddLiquidity` reverts `ExclusivePool()` when `exclusive`; non-exclusive passes.
**Pass:** Test: `PositionManager`/`PoolModifyLiquidityTest` add reverts; hook's own `modifyLiquidity` succeeds; `invariant_Exclusivity` (I2) green.

### A1.5 Local demo v1 (S1)
**What:** Extend `LocalDemo.s.sol`: create demo pool WETH/USDC (tickSpacing 10, base fee 3000, epochLength 600, quote = USDC), mint mocks to 5 demo EOAs (anvil accounts 0–4), deposit into `DEFAULT`; write all ids to `deployments/local.json` including `defaultStrategyId`.
**Pass:** `make local` then `cast call $HOOK "getPool(bytes32)"` returns the config; handoff note "S1 ready" with the JSON schema.

### B1.1 Web: Pools + Pool (League board) skeleton (needs S1)
**What:** `/pools` and `/pool/[id]` reading `getPool`, `getLeague`, strategy list via `getStrategy` multicall; stage badges; empty states; "mock mode" (env `NEXT_PUBLIC_MOCK=1`) renders from `fixtures/` so UI work never blocks on contracts.
**Pass:** Pages render against anvil + `deployments/local.json`; Lighthouse accessibility ≥ 90; no console errors.

### B1.2 Agent: keeper skeleton (needs S1)
**What:** `tenure keeper --pool <id> --interval 15s`: loop → `roll` if due → `settle` for strategies with `cp.epoch < epoch` → `rebalanceLeague` once per epoch → `poke` program strategies; every call wrapped in simulate-then-send; idempotent; structured logs (pino).
**Pass:** Runs against anvil without crashing while functions are stubs (reverts logged, not thrown); vitest for scheduling logic.

### B1.3 Agent: flow simulator (needs S1, B0.6)
**What:** `tenure flow --pool <id> --dataset data/x.json --scale 0.01 --speed 20 --wallets 3`: replays swaps through `PoolSwapTest` (anvil/testnet) with per-swap `zeroForOne/amountSpecified × scale`, time-compressed; mints mock tokens via `faucet` as needed; respects `--max-slippage` and skips swaps that would revert (logs).
**Pass:** 2,000 swaps replayed on anvil in < 3 min; pool tick moves; failure rate < 2%.

### B1.4 Fixtures part 2 (S2 complete)
**What:** Add `fixtures/eip712.json` placeholder structure (filled in B3.1), `fixtures/valuation.json` (block-open ring mean cases), `fixtures/vol.json` (EWMA cases).
**Pass:** Files present, schema documented; A acknowledges in STATUS-A.

---

## Phase 2 — Measurement (A) · Pages (B)

### A2.1 `PriceMemoryLib` + `beforeSwap` observe
**What:** Per-pool ring of `K_twap` block-open ticks (transient `lastBlock`); `getValuation(pool) → (valTick, sqrtPriceVal)`.
**Pass:** Fixture test `fixtures/valuation.json`; `test_Valuation_SingleBlockSpikeBounded` (< 1/K of spike); gas of `beforeSwap` ≤ 25k when nothing else happens.

### A2.2 `VolLib` + `afterSwap`
**What:** EWMA of squared block-open tick changes (λ=0.97 WAD), `sigmaTicksWad` exposed in `ProgramCtx`.
**Pass:** Fixture test `fixtures/vol.json`; gas delta ≤ 10k.

### A2.3 Epoch roll
**What:** `roll(pool)` permissionless; lazy in `afterSwap` when due; O(1); emits `EpochRolled`.
**Pass:** `test_Roll_IsO1_WithManyStrategies` (gas within ±5% between 1 and 50 strategies); `invariant_RollBounded` (I9).

### A2.4 `BenchmarkLib` (uses fixtures)
**What:** Full-range virtual passive LP (and `Band` variant with a sensor) per PRD §7.5; HODL value for display.
**Pass:** Fixture test; property `benchmarkNAV` non-decreasing in fee growth at fixed price.

### A2.5 `ScoringLib` (uses fixtures)
**What:** Observation update per PRD §7.6: `alpha, n, sums, nPos, R, peakR, maxDD, t, cons`; `Fixed.sol` sqrt/log2.
**Pass:** Fixture test within 1e-9 relative; fuzz `t` finite, `DD ∈ [0,1e4]`.

### A2.6 `settle()` for real strategies + history + views (S3)
**What:** `settle(id)` for Seeded/Funded strategies: accrue (poke legs with `liquidityDelta=0` to realize fees → claims), NAV, benchmark, observation, checkpoint, `history[id]` ring (512) and `Settled` event; views `getStrategyNAV, getHistory, getLadderProgress`. Ladder transitions and fees come in Phase 4 — leave hooks (`_afterObservation`) in place.
**Pass:** `test_Settle_OncePerEpoch`, `test_Settle_MultiEpochGapIsOneObservation`; history returns correct window; handoff "S3 ready".

### A2.7 Gas snapshots
**What:** `forge snapshot` committed; `docs/contracts/gas.md` with per-op table.
**Pass:** Snapshot file in repo; CI `--check` green.

### B2.1 Web: Strategy page charts (needs S3)
**What:** `/strategy/[id]`: NAV vs benchmark vs HODL (from `getHistory`), range-over-price ribbon (legs from `TargetApplied` events + price from `Settled`/`EpochRolled`), observations table, ladder progress bars (from `getLadderProgress`), manager/operator block.
**Pass:** Renders ≥ 100 observations smoothly on anvil; event log fetch uses chunked ranges (≤ 10k blocks); mock mode works.

### B2.2 Web: Rules page
**What:** `/rules` renders ladder params, policy, fee caps, formulas (KaTeX) from on-chain `getPool` — no hardcoded numbers.
**Pass:** Values change when a different pool is selected.

### B2.3 Agent: keeper full logic
**What:** Ordering: roll → settle all → rebalanceLeague → poke; retry/backoff; nonce management; `--once` mode for scripts; metrics summary every N loops.
**Pass:** 30-minute soak on anvil with `flow` running: no missed epochs; no stuck nonces.

### B2.4 Docs: math
**What:** `docs/math.md` — PRD §7 formulas with worked numeric examples generated from fixtures.
**Pass:** Linked from README; numbers reproducible via `pnpm --filter agent fixtures`.

---

## Phase 3 — Strategies (A) · Manager tooling (B)

### A3.1 Strategy registry
**What:** `registerStrategy(RegisterParams{pool, manager, operator, program, programParams, initialTarget, perfFeeBps, gate, backtestHash, claimedAlphaBps, claimedDDBps})`: charges `bondReg` in quote token (held as claims), enforces `maxShadowsPerManager`, stage=Shadow, `shadowsByManager++`; `setOperator`, `setFee` (only lower immediately; raise applies next epoch), `setGate` (Shadow only), `retire` (returns `bondReg` − 10% burn to sensor reserve).
**Pass:** Unit tests for each path and revert; events emitted.

### A3.2 `IntentLib` + `submitTarget` (S4 with B3.1)
**What:** EIP‑712 domain/type per PRD §7.14; ECDSA + ERC‑1271; nonce/deadline; policy checks (width, offset vs `valTick`, cooldown, alignment); then `_applyTarget` (accrue → burn legs → reshape → mint legs; for Shadow see A3.4).
**Pass:** `test_Eip712_DigestMatchesFixture` against `fixtures/eip712.json`; all policy violation reverts covered; `TargetApplied` event.

### A3.3 Programs
**What:** `IStrategyProgram`, `VolBandProgram` (PRD §7.13), `DEFAULT` strategy wired to it with `(k=3, horizon=3600, tau=0.5, minW=600, maxW=6000, core=10000)`; `poke(id)` with `view` call gas cap 200k and try/catch → no-op on failure.
**Pass:** `test_VolBand_RecentersWhenOutsideTauBand`; `test_Poke_MaliciousProgramIsNoOp`; DEFAULT never reverts in 1k-random-swap fuzz.

### A3.4 `ShadowLib` — virtual ledger + sensors
**What:** Virtual `idle0/idle1` (50/50 at `V0`), virtual legs via `ReshapeLib`, sensors (1‑wei positions, salt `keccak(id, legIndex)`) minted from `sensorReserve`, `fgiLast` per leg, `accrue` via `StateLibrary.getFeeGrowthInside`; `settle()` extended to Shadow (totalShares = 1 virtual).
**Pass:** **Exactness test:** with a large external LP (non-exclusive test pool), a Shadow with virtual `Lv` and a real position with the same `Lv` and range under 500 random swaps have NAV within 1e-6 relative; `invariant_Sensors` (I7); sensor reserve accounting correct.

### A3.5 Capacity hooks (prep for P1)
**What:** Store `L_active` sample at accrue (`getLiquidity`) in checkpoint for later S2; no behavior change.
**Pass:** Field populated in tests.

### B3.1 Agent: manager mode + EIP‑712 (S4)
**What:** `tenure manager --strategy <id> --brain volband|csv|pyth(P1) --every 30s`: computes target (volband from on-chain `getValuation`/`sigma`; csv from a scripted file), signs with viem `signTypedData` using the operator key, submits `submitTarget`; writes `fixtures/eip712.json` `{domain, types, message, privateKey(test only), signature, digest}` for a known anvil key so A can assert the digest.
**Pass:** Vitest: digest equals `hashTypedData`; on anvil the submitted target is applied (event seen); fixture committed and acknowledged by A.

### B3.2 Web: Manage page
**What:** `/manage`: register (intent or program), fee, gate (P1), backtest declaration (P1 fields present but optional), operator; "Set target" form with policy preview (reads `getPool.policy`, `getValuation`) and `signTypedData` → `submitTarget`; stage progress; bond/unbond/retire; program param editor for `VolBandProgram`.
**Pass:** Full manager story M1–M8 executable on anvil; every disabled button shows a reason.

### B3.3 Local orchestration
**What:** `pnpm demo:local`: starts anvil, runs `make local` (A's script), starts `flow`, `keeper`, two `manager` processes (volband variants), prints dashboard URL. `pnpm demo:local --fast` uses `anvil --block-time 1` and `evm_increaseTime` to roll epochs quickly.
**Pass:** In ≤ 10 minutes on a laptop: ≥ 24 observations for each strategy visible in UI.

---

## Phase 4 — Economics (A) · Depositor UX (B)

### A4.1 `LadderLib` + `postBond`
**What:** Transitions per PRD §7.7 evaluated in `_afterObservation`; `postBond(id, amt0, amt1)` converts Shadow→Seeded (virtual → real: discard virtual, deposit bond as bonded shares, reshape, reset stats); `fastTrack(id)` (curator) → Seeded requires bond; Freeze (reshape to DEFAULT target, revoke operator, remove from `fundedIds`, `unbondAt`), Retire at `nMax`.
**Pass:** State-machine tests for every transition and every "not yet" branch; deflation `t1 + kDeflate·log2(k)`; `maxFundedStrategies` enforced.

### A4.2 `FeeLib` HWM alpha-only fee (uses fixtures)
**What:** PRD §7.8 incl. post-fee `R/hwmR/peakR` update, curator cut.
**Pass:** Fixture test; `invariant_NoFeeWithoutAlpha` (I3); property HWM never decreases.

### A4.3 Bond & slash
**What:** Bonded shares lock; `slash(bps)` burn; early-kill rule; `unbond` after cooldown.
**Pass:** `invariant_BondLocked` (I4), `invariant_SlashBounded` (I5); NAV/share of others increases on slash (test).

### A4.4 `LeagueLib`
**What:** League shares, `depositLeague/withdrawLeague/rebalanceLeague` per PRD §7.15; weights with cap/renormalize; turnover cap; fallback to DEFAULT; requires funded strategies settled this epoch.
**Pass:** Unit tests for weights; `invariant_ZeroSwapMigration` (I10) covers League; NAV conservation ± rounding.

### A4.5 `switchStrategy`
**What:** Pro-rata burn in A → inventory → mint in B with reshape; gate check on destination; works while A frozen.
**Pass:** No `Swap` event (I10); NAV conserved ± 2 wei/token.

### A4.6 Invariant suite complete
**What:** Handlers exercising all entry points incl. `unlock` forwarding paths; I1–I10 from PRD §10.3.
**Pass:** `forge test --mt invariant` profile `deep` green (depth 50, runs 256) at least once; profile `ci` in CI.

### A4.7 Size & linking
**What:** `ReshapeLib`, `ShadowLib`, `ScoringLib`, `LeagueLib` as external linked libraries if the hook exceeds 24 KB; deployment scripts link them.
**Pass:** `forge build --sizes`: every contract < 24,576 bytes.

### B4.1 Web: Deposit / Withdraw / Switch
**What:** Panels on the strategy page with previews (`previewDeposit/previewWithdraw/previewSwitch`), token approvals (ERC‑20 approve to hook; Permit2 optional), min-out slippage field, gate feedback, stage/frozen/paused reasons; transaction toasts with explorer links; mock-token faucet button on testnets.
**Pass:** D1, D3, D4 executable on anvil; error states tested manually and listed in `docs/ux-checklist.md`.

### B4.2 Web: League UI
**What:** League card on `/pool/[id]`: NAV, weights donut, deposit/withdraw, last rebalance, turnover; strategy rows show League weight.
**Pass:** D2 executable; weights sum to 100%.

### B4.3 Web: Ladder & fee visuals
**What:** Progress bars (n vs N, t vs deflated T, DD vs D, consistency), "why not promoted yet" explainer, fee events timeline with `R/HWM/feeShares`, bond/slash badges.
**Pass:** D5, D6, M4, M7 stories verifiable visually with `pnpm demo:local`.

### B4.4 Web: Admin page
**What:** `/admin` (visible to pool curator): create pool wizard (param bounds from contract), fast-track, pause deposits, flow-simulator controls (start/stop presets by calling a local agent HTTP endpoint when running locally; disabled on Vercel).
**Pass:** C1, C2 executable on anvil.

### B4.5 Agent: League-aware keeper
**What:** Keeper settles all funded strategies then calls `rebalanceLeague`; handles `maxFundedStrategies`; logs weights.
**Pass:** Soak test: rebalances once per epoch, never reverts due to ordering.

---

## Phase 5 — Testnet deployment & evidence

### H5.1 `[HUMAN NEEDED — non-blocking]` Fund wallets
**What:** Three funded EOAs on Ethereum Sepolia: `deployer`, `keeper`, `flow`.
**Default / Meanwhile:** Agent A reads `priv_key` from `.env` as `deployer` and checks `cast balance --rpc-url "$ETH_SEPOLIA_RPC"` (default `https://ethereum-sepolia-rpc.publicnode.com`). If ≥ 0.2 ETH: proceed to A5.1 immediately; generate `keeper` and `flow` keys with `cast wallet new`, write them to the local `.env` (never committed), and sweep 0.1 ETH to each from the deployer. If < 0.2 ETH: print all three addresses with the Ethereum Sepolia faucet links in `HUMAN-TODO-A.md`, run every deploy script in **dry-run** (`forge script` without `--broadcast`) to prove they work, and continue with A5.3 (replay harness) which needs no chain. Agent B continues on anvil with `pnpm demo:local`. Re-check balances at the start of every session; deploy automatically once funded.
**Pass:** `cast balance` ≥ 0.1 ETH for all three (or dry-runs green + HUMAN-TODO entry present).

### A5.1 Deploy to Ethereum Sepolia (S5)
**What:** `script/00_DeployLibs.s.sol`, `01_DeployHook.s.sol` (HookMiner, CREATE2 deployer `0x4e59b44847b379578588920cA78FbF26c0B4956C`), `02_CreatePool.s.sol` (WETH mock/USDC mock pool; a second pool with a third-party testnet pair optional), `03_SeedDemo.s.sol` (DEFAULT seed, sensor reserve), `04_RegisterStrategies.s.sol` (6 strategies: 3 VolBand variants, 2 intent-managed, 1 "far-range" bad one); write `deployments/ethereum-sepolia.json`; verify on Etherscan. Use the PoolManager in `prd.md` §9.
**Pass:** Hook address flags valid; `cast call` on `getPool` works; sources verified via Sourcify (`--verifier sourcify`), falling back to a `PENDING-HUMAN` entry for an Etherscan-style key if Sourcify rejects chain 11155111; handoff "S5 ready".

### A5.2 Testnet e2e script
**What:** `script/e2e.sh`: runs 04 → waits for `flow` (B) → loops keeper via `cast` for N epochs → asserts promotions/fee/freeze/slash via `cast call` + event logs → prints summary. Uses demo-length epochs (600 s) and a deliberately bad strategy to trigger Freeze/Slash.
**Pass:** Summary shows ≥ 3 promotions to Funded, ≥ 1 fee crystallization with `feeShares > 0`, ≥ 1 epoch with gain but `feeShares == 0`, ≥ 1 Freeze + Slash. Paste summary in STATUS.

### A5.3 Replay harness (S6)
**What:** `test/replay/Replay.t.sol` per PRD §8.2: loads `data/*.json`, replays ≥ 20k swaps with `vm.warp` per block timestamp (epochLength 3600 in-sim), strategy bundle incl. Sybil cluster; keeper logic in-test; writes `out/replay_results.json` and `out/replay_results.md`; asserts thresholds (DEFAULT never freezes; bad strategy never promotes; ≥ 1 VolBand promotes; Sybil promotions ≤ 1 with deflation vs ≥ 2 without).
**How:** Run under profile `replay` (no fuzz, `gas_limit` high); keep runtime < 15 min; document the command.
**Pass:** `forge test --mp test/replay/Replay.t.sol --profile replay` green; outputs committed under `docs/replay/` (B copies) or `contracts/out` artifact uploaded in CI.

### B5.1 Testnet operations (needs S5, H5.1)
**What:** Run `flow` (dataset-driven, scale tuned so pool depth is realistic), `keeper`, and two `manager` processes against Ethereum Sepolia for ≥ 2 hours of continuous operation; keep it running whenever judges may be looking, on a laptop or free tier (e.g., a GitHub Actions scheduled workflow is **not** reliable enough — document a `pnpm demo:testnet` one-liner the Owner can run).
**Pass:** ≥ 12 observations per strategy visible on the live UI; keeper logs clean.

### B5.2 Charts from replay (needs S6)
**What:** `pnpm --filter agent charts --in contracts/out/replay_results.json --out docs/replay/`: NAV vs benchmark per strategy, promotions timeline, Sybil deflation comparison, gas table.
**Pass:** PNGs + `docs/replay/README.md` committed.

### B5.3 README assembly
**What:** `README.md` per PRD §13.2: title/one-liner, architecture diagram (mermaid), ladder rules, math links, addresses from `deployments/*.json` (auto-generated section via `pnpm gen:readme`), how to run (contracts/agent/web/e2e), tests + replay table + charts, **Partner integrations** (exactly what is in code), **Prior art & credits**, limitations, license, video link placeholder.
**Pass:** Owner review checklist (PRD §13.3) items for README all ticked; links resolve.

### B5.4 FAQ & judge Q&A
**What:** `docs/faq.md` answering PRD §13.4 questions with pointers to code/tests.
**Pass:** Every question has an answer with a file/test reference.

### H5.2 `[HUMAN NEEDED — non-blocking]` Vercel project
**What:** A Vercel project linked to the repo (`web/` root) with `NEXT_PUBLIC_CHAIN_ID=11155111`, RPC, WalletConnect project id, preview deploys.
**Default / Meanwhile:** Agent B runs `vercel whoami`; if authenticated, `vercel link` + `vercel env add` + `vercel --prod` from `web/` and logs done-by-agent. If not, B writes `docs/deploy-vercel.md` (exact clicks + env table), keeps a reproducible `pnpm --filter web build && pnpm --filter web start` path, and uses the WalletConnect-free injected connector so the app works without a project id. README gets a `<!-- VERCEL_URL -->` placeholder that `pnpm gen:readme` fills when `deployments/vercel.json` exists.
**Pass:** Production URL live (agent or Owner) **or** local production build verified + HUMAN-TODO-B entry present.

### B5.5 Vercel deploy & smoke
**What:** `vercel.json`/`next.config` for monorepo; production build reads `deployments/ethereum-sepolia.json` at build time; mock mode off; 404/empty states polished.
**Pass:** Lighthouse performance ≥ 80 on `/pool/[id]`; no console errors; chain switch prompt works.

### H5.3 `[HUMAN NEEDED — non-blocking]` Fresh-wallet smoke test
**What:** A brand-new wallet performs: faucet → mock-token faucet in UI → deposit to League → follow a strategy → switch → withdraw.
**Default / Meanwhile:** Agent B runs it itself: generate a fresh key, fund 0.02 ETH from the `flow` wallet, drive the UI with Playwright (injected test wallet), record a screen video to `docs/smoke/` and a results table to `docs/smoke/README.md`; file any friction as B tasks. Owner repeat is optional and logged as `PENDING-HUMAN (optional)`.
**Pass:** All six actions succeed in < 10 minutes in the automated run.

---

## Phase 6 — P1 differentiators (only after every P0 step in your area is green)

### H6.0 `[HUMAN NEEDED — non-blocking]` P1 decisions
**What:** Which P1 items to build given time and partner prizes.
**Default / Meanwhile:** Build in the default order S1, S2, S3, S4, S5, S9, S6, S7, S8. S6 (Pyth) proceeds if the deployer has ≥ 0.1 ETH spare; S7 (ERC‑8004, Base Sepolia) proceeds only if a Base Sepolia balance ≥ 0.2 ETH exists for `priv_key` — otherwise it is implemented and unit-tested against a `MockReputationRegistry` and logged `PENDING-HUMAN` for funds. The Owner can reorder or strike items in `DECISIONS.md` at any time; agents re-read it each session.
**Pass:** Default order logged in STATUS; DECISIONS.md section present for the Owner.

### A6.1 S1 directional inventory fee
**What:** PRD §7.11; `skew_pool` cached at settle/reshape; fee override in `beforeSwap` with `OVERRIDE_FEE_FLAG`; bounded.
**Pass:** Tests: fee direction/sign correct; bounds; gas ≤ +8k in `beforeSwap`.

### A6.2 S2 capacity-adjusted shadow estimate
**What:** `adj = L_active/(L_active+Lv)` at accrue; raw and adjusted stored; promotion uses adjusted.
**Pass:** Test: adjusted ≤ raw; equals raw when `L_active ≫ Lv`.

### A6.3 S3 gates
**What:** `IGate`, `AllowlistGate`, `ERC20BalanceGate`; checks in `deposit`/`switch` destination; gas-capped view call.
**Pass:** Tests incl. malicious gate (revert → deny).

### A6.4 S5 lazy apply
**What:** `pendingTarget` set by `queueTarget` (same signature checks) applied in `beforeSwap` under a gas cap, ≤ 1 per swap.
**Pass:** Test: applied on next swap; gas cap respected; falls back to `apply(id)`.

### A6.5 S6 `PythBandProgram`
**What:** Pyth on Ethereum Sepolia (contract from Pyth's EVM address list, not the Unichain Sepolia address), ETH/USD id, staleness ≤ 60 s, convert price → tick with token decimals; keeper pushes `updatePriceFeeds` (B6.3).
**Pass:** Fork-less unit tests with a `MockPyth`; testnet poke succeeds with live Hermes data.

### A6.6 S7 ERC‑8004 sink + Base Sepolia deploy
**What:** `ERC8004Sink.giveFeedback` on `Promoted/Frozen/Slashed` with tag1 `tenure`, value = evidence score (decimals 18); deploy full stack on Base Sepolia (`PoolManager 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408`); `deployments/base-sepolia.json`. Base Sepolia funds: non-blocking per H6.0 (mock-tested first, live deploy when funded).
**Pass:** Unit tests against `MockReputationRegistry` green; when funded, feedback visible on `erc-8004.quicknode.com` for the test agent id.

### A6.7 S8 keeper bounty · A6.8 S9 `coreWeightBps`
**Pass:** Tests; bounty ≤ configured cap; coreWeight fixtures match.

### B6.1 S4 backtest declaration & divergence badge
**What:** Manage form fields; strategy page badge comparing declared α/DD vs live; tooltip explaining.
**Pass:** Visible on anvil demo.

### B6.2 UI for S1/S2/S3 · B6.3 Pyth brain + feed pusher in keeper · B6.4 ERC‑8004 register helper (`tenure agent register --uri ...`) · B6.5 bounty claim in keeper
**Pass:** Each has a vitest and a visible UI/CLI effect; README partner section updated only for shipped items.

---

## Phase 7 — Freeze, regression, submission

### A7.1 Final regression & redeploy
**What:** `forge test` profile `deep`; replay re-run; redeploy final build if any contract changed; update `deployments/*.json`; tag `v1.0.0` after B7.1 merges.
**Pass:** All green; addresses in README match on-chain code hash (`cast code | sha256`).

### A7.2 Contract docs final
**What:** `docs/contracts/{architecture.md, interface-v1.md, invariants.md, gas.md, security.md}` complete.
**Pass:** Linked from README; no TODOs.

### B7.1 README & docs final
**What:** Insert final numbers, addresses, video link; run link checker; confirm partner statement and credits.
**Pass:** `pnpm readme:check` green; Owner checklist ticked.

### B7.2 Final Vercel deploy
**Pass:** Production URL matches README; smoke test repeated.

### B7.0 Video and submission prep (agent work that precedes the two true human gates)
**What:** `docs/video/script.md` (PRD §13.1 timed script with on-screen actions), `docs/video/shotlist.md`, silent Playwright screen recordings of each demo beat in `docs/video/broll/` (promotion, League deposit, fee crystallization, freeze+slash, switch), a one-slide `docs/video/why-a-hook.md`; `docs/submission.md` with every form field pre-written (name, tagline ≤ 100 chars, description, repo URL, branch `main`, video URL placeholder, partner integrations statement, team, chain + addresses).
**Pass:** Files exist; B-roll plays; Owner only has to speak over it and paste fields.

### H7.1 `[HUMAN NEEDED — blocking]` Record demo video (≤ 5 min, human voice)
**What:** Owner records per `docs/video/script.md` (may reuse B-roll), uploads, pastes the link into `backlog/DECISIONS.md`. Agent B then inserts it into README (B7.1) and `docs/submission.md`.
**Pass:** Link works; length ≤ 5:00.

### H7.2 `[HUMAN NEEDED — blocking]` Submit
**What:** Owner flips the repo to public (or ticks the box so Agent A runs `gh repo edit --visibility public`), submits the Atrium form and Hook Directory entry from `docs/submission.md`; both agents verify `main` is tagged `v1.0.0` and CI is green beforehand.
**Pass:** Confirmation received; both agents stop merging to `main`.

---

## Appendix A — Parallelization map (ordering only; no pace implied)

```
Wave 0  A0.0 (B waits for this only)
Wave 1  A0.1 A0.2 A0.3 A0.4          ║ B0.1 B0.2 (B0.3 after S0) B0.4 B0.5 B0.6
Wave 2  A1.1 A1.2 A1.3 A1.4 A1.5(S1) ║ B1.4 → B1.1 B1.2 B1.3 (after S1)
Wave 3  A2.1 A2.2 A2.3 A2.4 A2.5 A2.6(S3) A2.7 ║ B2.3 B2.2 B2.4 → B2.1 (after S3)
Wave 4  A3.1 A3.2(S4) A3.3 A3.4 A3.5 ║ B3.1(S4) B3.2 B3.3
Wave 5  A4.1 A4.2 A4.3 A4.4 A4.5 A4.6 A4.7 ║ B4.1 B4.2 B4.3 B4.4 B4.5
Wave 6  H5.1 → A5.1(S5) A5.2 A5.3(S6) ║ B5.1 (after S5) B5.2 (after S6) B5.3 B5.4 H5.2 B5.5 H5.3
Wave 7  H6.0 → A6.x                  ║ B6.x
Wave 8  A7.1 A7.2                    ║ B7.0 B7.1 B7.2 → H7.1 H7.2 (Owner)
Waves are dependency groups, not time boxes. An agent moves to its next wave as soon as its own steps are green
and the sync point it needs exists; it never waits for the other agent to finish a wave.
Human gates H0.1 H0.2 H5.1 H5.2 H5.3 H6.0 are non-blocking: agents apply defaults and log PENDING-HUMAN.
```

## Appendix B — STATUS file template (`backlog/STATUS-A.md` / `STATUS-B.md`)

```
## Session <n> · <agent>
Done: A1.2 (ReshapeLib) — pass: `forge test --mt Reshape` 38 passed; fuzz 10k.
In progress: A1.3 — claims settlement.
Pending-human (see HUMAN-TODO-A.md): H5.1 wallets (default applied: dry-run deploys)
Next: A1.4, A1.5
Handoffs written: A-to-B #3 (S1 schema)
Handoffs read/acked: B-to-A #2
```

## Appendix C — Handoff entry template

```
### #<n> <from>→<to> · <step id>
Request/Notice: ...
Interface/Artifact: path, function signature, JSON schema
Needed by: <dependent step id>
Status: open | acked | done
```

## Appendix C2 — HUMAN-TODO entry template (`backlog/HUMAN-TODO-A.md` / `-B.md`)

```
- [ ] H5.1 · Fund wallets · PENDING-HUMAN · raised at step A5.1 by A
      What you need to do: send ≥ 0.2 ETH (Ethereum Sepolia) to deployer 0x…, keeper 0x…, flow 0x…
      Links: https://www.alchemy.com/faucets/ethereum-sepolia · https://faucet.quicknode.com/ethereum/sepolia · https://cloud.google.com/application/web3/faucet/ethereum/sepolia
      Default applied meanwhile: dry-run deploys; replay harness; anvil demo
      After completion run: `make deploy-sepolia && make e2e`   (agent re-checks balances every session)
```
Mark done by changing `[ ]` to `[x]`; the owning agent executes the "After completion" command in its next session and moves the entry to a "Done" section.

## Appendix D — Agent kickoff prompts

**Agent A (Protocol) prompt**

> You are Agent A, the Protocol engineer for the Tenure project (Uniswap v4 hook, UHI11). Read `backlog/BACKLOG.md` §0 fully, then `prd.md` (focus §4, §6, §7, §9, §10, §11) and `analysis.md` §5–§6. You own only `contracts/**`, `abi/**`, `deployments/**`, `docs/contracts/**`, `.github/workflows/contracts.yml`, `handoffs/A-to-B.md`, `backlog/STATUS-A.md`, `backlog/HUMAN-TODO-A.md`. Never edit anything else; request changes via `handoffs/A-to-B.md`. Begin with A0.0 (repo prep — it is the only step Agent B waits on), then work the backlog in order; there is no schedule, only step order, pass criteria, and priority rules (§0.8). Never stop for a human: every `[HUMAN NEEDED]` step has a Default and a Meanwhile — try to do it yourself (e.g., `gh` if authenticated, `priv_key` from `.env` if funded), otherwise apply the default, append a `PENDING-HUMAN` entry to `backlog/HUMAN-TODO-A.md` (what the Owner must do, links, the command to run afterwards), and continue. Re-check `HUMAN-TODO-A.md` and `backlog/DECISIONS.md` at the start of every session and execute the "After completion" commands for ticked items. For each step: implement, meet the Pass criteria exactly, paste the command output into `backlog/STATUS-A.md`, merge to `main` only when `make ci` (or GitHub CI once a remote exists) is green. `.env` holds `priv_key`: read it from the environment only, never print or commit it. Use your own judgment for internal design and anything unspecified, but do not change ladder rules, formulas, storage semantics, the P0 list, or interface v1 without a handoff (and Agent B's ack for breaking ABI changes). Start now with A0.0.

**Agent B (Product) prompt**

> You are Agent B, the Product engineer for the Tenure project (Uniswap v4 hook, UHI11). Read `backlog/BACKLOG.md` §0 fully, then `prd.md` (focus §3, §4, §7, §8, §9, §13) and `analysis.md` §5–§6. You own only `web/**`, `agent/**`, `data/**`, `fixtures/**`, `docs/**` (except `docs/contracts`), `README.md`, root `package.json`/workspace files, `.github/workflows/web.yml`, `handoffs/B-to-A.md`, `backlog/STATUS-B.md`, `backlog/HUMAN-TODO-B.md`. Never edit anything else; request changes via `handoffs/B-to-A.md`. Wait only for Agent A's A0.0 handoff ("B may start"), then work the backlog in order from B0.1 — there is no schedule, only step order, pass criteria, and priority rules (§0.8); B0.5 (math reference + fixtures) and B0.6 (swap datasets) come first because Agent A's tests depend on them. Build against the ABI in `abi/` and `deployments/local.json`; use mock mode (`fixtures/`) whenever contracts are not ready so you are never blocked. Never stop for a human: every `[HUMAN NEEDED]` step has a Default and a Meanwhile — try to do it yourself (e.g., `vercel` if authenticated, Playwright for the smoke test, B-roll recordings for the video), otherwise apply the default, append a `PENDING-HUMAN` entry to `backlog/HUMAN-TODO-B.md`, and continue. Re-check `HUMAN-TODO-B.md` and `backlog/DECISIONS.md` at the start of every session. For each step: implement, meet the Pass criteria exactly, paste the command output into `backlog/STATUS-B.md`, merge to `main` only when `pnpm ci` (or GitHub CI once a remote exists) is green. Never commit `.env`. Use your own judgment for UX, tooling, and anything unspecified, but keep the math reference identical to PRD §7 and never claim features in README that are not merged. Start now by checking for the A0.0 handoff, then B0.1.
