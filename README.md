# Tenure

A prop firm for liquidity providers, enforced by a Uniswap v4 hook.

Live app (Ethereum Sepolia): https://tenure-chi-five.vercel.app

Managers prove themselves in shadow on live flow, earn capital by beating a passive liquidity twin, get paid only above a high-water mark, and get frozen and slashed when they do not.

The interface is frozen (`docs/contracts/interface-v1.md`, `abi/`). On `main`: pool creation, exclusive liquidity, reshape, deposit and withdraw into `DEFAULT`, block-open valuation, realized vol, epoch roll, and `settle` (one observation per epoch for Shadow, Seeded, and Funded). `registerStrategy` opens a Shadow with virtual inventory and a 1-wei sensor per leg. `submitTarget` applies an EIP-712 target from the manager or operator. `poke` asks `VolBandProgram` for a range and does nothing when the program fails or spot is still inside the band. `postBond` promotes an eligible or fast-tracked Shadow to Seeded. `fastTrack` and `pauseDeposits` are curator calls. `settle` promotes Seeded to Funded, freezes on a kill, crystallizes a Funded performance fee in new shares when `R` is above the high-water mark, and burns `slashBps` of bonded shares once when that kill sets the slash flag. `unbond` clears the bond lock after Frozen or Retired and the cooldown. `withdraw` reverts `BondLocked` if the manager would be left under `bondedShares`. `depositLeague`, `withdrawLeague`, `rebalanceLeague`, and `getLeague` are live. `switchStrategy` and `previewSwitch` are live. The capital panel sends the switch when the preview returns shares. Source `queueTarget` stores a signed target and the next swap applies at most one. `reapply` applies that pending target or reverts `NothingQueued`. The Sepolia hook still reverts `reapply` with `NotImplemented`. The web sends `deposit`, `withdraw`, `postBond`, `unbond`, `depositLeague`, `withdrawLeague`, `switchStrategy`, `createPool`, `fastTrack`, and `pauseDeposits`. After Approve on the strategy page, the League panel, `/manage`, or `/admin`, the page waits for the receipt and rereads the allowance, so the next label appears without a reload. `/manage` releases the bond after Frozen or Retired once the cooldown has passed. The strategy page lists `FeeCrystallized` and `Slashed` from the deployment block and shows a bond-lock badge. Transaction status links the hash on Sepolia and Base Sepolia. A manager withdraw that would leave fewer shares than `bondedShares` stays disabled. The keeper settles Shadow, Seeded, and Funded strategies, then calls `rebalanceLeague` when `LEAGUE` is set and every funded strategy can be settled in that pass.

## Architecture

```mermaid
flowchart LR
  Depositor[Depositor wallet] --> Web[Next.js UI]
  Manager[Manager key] --> Agent[tenure CLI]
  Keeper[Keeper] --> Agent
  Web --> Hook[TenureHook]
  Agent --> Hook
  Hook --> PM[v4 PoolManager]
  Flow[Flow simulator] --> SwapTest[PoolSwapTest]
  SwapTest --> PM
```

Liquidity is hook-owned. A target is at most three legs (core, upper wing, lower wing) reshaped without a swap. `beforeSwap` records the block-open tick; `afterSwap` updates realized vol and rolls the epoch when it is due. `settle` writes one observation per epoch (`getHistory`, last 512). The pool page shows `getValuation` and `getVolatility`. The strategy page charts `getHistory` after `settle`. The League holds Funded strategies at capped evidence weights and rebalances without a swap. `switchStrategy` moves a holder's inventory the same way. Module layout: `docs/contracts/architecture.md`.

## Ladder

Shadow, on a refundable registration bond, is scored on live flow with a virtual ledger. Seeded requires evidence, consistency, a drawdown ceiling, and the manager's own bond. Funded is depositor capital. Freeze revokes the operator and reshapes to the pool DEFAULT. Slash burns bonded shares. The exact thresholds are per pool — the `/rules` page reads them from config, and `docs/math.md` has the formulas.

## Math

`agent/src/math` is the reference for PRD §7. `pnpm fixtures` writes `fixtures/*.json` and `docs/math.md`. Integers are decimal strings. Coverage on `agent/src/math` is gated at 95% lines.

## Addresses

