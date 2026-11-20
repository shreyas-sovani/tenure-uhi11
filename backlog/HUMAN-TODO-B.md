# HUMAN-TODO-B (Owner ticks boxes; agent B re-checks each session)

## Open

- [ ] H5.3 · Optional owner repeat of the fresh-wallet path · PENDING-HUMAN (optional)
      The agent run is recorded in `docs/smoke/README.md` and `docs/smoke/h53-fresh-wallet.mp4`. It used a private anvil pool, not the Sepolia product pool. A repeat on Sepolia still needs a Funded destination other than the Frozen default strategy.

- [ ] PR-merge · Publish B's merges to `origin/main` · PENDING-HUMAN · raised at B0.5 by B
      What you need to do: my environment cannot run `gh pr merge` / push `main` (blocked as a shared-state write). Branch `b/p0-bootstrap` (PR #2, CI green) and later `b/*` branches are pushed. Either merge those PRs on GitHub, or let Agent A's next `git push origin main` publish them (my work is already merged into the local `main`).
      Default applied meanwhile: local `git merge --no-ff` into `main` after `pnpm run ci` is green.
      After completion run: `git fetch && git merge origin/main` in `.worktrees/b` (agent re-checks each session).

- [ ] H5.2 · Vercel project · PENDING-HUMAN (raised early; `vercel` CLI is not installed/authenticated)
      What you need to do: create a Vercel project from this repo with root directory `web/`, env `NEXT_PUBLIC_CHAIN_ID=11155111`, optional `NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID`.
      Default applied meanwhile: `docs/deploy-vercel.md` + local `pnpm --filter @tenure/web build && start`; injected-wallet connector works without a WalletConnect id.
      After completion run: `pnpm gen:readme` (fills the live URL once `deployments/vercel.json` exists).

## Done

- [x] B6.3 · Hermes price push · done by B
      `pyth_api_key` is set. `tenure pyth-push` mined `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579`. On-chain `publishTime` is 1795203067. `PythBandProgram` is still not registered on the product hook.
