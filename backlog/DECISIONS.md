# DECISIONS (Owner-edited; agents read only)

Defaults applied by the agents (BACKLOG §0.7 / H0.1). Tick to confirm, or edit the line to change it;
agents re-read this file at the start of every session.

- [ ] (1) Production code may begin now under Atrium's pre-work rule — default: **yes, start now; every line treated as new code**
- [ ] (2) Alumni / returning status — default: **not assumed; no alumni-track claims made anywhere**
- [ ] (3) Project name — default: **Tenure** (`contracts/src/Constants.sol:PROJECT_NAME`, `web/lib/brand.ts`, `agent/src/brand.ts`; rename via `make rename NAME=…` / `pnpm rename --name …`)
- [x] (4) Primary chain — **Ethereum Sepolia (11155111)**, chosen by the Owner on 2026-10-20. Base Sepolia stays the ERC-8004 sink (P1). Canonical v4 addresses and the RPC are in `prd.md` §9 and `docs/contracts/networks.md`.
- [ ] (5) P1 integration order — default: **S1, S2, S3, S4, S5, S9, S6, S7, S8** (Pyth only if deployer has >= 0.1 ETH spare; ERC-8004 live only if Base Sepolia balance >= 0.2 ETH)

## Freeze / submission

SUBMISSION: (not set — write `SUBMISSION: GO` here to freeze features and start Phase 7)

## Demo video

Video URL: (Owner pastes after H7.1)
