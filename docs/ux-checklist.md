# UX checklist

Error and disabled states exercised in the UI. Buttons that cannot run render the reason next to them (`web/components/reason-button.tsx`). The decision logic is `agent/src/ux/reasons.ts`, covered by `agent/test/product.test.ts`.

| Story | State                  | What the user sees                                                                         |
| ----- | ---------------------- | ------------------------------------------------------------------------------------------ |
| D1    | Not connected          | "Connect a wallet"                                                                         |
| D1    | Mock mode              | "Mock mode does not send transactions"                                                     |
| D1    | Shadow / Seeded        | "Deposits are only open for Funded strategies"                                             |
| D1    | Frozen                 | "Frozen strategies do not take deposits"                                                   |
| D1    | Paused                 | "Curator paused deposits"                                                                  |
| D1    | Gate                   | "Gate denied this address"                                                                 |
| D1    | Empty amount           | "Enter an amount"                                                                          |
| D1    | Missing allowance      | Button becomes "Approve token0" / "Approve token1", then the next action after the receipt |
| D3    | Frozen                 | Withdraw stays enabled for a holder                                                        |
| D3    | Manager under bond     | "Bond is locked until unbond after the cooldown"                                           |
| M7    | Still funded           | "Unbond opens after the strategy is Frozen or Retired"                                     |
| M7    | Cooldown               | "Cooldown until …"                                                                         |
| M7    | Seeded or Funded       | Badge "Bond locked"                                                                        |
| M7    | Frozen cooldown        | Badge "Bond locked until …"                                                                |
| D1    | After a transaction    | Hash text. Sepolia and Base Sepolia link the explorer. Anvil stays plain text.             |
| D3    | Shares above balance   | "Amount exceeds your shares"                                                               |
| D4    | Same strategy          | "Pick a different strategy"                                                                |
| D4    | Destination not Funded | "Destination must be Funded"                                                               |
| D4    | Destination gate       | "Destination gate denied this address"                                                     |
| D2    | Module unlinked        | "League deposit opens when the league module is linked"                                    |
| D2    | League weights         | Donut plus a line that states the sum                                                      |
| M2    | Policy miss            | Manage page lists width, alignment, offset, cooldown                                       |
| M4    | Not eligible           | "Not promoted yet" with the missing threshold                                              |
| C1    | Out of bounds          | Create form lists the PRD §4.3 bound that failed                                           |
| C1    | Ready                  | Create pool approves the sensor reserve and broadcasts                                     |
| C2    | Not curator            | "Connected wallet is not this pool's curator"                                              |
| Flow  | Server down            | "Local control server is not running"                                                      |
| Flow  | Vercel                 | Controls hidden, "Disabled on Vercel"                                                      |

A failed chain read shows a status banner and the demo book. `getPool` on a local anvil deployment reads the real config. On a live Funded strategy the capital panel sends `approve`, `deposit`, and `withdraw` with a slippage floor from `previewDeposit` / `previewWithdraw`. Switch sends `switchStrategy` when `previewSwitch` returns shares, stays closed when that view reverts or returns zero, and says when the destination has a gate. The strategy page lists `Switched` events. `settle` on `DEFAULT` succeeds after `roll` and then fills `getHistory`. `/manage` sends `registerStrategy`, `submitTarget`, `setFee`, `setOperator`, `retire`, `postBond`, and `unbond` when the connected wallet is the manager. The bond stays disabled until the shadow is ladder-eligible or fast-tracked, and the button says which. `/admin` sends `createPool` for the connected wallet (that wallet becomes curator), plus `fastTrack` and `pauseDeposits` for the existing curator. The ladder on a new pool is the demo ladder. The keeper settles Shadow, Seeded, and Funded strategies and pokes programs. `tenure keeper --epochs 24` warps anvil time so each of those strategies records 24 observations. Funded settle mints a performance fee in shares when R beats the high-water mark, and a kill can slash bonded shares once. The strategy page reads `FeeCrystallized` and `Slashed` from the hook. `unbond` sends after Frozen or Retired once `unbondAt` has passed. `withdraw` stays disabled for the manager when the remaining shares would fall under `bondedShares`. `depositLeague` and `withdrawLeague` send once `getLeague` succeeds. The keeper calls `rebalanceLeague` when `LEAGUE` is set and every funded strategy can be settled in that pass. A reverted `settle` or `rebalanceLeague` receipt is retried once before the next action. `AlreadyObserved` waits 1.5 seconds and is sent only if a second read succeeds. `LeagueNotReady` and `LeagueAlreadyRebalanced` are not retried. On a live pool, `/manage` says `queueTarget` and `reapply` are not on the Sepolia hook. The button still sends `submitTarget`. The pool table column `Observations` is the recorded count over the count required for the next stage. The app does not send `setReputationSink`, `fundBounty`, or `setBountyCap`. The pool header shows the stored base fee and the stored `dirFeeMaxBps`. On Ethereum Sepolia that cap is 3000 and the deployed hook still charges the stored fee. A live Shadow page says the deployed bytecode credits the raw shadow fee. `getShadowFees` reverts on that hook. `AllowlistGate` and `ERC20BalanceGate` are not deployed with it. Registration still has an optional gate address, and `setGate` still succeeds only in Shadow.