| Chain                     | Status                                                                                                                                                                                                                                                                 |
| ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Anvil 31337               | Snapshot in `deployments/local.json`. Hook `0xa903A4e2be203067f432085adB90C24c91b668C0`, pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`, DEFAULT strategy `1`. Restarting anvil and running `make -C contracts local` writes new addresses. |
| Ethereum Sepolia 11155111 | Hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` on PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`. Pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`. Addresses: `deployments/ethereum-sepolia.json`.                              |
| Base Sepolia 84532        | Hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0`, pool `0xc39fa9dcea38609ac27216f302eab36c4e602e42665dfa8ae717a898d1430d5c`. Not the product pool. Addresses: `deployments/base-sepolia.json`.                                                                        |

`pnpm gen:readme` can refresh the address block from `deployments/ethereum-sepolia.json`. This table matches that file.

## How to run

Requirements: Node 20, pnpm 9, Foundry (for the contract side).

```bash
pnpm i
pnpm fixtures          # math fixtures + docs/math.md
anvil &
make -C contracts local          # writes deployments/local.json; then pnpm gen copies the addresses
pnpm tenure --help
pnpm --filter @tenure/web dev          # Ethereum Sepolia by default; switch the wallet to anvil (31337) for the local pool
NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev   # demo book, no chain
```

Agent:

```bash
pnpm tenure keeper --pool "$POOL" --interval 15s --once
pnpm tenure keeper --pool "$POOL" --epochs 24   # anvil only: warp 24 epochs and settle
pnpm tenure flow --pool "$POOL" --dataset data/unichain_ethusdc_61233331_61440000.json --scale 0.01 --speed 20 --wallets 3 --dry-run
pnpm tenure register --pool "$POOL" --fee 500
pnpm tenure manager --strategy 2 --brain volband --every 30s --once
pnpm tenure pyth-push --rpc https://ethereum-sepolia-rpc.publicnode.com
pnpm tenure charts --in contracts/out/replay_results.json --out docs/replay
pnpm tenure control                    # 127.0.0.1:8787 for the admin flow buttons
pnpm demo:local                        # prints the anvil + make local + flow + keeper + managers sequence
pnpm demo:testnet                      # prints flow, keeper, and two managers. Flow reads PoolSwapTest from deployments/ethereum-sepolia.json. `--wallets` is logged and every swap uses FLOW_PRIVATE_KEY. The managers take `--key-env`.
```

`KEEPER_PRIVATE_KEY` and `FLOW_PRIVATE_KEY` come from the environment (see `.env.example`). The default manager key is `OPERATOR_PRIVATE_KEY`, then `FLOW_PRIVATE_KEY`, then anvil account #1. `--key-env` reads only that variable. Sends for one address take a file lock. Never commit `.env`. `tenure register` takes `--backtest`, `--claimed-alpha`, and `--claimed-dd`. The strategy page shows those claims against live alpha and drawdown when the hash is not zero.

Datasets: `data/unichain_ethusdc_61233331_61440000.json` (21,000 swaps) and `data/base_ethusdc_52620203_52700000.json` (10,500). `pnpm tenure validate-data` checks monotone blocks and non-zero amounts.

## Tests

```bash
pnpm run ci     # lint, typecheck, agent vitest, web build
```

`make -C contracts ci` is the contract suite. The last full total recorded in `backlog/STATUS-A.md` is 111 passed, at the switch commit. Replay is separate (`make -C contracts replay`, 21,000 swaps). `pnpm run ci` is lint, typecheck, agent vitest, and the web build. `pnpm ci` is a pnpm builtin, so the script is `pnpm run ci`. Per-op gas: `docs/contracts/gas.md`.

The 21,000-swap replay table is `docs/contracts/replay.md`. Charts from that run are in `docs/replay/`. `contracts/out/replay_results.json` is gitignored and rewritten by `make -C contracts replay`. `contracts/scripts/e2e.sh` and `contracts/scripts/e2e-fees.sh` drive a second Sepolia pool, `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae` (tick spacing 1, 60-second epoch, `n1 = n2 = 1`). The pool in `deployments/ethereum-sepolia.json` stays spacing 10 with a 600-second epoch. The app links that product pool. `nextStrategyId` on the hook is 15 after the fast-pool run. Strategy 14 on the fast pool is not a long-lived Funded position.

## Partner integrations

The Ethereum Sepolia product hook does not call a partner.

- Pyth: `tenure manager --brain pyth` reads the Hermes ETH/USD price and recenters a band. `PythBandProgram` is deployed at `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` and is not registered on the Sepolia hook. It is view-only and uses Sepolia Pyth Core `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. `tenure pyth-push` sends `Authorization: Bearer` from `pyth_api_key` and calls `updatePriceFeeds` on the Sepolia Pyth contract, paying `getUpdateFee`. Push `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579` mined with status 1, fee 1 wei, and `publishTime` 1795203067. At Ethereum Sepolia block 12181055 that publish time was 51173 seconds old. `getPriceUnsafe` on `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` still returns that publish time. The program is still not registered on the product hook. The product pool's valuation tick is 199680 and `maxOffset` is 2000. The fresh ETH/USD price centers near tick 202595, so `poke` would skip that target and would not emit `TargetApplied`.
- ERC-8004: `tenure register-agent --uri https://…` prints the `register(string)` arguments for the Base Sepolia identity registry. The Base Sepolia hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` points at sink `0x63634289880D5ab9D74f43FA7Dc196c1F0605989`. Agent 10730, strategy 2, has one `tenure` / `promoted` feedback row at value 0: `https://erc-8004.quicknode.com/agents/base-sepolia/10730`. The Sepolia product hook does not have `setReputationSink`, and this app does not call `giveFeedback`.

