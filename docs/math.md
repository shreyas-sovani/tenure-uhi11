# Tenure math

These are the PRD §7 formulas as implemented in `agent/src/math`. Every integer in the
examples is copied from `fixtures/*.json`. Regenerate both with `pnpm fixtures`.

Units: `WAD = 1e18`. `t`, `alpha`, `R`, `S` are WAD. Drawdowns and consistency are basis points.
`kDeflate` is in bps (5000 = 0.5). Ladder deflation uses `floor(log2 n)` = bit-length − 1.

The contract scales shares by `SHARE_SCALE = 1e12`, so its per-share `S` is
`nav * 1e18 * 1e12 / totalShares` (`docs/contracts/interface-v1.md`). These fixtures follow the PRD
form `S = nav * 1e18 / totalShares` and do not apply that scale.
`ProgramCtx.sigmaTicksWad` is `uint128`. `vol.json` keeps full-precision `sigmaWad`.

## 7.1 Valuation

PRD §7.1 valuation tick: mean of the ring (most recent ≤ K block-open ticks), rounded half up (floor((2Σ+K)/(2K)) with K = ring length). Partial rings average over the filled slots.

First fixture case:

```json
{
  "name": "001-single",
  "input": {
    "ring": ["100"]
  },
  "output": {
    "valTick": "100",
    "sqrtPriceVal": "79625275426524748796330556128"
  }
}
```

## 7.5 Benchmark

PRD §7.5 passive benchmark. fn=init (split 50/50 by value → liquidity, range), fn=nav (NAV_b + HODL), fn=feeDelta (L·Δfg/2^128 with mod-2^256 wraparound). q is the quote currency (1 = token1).

First fixture case:

```json
{
  "name": "001-fee-delta",
  "fn": "feeDelta",
  "input": {
    "liquidity": "0",
    "fgNow": "5",
    "fgCp": "1"
  },
  "output": {
    "fees": "0"
  }
}
```

## 7.6 Scoring

PRD §7.6 observation statistics. fn=series: sSeries[0]/bSeries[0] are the stage-start values, each next pair is one settle; output.steps[i] holds the observation and cumulative stats after settle i+1. fn=evidence: t over a plain alpha series (tWindow). All WAD-scaled integers; ddBps/consBps/n/nPos/maxDDBps are plain integers.

First fixture case:

```json
{
  "name": "001-flat-equal",
  "fn": "series",
  "input": {
    "sSeries": [
      "10000000000000000000000",
      "10010000000000000000000",
      "10020010000000000000000",
      "10030030010000000000000",
      "10040060040010000000000",
      "10050100100050010000000",
      "10060150200150060010000",
      "10070210350350210070010",
      "10080280560700560280080"
    ],
    "bSeries": [
      "10000000000000000000000",
      "10010000000000000000000",
      "10020010000000000000000",
      "10030030010000000000000",
      "10040060040010000000000",
      "10050100100050010000000",
      "10060150200150060010000",
      "10070210350350210070010",
      "10080280560700560280080"
    ]
  },
  "output": {
    "steps": [
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "1",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "2",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "3",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "4",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "5",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "6",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "1000000000000000",
        "rB": "1000000000000000",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "7",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      },
      {
        "alpha": "0",
        "rS": "999999999999999",
        "rB": "999999999999999",
        "t": "0",
        "ddBps": "0",
        "consBps": "0",
        "mean": "0",
        "std": "1000000000000",
        "stats": {
          "n": "8",
          "nPos": "0",
          "sumA": "0",
          "sumA2": "0",
          "R": "1000000000000000000",
          "peakR": "1000000000000000000",
          "maxDDBps": "0"
        }
      }
    ]
  }
}
```

## 7.7 Ladder

