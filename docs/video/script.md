# Demo video script (≤ 5:00)

The Owner speaks. Record the product pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`, not the 60-second pool. The deployed Sepolia hook does not charge the directional fee, and `getShadowFees` reverts on it. The shots are in `shotlist.md`. Pool creation, deposit, shadow registration, `postBond`, fee minting, freeze, slash, a League deposit, and `switchStrategy` are on the hook. `make -C contracts local` still runs out of memory in `HookMiner.find`. The anvil snapshot in `deployments/local.json` (hook `0xf7300844…`) predates the fee, the slash, the League, and switch, so those shots need a fresh deploy.

| Time | Say                                                                                                                                                  | On screen                                                               |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| 0:00 | Curated liquidity still allocates by trust. Fees get paid on beta. Managers have no downside.                                                        | Title card                                                              |
| 0:20 | Tenure is a prop firm for LPs inside a Uniswap v4 hook. Shadow, then bond, then capital. Paid only above a high-water mark. Fired on drawdown.       | `/rules` with the ladder                                                |
| 0:50 | These shadows are racing on the same flow. Open one. The range sits on the valuation tick. The score is against a passive twin, not against a story. | `/pool/…` then `/strategy/4`                                            |
| 1:40 | Settlement promotes. The manager posts a bond and becomes Seeded, then Funded. Dana deposits into the League. Weights move.                          | `/strategy/5` then League card, deposit panel                           |
| 2:30 | This epoch made money and paid no fee, because R is under the high-water mark. The next one clears it, and fee shares mint to the manager.           | Fee section on `/strategy/2`                                            |
| 3:10 | Drawdown breaches the kill limit. Frozen, operator revoked, bond slashed. Depositors' NAV per share goes up. Switch to another strategy. No swap.    | `/strategy/6`, switch panel                                             |
| 3:50 | Twenty thousand real swaps, the invariant list, the gas table.                                                                                       | `docs/replay` when S6 exists; until then the fixtures and `pnpm run ci` |
| 4:30 | Why a hook: the pool has to own the positions and keep the score. What's next is on the slide.                                                       | `docs/video/why-a-hook.md`                                              |

Stop before 5:00.
