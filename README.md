<div align="center">

# Tenure

### A prop firm for liquidity providers, enforced by a Uniswap v4 hook.

**The pool hires managers, scores them on its own swaps, pays them only above a high-water mark, and fires them in the same contract that holds the liquidity.**

[![Contract tests](https://img.shields.io/badge/contract%20tests-147%20passing-brightgreen?style=flat-square)](#tests)
[![Agent tests](https://img.shields.io/badge/agent%20tests-194%20passing-brightgreen?style=flat-square)](#tests)
[![Invariants](https://img.shields.io/badge/invariants-I1%E2%80%93I10-brightgreen?style=flat-square)](#tests)
[![Replay](https://img.shields.io/badge/replay-21%2C000%20real%20swaps-brightgreen?style=flat-square)](#tests)
[![Uniswap v4](https://img.shields.io/badge/Uniswap-v4%20Hook-%23FF007A?style=flat-square)](https://docs.uniswap.org/contracts/v4/overview)
[![Chain](https://img.shields.io/badge/chain-Ethereum%20Sepolia-%23627EEA?style=flat-square)](https://sepolia.etherscan.io/address/0x58bE4CEA138541a235a6064fA5030590Ac1328c0)
[![Live app](https://img.shields.io/badge/live%20app-tenure--chi--five.vercel.app-%230d7480?style=flat-square)](https://tenure-chi-five.vercel.app)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

**[Launch the app](https://tenure-chi-five.vercel.app)** · **[Open the live pool](https://tenure-chi-five.vercel.app/pool/0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1)** · **[The hook on Etherscan](https://sepolia.etherscan.io/address/0x58bE4CEA138541a235a6064fA5030590Ac1328c0)**

[![Watch the demo](https://img.youtube.com/vi/mnvm1224bUE/maxresdefault.jpg)](https://youtu.be/mnvm1224bUE)

▶️ **[Watch the 5-minute demo](https://youtu.be/mnvm1224bUE)**: real wallet, real Sepolia transactions, no mock screens.

</div>

---

## The problem

Liquidity management is a trust game, and LPs always lose it.

A manager collects a fee whether they beat the market or just sat in the pool collecting beta. If the book blows up, the depositors eat the loss and the manager keeps the track record. No bond. No firing. No shared score.

A vault standing next to a Uniswap pool cannot fix this. It does not own the positions. Anyone can still mint liquidity beside it. It cannot score a manager on the same swaps the depositors are sitting in.

## The solution

**Tenure moves the firm inside the pool.**

The hook owns every position and rejects everyone else's liquidity. Managers earn their seat in public:

| Step           | What happens                                                                                       | Who decides                   |
| -------------- | -------------------------------------------------------------------------------------------------- | ----------------------------- |
| 🫥 **Shadow**  | A virtual book, scored on live swaps against a passive full-range twin that walked the same path.  | The hook                      |
| 🔒 **Seeded**  | The manager posts a real bond. It is locked to them.                                               | The hook, from the evidence   |
| 🏦 **Funded**  | Depositor capital is allowed in.                                                                   | The hook, settle after settle |
| 💸 **Paid**    | New fee shares mint **only** when performance clears the high-water mark.                          | The math                      |
| 🧊 **Frozen**  | Drawdown hits the kill line: operator revoked, inventory reshaped to the pool default.             | The hook, no human            |
| 🔥 **Slashed** | A kill that sets the slash flag burns bonded shares, once. Everyone else's tokens-per-share go up. | The hook, no human            |

No oracle. No allowlist. No committee. The score is the pool's own fee growth against its own passive twin.

### The ladder

```mermaid
stateDiagram-v2
    [*] --> Shadow: registerStrategy with a refundable bond
    Shadow --> Seeded: postBond once evidence clears or the curator fast-tracks
    Shadow --> Retired: still ineligible at nMax
    Seeded --> Funded: settle clears n2 and t2 and d2
    Funded --> Frozen: drawdown kill or evidence floor
    Seeded --> Frozen: drawdown kill
    Frozen --> [*]: unbond after the cooldown
    Retired --> [*]: 90 percent of the bond returns
```

## What you get

| Seat            | What Tenure gives you                                                                                                                                                                                                  |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Depositors**  | Follow one manager, or hold the **League**: the funded strategies of the pool at capped evidence weights. When a manager is fired, you can **switch** to another funded strategy in one transaction, with **no swap**. |
| **Managers**    | A permissionless path from zero to depositor capital: shadow book, then bond, then capital. Sign EIP-712 ranges, or point the strategy at the on-chain `VolBandProgram`.                                               |
| **Curators**    | Create pools, fast-track a shadow, pause deposits. Curators **cannot move funds**.                                                                                                                                     |
| **Integrators** | One hook address, one frozen ABI (`docs/contracts/interface-v1.md`). Reads for every number on every screen.                                                                                                           |

## Try it in 60 seconds

**[tenure-chi-five.vercel.app](https://tenure-chi-five.vercel.app)** · Ethereum Sepolia · any injected wallet · mock tokens

| Click                                                   | What you will see                                                                                                                          |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| [**Rules**](https://tenure-chi-five.vercel.app/rules)   | The ladder, fees, and formulas, read live from `getPool`. Flip the pool selector and the numbers change.                                   |
| [**Pools**](https://tenure-chi-five.vercel.app/pools)   | Every pool, its valuation, its epoch, and how many strategies sit at each stage.                                                           |
| **A pool**                                              | The strategy table (stage, observations, evidence, drawdown, fee, League weight) and the League donut that always sums to 100%.            |
| **A strategy**                                          | The reason it is or is not promoted, in one sentence from the contract. NAV vs benchmark vs HODL, the range ribbon, and every observation. |
| **Mint, Deposit, Switch** (on a Funded strategy)        | Real transactions. The button changes label by itself after each receipt, and every disabled button prints its reason.                     |
| [**Manage**](https://tenure-chi-five.vercel.app/manage) | Register a shadow, sign a target, post a bond, unbond. A policy miss shows the exact rule that failed.                                     |
| [**Admin**](https://tenure-chi-five.vercel.app/admin)   | Create a pool inside the global bounds. Curator-only fast-track and pause.                                                                 |

<details>
<summary><b>What every disabled button is telling you</b></summary>

| Message                                                             | Why                                                      |
| ------------------------------------------------------------------- | -------------------------------------------------------- |
| Deposits are only open for Funded strategies                        | Shadow and Seeded books have not earned depositor money. |
| Frozen strategies do not take deposits                              | The hook already fired this book.                        |
| Bond is locked until unbond after the cooldown                      | The manager's skin in the game cannot leave early.       |
| Destination must be Funded                                          | A switch only lands in a book that earned it.            |
| Not promoted yet: need N observations, evidence X, drawdown under Y | The exact missing threshold.                             |

</details>

## Proof

Everything below is a transaction you can open.

**The demo, on the live product pool** (hook `0x58bE…28c0`, all receipts status `1`):

| Step                            | Transaction                                                                                                             | What it proves                                                  |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| Curator fast-tracks Strategy 4  | [`0x778dbae3…fa53`](https://sepolia.etherscan.io/tx/0x778dbae323243c3421ce4f96223750ddec1eb9eaaaddb6e11ab78b2b7983fa53) | `FastTracked`. The evidence check is waived, the bond is not.   |
| Manager posts the bond          | [`0xb87e02e0…3a94`](https://sepolia.etherscan.io/tx/0xb87e02e0be938a238a28cb263430ddfcba62f7f08a5751bf7c86f9432f3d3a94) | `BondPosted`. Shadow → **Seeded**, shares locked.               |
| Depositor buys into Strategy 14 | [`0x06f53d7c…5bac`](https://sepolia.etherscan.io/tx/0x06f53d7cbea60363381fae6bcf4786acf5740b6ff4871628aab9736ad25f5bac) | Real shares in a Funded book.                                   |
| Depositor switches to DEFAULT   | [`0x2576af34…51c4`](https://sepolia.etherscan.io/tx/0x2576af34fe2afef8bfeb6c325947d01ea1da27f5f404227665e5b574049e51c4) | The hook emits `Switched`. The PoolManager emits **no `Swap`**. |

**The ladder firing on its own** (no human in the loop):

| Event                                           | Transaction                                                                                                             | What happened                                                                             |
| ----------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Fee minted, then freeze, then slash (fast pool) | [`0x3797c0b6…ce24`](https://sepolia.etherscan.io/tx/0x3797c0b66087ca2b8de9835f06c27405c7272a9b2e8640b540171c4523d5ce24) | One settle: `FeeCrystallized`, `Settled`, `Slashed`, `Frozen`.                            |
| Promotion (fast pool)                           | [`0xcf01b12c…97ec`](https://sepolia.etherscan.io/tx/0xcf01b12c7c5961a6b9ec622e9fcde226697d7275de01bea2c139fd7c498397ec) | A positive-alpha settle ends in `Promoted`.                                               |
| DEFAULT fired on drawdown                       | [`0x531506f6…1963`](https://sepolia.etherscan.io/tx/0x531506f67ac3d4b41e70938d8e7c7f7f8ea1a6d855233b8d76eff95ba5dd1963) | `Frozen`, reason `DrawdownKill`. The pool's own default strategy, fired by its own rules. |

**Endurance:** a 120-minute run on the product pool (flow, keeper, two managers) logged **9 rolls, 72 settles, 12 League rebalances, 324 pokes, and zero reverted lines**.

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

One address, one ABI. `TenureHook` runs the callbacks, the epoch roll, and `settle`. Every other entry point `delegatecall`s a module over shared storage:

| Module           | Owns                                                        |
| ---------------- | ----------------------------------------------------------- |
| `LedgerModule`   | `createPool`, deposit, withdraw, previews, the registry     |
| `EngineModule`   | reshape, accrue, the share math                             |
| `StrategyModule` | `submitTarget`, `poke`, `postBond`, fees, the ladder, slash |
| `LeagueModule`   | `depositLeague`, `rebalanceLeague`, `switchStrategy`        |
| `ViewModule`     | every read the UI makes                                     |

Liquidity is hook-owned. A target is at most three legs (core plus two wings), reshaped **without a swap**. `beforeSwap` records the block-open tick and stays within **25,000 gas** when it only records. `afterSwap` updates realized volatility and rolls the epoch when it is due. `settle` writes one observation per epoch. Details: [`docs/contracts/architecture.md`](docs/contracts/architecture.md).

## Ladder

Thresholds are **per pool**. The live product pool asks:

| Gate            | Requirement                                                                                                                  |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Shadow → Seeded | **24** observations, evidence `t ≥ 2 + 0.5·log2(shadows)`, drawdown ≤ **3%**, consistency ≥ **55%**, bond of **1,000** quote |
| Seeded → Funded | **12** more observations, `t ≥ 1.5`, drawdown ≤ **4%**                                                                       |
| Freeze          | Drawdown ≥ **6%**, or a Funded window whose evidence falls through the floor                                                 |
| Slash           | **50%** of bonded shares at drawdown ≥ **10%**, once                                                                         |
| Retire          | Still ineligible at **96** observations: 90% of the registration bond returns                                                |
| Epoch           | **600 seconds**                                                                                                              |

The sybil guard is in the threshold itself: each doubling of the shadows one manager runs raises that manager's own evidence bar (`deflatedT1`). Open [`/rules`](https://tenure-chi-five.vercel.app/rules) to see it live.

## Math

`agent/src/math` is the reference for every formula. `pnpm fixtures` writes `fixtures/*.json` and [`docs/math.md`](docs/math.md). Integers are decimal strings, so a Solidity test and a TypeScript test read the same file.

```
α        = r_strategy − r_benchmark
t        = mean(α) · √n / std(α)
R'       = R · (1 + r_strategy) / (1 + r_benchmark)
feeShares = totalShares · (R − hwm) / R · perfFeeBps / 10000      when R > hwm
```

**584 fixture cases** (reshape, benchmark, scoring, fee, ladder, valuation, volatility, EIP-712) pin the contract to this reference.

## Addresses

**Ethereum Sepolia (11155111)**. This is the product deployment.

| Contract                | Address                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| **TenureHook**          | [`0x58bE4CEA138541a235a6064fA5030590Ac1328c0`](https://sepolia.etherscan.io/address/0x58bE4CEA138541a235a6064fA5030590Ac1328c0) |
| PoolManager (canonical) | [`0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`](https://sepolia.etherscan.io/address/0xE03A1074c86CFeDd5C142C4F04F1a1536e203543) |
| Product pool id         | `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` (spacing 10, epoch 600s)                                   |
| Fast pool id            | `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae` (spacing 1, epoch 60s)                                     |
| VolBandProgram          | [`0x83ee93675B62c350bc0783224138181bB6ED4c1f`](https://sepolia.etherscan.io/address/0x83ee93675B62c350bc0783224138181bB6ED4c1f) |

The hook and `VolBandProgram` are full Sourcify matches. All addresses live in [`deployments/ethereum-sepolia.json`](deployments/ethereum-sepolia.json).

<details>
<summary><b>Modules, tokens, and other chains</b></summary>

| Contract                                 | Address                                                                                                                         |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| LedgerModule                             | `0x484E54c1cB5908EF66464ADCceCD7B5CA76b4436`                                                                                    |
| EngineModule                             | `0x1Bf59A934ea80B2230A6a5936E13171dC2C88Fa4`                                                                                    |
| StrategyModule                           | `0xb1E557681DbF97fd03C5C4f5aDf2B921ffeC7F6d`                                                                                    |
| LeagueModule                             | `0xdD2618b37044e9befD73B11AEa6bF5557A1E4967`                                                                                    |
| ViewModule                               | `0x2aD12f3021a8D4A79c27b78c1a739edf17Ec6bb5`                                                                                    |
| Mock WETH                                | `0xc6c7e9785adac4087fc871d58e1258f31fa92256`                                                                                    |
| Mock USDC                                | `0x82D2C7168a98cfD53BA2cb33B6175fB0a45879bE`                                                                                    |
| PoolSwapTest                             | `0x9B6b46e2c869aa39918Db7f52f5557FE577B6eEe`                                                                                    |
| Base Sepolia hook (not the product pool) | `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0`                                                                                    |
| Anvil snapshot                           | Hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. Restarting anvil and running `make -C contracts local` writes new addresses. |

</details>

## How to run

Requirements: Node 20, pnpm 9, Foundry.

```bash
pnpm i
pnpm fixtures                       # math fixtures + docs/math.md
pnpm --filter @tenure/web dev       # Ethereum Sepolia by default
NEXT_PUBLIC_MOCK=1 pnpm --filter @tenure/web dev   # demo book, no chain
```

<details>
<summary><b>Run your own pool locally (anvil)</b></summary>

```bash
anvil &
make -C contracts local             # writes deployments/local.json; then pnpm gen copies the addresses
pnpm tenure --help
pnpm tenure keeper --pool "$POOL" --epochs 24      # anvil only: warp 24 epochs and settle
pnpm tenure flow --pool "$POOL" --dataset data/unichain_ethusdc_61233331_61440000.json --scale 0.01 --speed 20 --wallets 3 --dry-run
pnpm tenure register --pool "$POOL" --fee 500
pnpm tenure manager --strategy 2 --brain volband --every 30s --once
pnpm tenure control                 # 127.0.0.1:8787 for the admin flow buttons
pnpm demo:local                     # prints the whole sequence
```

</details>

<details>
<summary><b>Run the Sepolia loop</b></summary>

```bash
pnpm demo:testnet                   # prints flow, keeper, and two managers for the product pool
pnpm tenure keeper --pool "$POOL" --interval 15s --once
pnpm tenure pyth-push --rpc https://ethereum-sepolia-rpc.publicnode.com
```

`KEEPER_PRIVATE_KEY` and `FLOW_PRIVATE_KEY` come from the environment (see `.env.example`). Sends for one address take a file lock. Never commit `.env`.

</details>

Datasets: `data/unichain_ethusdc_61233331_61440000.json` (21,000 swaps) and `data/base_ethusdc_52620203_52700000.json` (10,500). `pnpm tenure validate-data` checks monotone blocks and non-zero amounts.

## Tests

```bash
pnpm run ci                         # lint, typecheck, agent vitest, web build
make -C contracts ci                # the contract suite + the 24,576-byte size gate
```

| Suite                        | Result                                                      | What it guarantees                                                                                                                                                |
| ---------------------------- | ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Contracts (`contracts/test`) | **147 passing** (last full CI total, `backlog/STATUS-A.md`) | Unit, fuzz, and invariant suites across the hook and its modules. The replay runs separately (below).                                                             |
| Agent (`agent/test`)         | **194 passing** across 27 files                             | Math, CLI, keeper, EIP-712, UX reasons, product logic.                                                                                                            |
| Invariants **I1–I10**        | Passing                                                     | Solvency, exclusivity, no dilution, fee only above the mark, bond lock, slash bounded, sensor accounting, policy auth, roll bounded, League never emits a `Swap`. |
| Math fixtures                | **584 cases**                                               | The contract and the TypeScript reference agree on every case.                                                                                                    |
| Replay                       | **21,000 real Unichain swaps**, 0 skipped                   | See below.                                                                                                                                                        |
| Gas                          | `beforeSwap` ≤ 25k, `afterSwap` vol step ≤ 10k, `roll` O(1) | [`docs/contracts/gas.md`](docs/contracts/gas.md). Every contract is under the 24,576-byte limit.                                                                  |

<details>
<summary><b>The 21,000-swap replay</b></summary>

Real ETH/USDC flow, replayed through the hook in about **8.5 seconds**. The ladder is the shortened demo (`n1=8`) so a promotion can land inside the file.

| Strategy        | Stage at the end                          | Promoted |
| --------------- | ----------------------------------------- | -------- |
| DEFAULT         | Funded                                    | n/a      |
| VolBand ×3      | **Funded**                                | yes      |
| Intent ×2       | **Funded**                                | yes      |
| FarRange        | **Retired**                               | no       |
| Sybil clones ×6 | Seeded, **none Funded** with deflation on | no       |

Full table: [`docs/contracts/replay.md`](docs/contracts/replay.md). Reproduce with `make -C contracts replay`.

</details>

## Partner integrations

The product hook does not call a partner. Two integrations are built and exercised around it:

- **Pyth.** `tenure manager --brain pyth` recenters a band from the Hermes ETH/USD price. `tenure pyth-push` sent a real `updatePriceFeeds` ([`0xf1cc02e7…d579`](https://sepolia.etherscan.io/tx/0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579)). `PythBandProgram` ([`0xe4cF…5005`](https://sepolia.etherscan.io/address/0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005)) is deployed and view-only. It is **not registered** on the product hook: the fresh price centers outside this pool's `maxOffset`, so a poke would skip it.
- **ERC-8004.** `tenure register-agent` prints the registry call. The Base Sepolia hook `0x0358…e8c0` points at sink `0x6363…5989`, and agent [10730](https://erc-8004.quicknode.com/agents/base-sepolia/10730) carries one `tenure` / `promoted` feedback row. The Sepolia product hook has no reputation sink.

## Prior art and credits

Uniswap v4-core, v4-periphery, and the v4-template. Solady. OpenZeppelin `uniswap-hooks` was considered and not used; the hook code is original. The τ-reset band follows the volatility-band literature. The ladder is a prop-firm structure: prove it, then get capital, then a high-water-mark fee, then a slash. Directional fees and high-water-mark fee shares have prior art in Arrakis, VolatilePair-style inventory fees, and fund accounting. The combination inside one exclusive hook is the product.

## Limitations

We would rather tell you than have you find it.

- **Testnet only.** Mock tokens, unaudited, no mainnet deploy. Testnet flow is not mainnet flow.
- **Source is ahead of the deployed bytecode.** These ship in `contracts/src` with tests, and the Sepolia hook was not redeployed: the directional LP fee (the cap is stored, the charge is not applied), the capacity-adjusted shadow fee (`getShadowFees` reverts on Sepolia), `queueTarget` and `reapply`, the reputation sink, the keeper bounty, and the gate contracts.
- **A Shadow is a counterfactual.** Virtual inventory, 1-wei sensors, `aum = 0`, diluted when the pool is thin.
- **Valuation is the mean of block-open ticks, not an oracle.** Intents can be front-run.
- **The live product book is honest, not flattering.** DEFAULT was frozen by a drawdown kill, and no Funded strategy holds depositor money there today. The fast pool is where promotions are visible.
- **Gas.** `settle` and `rebalanceLeague` send with a 2,000,000 gas limit because the deployed `applyLadder` frame runs out near 820,000.

More: [`docs/faq.md`](docs/faq.md) answers the judge questions, each pointing at a file.

## License

MIT. See [`LICENSE`](LICENSE).

## Video

▶️ **[Watch the demo on YouTube](https://youtu.be/mnvm1224bUE)**

The script, shot list, and the "why a hook" slide are in [`docs/video/`](docs/video/).

<!-- VIDEO_URL: https://youtu.be/mnvm1224bUE -->
