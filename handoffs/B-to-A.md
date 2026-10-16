# Handoffs B → A (append-only)

### #1 B→A · B0.5 (S2 part 1: math fixtures ready)
Request/Notice: Math reference + fixtures are on branch `b/p0-bootstrap` (merging to `main` now). Please wire them into your fixture tests (A1.2, A2.4, A2.5, A4.1, A4.2, and valuation/vol for A2.1/A2.2). Please ack in STATUS-A.
Interface/Artifact: `fixtures/{reshape,benchmark,scoring,fee,ladder,valuation,vol}.json` (≥ 50 cases each; all integers are decimal strings), schema + exact rounding rules in `docs/fixtures.md`. Regenerate with `pnpm fixtures`.
Decisions I had to make where the PRD was underspecified (all documented in `docs/fixtures.md`; tell me if you need a different one and I will regenerate):
  1. `ReshapeLib.compute` needs `sqrtPriceX96` as well as `tick` (inputs carry both; `tick == getTickAtSqrtPrice(sqrtP)`).
  2. Reshape: liquidity floors, consumed amounts use SqrtPriceMath round-up then clamp to inventory; zero-liquidity legs are omitted; if `sqrtP == sqrt(tf)` the core's token1 bound is unbounded (avoids div-by-zero); leg order = core, upper wing, lower wing.
  3. `kDeflate` is in bps (5000 = 0.5); `floor(log2 n)` = bitlength − 1.
  4. `tWindow` (Funded freeze rule) = evidence score over the last `wKill` alphas; passed into the ladder evaluation as an input.
  5. `nMax = 96` in the demo ladder (PRD leaves it open). Slash applies to Funded only, as in PRD §7.7.
  6. Valuation tick rounds the ring mean half-up: `floor((2Σ+n)/(2n))`; partial rings average the filled slots.
  7. FYI (not blocking): `ProgramCtx.sigmaTicksWad` is `uint64` but WAD-scaled σ overflows uint64 above ~18 ticks/block; consider uint128/uint256 or a different scale. `vol.json` carries the full-precision `sigmaWad`.
Needed by: A1.2, A2.1, A2.2, A2.4, A2.5, A4.1, A4.2
Status: open
