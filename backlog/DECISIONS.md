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

## Owner review · 2026-11-21

`main` and `origin/main` were `dc71a0e` before this note. Agent A session 56 and Agent B session 88 are the last sessions. Both loops are stopped.

Production app: https://tenure-chi-five.vercel.app

Blocking before submission:

- H7.1 Record the demo (human voice, at most 5:00) and paste the URL in the Demo video section above.
- H7.2 Make https://github.com/shreyas-sovani/tenure-uhi11 public, then submit the Atrium form and the Hook Directory from `docs/submission.md`.

`SUBMISSION: GO` is not set, so Phase 7 has not started. That includes the `v1.0.0` tag, the deep replay re-run, and the final README freeze.

Not blocking:

- H0.1 boxes (1), (2), (3), and (5) stay unticked. Defaults remain in force. Chain (4) is confirmed.
- H0.2 branch protection. A private free-tier repo may not support it. Agents do not force-push.
- H5.1 module Sourcify. The Sepolia hook and `VolBandProgram` match. Ledger, strategy, league, views, and engine were edited after that deploy, so the current source will not match that bytecode.
- H6.0 Pyth poke. `updatePriceFeeds` is already mined. The stored price sits outside the product pool's `maxOffset` of 2000 ticks, so a poke on that pool would not apply.
- H5.3 optional owner repeat of the fresh-wallet path. The agent run is on a private anvil and is recorded in `docs/smoke/`.
- `pnpm gen:readme` has no `agent/src/cli/gen-readme.ts`. The production URL is written in the README, `docs/submission.md`, and `deployments/vercel.json` directly.
