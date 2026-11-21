# HUMAN-TODO-B (Owner ticks boxes; agent B re-checks each session)

## Open

- [ ] H5.3 · Optional owner repeat of the fresh-wallet path · PENDING-HUMAN (optional)
      The agent run is recorded in `docs/smoke/README.md` and `docs/smoke/h53-fresh-wallet.mp4`. It used a private anvil pool, not the Sepolia product pool. A repeat on Sepolia still needs a Funded destination other than the Frozen default strategy.

## Done

- [x] H5.2 · Vercel project · done 2026-11-21 by the Owner
      Production: https://tenure-chi-five.vercel.app
      Project `tenure`, root directory `web`, Node 24.x. Env on production and preview: `NEXT_PUBLIC_CHAIN_ID=11155111`, `NEXT_PUBLIC_ETH_SEPOLIA_RPC=https://ethereum-sepolia-rpc.publicnode.com`, `NEXT_PUBLIC_VERCEL=1`. No WalletConnect project id; the injected wallet is the connector. `deployments/vercel.json` holds the URL. `pnpm gen:readme` could not run because `agent/src/cli/gen-readme.ts` is not in the tree. The URL is written in the README and `docs/submission.md` directly.
- [x] PR-merge · Publish B's merges to `origin/main` · done 2026-11-21
      `origin/main` was already `dc71a0e`, the same commit as local `main` and `b/p1-product`, before the production-URL commit.

- [x] B6.3 · Hermes price push · done by B
      `pyth_api_key` is set. `tenure pyth-push` mined `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579`. On-chain `publishTime` is 1795203067. `PythBandProgram` is still not registered on the product hook.
