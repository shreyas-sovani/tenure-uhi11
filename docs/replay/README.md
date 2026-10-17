# Replay charts

`pnpm tenure charts --in <replay_results.json> --out docs/replay` writes PNGs:

- `<strategy>-nav.png` — NAV, benchmark, and HODL
- `promotions.png`
- `sybil.png` when the file has a `sybil` object

Expected JSON:

```json
{
  "strategies": [
    {
      "name": "VolBand",
      "promotions": [12],
      "history": [{ "epoch": 1, "nav": "10000", "benchmark": "10000", "hodl": "10000" }]
    }
  ],
  "sybil": { "withDeflation": 1, "withoutDeflation": 3 }
}
```

The Foundry harness (S6) has not written `contracts/out/replay_results.json` yet, so this directory has no results table and no claim about promotions. Regenerate when that file exists. Do not commit a hand-drawn chart as if it were the 20k-swap run.
