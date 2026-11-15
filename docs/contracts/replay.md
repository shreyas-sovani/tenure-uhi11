# Replay harness (A5.3)

`contracts/out/` is gitignored. This file is the committed record of the last green run.
Regenerate with `make -C contracts replay`.

# Replay results

Dataset `data/unichain_ethusdc_61233331_61440000.json` (21,000 Unichain ETH/USDC swaps).

Command: `FOUNDRY_PROFILE=replay forge test --match-path test/replay/Replay.t.sol`

Demo ladder (not product defaults): n1=8, n2=4, nMax=40, t1=0, t2=0, c1=0, d1=10000, d2=10000, dKill=800, dSlash=1500, wKill=12, tKill=0, slashBps=5000, mEarly=6, bMin=1000e6, bondReg=25e6, maxShadows=8, kDeflate=5000, epochLength=3600. The shortened ladder is intentional so a promotion can land inside this file.

Swaps are divided by 2 and capped at 0.05 WETH or 100 USDC of the input token. Base fee is 1% (10000). At the dataset's 5 bps, DEFAULT's windowed evidence goes negative and `tKill=0` freezes it. Executed 21000, skipped 0. Pool tick -198170 to -198288 (dataset end tick -198413). Epoch 59. Wall time about 8.5 seconds after compile.

Fee shares are inferred from balances: manager shares above `bondedShares`, plus the curator's shares. DEFAULT fees are the curator's shares above the seed. `t` is WAD.

| id | strategy | stage | n | t | maxDD | promoted | fee shares |
|----|----------|-------|---|---|-------|----------|------------|
| 1 | DEFAULT | Funded | 59 | 5485833006922487844 | 0 | no | 0 |
| 2 | VolBand-0 | Funded | 47 | 5386089098763901192 | 31 | yes | 150114430436838067163 |
| 3 | VolBand-1 | Funded | 47 | 4302962543280956423 | 6 | yes | 85394353338577799124 |
| 4 | VolBand-2 | Funded | 47 | 5130039730487951245 | 34 | yes | 102873308778004093515 |
| 5 | Intent-0 | Funded | 47 | 5130039730487951245 | 34 | yes | 102873308778004093515 |
| 6 | Intent-1 | Funded | 47 | 5130039730487951245 | 34 | yes | 102873308778004093515 |
| 7 | FarRange | Retired | 40 | -4407697186435316972 | 3 | no | 0 |
| 8 | Sybil-0 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |
| 9 | Sybil-1 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |
| 10 | Sybil-2 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |
| 11 | Sybil-3 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |
| 12 | Sybil-4 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |
| 13 | Sybil-5 | Seeded | 51 | -4773035437512778227 | 3 | yes | 0 |

## Sybil

With `kDeflate=5000` on the full file, 0 of 6 sybil strategies are Funded and all 6 leave Shadow.

With `kDeflate=0` on the first 4000 swaps, 6 of 6 leave Shadow. That case is not a second full pass. On the full file every clone still clears the deflated Shadow bar at n=8. None reaches Funded: after `postBond` the evidence mean goes negative, and `t2=0` blocks Seeded to Funded.
