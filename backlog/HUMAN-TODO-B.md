# HUMAN-TODO-B (Owner ticks boxes; agent B re-checks each session)

## Open

- [ ] PR-merge · Publish B's merges to `origin/main` · PENDING-HUMAN · raised at B0.5 by B
      What you need to do: my environment cannot run `gh pr merge` / push `main` (blocked as a shared-state write). Branch `b/p0-bootstrap` (PR #2, CI green) and later `b/*` branches are pushed. Either merge those PRs on GitHub, or let Agent A's next `git push origin main` publish them (my work is already merged into the local `main`).
      Default applied meanwhile: local `git merge --no-ff` into `main` after `pnpm run ci` is green.
      After completion run: `git fetch && git merge origin/main` in `.worktrees/b` (agent re-checks each session).

- [ ] H5.2 · Vercel project · PENDING-HUMAN (raised early; `vercel` CLI is not installed/authenticated)
      What you need to do: create a Vercel project from this repo with root directory `web/`, env `NEXT_PUBLIC_CHAIN_ID=11155111`, optional `NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID`.
      Default applied meanwhile: `docs/deploy-vercel.md` + local `pnpm --filter @tenure/web build && start`; injected-wallet connector works without a WalletConnect id.
      After completion run: `pnpm gen:readme` (fills the live URL once `deployments/vercel.json` exists).

- [ ] B6.3 · Hermes price push · PENDING-HUMAN · raised at B6.3 by B
      What you need to do: Hermes `https://hermes.pyth.network/v2/updates/price/latest` returned HTTP 401 with no API key in `.env`. Provide a Hermes key the keeper can send, or confirm a public URL that returns the ETH/USD update bytes.
      Default applied meanwhile: `tenure pyth-push` parses a Hermes v2 body and calls `updatePriceFeeds` with `getUpdateFee`. The live call stops at HTTP 401. The Sepolia price was not updated. `PythBandProgram` is still not registered on the product hook.
      After completion run: `pnpm tenure pyth-push --rpc https://ethereum-sepolia-rpc.publicnode.com`

## Done
