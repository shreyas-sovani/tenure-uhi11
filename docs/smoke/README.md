# Smoke test

`make -C contracts local` creates a WETH/USDC pool and deposits into `DEFAULT` from anvil accounts 0–4. `getPool`, `sharesOf`, and `getLeague` succeed. After `roll`, `settle` on strategy 1 writes history (`getHistory`, `getLadderProgress`). `registerStrategy` opens a Shadow strategy for `bondReg` of the quote token. `depositLeague`, `withdrawLeague`, `rebalanceLeague`, and `switchStrategy` are live. `reapply` still reverts `NotImplemented`.

What you can do on anvil today:

1. `anvil &` then `make -C contracts local`.
2. Point a wallet at chain 31337 and open the app (`pnpm --filter @tenure/web dev`).
3. Read the pool from `deployments/local.json` (`defaultPoolId`, `defaultStrategyId` 1).
4. `deposit` / `withdraw` on strategy 1. Mock tokens expose `faucet(uint256)`.

What still needs the strategy and league modules, so the UI demo book covers it:

1. `NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev`
2. Open `/pools`, `/pool/<demo id>`, `/strategy/2`, `/strategy/6`, `/manage`, `/rules`, `/admin`.
3. Confirm every disabled button has a visible reason (`docs/ux-checklist.md`).
4. Change the pool on `/rules` and confirm a threshold changes.
5. On `/strategy/6`, confirm withdraw is not given the frozen-deposit reason.

The six-step fresh-wallet path (faucet → mint → League deposit → follow a strategy → switch → withdraw) can run against anvil. The Owner's optional repeat stays in `backlog/HUMAN-TODO-B.md`.
