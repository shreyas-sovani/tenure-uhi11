# UX checklist

Error and disabled states exercised in the UI. Buttons that cannot run render the reason next to them (`web/components/reason-button.tsx`). The decision logic is `agent/src/ux/reasons.ts`, covered by `agent/test/product.test.ts`.

| Story | State                  | What the user sees                                   |
| ----- | ---------------------- | ---------------------------------------------------- |
| D1    | Not connected          | "Connect a wallet"                                   |
| D1    | Mock mode              | "Mock mode does not send transactions"               |
| D1    | Shadow / Seeded        | "Deposits are only open for Funded strategies"       |
| D1    | Frozen                 | "Frozen strategies do not take deposits"             |
| D1    | Paused                 | "Curator paused deposits"                            |
| D1    | Gate                   | "Gate denied this address"                           |
| D1    | Empty amount           | "Enter an amount"                                    |
| D1    | Missing allowance      | Button becomes "Approve token0" / "Approve token1"   |
| D3    | Frozen                 | Withdraw stays enabled                               |
| D3    | Shares above balance   | "Amount exceeds your shares"                         |
| D4    | Same strategy          | "Pick a different strategy"                          |
| D4    | Destination not Funded | "Destination must be Funded"                         |
| D4    | Destination gate       | "Destination gate denied this address"               |
| D2    | League weights         | Donut plus a line that states the sum                |
| M2    | Policy miss            | Manage page lists width, alignment, offset, cooldown |
| M4    | Not eligible           | "Not promoted yet" with the missing threshold        |
| C1    | Out of bounds          | Create form lists the PRD §4.3 bound that failed     |
| C2    | Not curator            | "Connected wallet is not this pool's curator"        |
| Flow  | Server down            | "Local control server is not running"                |
| Flow  | Vercel                 | Controls hidden, "Disabled on Vercel"                |

`getPool`, `getLeague`, and `registerStrategy` are live on a local anvil deployment. A chain read that still reverts shows a status banner and the demo book. `settle` on `DEFAULT` succeeds after `roll` and then fills `getHistory`.