## Prior art and credits

Uniswap v4-core, v4-periphery, and the v4-template. Solady. OpenZeppelin `uniswap-hooks` was considered and not used; the hook code is original. The τ-reset band follows the volatility-band literature. The ladder is a prop-firm structure (prove it, then get capital, then a high-water-mark fee, then a slash). Directional fees and high-water-mark fee shares have prior art in Arrakis, VolatilePair-style inventory fees, and fund accounting; the combination inside one exclusive hook is the product.

## Limitations

A Shadow has virtual inventory and 1-wei sensors. Its observation stores `aum = 0`. Shadow NAV is a counterfactual on other people's flow and is diluted when the pool is thin. Funded `settle` mints fee shares only when `R` beats `hwmR`; the observation's `S` is the pre-fee value, and the share count is the `FeeCrystallized` event. A kill burns `slashBps` of bonded shares once and leaves the inventory in place, so other holders' claim on the tokens rises. Fee shares are not bonded. Source `queueTarget` does not reshape. `reapply` applies the stored target or reverts `NothingQueued` (`contracts/test/unit/LazyApply.t.sol`). The Sepolia hook does not have those calls. The anvil snapshot in `deployments/local.json` is hook `0xa903A4e2be203067f432085adB90C24c91b668C0` from `make -C contracts local`. Restarting anvil and running that command writes new addresses. Valuation is the mean of block-open ticks, not an oracle. Intents can be front-run. The Ethereum Sepolia hook is `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`. Its bytecode does not apply the directional fee. `getPool` on the product pool still stores `dirFeeMaxBps` 3000, and the pool page labels that as the stored cap. A later deploy charges more when a swap adds to the heavy Funded token and less when it reduces the skew. That charged fee is word 5 of the PoolManager `Swap` log, not a `getPool` field. `dirFeeMaxBps == 0` leaves the stored dynamic fee. Source also scales an in-range Shadow leg by `L_active / (L_active + L_virtual)` and adds `getShadowFees`. `AllowlistGate` and `ERC20BalanceGate` are standalone contracts the hook does not deploy. `pnpm gen` exported `getShadowFees`. A call on the Sepolia hook reverts, and a live Shadow page says so. `setGate` is already on that hook and still succeeds only in Shadow. Source pays the caller of a direct `settle` or `roll` a quote-token tip of `min(cap, reserve)` (`contracts/test/unit/Bounty.t.sol`). Cap 0 or reserve 0 pays nothing. The `afterSwap` roll does not pay. The Sepolia hook does not include that payment, and the keeper does not call `fundBounty` or `setBountyCap`. On the Sepolia product pool, DEFAULT (strategy 1) is Frozen for `DrawdownKill`. Its operator is cleared, `fundedIds` is empty, and `unbondAt` is 1794814656. That settle did not emit `Slashed`. A 120-minute publicnode window of flow, keeper, and the two operator managers ended with a keeper log of 9 rolls, 72 settles, 12 league rebalances, and 324 pokes and no reverted line. `getLadderProgress` `n` after that window is 23, 62, 63, 64, 62, 64, 63. `settle` and `rebalanceLeague` pin a 2,000,000 gas limit because the deployed `applyLadder` frame runs out of gas near an 820,000 limit. Promotion from Seeded to Funded needs 12 epochs of 600 seconds, so the fresh-wallet follow cannot finish in 10 minutes on this pool. The Sepolia hook and `VolBandProgram` are full Sourcify matches. Ledger, strategy, league, views, and engine are not, because their source changed after the deploy.

## License

MIT. See `LICENSE`.

## Video

<!-- VIDEO_URL -->

Owner records the demo. The script, shot list, and the "why a hook" slide are in `docs/video/`.
