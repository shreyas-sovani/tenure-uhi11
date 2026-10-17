# Math fixtures (sync point S2)

`fixtures/*.json` are the **single source of truth** shared by the TypeScript reference
(`agent/src/math`) and the Solidity libraries (`contracts/`). They are generated deterministically
(seeded PRNG) by:

```bash
pnpm fixtures          # = pnpm --filter @tenure/agent fixtures
```

The TypeScript reference mirrors PRD §7 with Solidity integer semantics (floor division, signed
division truncates toward zero, `mulDiv` reverts on overflow/zero division). `agent/test` keeps ≥ 95 %
line coverage on `agent/src/math` (currently 100 %) and a test fails if a committed fixture differs from
a fresh regeneration.

## Common envelope

```jsonc
{
  "schema": "reshape/v1",          // <name>/v1
  "description": "…",
  "generatedBy": "pnpm --filter @tenure/agent fixtures",
  "cases": [ { "name": "001-…", "input": { … }, "output": { … } } ]
}
```

**Every integer is a decimal string** (amounts, liquidity, WAD values, _and_ ticks / bps / counts).
Booleans and stage names (`"Shadow"`…) are native JSON. In Foundry: `vm.parseJsonUint/Int/…` on the
string works; `stdJson.readString` + `vm.parseUint` also works.

Conventions: `WAD = 1e18`; `Q96 = 2^96`; `Q128 = 2^128`; quote currency `q = 1` (token1) unless a case
sets `q`; ticks are `int24`; bps are 1e4-based.

## Files

### `reshape.json` — `ReshapeLib.compute` (PRD §7.10) · ≥ 150 cases

```
input : { spacing, sqrtPriceX96, tick, b0, b1, target:{lower,upper,coreWeightBps} }
output: { legCount, legs:[{lower,upper,liquidity,kind}], idle0, idle1 }
```

Rules the Solidity port must match exactly:

1. **`sqrtPriceX96` is an input** (the PRD signature only lists `tick`; the exact slot0 price is needed).
   `tick == TickMath.getTickAtSqrtPrice(sqrtPriceX96)`.
2. `tf = floor(tick/spacing)*spacing`, `tcu = tf + spacing`.
3. `tick < a` → single leg `(a,b)` kind `2` from `b0` (`idle1 = b1`). `tick ≥ b` → single leg kind `1` from `b1`
   (`idle0 = b0`).
4. Otherwise: `L0max = LiquidityAmounts.getLiquidityForAmount0(sqrtP, sqrt(tcu), b0)`,
   `L1max = getLiquidityForAmount1(sqrt(tf), sqrtP, b1)` — **if `sqrtP == sqrt(tf)` then `L1max` is
   unbounded** (no token1 is needed at the exact lower edge; avoids a division by zero).
   `Lcore = min(L0max, L1max) * coreWeightBps / 1e4` (floor).
5. Amounts consumed use **round-up** (`SqrtPriceMath.getAmount{0,1}Delta(..., roundUp=true)`), i.e. what
   `PoolManager.modifyLiquidity` charges. `c0 = min(core0, b0)`, `c1 = min(core1, b1)`; `r = b − c`.
6. Upper wing `(tcu, b)` if `tcu < b && r0 > 0` with `L = getLiquidityForAmount0(sqrt(tcu), sqrt(b), r0)`;
   lower wing `(a, tf)` if `a < tf && r1 > 0` with `L = getLiquidityForAmount1(sqrt(a), sqrt(tf), r1)`.
   `idle = r − roundUpAmount(wing)` (clamped at 0).
7. **Legs with `liquidity == 0` are omitted.** Order: core, upper wing (kind 2), lower wing (kind 1).
8. Observed property over 20 000 random cases: Σ round-up amounts of all legs ≤ inventory (no
   overshoot). Tests assert ≤ inventory + 3 wei as a safety margin.

### `benchmark.json` — passive benchmark (PRD §7.5) · ≥ 90 cases

`fn` selects the function:

| `fn`       | input                                                              | output                                  |
| ---------- | ------------------------------------------------------------------ | --------------------------------------- |
| `init`     | `navB0, valTick, sqrtPriceVal, spacing, type (FullRange            | Band), bandWidth, q`                    | `xB, yB, liquidity, lower, upper` |
| `nav`      | `liquidity, lower, upper, bFees0, bFees1, sqrtPriceVal, xB, yB, q` | `navB, hodl`                            |
| `feeDelta` | `liquidity, fgNow, fgCp`                                           | `fees = L·(fgNow−fgCp mod 2^256)/2^128` |

- Split: `half = navB0/2` (floor). `q=1`: `yB = half`, `xB = token1ToToken0(half)`; `q=0` mirrored.
  `token0ToToken1(x) = mulDiv(mulDiv(x, sqrtP, Q96), sqrtP, Q96)`; `token1ToToken0(y) = mulDiv(mulDiv(y, Q96, sqrtP), Q96, sqrtP)`.
- `FullRange`: `[minUsableTick(spacing), maxUsableTick(spacing)]`.
  `Band(w)`: `lower = max(floorToSpacing(valTick−w), minUsable)`, `upper = min(ceilToSpacing(valTick+w), maxUsable)`.
- `liquidity = LiquidityAmounts.getLiquidityForAmounts(sqrtPriceVal, sqrtA, sqrtB, xB, yB)` (floor).
- `navB = value(legs at sqrtPriceVal) + bFees_q + bFees_¬q·P` with floor-rounded `getAmountsForLiquidity`.
- `hodl = quoteValue(xB, yB, sqrtPriceVal)`.

### `scoring.json` — observation statistics (PRD §7.6) · ≥ 60 cases

