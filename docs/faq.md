# Judge Q&A

Short answers. Each one points at a file.

**Why a hook?** The pool has to own the positions, reject other liquidity, and score managers on the same swaps the depositors eat. A vault sitting beside the pool cannot do that. See `docs/video/why-a-hook.md` and `beforeAddLiquidity` in `docs/contracts/interface-v1.md`.

**Shadow dilution.** A shadow's virtual liquidity earns `feeGrowthInside` as if it were real, which overstates fees when it would have been a large share of the pool. P1 stores `L_active / (L_active + Lv)` and promotes on the adjusted number. The raw number stays visible. Noted in README limitations. The exactness test is `contracts/test/unit/Shadow.t.sol`.

**Benchmark choice.** Full-range passive LP started with the same quote value, so inception alpha is zero. A band benchmark is a pool parameter. HODL is display-only (`docs/math.md`, PRD §7.5, `agent/src/math/benchmark.ts`).

**Sybil shadows.** Registration bond with a 10% burn, `maxShadowsPerManager`, and `deflatedT1 = t1 + kDeflate · floor(log2 n)`. Fixture: `fixtures/ladder.json`. Reference: `agent/src/math/ladder.ts`.

**Valuation manipulation.** Block-open ticks, mean of K, so a single-block spike moves the valuation by less than 1/K. The hook records the pre-swap tick in `beforeSwap` (`docs/contracts/architecture.md`, `fixtures/valuation.json`).

**How is this different from Arrakis, Gamma, Bunni, AlphaGrid?** Those are managers or vaults. Tenure is the pool hiring and firing managers, with the score computed from the pool's own fee growth and a passive twin on the same path. No custom curve, no LDF interpreter.

**What happens on demotion?** Freeze sets the target to DEFAULT, zeros the operator, pulls the strategy out of the League, and starts the unbond clock. Withdrawals and switches stay open. Deposits stop. Slash burns bonded shares only, which raises NAV/share for everyone else. PRD §7.7 and §7.9. The UI copy is on `/strategy/[id]`.

**Gas.** `docs/contracts/gas.md` and `contracts/.gas-snapshot`. `beforeSwap` stays within 25k gas when it only records the tick. `make -C contracts ci` fails if any contract exceeds 24,576 bytes. The keeper and the UI do not guess gas.

**What breaks in production?** Fee-on-transfer tokens, a malicious program that isn't gas-capped (the interface caps `poke` at 200k and treats a revert as a no-op), oracle staleness if Pyth is turned on, and an L2 sequencer halt. Testnet flow is not mainnet flow. No proxies, no upgrade key.

**Path to mainnet, and who the first managers are.** No mainnet deploy. `createPool` creates `DEFAULT` (strategy id 1, stage Funded) with program `VolBandProgram` and params `(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)` (`docs/contracts/architecture.md`). `settle` and `poke` are live on that strategy. Another manager can `registerStrategy` into Shadow (virtual inventory, one sensor per leg) and can `submitTarget`. `settle` writes that shadow's history with `aum = 0`. `postBond` promotes that shadow to Seeded when it is eligible or fast-tracked, and `settle` can promote Seeded to Funded or freeze on a drawdown. Slash is not burned yet, and performance-fee shares are not minted yet.
