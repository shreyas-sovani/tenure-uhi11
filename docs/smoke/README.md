# Smoke test

`make -C contracts local` creates a WETH/USDC pool and deposits into `DEFAULT` from anvil accounts 0–4. `getPool`, `getValuation`, `getVolatility`, and `sharesOf` succeed. After `roll`, `settle` writes history for `DEFAULT` and for a Shadow (`getHistory`, `getLadderProgress`). A Shadow observation has `aum = 0`. `poke` recenters a program strategy when spot leaves the tau band. `registerStrategy` opens a Shadow for `bondReg` of the quote token, seeds virtual inventory, and mints a 1-wei sensor per leg. `submitTarget` applies a signed range. `postBond` promotes an eligible or fast-tracked Shadow. `fastTrack` and `pauseDeposits` are curator calls. Funded `settle` mints a performance fee in shares when `R` beats the high-water mark, and a kill can slash bonded shares once. `unbond` releases that lock after the cooldown. `depositLeague`, `withdrawLeague`, `rebalanceLeague`, and `switchStrategy` are live on a hook that links `LeagueModule`. The pool page sends the League deposit and withdraw once `getLeague` succeeds. The capital panel sends `switchStrategy` when `previewSwitch` returns shares. The keeper calls `rebalanceLeague` when `LEAGUE` is set and every funded strategy can be settled in that pass. `reapply` still reverts `NotImplemented`. The snapshot in `deployments/local.json` predates the fee, the slash, the League, and switch. The Ethereum Sepolia hook is `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` (`deployments/ethereum-sepolia.json`). `pnpm demo:testnet` prints flow, keeper, and two managers for that pool. Keeper passes on the spacing-10 Sepolia pool have rolled its 600-second epoch. `historyLength` is 10, 9, 9, 10, 8, 10, 10 for strategies 1–7. The pool epoch is 11 and `lastLeagueEpoch` is 11. A settle sometimes mines as a revert after simulation succeeds. The keeper retries that settle once before the next action, and retries `rebalanceLeague` the same way. On the epoch-11 pass the first rebalance receipt reverted (`0xfacf575c3ea562f0bbfe411765f0911d09a15df57014692c7ca13fb7a657cb4c`) and the retry succeeded (`0x2b2534bafb088fb6ff002423e5fec1a9998d9407d2970a5c786ef26bb446b789`). League weights stayed 100% on strategy 1. `contracts/scripts/e2e.sh` and `contracts/scripts/e2e-fees.sh` are Agent A's drivers for a second pool (`0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae`, spacing 1, 60-second epoch) and are not part of this pool. `nextStrategyId` is 15. The product pool stores `dirFeeMaxBps` 3000, and the deployed hook bytecode does not apply that override.

What you can do on anvil today:

1. `anvil &` then `make -C contracts local`.
2. Point a wallet at chain 31337 and open the app (`pnpm --filter @tenure/web dev`).
3. Read the pool from `deployments/local.json` (`defaultPoolId`, `defaultStrategyId` 1).
4. `deposit` / `withdraw` on strategy 1. Mock tokens expose `faucet(uint256)`.
5. `/manage` registers a Shadow and signs `submitTarget`. `postBond` enables when the shadow is eligible or fast-tracked. `unbond` enables after Frozen or Retired once the cooldown has passed. The strategy page lists `FeeCrystallized` and `Slashed`, and shows a bond-lock badge on Seeded and Funded strategies. Transaction status links the hash on Sepolia and Base Sepolia. Anvil has no explorer, so the hash stays text. `/admin` fast-tracks and pauses deposits for the curator.

What still needs the ladder and league modules, so the UI demo book covers it:

1. `NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev`
2. Open `/pools`, `/pool/<demo id>`, `/strategy/2`, `/strategy/6`, `/manage`, `/rules`, `/admin`.
3. Confirm every disabled button has a visible reason (`docs/ux-checklist.md`).
4. Change the pool on `/rules` and confirm a threshold changes.
5. On `/strategy/6`, confirm withdraw is not given the frozen-deposit reason.

The six-step fresh-wallet path (faucet → mint → League deposit → follow a strategy → switch → withdraw) can run against anvil. The Owner's optional repeat stays in `backlog/HUMAN-TODO-B.md`.
