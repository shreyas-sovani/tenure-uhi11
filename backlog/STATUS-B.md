# STATUS-B (append-only)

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
