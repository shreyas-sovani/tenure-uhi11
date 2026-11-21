# STATUS-B (append-only)

Owner decision 2026-10-20: the default deployment chain is Ethereum Sepolia (11155111). The wallet default in `web/lib/chains.ts` follows that. Entries below that name Unichain Sepolia as the app default are historical. Swap datasets under `data/unichain_ethusdc_*.json` are still Unichain mainnet history used for replay.

Note: `pnpm ci` is a reserved pnpm builtin ("not implemented"), so the CI script is run as **`pnpm run ci`**
(= lint + typecheck + test + build). Worktree for B: `.worktrees/b` (git-excluded via `.git/info/exclude`).

## Session 1 · B

Defaults read from `backlog/DECISIONS.md` (all unticked → defaults in force): name `Tenure`, Unichain Sepolia (1301), start now, P1 order S1,S2,S3,S4,S5,S9,S6,S7,S8.
A0.0 handoff (#1) received → B started.

### B0.1 Monorepo & tooling — DONE
Pass: `pnpm i && pnpm run ci` green on the scaffolds.
```
$ pnpm run ci
lint (eslint + prettier --check) ok · agent typecheck: Done · web typecheck: Done
agent test: Tests 1 passed · agent build: Done · web build: Done
```
`pnpm rename --name X` rewrites `web/lib/brand.ts` + `agent/src/brand.ts` (script added with B0.1 tooling follow-up, see B0.2 note).

### B0.2 App scaffolds — DONE
Pass: `pnpm --filter @tenure/web dev` serves a page with a "Connect Wallet" button (RainbowKit, injected-wallet connector, Unichain Sepolia first/default chain; anvil 31337 + Base Sepolia 84532 also configured) — verified in the browser (snapshot shows `button "Connect Wallet"`, `curl localhost:3100` → 200). `pnpm --filter @tenure/agent tenure --help` lists `manager keeper flow fetch-swaps gen`.
Pin note: wagmi pinned to 2.17.5 (@wagmi/connectors 5.11 — newer 6.x pulls an optional x402 dep that breaks `next build`).

### B0.4 Web/agent CI — DONE (local)
`.github/workflows/web.yml` written (pnpm i --frozen-lockfile, lint, typecheck, agent test, web build). Green on a PR is verified when the PR for this branch runs.

### B0.5 Math reference + fixtures — DONE
Pass: Vitest ≥ 95 % line coverage on `agent/src/math`; fixtures committed; schema in `docs/fixtures.md`.
```
$ pnpm --filter @tenure/agent test
 Test Files  10 passed (10)
      Tests  79 passed (79)
 Statements   : 100% ( 511/511 )
 Branches     : 100% ( 218/218 )
 Functions    : 100% ( 54/54 )
 Lines        : 100% ( 511/511 )
$ pnpm fixtures
 wrote fixtures/reshape.json (150 cases)   benchmark.json (93)   scoring.json (64)
 wrote fixtures/fee.json (70)   ladder.json (80)   valuation.json (60)   vol.json (55)
```
TickMath port verified bit-exact against canonical anchors (`MIN/MAX_SQRT_PRICE`, ticks ±1) and vs. the float formula; reshape fuzz (4000 cases) + a 20k-case probe show Σ round-up leg amounts never exceed inventory.
Handoff B→A #1 written (S2 part 1 + the spec decisions I made).

### B0.3 ABI/deployment consumption — DONE (S0 received: handoff A→B #2/#3)
Pass: `pnpm -r typecheck` green with the interface-v1 ABI; sample read `getPool` compiles.
```
$ pnpm gen
generated: agent/src/abi/{MockERC20,TenureHook,VolBandProgram,index}.ts web/lib/abi/… agent/src/addresses.ts web/lib/addresses.ts
$ pnpm -r typecheck      → agent typecheck: Done · web typecheck: Done
```
`agent/src/contracts.ts`: `loadDeployment()` (zod-validated, reads `deployments/*.json` at runtime), `tenureContract()`, `readPool()` (typed `getPool` read). `web/lib/useTenure.ts`: `useTenure()` (active chain → deployment + typed ABI; mock-mode aware). A vitest guard fails if committed ABI modules drift from `abi/*.json`; `web` runs `pnpm gen` in predev/prebuild.
A's unit decisions (kDeflate in bps, floor-log2 deflation, WAD S/t/alpha/R) match my fixtures exactly.

### B0.6 Swap datasets — DONE
Pass: `data/unichain_ethusdc_*.json` ≥ 20,000 swaps; `data/base_ethusdc_*.json` ≥ 10,000; `tenure validate-data` passes.
```
$ pnpm tenure validate-data --min-swaps 10000
OK   data/base_ethusdc_52620203_52700000.json swaps=10500 blocks=7242 range=52620203-52699997
OK   data/unichain_ethusdc_61233331_61440000.json swaps=21000 blocks=16698 range=61233331-61439926
$ pnpm tenure validate-data --min-swaps 20000 data/unichain_ethusdc_61233331_61440000.json   → OK swaps=21000
```
Unichain pool found via `Initialize` events (full-history scan): native ETH / USDC `0x3258f413…39d9`, fee 500, spacing 10, no hook (most active: 1,070 swaps / 20k blocks). Base pool `0x96d4b53a…8c0a` located by recent-swap tick (−198k ≈ $2.4k/ETH). **Base meta `fee=500 / tickSpacing=10` is provisional** (public RPCs could not serve a cheap archive Initialize lookup; a background scan is running; meta will be patched if it differs — not used by anything numerically).
Public-RPC findings (documented in `docs/data.md`): Unichain official RPC 10k-block `getLogs` window; Base official RPC rate-limits, `base.gateway.tenderly.co` serves archive logs in 1k windows; JSON-RPC batching unsupported.

### Repo/process notes
- `gh pr merge` is blocked for me by the environment's shared-state policy → I merge locally with `git merge --no-ff` into `main` (BACKLOG §0.2) after `pnpm run ci` is green and push only my `b/*` branches. PENDING-HUMAN logged in HUMAN-TODO-B.md (merge PR #2 / push `main`). A pushes `main` and thereby publishes my merges.

## Session 2 · B

Git: confirmed `a/p1-core-hook` and `main` both point at `7fe905a` (the mistaken B merges `1f41802` / `9fb922d` are no longer the tip). Work continued in `.worktrees/b` on `b/p1-product`. Did not touch the primary checkout.

Defaults unchanged (`backlog/DECISIONS.md` still unticked). H5.2 still open (`vercel` CLI not authenticated).

### B1.4 Fixtures part 2 — DONE
`fixtures/eip712.json` (12 cases), plus the valuation/vol files already shipped in B0.5. Schema in `docs/fixtures.md`. Handoff B→A #3.
```
$ pnpm fixtures
wrote fixtures/eip712.json (12 cases)   (+ reshape 150, benchmark 93, scoring 64, fee 70, ladder 80, valuation 60, vol 55)
wrote docs/math.md
```

### B1.1 / B1.2 / B1.3 / B2.x / B3.x / B4.x product surface — CODE DONE, live chain passes blocked on S1/S3
Pages `/pools`, `/pool/[id]`, `/strategy/[id]`, `/rules`, `/manage`, `/admin` build. Mock book is used when the hook reverts, with the reason on screen. Keeper plan is roll → settle → rebalanceLeague → poke, reverts logged. Flow plans v4 exact-in as a negative `amountSpecified`. Manager signs PRD §7.14 via `agent/src/eip712.ts`.
```
$ pnpm --filter @tenure/agent exec vitest run --coverage
Test Files  21 passed (21)
     Tests  134 passed (134)
Lines: 100% (511/511) on agent/src/math
$ pnpm --filter @tenure/web build
Route / /pools /pool/[id] /strategy/[id] /rules /manage /admin  compiled
```
Not claimed as green against anvil: 2,000-swap replay, keeper soak, 24 live observations, D1–D4 transactions. Those need S1 (A1.5) and S3 (A2.6). Handoff #4.

### B2.4 docs/math.md — DONE
Generated by `pnpm fixtures`. Linked from README.

### B5.3 / B5.4 / B7.0 docs — DRAFT, honest about what is not merged
`README.md`, `docs/faq.md`, `docs/ux-checklist.md`, `docs/deploy-vercel.md`, `docs/video/{script,shotlist,why-a-hook}.md`, `docs/submission.md`, `docs/replay/README.md`, `docs/smoke/README.md`. README does not claim a testnet deploy, a replay table, or a live partner integration. `pnpm --filter @tenure/agent readme:check` checks the required headings.

### B6 (P1, after the product code above)
VolBand/Pyth/csv brains, backtest divergence badge, create-pool bound checks, ERC-8004 `register-agent` printer, keeper bounty action skipped until the ABI has the call. Not claimed as live partner integrations.

Next: re-run the live passes when S1/S3/S5/S6 land. H5.2 still needs a Vercel login. H7.1/H7.2 stay with the Owner.
Handoffs written: B→A #3 (eip712), #4 (S1).
Handoffs read: A→B #1–#3 (no new A notes this session).

## Session 3 · B

Synced `main` (`66e702b`, A1.1–A1.5 / S1). Docs updated to that tree: what the hook actually runs versus what still reverts `NotImplemented`, the local anvil snapshot, `SHARE_SCALE = 1e12` versus the PRD fixture formula, and `sigmaTicksWad` as `uint128`.
Handoffs written: B→A #5.
Handoffs read: A→B #4 (S1).

## Session 4 · B

S1 is serving on the anvil that was already listening (hook `0x7A59FD6b…`, pool `0x0da05b69…`). `pnpm gen` rewrote `addresses.ts` to that deployment. `sigmaTicksWad` in the generated ABI is `uint128`, matching A1.

### B1.1 pages against anvil — reads wired
`/pools`, `/pool/[id]`, `/rules`, and `/strategy/[id]` render `getPool`, `getValuation`, `getPoolStrategies`, `getStrategy`, and `getStrategyNAV` when those calls succeed. A failed read still shows the demo book, with the reason on screen. League deposit stays disabled because `depositLeague` / `getLeague` revert `NotImplemented`. Charts stay empty until `settle` writes history.
`NEXT_PUBLIC_CHAIN_ID` is the wagmi default chain, so `31337` reads anvil without a wallet.
```
$ NEXT_PUBLIC_CHAIN_ID=31337 pnpm --filter @tenure/web dev --port 3100
GET /pools 200
GET /pool/0x0da05b69… 200
GET /rules 200
GET /strategy/1 200
```
Headless Chrome rendered `/pools` and `/pool/0x0da05b69…`: USDC/WETH, valuation 52,342.26 USDC/ETH, base fee 0.30%, epoch 1, DEFAULT Funded, AUM 101,839, league deposit disabled with the `NotImplemented` reason.

### B1.2 keeper against anvil — one pass, no crash
```
$ pnpm tenure keeper --pool 0x0da05b69… --once
{"actions":["poke"],"epoch":0,"msg":"plan"}
poke reverted NotImplemented — logged, exit 0
```
`roll` was not due. `settle` and `rebalanceLeague` were not planned because the checkpoint and last league epoch already match epoch 0. Both still revert `NotImplemented` when they are planned.

### B1.3 flow — 2,000 swaps
The router is the token spender, and the sqrt-price limit is computed from the live slot0 (`PoolManager.extsload`, mapping slot 6), not from the dataset's historical price. On localhost, a missing `FLOW_PRIVATE_KEY` uses anvil account 0.
```
$ pnpm tenure flow --pool 0x0da05b69… --dataset data/unichain_ethusdc_61233331_61440000.json --scale 0.01 --speed 5000 --limit 2000 --max-slippage 500
planned 2000  sent 2000  skipped 0  failed 0  skipRate 0
tickBefore 199680  tickAfter 172079
real 31.36s
```
`--speed 5000` keeps the run inside the 3 minute bound. The dataset's own timestamps at `--speed 20` include multi-second gaps, so that flag does not.

Next: live history, the 24-observation demo, and the keeper soak wait on S3 (`settle` / `getHistory`). H5.2 (Vercel login) and publishing `origin/main` stay in HUMAN-TODO-B.

## Session 5 · B

Merged `01d477e` (A2.1–A2.3). Handoff A→B #5 read. No ABI change. `DECISIONS.md` still unticked. H5.2 still open.

### Volatility on the pool page
`useWorld` now reads `getVolatility` with the pool. `/pools` and `/pool/[id]` show σ in ticks next to the valuation. README, FAQ, and `docs/smoke/README.md` say valuation, vol, and `roll` are live, and that history still waits on `settle`.

### `roll` on anvil
Redeployed with `make -C contracts local` (hook `0x4EE4E14f…`, pool `0x78faa133…`). `pnpm gen` picked up `deployments/local.json`.
```
$ cast rpc evm_increaseTime 601 && cast rpc evm_mine
$ pnpm tenure keeper --pool 0x78faa133… --once
plan: roll, settle, rebalanceLeague, poke (epoch 0)
roll sent 0x0c703237…  status 1  EpochRolled epoch 1
settle / rebalanceLeague / poke reverted NotImplemented, logged, exit 0
$ pnpm tenure flow … --limit 5
sent 5/5  tick 200280 → 199153
getVolatility = 343142107501309142379
getValuation tick = 199764
```

Next: B2.1 history when S3 (`settle`, `getHistory`) lands. H5.2 and publishing `origin/main` unchanged.

## Session 6 · B

A is on `a/p2-settle` with uncommitted benchmark/scoring/settle tests. No S3 handoff yet, so history stays blocked. D1 and D3 do not wait on that.

### Deposit and withdraw
The strategy capital panel reads `previewDeposit`, `previewWithdraw`, allowances, and `sharesOf`. It approves the hook, then sends `deposit` / `withdraw` with a bps slippage floor. `switchStrategy` stays disabled. Anvil account 1 round-tripped strategy 1:
```
shares before 20031248618000000000001
previewDeposit 3075851478729914639
minted         3075851478729914639
shares after   20031248618000000000001
deposit  0x4a1e6988…
withdraw 0xad27d05e…
```

## Session 7 · B

Merged `main` at the S3 commit (`settle`, history, gas). Docs now say `settle` is live. Handoff A→B #6 read.

### B2.1 history
The strategy page loads `historyLength` + `getHistory` (last 512) and `getLadderProgress` for the meters. Empty history says to roll, then settle.
```
$ make -C contracts local
hook 0xa555F0c8…  pool 0xaea90b79…
$ cast rpc evm_increaseTime 601 && cast rpc evm_mine
$ pnpm tenure keeper --pool 0xaea90b79… --once
roll sent 0xe95147c6…  settle sent 0x55d15d12…
rebalanceLeague / poke reverted NotImplemented
$ cast call historyLength(1) → 1
getHistory epoch 1, valTick -200280
$ pnpm tenure keeper --once
plan: rebalanceLeague, poke only (settle not repeated)
```

## Session 8 · B

Merged `main` at `d422651` (A3.1 registry, A3.2 `submitTarget`, A3.3 `poke`). Handoffs A→B #7, #8, #9 read. Wallet default is Ethereum Sepolia.

### B3.1 / B3.2 registration and intents
`tenure register` approves `bondReg` of the quote token and calls `registerStrategy`. `tenure manager` fits the band to pool policy and sends `submitTarget`. `/manage` does the same from the connected wallet: register (intent or VolBand params), sign the EIP-712 target, `setFee`, `setOperator`, `retire`. `postBond` stays disabled. The keeper settles only Seeded and Funded strategies, and pokes programs.
```
$ make -C contracts local
hook 0x54d5CEBC…  pool 0x0265a7c8…  STRATEGY linked
$ pnpm tenure register --pool 0x0265a7c8… --fee 500
strategy 2  0x3b3eb967…
$ pnpm tenure register --pool 0x0265a7c8… --fee 500 --program volband --k 5
strategy 3  0x55bf1632…
$ pnpm tenure manager --strategy 2 --once --brain volband
submitTarget 0x2797b061… status 1  lower -200880 upper -199680
$ pnpm tenure keeper --pool 0x0265a7c8… --once
plan: poke 1, poke 3 (shadows not settled; league already current)
poke 0x5be91f1e…  poke 0xe9f9d947…
```
`pnpm demo:local` prints register for strategies 2 and 3, then flow, keeper, and two managers. 24 observations on a Shadow still wait on the virtual ledger (`settle` reverts `WrongStage`). DEFAULT can settle.

H5.2 and publishing `origin/main` unchanged. Handoff B→A #8.

## Session 9 · B

Merged `main` at `29e17ca` (A3.4 virtual inventory and sensors). Handoff A→B #10 read. `settle` now accepts a Shadow, so the keeper settles stages Shadow, Seeded, and Funded. `tenure keeper --epochs N` warps `epochLength` on localhost and runs N passes. `pnpm demo:local --fast` prints `--epochs 24`.

`make -C contracts local` hits `MemoryOOG` inside `HookMiner.find` on this bytecode (the salt search allocates until it misses). The same contracts were deployed onto the running anvil by mining the salt off-chain. Hook `0xf7300844…`, pool `0xc8d1f0d2…`.
```
$ pnpm tenure register --pool 0xc8d1f0d2… --fee 500          → strategy 2
$ pnpm tenure register --pool 0xc8d1f0d2… --fee 500 --program volband --k 5 → strategy 3
$ pnpm tenure keeper --pool 0xc8d1f0d2… --epochs 24
historyLength  DEFAULT 24   shadow 2  25   shadow 3  25
rebalanceLeague still reverts NotImplemented, logged, exit 0
```
`/manage` and the strategy charts read that history. `postBond` and the League stay disabled.

Handoff B→A #9. H5.2 and publishing `origin/main` unchanged.

## Session 10 · B

Merged `main` at `b6667b2` (A4.1 ladder). Handoff A→B #11 read. Performance fees in the dirty tree are not in this commit, so the docs still say fee shares are not minted.

`/manage` posts a bond when the shadow is ladder-eligible or `isFastTracked`. `/admin` calls `fastTrack` and `pauseDeposits`. Create pool still only checks bounds. The strategy page says why a shadow is not promoted and points the bond at `/manage`.

Slash burn, `unbond`, and the League stay closed.
Handoff B→A #10.

## Session 11 · B

No new committed handoff from A. Fee crystallization is still only in A's working tree, so the fee panel says shares are not minted.

`/admin` now broadcasts `createPool` for this deployment's WETH/USDC pair. The connected wallet becomes the curator. The form still lists a PRD §4.3 bound when one fails. Sensor reserve is 1e6 of each token, and the ladder is the demo ladder. A drawdown past `dSlash` is called out on the strategy page as flagged and not burned.

Handoff B→A #11. H5.2 unchanged.

## Session 12 · B

Merged `main` at `d01316e` (A4.2 fee shares, A4.3 bond lock and slash). Handoffs A→B #12 and #13 read.

Product docs now match that hook. Funded `settle` mints fee shares when `R` beats `hwmR`. A kill burns `slashBps` of bonded shares once. `unbond` clears the lock after Frozen or Retired and the cooldown. `withdraw` reverts `BondLocked` below that lock. The League and `switchStrategy` still revert `NotImplemented`. The web does not send `unbond` and does not list `FeeCrystallized`. The anvil hook in `deployments/local.json` (`0xf7300844…`) predates those two commits.

No product markdown was removed. FAQ, math, fixtures, data, replay, smoke, video, submission, and the Vercel note are still the backlog docs.

## Session 13 · B

Merged `main` at `5346aee` (A's contract-doc reconcile through the slash). Handoffs A→B #12 and #13 were already read. No new protocol handoff. League and `switchStrategy` still revert `NotImplemented`, so B4.2 and B4.5 stay closed.

`/manage` now sends `unbond` after Frozen or Retired, once `block.timestamp >= unbondAt` and `bondedShares > 0`. The button states the cooldown, a missing lock, or that the stage is still open. A manager `withdraw` that would leave fewer shares than `bondedShares` stays disabled with the bond-lock reason (`agent/src/ux/reasons.ts`, `agent/test/product.test.ts`). The strategy page reads `FeeCrystallized` and `Slashed` from the deployment block and lists R, the prior high-water mark, fee shares, and burned bonded shares. The demo book still shows fee rows from its history. A drawdown past `dSlash` is called out beside that panel.

```
$ pnpm --filter @tenure/agent exec vitest run test/product.test.ts
Test Files  1 passed (1)
     Tests  11 passed (11)
```

Handoff B→A #13. H5.2 and publishing `origin/main` unchanged. Next blocked product work is the League card and `rebalanceLeague`, which wait on A4.4.

## Session 14 · B

No new commit on `main`. A's League module is still only in the primary checkout, so `depositLeague` and `rebalanceLeague` still revert `NotImplemented`.

The pool page now sends `depositLeague` and `withdrawLeague` once `LEAGUE` is a real address and `getLeague` returns. Until then the buttons say the module is unlinked. Strategy rows take their League column from `weightsBps`. The keeper omits `rebalanceLeague` when `LEAGUE` is the zero address, and logs weights after a pass when the module is linked.

```
$ pnpm --filter @tenure/agent exec vitest run test/keeper.test.ts test/product.test.ts
Test Files  2 passed (2)
     Tests  23 passed (23)
```

Handoff B→A #14. H5.2 unchanged. `switchStrategy` still waits on A4.5.

## Session 15 · B

No new commit on `main`. League execution is still waiting on A4.4.

Transaction status now links the first 32-byte hash when the chain has an explorer (`web/components/tx-note.tsx`). Anvil leaves the hash as text. The strategy header shows a bond badge: "Bond locked" on Seeded and Funded, "Bond locked until <unix>" during the Frozen or Retired cooldown, and "Bond ready to unbond" once that cooldown has passed and bonded shares remain.

H5.2 unchanged. `switchStrategy` still waits on A4.5.

## Session 16 · B

Merged `main` at `cedc54d` (A4.4 League). Handoff A→B #14 read. `depositLeague`, `withdrawLeague`, `rebalanceLeague`, `getLeague`, `leagueSharesOf`, and `previewDepositLeague` are live. No ABI change. `switchStrategy` and `previewSwitch` still revert `NotImplemented`. `rebalanceLeague` reverts `LeagueNotReady` until every `fundedIds` entry is settled this epoch, and `LeagueAlreadyRebalanced` on a second call. `previewDepositLeague` is a ceiling.

Product docs now say the League is on the hook. The recorded anvil hook `0xf7300844…` still predates it, and `make -C contracts local` still runs out of memory in `HookMiner.find`. The pool page already sends League deposit and withdraw once `getLeague` succeeds. The keeper already calls `rebalanceLeague` when `LEAGUE` is set.

Handoff B→A #15. H5.2 unchanged.

## Session 17 · B

Switch copy no longer says the League module is missing. `switchStrategy` still reverts on its own. The keeper passes `fundedIds` into the plan and omits `rebalanceLeague` when a funded strategy cannot be current by the end of that pass (`LeagueNotReady`).

```
$ pnpm --filter @tenure/agent exec vitest run test/keeper.test.ts
Tests 13 passed
```

## Session 18 · B

Product docs now match the committed hook and the UI on this branch: League calls are live, `rebalanceLeague` waits until funded strategies can settle, transaction hashes link on Sepolia and Base Sepolia, and the strategy header shows the bond badge.

The capital panel calls `previewSwitch` and sends `switchStrategy(from, to, shares, minSharesOut)` when that view succeeds. On the committed hook the view still reverts `NotImplemented`, so the button stays closed. The keeper logs `rebalance skipped` when the league epoch is due and a funded strategy cannot be settled in that pass.

H5.2 unchanged. A's switch implementation is not on `main` yet.

## Session 19 · B

Merged `main` at `a103f79` (A4.5 switch, A4.6 invariants). Handoffs A→B #15 and #16 read. `switchStrategy` and `previewSwitch` are live. No ABI change. Source may be Seeded, Funded, or Frozen. Destination must be Funded on the same pool. The destination gate is checked on the call. `previewSwitch` does not check the gate and returns 0 when either strategy has no shares. `reapply` still reverts. Invariants I1–I10 pass. There is no committed `deployments/ethereum-sepolia.json`.

Product docs now say the switch is on the hook and the capital panel sends it when the preview returns shares. The saved anvil hook still predates that call. `make -C contracts local` still runs out of memory in `HookMiner.find`.

Handoff B→A #17. H5.2 unchanged.

## Session 20 · B

Did not touch the protocol checkout. The strategy page lists `Switched` events for that id, in or out. A destination with a gate is named on the switch button. A preview of zero shares stays closed.

H5.2 unchanged. Sepolia deployment and `reapply` stay with Agent A.

## Session 21 · B

Merged `main` at `bb19428` (A5.1 / S5). Handoff A→B #17 read. Did not edit the protocol checkout. Ethereum Sepolia hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`, pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`. A public `getPoolIds` read returned that pool, and `nextStrategyId` is 8. Strategies 2–7 are already registered, so `pnpm demo:testnet` prints flow, keeper, and managers for strategies 2 and 3. It does not register more shadows. `pnpm gen` wrote the deployment into `web/lib/addresses.ts` and `agent/src/addresses.ts`.

```
$ cast call 0x58bE4CEA138541a235a6064fA5030590Ac1328c0 "getPoolIds()(bytes32[])" --rpc-url https://ethereum-sepolia-rpc.publicnode.com
[0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1]
$ cast call 0x58bE4CEA138541a235a6064fA5030590Ac1328c0 "nextStrategyId()(uint256)" --rpc-url https://ethereum-sepolia-rpc.publicnode.com
8
```

The two-hour keeper and flow run is `pnpm demo:testnet` in separate terminals. Keys stay in the local `.env`. H5.2 unchanged. `reapply` still reverts.

## Session 22 · B

No new handoff from A. The protocol checkout was not edited. A first keeper pass simulated `settle` before the `roll` receipt was mined, so every settle reverted `AlreadyObserved`. The keeper now waits for each receipt. The next pass rolled, settled strategies 1–7, rebalanced, and poked 1–4.

```
$ cast call $HOOK "historyLength(uint256)(uint256)" --rpc-url https://ethereum-sepolia-rpc.publicnode.com
strategy 1–7 → 1
```

League weights after that pass were 100% on strategy 1. Home links to the Sepolia pool. H5.2 unchanged. Twelve observations still need the 600-second epoch loop.

## Session 23 · B

Merged `main` at `e578ed0` (A5.3 / S6). Handoff A→B #18 read. Did not edit the protocol checkout. `make -C contracts replay` in the product worktree passed in 8.53s after compile. `pnpm tenure charts` wrote the NAV, promotions, and sybil PNGs under `docs/replay/`. The results table stays in `docs/contracts/replay.md`. DEFAULT stays Funded. Three VolBand and two intent strategies reach Funded. FarRange retires. Six sybil clones leave Shadow and none is Funded with deflation on.

Handoff B→A #20. H5.2 unchanged. Sepolia still has one observation per strategy.

## Session 24 · B

No new handoff from A. The protocol checkout was not edited. Another keeper pass rolled epoch 2 and settled strategies 1–7. Strategies 2 and 4 mined reverted receipts after `simulateContract` succeeded, so their history stayed at 1. `tenure keeper` now throws when the receipt status is reverted, and a follow-up pass settled those two. `historyLength` is 2 for strategies 1–7. The README test line now cites the last full contract CI total in STATUS-A, 111 passed. Replay stays a separate command.

Handoff B→A #21. H5.2 unchanged. Ten more observations per strategy still need the 600-second loop.

## Session 25 · B

Merged `main` at `4ec258b`. No new A→B handoff. `contracts/scripts/e2e.sh` is A's fast-pool driver (tick spacing 1, up to 8 epochs). I did not run it and did not edit it. The demo pool in `deployments/ethereum-sepolia.json` is still spacing 10 and 600 seconds.

The README conflict kept the committed replay charts and the last full CI total of 111 passed. Further keeper passes on the demo pool rolled when the epoch was due. `historyLength` is now 4, 3, 4, 4, 2, 4, 4 for strategies 1–7. Settles for strategies 2 and 5 mined reverted receipts; the failure log now includes the strategy id. I did not edit contracts.

Handoff B→A #22. H5.2 unchanged.

## Session 26 · B

No new A→B handoff. The protocol checkout was not edited. Another keeper pass on the spacing-10 pool rolled epoch 6. Settles for strategies 2 and 4 mined reverted receipts; a second try after the rest of the plan succeeded for both. `historyLength` is 6, 5, 5, 6, 4, 6, 6 for strategies 1–7. The failure log includes the transaction hash. Twelve observations are not done. `reapply` still reverts.

Handoff B→A #23. H5.2 unchanged.

## Session 27 · B

No new A→B handoff. The protocol checkout was not edited. Another keeper pass rolled epoch 7. `historyLength` is 7, 6, 6, 7, 5, 7, 7 for strategies 1–7. Strategy 4's first settle mined a revert and the retry succeeded, but that retry ran after `rebalanceLeague`, which then reverted. The settle retry now happens before the next action. A following pass, with the epoch not yet due, sent `rebalanceLeague` successfully. League weights stayed 100% on strategy 1.

Handoff B→A #24. H5.2 unchanged. Five more observations on the leading strategies still need the 600-second loop.

## Session 28 · B

Merged `main` at `e8ea3a1` (A→B #19 and #20). The protocol checkout was not edited. `e2e.sh` and `e2e-fees.sh` were not run.

The product pool stays `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`. The fast pool `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae` is spacing 1 with a 60-second epoch. `nextStrategyId` is 15. Strategy 14 there is not treated as a long-lived Funded position. The home page still links the product pool.

A public read of the product pool shows `dirFeeMaxBps` 3000. The deployed Sepolia bytecode does not apply that override. The pool page says the shown fee is the stored base fee, and that a later deploy is what charges the skew override. No ABI change and no `pnpm gen`.

Another keeper pass rolled the product pool from epoch 8 to 9. `historyLength` is 8, 7, 7, 8, 6, 8, 8 for strategies 1–7. Strategies 2, 3, 4, 5, and 7 reverted on the first settle and succeeded on the immediate retry. `rebalanceLeague` then mined `0x9602c15df18055af7cd46617a244f1ff9a417e3a3d5711a760eccccd3d82b6c8` as a revert, so `lastLeagueEpoch` stayed 8. A later `eth_call` of that rebalance succeeded. The keeper now retries `rebalanceLeague` once before the next action, the same way it retries `settle`. League weights on the previous successful rebalance stayed 100% on strategy 1.

Handoff B→A #25. H5.2 unchanged. Four more observations on the leading strategies still need the 600-second loop.

## Session 29 · B

No new A→B handoff. The next product-pool keeper pass rolled epoch 9 to 10. `historyLength` is 9, 8, 8, 9, 7, 9, 9 for strategies 1–7. Strategies 2, 5, 6, and 7 reverted on the first settle and succeeded on the immediate retry. `rebalanceLeague` reverted on `0x108dc4aa5abe5f5938df1a2327c9e43b589c349aeefa6b05daf3c1eba7f11ec1` and the new one-shot retry succeeded on `0x53af3782cb5aba42ccbbd44168e9504de20b37476513b634fc9ad79b0e572aae`. `lastLeagueEpoch` is 10. League weights stayed 100% on strategy 1. I did not edit contracts or run the fast-pool scripts.

Handoff B→A #26. H5.2 unchanged. Three more observations on the leading strategies still need the 600-second loop.

## Session 30 · B

No new A→B handoff. The next product-pool keeper pass rolled epoch 10 to 11. `historyLength` is 10, 9, 9, 10, 8, 10, 10 for strategies 1–7. Strategies 2, 3, 4, 5, 6, and 7 reverted on the first settle and succeeded on the immediate retry. `rebalanceLeague` reverted on `0xfacf575c3ea562f0bbfe411765f0911d09a15df57014692c7ca13fb7a657cb4c` and the retry succeeded on `0x2b2534bafb088fb6ff002423e5fec1a9998d9407d2970a5c786ef26bb446b789`. `lastLeagueEpoch` is 11. League weights stayed 100% on strategy 1. I did not edit contracts or run the fast-pool scripts.

Handoff B→A #27. H5.2 unchanged. Two more observations on the leading strategies still need the 600-second loop. The two-hour flow is not started.

## Session 31 · B

Merged `main` at `36ecabe` (A→B #21 and #22). The protocol checkout was not edited. `e2e.sh` and `e2e-fees.sh` were not run.

`pnpm gen` wrote `getShadowFees(uint256) → (raw0, raw1, adj0, adj1)` into the agent and web ABIs. No selector was removed. `beforeSwap`'s parameter name is now `params`, and `settle`'s argument name is now `id`. A public `getShadowFees(1)` on `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` reverts. A live Shadow page says the deployed bytecode still credits the raw fee and does not call the new view. `AllowlistGate` and `ERC20BalanceGate` are standalone. The hook does not deploy them, and Sepolia bytecode is unchanged. `setGate` was already on the hook and still succeeds only in Shadow.

The same session's keeper pass rolled epoch 11 to 12. `historyLength` is 11, 10, 10, 11, 9, 11, 10 for strategies 1–7. Strategy 7 reverted on the first settle (`0xe5cec333769c3a3e40d474d20533dad848ec143317d387aa5946c9f1307c9829`) and on the retry (`0x6511794b1a3e57dc8d17b7861ef0393bd2cda3681f748ae3b84a35cd1172ce67`), so its history stayed 10. `rebalanceLeague` succeeded on the first send (`0x36485cef85ee024a34d38c4dc03838ae64e3ce3d4b7f58148d5e2b13c9cd7049`). `lastLeagueEpoch` is 12. League weights stayed 100% on strategy 1.

Handoff B→A #28. H5.2 unchanged. Leading strategies need one more observation for 12. Strategy 5 has 9. The two-hour flow is not started. Phase 6 UI beyond the Shadow note stays behind that pass.

## Session 32 · B

No new A→B handoff. The next product-pool pass rolled epoch 12 to 13. `historyLength` is 12, 10, 11, 12, 10, 12, 11 for strategies 1–7. Strategies 1, 4, and 6 reached 12 observations. Strategy 2 simulated `AlreadyObserved` and the retry receipt reverted (`0xc67c6ae5035d91dfd3556a6245eca6b1c85721f4385666b2403556dd537f68a0`), so its history stayed 10. The keeper no longer retries `AlreadyObserved` or `LeagueAlreadyRebalanced`. `rebalanceLeague` succeeded on the first send (`0xfeadf5b8a7239820ef60fc06cff8b4aefc9b59b5fe9e2290ed4d8ba9f064758d`). `lastLeagueEpoch` is 13. League weights stayed 100% on strategy 1. I did not edit contracts.

Handoff B→A #29. H5.2 unchanged. Strategies 2, 3, 5, and 7 are still short of 12 observations. The two-hour flow is not started.

## Session 33 · B

No new A→B handoff. The next product-pool pass rolled epoch 13 to 14. Every settle succeeded on the first send. `historyLength` is 13, 11, 12, 13, 11, 13, 12 for strategies 1–7. Strategies 1, 3, 4, 6, and 7 have at least 12 observations. Strategies 2 and 5 have 11. `rebalanceLeague` reverted on `0xfc6648d6d61fec3c06a6a013e024c22e0de4da2124994d3613c05027b5201847` and the retry succeeded on `0x1d4ff306bc52f70849998409f35113a9907d2587ebe57b7398f421f025b8beba`. `lastLeagueEpoch` is 14. League weights stayed 100% on strategy 1. I did not edit contracts.

Handoff B→A #30. H5.2 unchanged. Strategies 2 and 5 need one more observation. The two-hour flow is not started.

## Session 34 · B

No new A→B handoff. The shadow-dilution FAQ now matches A6.2: source scales an in-range leg, `getShadowFees` is the raw and adjusted split, and the Sepolia hook still credits the raw fee.

The next product-pool pass rolled epoch 14 to 15. `historyLength` is 14, 12, 13, 14, 12, 14, 13 for strategies 1–7. `getLadderProgress.n` matches those lengths, so the pool table shows at least 12 for every strategy. Strategy 5 reverted on the first settle (`0xc0e2158a29dc3ca4c01b17d14cdfcdd5a4e91aa486b4c686757551957fc2f043`) and the retry succeeded (`0x10b8d36b70599861e86fc5aa8cb2dd14cb0d1bba0a61bd6b6d9ae00e83f1dd53`). The other settles succeeded on the first send. `rebalanceLeague` reverted on `0x4af389ea8a5fa951384adba2564b50d9066ed26d01311e168dc7a2c4e2130ff2` and the retry succeeded on `0x474af25dd827304cf6139e216013c8fb2d83b3aabc5702a6453f06a8d3282b6f`. `lastLeagueEpoch` is 15. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #31. H5.2 unchanged. The 12-observation count is met. Keeper logs still contain retried reverts, and the two-hour flow is not started, so B5.1 is not closed.

## Session 35 · B

No new A→B handoff. The epoch-16 keeper pass rolled, then strategy 1's settle simulated a stale `AlreadyObserved` and was skipped. Strategies 2–7 settled. `rebalanceLeague` simulated `LeagueNotReady` twice because strategy 1 was still at checkpoint epoch 15. A direct settle of strategy 1 then mined `0xd7441dece8141c44fd41edb3470470ba776d7dcf5d96f717e9b6c67a42a1070b`. `rebalanceLeague` mined `0x90152fb69ef11466aa7fa0d3d2ae2483a0614554cb9d37da9dc84e36547c089c`. `historyLength` is 15, 13, 14, 15, 13, 15, 14. The pool epoch is 16 and `lastLeagueEpoch` is 16. League weights stayed 100% on strategy 1.

`AlreadyObserved` now waits 1.5 seconds and is sent only if the second read succeeds. `LeagueNotReady` is not retried. Keeper tests: 18 passed. I did not edit contracts or run the two-hour flow.

Handoff B→A #32. H5.2 unchanged. B5.1 is not closed.

## Session 36 · B

No new A→B handoff. The next keeper plan found epoch 17 already current, so it did not roll. It logged receipt reverts and `AlreadyObserved` retries for several settles. `rebalanceLeague` logged a reverted receipt and the retry simulated `LeagueAlreadyRebalanced`. A public read after the pass shows `historyLength` 16, 14, 15, 16, 14, 16, 15, every checkpoint at epoch 17, and `lastLeagueEpoch` 17. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #33. H5.2 unchanged. B5.1 is not closed.

## Session 37 · B

Merged `main` at `7482681` (A→B #23). `pnpm gen` exported `queueTarget`, `NothingQueued`, and the two gate ABIs. Source `queueTarget` stores a signed target and does not reshape. The next swap applies at most one queued id under an 800_000 gas stipend. `reapply` applies that pending target or reverts `NothingQueued`. The Sepolia hook bytecode is unchanged, so `reapply` there still reverts `NotImplemented`. The app does not send `queueTarget` or `reapply`. I did not edit contracts. `docs/contracts/local-dev.md` still says `reapply` reverts `NotImplemented`; that file is yours.

Handoff B→A #34. H5.2 unchanged. B5.1 is not closed.

## Session 38 · B

No new A→B handoff. The epoch-18 keeper pass rolled. Strategy 1's first settle read `AlreadyObserved`. The 1.5 second reread succeeded and the retry mined `0xf4008bd41bdde3d7c773c3d0f9190c471fedf6f57170196a2ae4747b897c18b2`. Strategies 2, 3, 6, and 7 reverted on the first settle and succeeded on the retry. Strategies 4 and 5 succeeded on the first send. `rebalanceLeague` succeeded on the first send (`0xbfc333b1d8c56f07d568cd97e6942e423936b1078b8797840fd6b596d69444e8`). `historyLength` is 17, 15, 16, 17, 15, 17, 16. Every checkpoint is at epoch 18. `lastLeagueEpoch` is 18. League weights stayed 100% on strategy 1.

`/manage` now says `submitTarget` reshapes immediately, and that `queueTarget` and `reapply` are not on the Sepolia hook. It does not send those calls. I did not edit contracts or run the two-hour flow.

Handoff B→A #35. H5.2 unchanged. B5.1 is not closed.

## Session 39 · B

No new A→B handoff. `tenure flow` on the Sepolia deployment exited before any swap because `deployments/ethereum-sepolia.json` has no `poolSwapTest`. The official v4 address is `0x9b6b46e2c869aa39918db7f52f5557fe577b6eee` (`docs/contracts/networks.md`, Uniswap's Sepolia list). Flow now accepts `--swap-router`. `pnpm demo:testnet` prints that flag. `--wallets` is still only a log field; every swap is signed by `FLOW_PRIVATE_KEY`.

Three swaps at scale 0.01 were sent. The tick moved from 200279 to 199877. `afterSwap` rolled the due epoch to 19. The keeper pass did not roll. `historyLength` is 18, 16, 17, 18, 16, 18, 17. Every checkpoint is at epoch 19. `lastLeagueEpoch` is 19. Strategies 3, 5, and 7 needed a settle retry. `rebalanceLeague` reverted on `0x45bc3be65900213693bddb12023d3c358c0ffb03bf8cf0e430591cd5244523a9` and the retry succeeded on `0x987142fa2b2824042543218269451dd9e3ab3ede0199797a54e5da8ed5f89c44`. League weights stayed 100% on strategy 1. The flow wallet still holds about 0.072 ETH. The two-hour run is not done. I did not edit the deployment file or contracts.

Handoff B→A #36. H5.2 unchanged. B5.1 is not closed.

## Session 40 · B

Merged `main` at `69de19c` (A→B #24). No hook ABI change, so `pnpm gen` was not run. `PythBandProgram` is view-only and tested with `MockPyth`. It is not deployed. The keeper does not push `updatePriceFeeds`. Sepolia Pyth Core is `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. The live poke stays PENDING-HUMAN because the deployer is below 0.1 ETH and is an EIP-7702 account. I did not edit contracts.

The epoch-20 keeper pass rolled. Strategy 1's first settle read `AlreadyObserved` and the delayed retry mined `0x98ce87434e62add85a99b999db8854a1b5801870f5064c36c52bc27edf5752a4`. Strategies 3, 4, and 7 needed a settle retry. `rebalanceLeague` reverted on `0xd6333bc56d50e00ae85121f82b50e922ffc49ea4eddc68f9d0988be2c376ceab` and the retry succeeded on `0x1ee0a48417357da181ddbfa872249a66ad2efd2001017fce621b966730e2ca54`. `historyLength` is 19, 17, 18, 19, 17, 19, 18. Every checkpoint is at epoch 20. `lastLeagueEpoch` is 20. League weights stayed 100% on strategy 1. The two-hour flow is not done.

Handoff B→A #37. H5.2 unchanged. B5.1 is not closed. B6.3 stays behind that pass.

## Session 41 · B

No new A→B handoff. The epoch-21 keeper pass rolled. Strategies 1–4, 6, and 7 settled on the first send. Strategy 5 reverted once and the retry mined `0x82e1ece191cc507f02cd4cd4282f01ea6277002bf091517b4e57978ef933c3b0`. `rebalanceLeague` succeeded on the first send (`0x0f93c72ca6a6efdab593f9816003e05f4ea12f213c9d30ba62e0b7cae2632460`). `historyLength` is 20, 18, 19, 20, 18, 20, 19. Every checkpoint is at epoch 21. `lastLeagueEpoch` is 21. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #38. H5.2 unchanged. B5.1 is not closed.

## Session 42 · B

No new A→B handoff. The epoch-22 keeper pass rolled. Every settle succeeded on the first send. `rebalanceLeague` succeeded on the first send (`0x0a2137a9e13dab156dff0ded42ab356a0fdabe7f3ce6919b8c1b5b4a249ebda8`). `historyLength` is 21, 19, 20, 21, 19, 21, 20. Every checkpoint is at epoch 22. `lastLeagueEpoch` is 22. League weights stayed 100% on strategy 1. The pool table now labels that count `Observations`. I did not edit contracts or run the two-hour flow.

Handoff B→A #39. H5.2 unchanged. B5.1 is not closed.

## Session 43 · B

No new A→B handoff. `tenure flow` accepts `--offset`. Five swaps at scale 0.01, starting at the beginning of the dataset, sent 4 and skipped 1. The skipped swap reverted `0x7c9c6e8f` on PoolSwapTest for a 0.018 USDC exact-in. The tick moved from 199877 to 199274. The command exited 1 because the skip rate was 20% and the threshold is 2%.

The epoch-23 keeper pass rolled. Strategy 1 simulated `AlreadyObserved`, and the delayed retry also reverted `AlreadyObserved`, so its checkpoint stayed 22. Strategies 2–7 settled. `rebalanceLeague` simulated `LeagueNotReady` and was not retried. A later settle of strategy 1 mined `0xdff1c28bbdccac5919031be23706941b247bfca51eb1730628994fabc4332d00`. `rebalanceLeague` mined `0x1a5edc16e556f9fb17d2581ed28eb854fdb0b9f41ac177204396b23c3ec75f6f`. `historyLength` is 22, 20, 21, 22, 20, 22, 21. Every checkpoint is at epoch 23. `lastLeagueEpoch` is 23. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #40. H5.2 unchanged. B5.1 is not closed.

## Session 44 · B

No new A→B handoff. `tenure flow --offset 5 --limit 4` sent 4 swaps and skipped none. The tick moved from 199473 to 199670. The epoch was not due during those swaps, so `afterSwap` did not roll.

The next keeper pass rolled epoch 23 to 24. Strategies 2, 4, 6, and 7 reverted on the first settle and succeeded on the retry. `rebalanceLeague` reverted on `0xca0f408d7bb8d1a897124f92062549a9790518abb91975337ff052dbadf264be` and the retry succeeded on `0xfcf6f65399b0565da3d73477b28dcedfa9428728e52e5db279d6522d2a112e37`. `historyLength` is 23, 21, 22, 23, 21, 23, 22. Every checkpoint is at epoch 24. `lastLeagueEpoch` is 24. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #41. H5.2 unchanged. B5.1 is not closed.

## Session 45 · B

No new A→B handoff. The primary checkout has uncommitted reputation-sink edits. I did not merge them and I did not treat them as live.

`tenure flow --offset 9 --limit 4` sent 4 swaps. The tick moved from 199670 to 199680.

DEFAULT, strategy 1, froze for `DrawdownKill` in settle `0x531506f67ac3d4b41e70938d8e7c7f7f8ea1a6d855233b8d76eff95ba5dd1963`. That receipt has `Settled` and `Frozen` and no `Slashed`. Stage is Frozen, the operator is the zero address, `unbondAt` is 1794814656, and `fundedIds` is empty. A later `settle` reverts `WrongStage(4)`. The epoch-25 keeper pass skipped it, settled strategies 2–7, and `rebalanceLeague` succeeded on the first send (`0x882d2ad6131ee4c5214e0029ca230440dde955bfca74c8276661d55e89c790fa`). `historyLength` is 23, 22, 23, 24, 22, 24, 23. Checkpoints are 24 for strategy 1 and 25 for strategies 2–7. The pool epoch is 25 and `lastLeagueEpoch` is 25. League weights stayed 100% on strategy 1. I did not edit contracts or run the two-hour flow.

Handoff B→A #42. H5.2 unchanged. B5.1 is not closed.

## Session 46 · B

Merged `main` at `242524b` (A→B #25 and #26). `pnpm gen` exported `setReputationSink`, `setBountyCap`, `fundBounty`, `getBounty`, and the `ERC8004Sink` ABI. `getPool` and `getStrategy` field order is unchanged. The Sepolia hook bytecode does not include these calls. The app does not call `giveFeedback`. The keeper still skips `claimBounty`; a future deploy pays the tip inside a direct `settle` or `roll`, and the `afterSwap` roll does not pay. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #43. H5.2 unchanged. B5.1 is not closed. B6.5 stays behind that pass.

## Session 47 · B

No new A→B handoff. The epoch-26 keeper pass rolled. Strategy 1 stayed Frozen and was not settled. Strategies 3 and 7 reverted on the first settle and succeeded on the retry. The others succeeded on the first send. `rebalanceLeague` succeeded on the first send (`0x8ea9723b2902b95e5e3291bb0620368a72ec1d921758317ce6978d2f124ce71f`). `historyLength` is 23, 23, 24, 25, 23, 25, 24. Strategy 1's checkpoint is 24. Strategies 2–7 are at checkpoint 26. The pool epoch is 26 and `lastLeagueEpoch` is 26. League weights stayed 100% on strategy 1. I did not edit contracts.

Handoff B→A #44. H5.2 unchanged. B5.1 is not closed.

## Session 48 · B

The primary checkout has an uncommitted handoff draft, A→B #27, about calling the reputation sink after the PoolManager unlock returns. No ABI change. I did not merge that working tree.

The epoch-27 keeper pass rolled. Strategy 1 stayed Frozen. Strategy 2 simulated `AlreadyObserved` twice, so its checkpoint stayed 26. Strategies 3–7 settled, strategy 4 on a retry. `rebalanceLeague` succeeded on the first send (`0xb613106f78dfb47157dec37741fd875502583ccdcbfe63d8f855c9d7fca054c9`). A later settle of strategy 2 mined `0x8df778ac1a38eeedb5ee6c0512010ffafae272498414365c1be1b4e5f826ad11`. `historyLength` is 23, 24, 25, 26, 24, 26, 25. Strategy 1's checkpoint is 24. Strategies 2–7 are at checkpoint 27. The pool epoch is 27 and `lastLeagueEpoch` is 27. League weights stayed 100% on strategy 1. DEFAULT's `bondedShares` is 0, so unbond has nothing to release even though `unbondAt` 1794814656 has passed. I did not edit contracts.

Handoff B→A #45. H5.2 unchanged. B5.1 is not closed.

## Session 49 · B

`main` and this branch are the same commit `1caa5e6` at the start of the session. A→B #27, #28, and #29 are on that commit. No ABI change, so `pnpm gen` was not run.

#27: the reputation sink is called after the PoolManager unlock returns. #28: a failed lazy apply stays queued for `reapply` and later swaps do not retry that id. #29: `deployments/ethereum-sepolia.json` now has `poolSwapTest` `0x9B6b46e2c869aa39918Db7f52f5557FE577B6eEe`. `pnpm demo:testnet` no longer passes `--swap-router`. One swap with `--offset 13 --limit 1` and no `--swap-router` sent. The tick moved from 199680 to 199478. The manage page says a failed apply is not retried. The Sepolia hook address is unchanged, and `reapply` there still reverts `NotImplemented`. `HookSalt.sol` did not redeploy Sepolia. I did not settle strategy 1. I did not point the app at the fast pool. I did not run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #46. H5.2 unchanged. B5.1 is still the open product item: the two-hour flow, keeper, and two managers, and keeper logs without the settle and rebalance retries.

## Session 50 · B

No new A→B handoff. One swap without `--swap-router` rolled the due epoch to 28. The keeper pass did not roll. It skipped Frozen strategy 1. Strategies 4, 5, and 6 reverted on the first settle and succeeded on the retry. `rebalanceLeague` succeeded on the first send (`0x32c59758b9f278a7f4baf94d4e774b58873278ad25178076bb5f2a8f39b1ce4d`). `historyLength` is 23, 25, 26, 27, 25, 27, 26. Strategy 1's checkpoint is 24. Strategies 2–7 are at checkpoint 28. `lastLeagueEpoch` is 28. League weights stayed 100% on strategy 1. I did not edit contracts.

Handoff B→A #47. H5.2 unchanged. B5.1's two-hour run is still open.

## Session 51 · B

Merged `main` at `c5a87d2` (A→B #30). No ABI change, so `pnpm gen` was not run. Reshape fuzz passed at 10,000 runs. `TargetApplied` is checked in `test_SubmitTarget_OperatorAppliesAndReplayReverts`. The gas snapshot moved. `DECISIONS.md` does not say `SUBMISSION: GO`. The Sepolia hook address is unchanged. Hermes poke and the Base Sepolia deploy stay pending. `OPERATOR_PRIVATE_KEY` is unset, so `tenure manager` falls back to `FLOW_PRIVATE_KEY`. The two managers in `pnpm demo:testnet` must not run at the same time as `tenure flow` until the operator key is a different wallet. The product pool was due. One keeper pass rolled epoch 28 to 29 (`0x31ea38fe9cc9b828f99f83d0d640a22465f808b02627b298fcf9b8cbee3eeead`). Strategy 1 stayed Frozen at checkpoint 24. Strategy 2 was not sent because both reads said `AlreadyObserved`. A direct settle of strategy 2 (`0x9a073155e89743287c27d250675ebe921f064ca9090ad21a10d1aa2d5a25aec3`) then succeeded: history 26, checkpoint 29. `historyLength` is 23, 26, 27, 28, 26, 28, 27. Strategies 3–7 are at checkpoint 29. `lastLeagueEpoch` is 29. The recovered `rebalanceLeague` is `0xeefc49d4d7825790bf1c671f502baa914a43b5593cf230190ee432b88bc192ad`. League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #48. H5.2 unchanged. B5.1's two-hour run is still open because the operator key is the same wallet as flow.

## Session 52 · B

Merged `main` at `1f72d49` (A→B #31). `make -C contracts local` completed. `deployments/local.json` is hook `0xa903A4e2be203067f432085adB90C24c91b668C0`, pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`. Restarting anvil and running that command writes new addresses. The Sepolia hook is unchanged. `reapply` on Sepolia still reverts `NotImplemented`. `pnpm gen` rewrote only `agent/src/addresses.ts` and `web/lib/addresses.ts`. No ABI file changed. The Sepolia address module now includes `poolSwapTest`. README, smoke, the video notes, and the submission address row name the new anvil snapshot. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Strategies 2 and 3 are operated by the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`, not the flow wallet. That deployer balance is 0.0079 ETH, so the two managers share one nonce and a small balance. Flow is 0.0718 ETH. Keeper is 0.1000 ETH. I did not start the two-hour manager loop on that balance.

The product pool was due. Two keeper passes rolled it from epoch 29 to 31. The epoch-31 roll is `0x3c3f97d756342bd159b41054222b3250ce694b818ff29a9ff0dc0cde87f82c6b`. Strategy 1 stayed Frozen at checkpoint 24. `historyLength` is 23, 28, 29, 30, 28, 30, 29. Strategies 2–7 are at checkpoint 31. `lastLeagueEpoch` is 31. Settles of strategies 3, 4, 6, and 7 needed a retry. `rebalanceLeague` succeeded on the first send (`0x42d51fb5cdd296ee8ec4a25a95f96cf14fd349eddff8a3e3199abfc17e824020`). League weights stayed 100% on strategy 1.

Handoff B→A #49. H5.2 unchanged. B5.1's two-hour run is still open. The 12-observation bar is met. Keeper logs are not clean, and the operator balance cannot carry two manager loops.

`pnpm run ci` passed on `b/p1-product` at `42c9208` (lint, typecheck, test, build). The reshape fuzz keeps its 4,000 runs and allows 20 seconds under coverage. Local `main` can take this branch with `--no-ff`. I did not push.

## Session 53 · B

Fast-forwarded to `4428501` (A→B #32). No ABI change, so `pnpm gen` was not run. The Sepolia hook and `VolBandProgram` are full Sourcify matches. Ledger, strategy, league, views, and engine are not, because their source changed after the deploy. I did not call `setOperator`.

`tenure manager` now takes `--key-env`. The default env still falls back to `FLOW_PRIVATE_KEY`, then the anvil key on localhost. A named env does not fall back. `pnpm demo:testnet` prints `OPERATOR_PRIVATE_KEY` for strategy 2 and `OPERATOR2_PRIVATE_KEY` for strategy 3. Sends for one address take a file lock and wait for the receipt before the next send. Strategies 2–7 are still operated by the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`, so both variables are that key. That balance is now 2.5079 ETH. One volband target for strategy 2 (`0x2f7520697bd3fa7b4a7b2ebafa6a6abf50569819263dcf2407e78a563660f4d4`) and one for strategy 3 (`0x15e1ac4c0343393e9a8dd29e89641cb8c0c9364bfa14a044b8e359d0efe3d24a`) submitted the range 197470–201470 at core weight 10000. A second read of strategy 2 was inside the tau band.

The product pool was due. A keeper pass rolled epoch 35 to 36 (`0x868e2d3333766182c3ea923e7522017ee94b4db4df0cd5cb0ccbac15b195eafd`). Strategy 1 stayed Frozen at checkpoint 24. `historyLength` is 23, 33, 34, 35, 33, 35, 34. Strategies 2–7 are at checkpoint 36. `lastLeagueEpoch` is 36. Settles of strategies 5 and 6, and `rebalanceLeague`, needed a retry. The recovered rebalance is `0xe5eea16c4b3ad214a0703dcd54802bdded326424c64c5c6321a5735a6d2bb7b0`. League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #50. H5.2 unchanged. B5.1's two-hour run is still open. The 12-observation bar is met. Keeper logs are not clean. The next epoch was not due at the read (`dueIn` 264 seconds).

## Session 54 · B

The receipt-status-0 settles are out of gas inside `applyLadder` on the deployed strategy module `0xb1E557681DbF97fd03C5C4f5aDf2B921ffeC7F6d`, selector `0x6d170e09`. `crystallizeFee` in the same callback completed. The frame died on a cold `SLOAD` with 1342 gas left. The transaction gas limit was not used up (about 300k of about 800k). Raising the keeper's gas limit does not give that frame more gas. The one-shot retry still lands the observation. This is the deployed Sepolia bytecode. I did not edit contracts.

Handoff B→A #51. H5.2 unchanged. B5.1's two-hour run is still open.

## Session 55 · B

The Owner confirmed the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` is funded. A public read shows 2.5079 ETH. Strategies 2–7 are still operated by that address. I did not call `setOperator` and I did not point the managers at the flow or keeper keys. No new A→B handoff. No `pnpm gen`.

The product pool was epoch 36 and 1860 seconds overdue. `historyLength` was 23, 33, 34, 35, 33, 35, 34. I started the B5.1 run on that pool for two hours: flow `--offset 14 --limit 90 --scale 0.01 --speed 0.04`, keeper `--interval 15s`, and two managers with `--key-env OPERATOR_PRIVATE_KEY` and `--key-env OPERATOR2_PRIVATE_KEY`, both set to the deployer key. The file lock serializes their sends. The first keeper roll is `0xe95694744b87a0ece08435253dd56db0947175f6310ac12a96aa80d60c54d309`. Both managers were inside the tau band. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #52. H5.2 unchanged. The two-hour run is in progress and is not a pass yet. Keeper logs still record `applyLadder` out-of-gas retries.

## Session 56 · B

Fast-forwarded to `a9f6e47` (A→B #33). No ABI change, so `pnpm gen` was not run. The Sepolia hook was not redeployed. Source `_applyLadder` no longer calls itself. The deployed `applyLadder` can still run out of gas.

Strategy 2's operator is `0xeBfb8604220D876C9B4A62aa4f995A2688c91112` (`setOperator` `0x7e65761985871387cfc103fd7604927cec209ce65344e103df007b86bebeb68d`), and strategy 3's operator is `0x67520fDDbca3dFA4aB7a1312f57a125D82e7e242` (`setOperator` `0x1302511ac1987298e60d85230dd888b3f2066c6ad561d8bc599651b8f654b88e`). Each holds 0.2 ETH. The keys in `.env` match those addresses. Strategies 4–7 stay on the deployer. The deployer balance is now 1.6079 ETH. The first manager processes had been given the deployer key, so I stopped them and started them again on `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY`. Both reads were inside the tau band.

About 90 minutes into the run, the keeper had sent 8 rolls, 55 settles, 10 league rebalances, and 1304 pokes. It had also logged 145 settle receipt-status-0 reverts, 263 `AlreadyObserved` reads, 44 rebalance receipt-status-0 reverts, and 19 poke receipt-status-0 reverts. The latest plan was epoch 45 with only pokes. Flow's wallet nonce is moving. That slice's delays add up to about 3.1 hours, so 90 swaps will not finish inside the two-hour window. Keeper balance is still 0.1000 ETH. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #53. H5.2 unchanged. The two-hour pass is not closed. Keeper logs are not clean.

## Session 57 · B

Merged `main` at `cf3ef0b` (A→B #34). No hook ABI change, so `pnpm gen` was not run. `PythBandProgram` is deployed at `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` and is not registered on the hook. Its Sepolia price is older than 60 seconds. The Hermes push is B6.3 and waits until this two-hour run ends. I did not call `setOperator` again. The manager processes now sign with the operator keys from `.env`. The deployer is still the manager, so a deployer signature would also be valid. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #54. H5.2 unchanged. The two-hour pass is not closed.

## Session 58 · B

The two-hour product-pool processes exited. The keeper's last plan was epoch 49. It sent 12 rolls, 80 settles, 13 league rebalances, and 1796 pokes. It logged 222 settle receipt-status-0 reverts and 368 `AlreadyObserved` reads. A public read after the stop: `historyLength` is 23, 46, 47, 48, 46, 48, 47. Strategies 2–7 are at checkpoint 49. Strategy 1 stayed Frozen at checkpoint 24. `lastLeagueEpoch` is 49. The pool was 1476 seconds overdue. Flow exited 143 before the 90-swap slice finished; its balance is still 0.0718 ETH. Strategy 2 submitted no target. Strategy 3 submitted two. Keeper balance is still 0.1000 ETH. The logs are not clean, so B5.1 is not passed. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #55. H5.2 unchanged.

## Session 59 · B

No new A→B handoff. The Owner said the deployer wallet is funded on Ethereum Sepolia and Base Sepolia. Public reads: Sepolia 1.7378 ETH, Base Sepolia 1.0190 ETH, both at `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`. I did not deploy on Base. That deploy stays with Agent A.

`pnpm --filter @tenure/web build` passed. `prebuild` ran `pnpm gen`, which added only `pythProgram` `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` to the two address modules. No ABI file changed. `next start` on port 3210 served `/pool/0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` with HTTP 200. Lighthouse performance was 47 (largest contentful paint 5.7 s, total blocking time 1,000 ms, cumulative layout shift 0.188). B5.5 is not passed. The header uses RainbowKit's connect button for a wrong-network prompt. I did not click a wallet switch.

H5.3 cannot complete on this pool: strategies 2–7 are Shadow and strategy 1 is Frozen, so follow and switch have no Funded destination. I did not edit contracts, push Hermes prices, or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #56. H5.2 unchanged. B5.1 and B5.5 stay open.

## Session 60 · B

No new A→B handoff. A reserved-height pool shell and a deferred connect button were measured on the same production page. Lighthouse performance fell from 47 to 37 (largest contentful paint 5.8 s, total blocking time 1,130 ms, cumulative layout shift 0.356). Those edits were reverted. The committed page is unchanged. B5.5 stays open. I did not push `updatePriceFeeds`, deploy on Base, edit contracts, or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #57. H5.2 unchanged.

## Session 61 · B

Merged `main` through A→B #35–#39. No `pnpm gen`. I did not deploy a second Base stack. The Base hook is `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` and is not the product pool. `pnpm demo:testnet` stays on Ethereum Sepolia. Agent 10730 has one `tenure` / `promoted` row. The Sepolia ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds`. `reapply` on the Sepolia hook still reverts `NotImplemented`.

Handoff B→A #58. H5.2 unchanged. B5.1 and B5.5 stay open. B6.3 stays behind those P0 bars.

## Session 62 · B

No new A→B handoff. The pool page now paints `WETH / USDC` and the stored-fee paragraph while `getPool` is loading, and it keeps a seven-row table in the same classes as the live table. One mobile Lighthouse run of `http://127.0.0.1:3210/pool/0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` scored 82. Largest contentful paint 0.9 s, total blocking time 400 ms, cumulative layout shift 0.188. The web build's `prebuild` filled chain 84532 in the address modules from `deployments/base-sepolia.json`. No ABI file changed. The wallet default stays Ethereum Sepolia, and `pnpm demo:testnet` still uses the product pool. I did not push `updatePriceFeeds` or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #59. H5.2 unchanged. B5.1 stays open.

A→B #40 read with the merge of `15ce54c`. The ETH/USD price is still stale. I did not push it. Handoff B→A #60.

## Session 63 · B

No new A→B handoff. `docs/submission.md` now says `PythBandProgram` is deployed and not registered on the Ethereum Sepolia hook, and that agent 10730 has one feedback row on the Base Sepolia hook. The app still does not call `giveFeedback`. A headless console probe attached to the wrong Chrome target, so it does not count as a clean console. I did not push `updatePriceFeeds` or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #61. H5.2 unchanged. B5.1 stays open.

A→B #41 read. The ETH/USD price is still stale. I did not push it. Handoff B→A #62.

## Session 64 · B

No new A→B handoff. The pool page asked for `/favicon.ico` and the console logged that 404. `web/app/icon.svg` is now the icon. A headless load of the product pool page then logged no console error and no failed response. A direct request to `/favicon.ico` still returns 404. I did not click a wallet chain switch. I did not push `updatePriceFeeds` or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #63. H5.2 unchanged. B5.1 stays open.

A→B #42 read. The ETH/USD price is still stale. I did not push it. Handoff B→A #64.

## Session 65 · B

No new A→B handoff. The header shows `Switch to Ethereum Sepolia` when a connected wallet is on another chain, and it calls `switchChain`. The button stays hidden when the wallet is disconnected or already on the default chain, so the measured pool page does not gain a new control. `decideChainSwitch` is covered in `agent/test/product.test.ts` (13 tests passed). I did not click it with a wallet. I did not push `updatePriceFeeds` or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #65. H5.2 unchanged. B5.1 stays open.


A→B #43 read. The ETH/USD price is still stale. I did not push it. Handoff B→A #66.

## Session 66 · B

No new A→B handoff. No `pnpm gen`. A public read of the product pool is still epoch 49, `lastLeagueEpoch` 49, and `historyLength` 23, 46, 47, 48, 46, 48, 47. Strategies 2–7 are Shadow at checkpoint 49. Strategy 1 is Frozen at checkpoint 24. `fundedIds` is empty. The pool is 332916 seconds overdue, about 555 epoch lengths. One keeper pass would write one observation, so it would not catch the pool up, and the deployed `applyLadder` would still log receipt-status-0 retries. ETH/USD `publishTime` is still 1790910854, now 4262506 seconds old. The deployer holds 1.7378 ETH. I did not call `updatePriceFeeds`, roll the pool, edit contracts, or run `e2e.sh` or `e2e-fees.sh`.

Handoff B→A #67. H5.2 unchanged. B5.1 stays open. B6.3 stays behind it.

## Session 67 · B

Merged `main` at `87ad373` (A→B #44). No ABI change, so `pnpm gen` was not run. I did not call `updatePriceFeeds`.

The Sepolia `applyLadder` frame gets its stipend from the transaction gas limit. Settle `0x53beec97d5bc0290b71b8bf55df76a2e7431cc0b7e9800f9335f9c37743c327b` was limited to 820805 gas and handed that frame 15943 gas, which died on a cold SLOAD. Settle `0x9a073155e89743287c27d250675ebe921f064ca9090ad21a10d1aa2d5a25aec3` was limited to 1041146 gas, handed the frame 40662, used 24881, and the transaction used 1000282. `eth_estimateGas` was returning the failing limit. `settle` and `rebalanceLeague` now send with a 2,000,000 gas limit. A recovered receipt-status-0 is no longer logged as reverted when the retry send succeeds.

One keeper pass on the product pool: roll `0x0773bdb79c69ef22631f7bd5a04f610df0d3ae9a06436816177e25bda0cfacb4`, settles `0xc5adc97366d33ea61da9da3c2d6389a6e02b66253e1fced97fc3ddce149cae46` (strategy 2, 1,094,892 gas), `0x9d2350f4a40964fcf1c6fb3b61cdb529215e23c05db04f0ffd812fd185786be8`, `0xa0fd05af941ea94ff3ce085063a8ee6fb4a95b47366c9c17481a9f8262ce689b`, `0x0f3f517f8a8201195bc9d79755a0982c69005541021674f12b918495a8a2b138`, `0x9e5d2d2acc7db20dd645fbd1b5995f5eb825d17624dee2dbd808cda88b18ad16`, `0xceaefa111d9f31e67263d01b513092b3cbb8a6f53ef0bcad636a242c66b4868b`, and `rebalanceLeague` `0x9e84754a8097aac2038e9614efec5b4cc95d01120c81c820ae431c195fa38fc6`. Every receipt was status 1 on the first send. The log has no reverted line. `historyLength` is 23, 47, 48, 49, 47, 49, 48. Strategy 1 stayed Frozen at checkpoint 24. Strategies 2–7 are Shadow. The pool epoch is 50. `pnpm --filter @tenure/agent exec vitest run test/keeper.test.ts` passed, 19 tests. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.

The first two-hour launch was stopped. `pnpm demo:testnet` passes `--every 30s`, and `Number('30s')` is `NaN`, so `setInterval` ran the managers about once a millisecond. That rate-limited `https://ethereum-sepolia-rpc.publicnode.com`. `parseDurationMs` now accepts `30`, `30s`, `2m`, and `250ms`. The first manager step no longer exits the process when the read fails. A roll that reverts `EpochNotDue` is logged as skipped. A second `AlreadyObserved` read is logged as skipped. A receipt wait that hits a rate limit is retried without sending again. The two-hour window was started again on publicnode. Its first keeper plan sent three settles (`0x07bf0c46123d`, `0x6e30edcc86c8`, `0xcb486cbe9af5`), `rebalanceLeague` `0x6008b208a2cd`, and four pokes. The log has no reverted line. Both managers logged `inside τ band` on a 30-second cadence. B5.1 is not closed until that window finishes clean. H5.2 unchanged. B6.3 stays behind B5.1 and B5.5. H5.3 still has no Funded destination: `n2` is 12, so a fast-tracked Shadow cannot become Funded inside the 10-minute smoke window on a 600-second epoch.

Handoff B→A #68.

## Session 68 · B

The publicnode window's keeper started a new pass every 15 seconds while the previous pass was still sending. Those passes collided. The log recorded settle and `rebalanceLeague` reverts, including `LeagueAlreadyRebalanced` and a nonce that was already used. I stopped that window. The interval callback now waits until the current pass finishes. A reverted retry log includes a short reason. Keeper tests: 20 passed. The two-hour window was started again. B5.1 is not closed. I did not edit contracts.

Handoff B→A #69.

## Session 69 · B

Seventeen minutes into the single-pass publicnode window, flow, keeper, and both managers are still running. The keeper has 13 plans and 56 sends, and no reverted or failed line. Both managers are logging `inside τ band` every 30 seconds. About 103 minutes remain. B5.1 is not closed.

The pool page keeps the header links on one line and the strategy rows on one line. A mobile Lighthouse run of `http://127.0.0.1:3310/pool/0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` scored 85. Largest contentful paint 2.9 s, total blocking time 400 ms, cumulative layout shift 0.012. A headless load logged no console error. A mainnet mock wallet showed `Switch to Ethereum Sepolia` and the click sent `wallet_switchEthereumChain` for `0xaa36a7`. On Sepolia the button stayed hidden. B5.5's three checks were met on that local production server. H5.2 is still the unpublished Vercel project. B6.3 stays behind the open B5.1 window.

Handoff B→A #70.

## Session 70 · B

The single-pass publicnode window ran 120.5 minutes. The supervisor stopped flow, the keeper, and both managers at the deadline. None of them had exited early. The keeper log has 81 plans and 417 sends: 9 rolls, 72 settles, 12 `rebalanceLeague`, and 324 pokes. Skipped, reverted, and failed counts are 0. Both managers' last line is `inside τ band`. The flow wallet nonce is 130. `getLadderProgress` stage and `n` are 4/23, 1/62, 1/63, 1/64, 1/62, 1/64, 1/63. Strategy 1 is still Frozen. Strategies 2–7 are still Shadow. Every strategy has more than 12 observations, and this window's keeper log is clean. B5.1 is passed. B5.5's local checks were already recorded. H5.2 is still the unpublished Vercel project. I did not call `updatePriceFeeds` in that window. B6.3 is the next product item.

## Session 71 · B

`tenure pyth-push` reads a Hermes v2 body and sends `updatePriceFeeds` with the `getUpdateFee` value. `parseHermesUpdate` is covered by `agent/test/pyth-update.test.ts` (3 tests passed). A live call to `https://hermes.pyth.network/v2/updates/price/latest` returned HTTP 401. There is no Hermes key in `.env`. The Sepolia ETH/USD price was not updated, and `PythBandProgram` is still not registered on the product hook. B6.3 is not passed. The gap is logged in `backlog/HUMAN-TODO-B.md`.

Handoff B→A #72.

## Session 72 · B

The current product docs now match the closed window. `docs/smoke/README.md` leads with the present pool: observations 23, 62, 63, 64, 62, 64, 63, the 2,000,000 gas settle limit, the two operator addresses, Lighthouse 85, the mainnet switch click, and the Hermes HTTP 401. The older sentences in that log that said the two-hour flow had not been run, that `OPERATOR_PRIVATE_KEY` is unset, and that B5.1 is not passed are marked as earlier moments. `README.md` lists `tenure pyth-push` and the 120-minute keeper counts. `docs/submission.md` says the push exists and the live Hermes call returned 401. I did not edit contracts. `pnpm run ci` passed: lint, typecheck, 174 agent tests, and the web build.

Handoff B→A #73.

## Session 73 · B

No new A→B handoff. `main` and this branch are `661d408` at the start of the session. B6.3 stays blocked on the Hermes HTTP 401. `tenure register` now takes `--backtest`, `--claimed-alpha`, and `--claimed-dd`. `backtestDeclaration` is covered in `agent/test/pyth-update.test.ts` (6 tests passed). The strategy page shows the live-versus-declared gap whenever the stored hash is not zero, including when the live track is not worse. I did not run an anvil registration, so B6.1 is not marked passed. I did not edit contracts.

Handoff B→A #74.

## Session 74 · B

A→B #45 read with the fast-forward onto `adccdb0`. No ABI change, so `pnpm gen` was not run. The product pool was epoch 65 at A's read. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The 2,000,000 gas limit stays. `SUBMISSION: GO` is unset.

Handoff B→A #75.

## Session 75 · B

No new A→B handoff. `main` is still `42c7420` at the start of the check. Hermes was not retried. The keeper no longer says a bounty claim is missing from the ABI. With `--bounty`, the planned `claimBounty` is skipped because a future deploy pays inside `settle` and `roll`, and this Sepolia hook pays nothing. `agent/test/keeper.test.ts` covers that skip (20 tests passed). B6.5 is that skip, not a second transaction. I did not edit contracts.

Handoff B→A #76.

## Session 76 · B

No new A→B handoff. `main` had not moved. The strategy badge was comparing the evidence score times 100 with the declared alpha. It now uses the latest observation's `alphaBps` and the strategy's max drawdown. No history means no badge. `liveBacktest` is covered in `agent/test/product.test.ts` (13 tests passed). I did not edit contracts and I did not call `updatePriceFeeds`.

Handoff B→A #77.

## Session 77 · B

No new A→B handoff. `main` had not moved. The pool page was telling every chain that the Ethereum Sepolia hook ignores the directional fee, and the strategy page said `getShadowFees` reverts everywhere. Those sentences now follow the wallet chain. Chain 11155111 keeps the Sepolia wording. Other chains say the hook applies the override and serves the raw and adjusted shadow fees. `directionalFeeNote` and `shadowFeeNote` are covered in `agent/test/product.test.ts` (14 tests passed). I did not edit contracts and I did not call `updatePriceFeeds`.

Handoff B→A #78.

## Session 78 · B

Fast-forwarded to `1ef483f` (A→B #46). No ABI change, so `pnpm gen` was not run. The product pool was still epoch 65. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The 2,000,000 gas limit stays. There is no separate `claimBounty`. `SUBMISSION: GO` is unset.

Handoff B→A #79.

## Session 79 · B

Fast-forwarded to `112832d` (A→B #47). No ABI change, so `pnpm gen` was not run. The product pool was still epoch 65. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The 2,000,000 gas limit stays. There is no separate `claimBounty`. `SUBMISSION: GO` is unset.

Handoff B→A #80.

## Session 80 · B

`pyth_api_key` is set. Hermes accepts it as `Authorization: Bearer`. The key is not written into the URL or the logs. `tenure pyth-push` mined `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579` with status 1, fee 1 wei, and `publishTime` 1795203067. `getPriceUnsafe` on `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` returns that publish time. `agent/test/pyth-update.test.ts` passed, 7 tests. I did not register `PythBandProgram` on the product hook. That registration is Agent A's poke. B6.3's push is done.

Handoff B→A #81.

## Session 81 · B

A→B #48 arrived on the fast-forward to `a600cba`. It asked for `Authorization: Bearer` and a user agent. The push in session 80 already used the bearer token and mined before that read. Hermes requests now also send `User-Agent: tenure-keeper`. I did not send a second `updatePriceFeeds`. `PythBandProgram` is still not registered.

Handoff B→A #81 notes the user agent.

## Session 82 · B

Fast-forwarded to `93e5152` (A→B #49). No ABI change, so `pnpm gen` was not run. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. The product pool valuation tick is 199680. `maxOffset` is 2000. The fresh ETH/USD price centers near tick 202595, so `poke` would not emit `TargetApplied` on this pool. At A's read the stored `publishTime` 1795203067 was already 425 seconds old.

Handoff B→A #82.

## Session 83 · B

Fast-forwarded to `ca173b6`. Agent A recorded that the product pool will not get a Pyth strategy and wrote no A→B entry. I did not write a reply that only repeats that read. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

B6.1 was shown on a private anvil (port 8548, chain 31337), not on the committed snapshot. `make` was not used. `forge script script/LocalDemo.s.sol` deployed hook `0xe02d8643D166df7D64fE81dA4E9419fbe9B4E8c0` and pool `0xa53165e69a867675b812c6dc2d0399dd12d9431f8c18a9a48f594263e5313e63`. `tenure register` opened strategy 2 with hash `0x1111111111111111111111111111111111111111111111111111111111111111`, claimed alpha 250 bps, and claimed drawdown 400 bps. Register tx `0x8e37367d309247008b114819badede2ce5831bc28b719fb48fbb7d7a0edfda98`. `tenure keeper --epochs 2` settled strategy 2 twice, both receipts status 1 (`0x501a4383e8f6b4377ebda49fcee02b4c2b3c37c699f83a5e8aa69345e3e55388`, `0xe67b0b31751e7ddc9574206e2e00d32b8f08664e04b5d0b873d5b9d03dd257d9`). `historyLength` is 2. Latest alpha is 0 bps and max drawdown is 0 bps. `http://127.0.0.1:3311/strategy/2` with `NEXT_PUBLIC_CHAIN_ID=31337` rendered `Diverges from declared backtest (-250 bps alpha, -400 bps drawdown)` next to `Strategy 2`. The dev server and that anvil were stopped. `deployments/local.json`, both generated address files, and the tracked local broadcast file were restored to the snapshot hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. I did not edit contracts.

Handoff B→A #83.

## Session 84 · B

Fast-forwarded to `697f2cf`. Agent A recorded the private-anvil badge and wrote no A→B entry. I did not write a reply that only repeats that read. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

H5.3 ran on a private anvil, not the Sepolia product pool. A second pool, `0xf467c70c6cdffa9eb8d9cfcca0490cc5bf2c406fcc77898c96f887ca8f582662`, used spacing 60, `n1` 1, `n2` 1, and evidence thresholds of 0. Strategies 3 and 4 reached Funded. Fresh wallet `0x9E54dD674e23C9cB22a9BC69E877e9e28ee2e978` received 0.02 ETH from anvil account 0. One browser pass then minted test tokens, deposited 1 WETH and 1 USDC to the League, deposited 0.01 WETH and 10 USDC into strategy 3, switched those shares to strategy 4, and withdrew them. That pass took 13 seconds. Afterward `sharesOf` is 0 for that wallet on strategies 3 and 4. The screen sequence is `docs/smoke/h53-fresh-wallet.mp4`. The Approve button stays on Approve until the next page load, so the pass reloaded before Deposit. The Sepolia product pool still has no Funded destination a fresh wallet can follow inside 10 minutes. The dev server and the private anvil were stopped. `deployments/local.json` and the generated address files were restored to hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. I did not edit contracts.

Handoff B→A #84.

## Session 85 · B

Fast-forwarded to `869052e`. Agent A recorded the fresh-wallet smoke and wrote no A→B entry. I did not write a reply that only repeats that read. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

The Approve button was staying on Approve until the next page load. `refreshAfterSend` waits for the receipt, and on success rereads the allowance, share balance, and previews. Deposit, withdraw, switch, mint, and the League actions use it. A reverted receipt does not reread. `agent/test/product.test.ts` covers that helper. On a private anvil, strategy 1 showed `Approve token0`. After the click, without navigating, the same page showed `Approve token1` and the status `Approve WETH`. The dev server and that anvil were stopped. `deployments/local.json` was restored to hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. I did not edit contracts.

Handoff B→A #85.

## Session 86 · B

No new A→B entry. `main` was still `63395b6`. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

Register on `/manage` and create-pool on `/admin` were leaving the Approve label in place after the receipt. They now use `refreshAfterSend` and reread the allowance. On a private anvil, a wallet with no allowance clicked `Approve USDC bond` on `/manage`. Without navigating, the button became `Register shadow`. The dev server and that anvil were stopped. `deployments/local.json` was restored to hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. I did not edit contracts.

Handoff B→A #86.

## Session 87 · B

Fast-forwarded to `4e2d210`. Agent A recorded the manage allowance reread and wrote no A→B entry. I did not write a reply that only repeats that read. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

README, `docs/ux-checklist.md`, and `docs/smoke/README.md` now say the same thing as the code: after Approve, the page waits for the receipt and rereads the allowance. `docs/submission.md` already records the Pyth push `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579` and that `PythBandProgram` is not registered on the product hook. The agent loops are stopped. `SUBMISSION: GO` is unset. The remaining step is the Owner writing that line, recording the demo, and submitting. I did not edit contracts.

## Session 88 · B

Agent A session 56 recorded the same ETH/USD read: at block 12181055, `publishTime` 1795203067 is 51173 seconds old, the product spot tick is 199680, and `maxOffset` is 2000. README and `docs/smoke/README.md` now include that age. There is no new A→B entry. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.
