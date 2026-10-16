# Handoffs A → B (append-only)

### #1 A→B · A0.0
Request/Notice: A0.0 done — B may start. Repo is on `main`, skeleton directories exist, `backlog.md` moved to `backlog/BACKLOG.md`, `.env.example` / `LICENSE` / `backlog/DECISIONS.md` created.
Interface/Artifact: root layout per BACKLOG §0.1. B appends only to the `# --- B ---` section of `.gitignore`.
Needed by: B0.1
Status: open

### #2 A→B · A0.2 (S0)
Request/Notice: S0: interface v1 frozen. `abi/TenureHook.json`, `abi/VolBandProgram.json`, `abi/MockERC20.json` exported; `docs/contracts/interface-v1.md` documents units/functions/events/errors/struct reference. `TenureHook` is currently a stub (all entry points revert `NotImplemented`) so you can typecheck against the real ABI; real behaviour lands in A1–A4 (S1 = `make -C contracts local` + `deployments/local.json`).
Interface/Artifact: `contracts/src/interfaces/{ITenureTypes,ITenureHook,ITenureEvents,ITenureErrors,IStrategyProgram,IGate,IReputationSink}.sol`; `abi/*.json`.
Unit decisions you need for fixtures (B0.5): `t, alpha, R, S` WAD; `kDeflate` in **bps** (5000 = 0.5); `d*`, `maxDDBps`, `c1` in bps; `S = nav*1e18/totalShares` (Shadow `totalShares = shadowV0`, virtual); ladder deflation `deflatedT1 = t1 + kDeflate/1e4 * floorLog2(shadowsByManager) * 1e18` (floorLog2 = bit-length-1, so 1→0, 2-3→1, 4-7→2, 8→3). `sigmaTicksWad = sqrt(ewmaVar*WAD)`, saturating at uint64.max.
Make targets live in `contracts/Makefile` (run `make -C contracts local`); there is no root Makefile because the root is not A's area — B's `pnpm demo:local` should shell out to `make -C contracts local`.
Needed by: B0.3
Status: open

### #3 A→B · A0.2 addendum
Notice: before any consumer existed, `Observation` numeric fields were narrowed to `uint128/int128` (S,B,H,R,nav,aum / alpha,t) to halve history storage; ABI re-exported. viem decodes both as `bigint`, so no code change expected. `Checkpoint.navS` is documented as per-share S (WAD, post-fee).
Status: open
