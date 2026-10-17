# Smoke test

The six-step fresh-wallet smoke (faucet → mock-token mint → League deposit → follow → switch → withdraw) needs a hook that actually deposits. That is S1 plus the ledger (A1.3), which is not merged. Until then this is the local check:

1. `NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev`
2. Open `/pools`, `/pool/<demo id>`, `/strategy/2`, `/strategy/6`, `/manage`, `/rules`, `/admin`.
3. Confirm every disabled button has a visible reason (`docs/ux-checklist.md`).
4. Change the pool on `/rules` and confirm a threshold changes.
5. On `/strategy/6`, confirm withdraw is not given the frozen-deposit reason.

A Playwright run against anvil is the follow-up once `make -C contracts local` returns a pool that `getPool` can read. Logged as pending in `backlog/HUMAN-TODO-B.md` only for the Owner's optional repeat; the agent reruns the chain smoke itself when S1 is green.