PRD §7.7. fn=deflatedT1: t1 + kDeflate(bps)·floor(log2(shadows))·WAD/1e4. fn=evaluate: stage transition inputs/outputs for `settle` (Shadow→Seeded is completed by postBond; `eligibleSeeded` only flags eligibility). Stats are current-stage stats; tWindow is t over the last wKill alphas. t/tKill/t1/t2 WAD-scaled; drawdown and consistency in bps.

First fixture case:

```json
{
  "name": "001-deflate",
  "fn": "deflatedT1",
  "input": {
    "t1": "2000000000000000000",
    "kDeflate": "5000",
    "shadowsByManager": "0"
  },
  "output": {
    "deflatedT1": "2000000000000000000"
  }
}
```

## 7.8 Performance fee

PRD §7.8 FeeLib.crystallize (post-fee R/hwmR/peakR update). curatorCutBps ≤ 2000, perfFeeBps ≤ 3000 in fixtures.

First fixture case:

```json
{
  "name": "001-below-hwm",
  "input": {
    "totalShares": "1000000000000000000000000",
    "R": "900000000000000000",
    "hwmR": "1000000000000000000",
    "peakR": "1000000000000000000",
    "perfFeeBps": "2000",
    "curatorCutBps": "1000"
  },
  "output": {
    "crystallized": false,
    "feeShares": "0",
    "managerShares": "0",
    "curatorShares": "0",
    "totalShares": "1000000000000000000000000",
    "R": "900000000000000000",
    "hwmR": "1000000000000000000",
    "peakR": "1000000000000000000"
  }
}
```

## 7.10 Reshape

PRD §7.10 ReshapeLib.compute. Liquidity rounds down; amounts consumed round up and clamp to inventory. kind: 0 core, 1 lowerWing, 2 upperWing. Zero-liquidity legs omitted; legs ordered core, upper wing, lower wing (as emitted by compute).

First fixture case:

```json
{
  "name": "001-full-range-s1",
  "input": {
    "spacing": "1",
    "sqrtPriceX96": "79228162514264337593543950336",
    "tick": "0",
    "b0": "10000000000000000000",
    "b1": "30000000000000000000000",
    "target": {
      "lower": "-887272",
      "upper": "887272",
      "coreWeightBps": "10000"
    }
  },
  "output": {
    "legCount": "2",
    "legs": [
      {
        "lower": "0",
        "upper": "1",
        "liquidity": "200014999875006249609402",
        "kind": "0"
      },
      {
        "lower": "-887272",
        "upper": "0",
        "liquidity": "30000000000000000001626",
        "kind": "1"
      }
    ],
    "idle0": "0",
    "idle1": "0"
  }
}
```

## 7.12 Volatility

PRD §7.12 VolLib. For each new block-open tick: d = tick − prev; ewma′ = λ·ewma/WAD + (WAD−λ)·d² with λ = 0.97e18, ewma starts at 0; σ = floor(sqrt(ewma·WAD)) (ticks per block, WAD-scaled). The on-chain field is uint128 (ITenureTypes.ProgramCtx); this file keeps full-precision sigmaWad.

First fixture case:

```json
{
  "name": "001-constant",
  "input": {
    "blockOpenTicks": ["500", "500", "500", "500", "500", "500", "500", "500", "500", "500"]
  },
  "output": {
    "steps": [
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      },
      {
        "d": "0",
        "ewmaVarWad": "0",
        "sigmaWad": "0"
      }
    ]
  }
}
```

## 7.13 VolBand

`half = clamp(k · σ · √horizon, minW, maxW)` with the center on `valTick`, then align to spacing.
DEFAULT is `(k=3, horizon=3600, τ=0.5, minW=600, maxW=6000, core=10000)`. A 1-tick σ
over 3600 blocks is `3·1·60 = 180`, which clamps up to `minW = 600`. See `agent/test/volband.test.ts`.

## 7.14 Intents

Domain `Tenure` / `1`, type `Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)`.
Vectors live in `fixtures/eip712.json` (anvil test key #1).
