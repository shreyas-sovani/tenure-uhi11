# Judge Q&A

Short answers. Each one points at a file.

**Why a hook?** The pool has to own the positions, reject other liquidity, and score managers on the same swaps the depositors eat. A vault sitting beside the pool cannot do that. See `docs/video/why-a-hook.md` and `beforeAddLiquidity` in `docs/contracts/interface-v1.md`.

**Shadow dilution.** A shadow's virtual liquidity earns `feeGrowthInside` as if it were real, which overstates fees when it would have been a large share of the pool. P1 stores `L_active / (L_active + Lv)` and promotes on the adjusted number. The raw number stays visible. Noted in README limitations. The exactness test is `contracts/test/unit/Shadow.t.sol`.

**Benchmark choice.** Full-range passive LP started with the same quote value, so inception alpha is zero. A band benchmark is a pool parameter. HODL is display-only (`docs/math.md`, PRD §7.5, `agent/src/math/benchmark.ts`).

**Sybil shadows.** Registration bond with a 10% burn, `maxShadowsPerManager`, and `deflatedT1 = t1 + kDeflate · floor(log2 n)`. Fixture: `fixtures/ladder.json`. Reference: `agent/src/math/ladder.ts`.

**Valuation manipulation.** Block-open ticks, mean of K, so a single-block spike moves the valuation by less than 1/K. The hook records the pre-swap tick in `beforeSwap` (`docs/contracts/architecture.md`, `fixtures/valuation.json`).

**How is this different from Arrakis, Gamma, Bunni, AlphaGrid?** Those are managers or vaults. Tenure is the pool hiring and firing managers, with the score computed from the pool's own fee growth and a passive twin on the same path. No custom curve, no LDF interpreter.

**What happens on demotion?** Freeze reshapes to the pool DEFAULT, clears the operator, and sets `unbondAt` to now plus `bondCooldown`. Deposits stop. A withdraw that would leave the manager under `bondedShares` reverts `BondLocked`. `unbond` clears that lock after Frozen or Retired once the cooldown has passed (`contracts/test/unit/Bond.t.sol`). `/manage` sends that call. The strategy page lists `FeeCrystallized` and `Slashed`. A manager withdraw that would fall under the lock stays disabled (`agent/src/ux/reasons.ts`). A kill inside `mEarly`, or a drawdown at `dSlash`, burns `slashBps` of the bonded shares once and emits `Slashed`. The inventory stays, so other holders receive more tokens per share. Fee shares are not bonded. A freeze removes the id from `fundedIds`, so the next `rebalanceLeague` drops that weight. The capital panel sends `switchStrategy` when `previewSwitch` returns shares (`web/components/capital-panel.tsx`, `contracts/test/unit/Switch.t.sol`).

**Gas.** `docs/contracts/gas.md` and `contracts/.gas-snapshot`. `beforeSwap` stays within 25k gas when it only records the tick. `make -C contracts ci` fails if any contract exceeds 24,576 bytes. The keeper and the UI do not guess gas.

**What breaks in production?** Fee-on-transfer tokens, a malicious program that isn't gas-capped (the interface caps `poke` at 200k and treats a revert as a no-op), oracle staleness if Pyth is turned on, and an L2 sequencer halt. Testnet flow is not mainnet flow. No proxies, no upgrade key.

**Path to mainnet, and who the first managers are.** No mainnet deploy. `createPool` creates `DEFAULT` (strategy id 1, stage Funded) with `VolBandProgram` params `(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)` (`docs/contracts/architecture.md`). Another manager can `registerStrategy` into Shadow and `submitTarget`. `postBond` promotes an eligible or fast-tracked Shadow to Seeded. Funded `settle` mints fee shares when `R` is above `hwmR` (`contracts/test/unit/Fee.t.sol`) and can freeze or slash (`contracts/test/unit/Bond.t.sol`). `depositLeague`, `withdrawLeague`, `rebalanceLeague`, and `switchStrategy` are live (`contracts/test/unit/League.t.sol`, `contracts/test/unit/Switch.t.sol`). The pool page sends the League deposit and withdraw once `getLeague` succeeds. The capital panel sends `switchStrategy` when `previewSwitch` returns shares (`web/components/capital-panel.tsx`). `reapply` is not wired. The hook is on Ethereum Sepolia at `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`. Addresses are in `deployments/ethereum-sepolia.json`.
