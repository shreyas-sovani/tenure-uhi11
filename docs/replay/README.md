# Replay charts

The Foundry replay test writes `contracts/out/replay_results.json` (gitignored). The committed record is `docs/contracts/replay.md`: 21,000 Unichain ETH/USDC swaps, 0 skipped, epoch 59, about 8.5s after compile. The ladder is the shortened demo (`n1=8`), not the product `n1=24`.

DEFAULT stays Funded. VolBand-0, VolBand-1, VolBand-2, Intent-0, and Intent-1 reach Funded. FarRange retires. With `kDeflate=5000`, six sybil clones leave Shadow and none is Funded. The deflation-off figure is the number that leave Shadow on the first 4000 swaps (6), not a second full-file Funded count.

```bash
pnpm tenure charts --in contracts/out/replay_results.json --out docs/replay
```

That writes one `<slug>-nav.png` per strategy (NAV, benchmark, and HODL), `promotions.png`, and `sybil.png`. The PNGs in this directory are generated from that JSON. The JSON has no gas table. The full results table is in `docs/contracts/replay.md`.