- `fn: "series"`: `input {sSeries[], bSeries[]}` (index 0 = stage-start values; each next pair is one
  `settle`), `output.steps[i]` = observation after settle `i+1`:
  `alpha, rS, rB, t, ddBps, consBps, mean, std, stats:{n,nPos,sumA,sumA2,R,peakR,maxDDBps}`.
- `fn: "evidence"`: `input {alphas[]}` → `output {t}` (used for `tWindow`).

Exact formulas:

```
rS = sNow·WAD / sPrev − WAD            (signed, truncating)         rB likewise
α  = rS − rB ; sumA += α ; sumA2 += α·α / WAD ; nPos += α>0
R  = R·(WAD + rS) / (WAD + rB) ; peakR = max ; ddBps = (peakR − R)·1e4 / peakR ; maxDDBps = max
mean = sumA / n (truncating)  ;  var = sumA2/n − mean·mean/WAD ; std = sqrtWad(max(var, ε)) ; ε = 1e6
sqrtN = isqrt(n·WAD²) ; t = (n < 3) ? 0 : mean·sqrtN / std (truncating)
consBps = nPos·1e4 / n
```

`sqrtWad(x) = isqrt(x·WAD)`; `isqrt` = floor square root.

### `fee.json` — `FeeLib.crystallize` (PRD §7.8) · ≥ 70 cases

```
input : { totalShares, R, hwmR, peakR, perfFeeBps, curatorCutBps }
output: { crystallized, feeShares, managerShares, curatorShares, totalShares, R, hwmR, peakR }
```

```
if R ≤ hwmR → no change.
outperf = (R − hwmR)·WAD / R
feeShares = ((totalShares·outperf / WAD)·perfFeeBps) / 1e4
curatorShares = feeShares·curatorCutBps / 1e4 ; managerShares = feeShares − curatorShares
totalShares' = totalShares + feeShares ; R' = R·totalShares / totalShares' ; hwmR' = R' ; peakR' = max(peakR, R')
```

(`perfFeeBps ≤ 3000`, `curatorCutBps ≤ 2000` in fixtures; within those bounds `hwmR' ≥ hwmR`.)

### `ladder.json` — `LadderLib` (PRD §7.7) · ≥ 80 cases

- `fn: "deflatedT1"`: `t1 + kDeflate·floor(log2(shadows))·WAD/1e4`; **`kDeflate` is in bps**
  (`5000` = 0.5); `floor(log2(n)) = bitLength(n) − 1`, `0` for `n ≤ 1`.
- `fn: "evaluate"`: `input {stage, stats:{n,t,tWindow,maxDDBps,consBps}, params, shadowsByManager, fundedCount}` →
  `output {next, eligibleSeeded, fundedBlocked, frozen, slash, retired}`.
  Params carry every ladder field in the demo set (`n1=24,n2=12,t1=2.0,t2=1.5,d1=300,d2=400,c1=5500,
dKill=600,wKill=24,tKill=0,dSlash=1000,slashBps=5000,mEarly=12,kDeflate=5000,nMax=96,maxFundedStrategies=8`).
  `nMax = 96` is a choice (PRD leaves it open).
- `tWindow` = `evidenceScore` over the last `wKill` alphas (computed by the caller / contract).
- Shadow→Seeded is completed by `postBond` (not `settle`); `eligibleSeeded` only flags eligibility.
  Slash applies to Funded only (as in PRD §7.7).

### `valuation.json` — oracle-free valuation tick (PRD §7.1) · ≥ 60 cases

`input {ring: [ticks…]}` (most recent block-open ticks, ≤ K; a partially filled ring averages the filled
slots) → `output {valTick, sqrtPriceVal}`. `valTick = floor((2·Σ + n) / (2·n))` (round half up, `n` =
ring length), `sqrtPriceVal = TickMath.getSqrtPriceAtTick(valTick)`.

### `vol.json` — realized volatility (PRD §7.12) · ≥ 55 cases

`input {blockOpenTicks:[…]}` → `output {steps:[{d, ewmaVarWad, sigmaWad}]}` (one step per tick after the
first). `ewma' = λ·ewma/WAD + (WAD−λ)·d²`, `λ = 0.97e18`, `ewma₀ = 0`; `sigmaWad = isqrt(ewma'·WAD)`.
Note: fixture `sigmaWad` is full precision. On-chain `ProgramCtx.sigmaTicksWad` is `uint128` (see `docs/contracts/interface-v1.md`). `PriceMemoryLib.sigmaWad` returns `uint128(sqrtWad(ewmaVar))`. The PRD sketch used `uint64`, which overflows above ~18 ticks/block.

### `eip712.json` — `submitTarget` intent digest/signature vectors (PRD §7.14, sync point S4) · 12 cases

```
input : { domain:{name:"Tenure",version:"1",chainId,verifyingContract}, primaryType:"Target",
          types:{Target:[strategyId uint256, tickLower int24, tickUpper int24, coreWeightBps uint16, nonce uint64, deadline uint64]},
          message:{…}, signerPrivateKey, signer }
output: { digest, signature }
```

`digest = keccak256(0x1901 ‖ domainSeparator ‖ structHash)` (viem `hashTypedData`); `signature` is the 65-byte
`r‖s‖v` secp256k1 signature by anvil's public test key #1 (`signer = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8`).
`verifyingContract` is a fixed placeholder (`0x7e4f…00a1`); the Solidity test must compute the digest for _that_
address and `chainId` (vm.chainId or a pure `digestFor(domain, message)` helper), then `ecrecover` must return
`signer`. B3.1 adds the manager's live signing path on top of the same `agent/src/eip712.ts`.

## Updating

Change the TypeScript reference **only** together with PRD §7. Run `pnpm fixtures`, commit the diff, and
note it in `handoffs/B-to-A.md` so A re-runs the Solidity fixture tests.
