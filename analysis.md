# UHI11 Hookathon — Research & Analysis

**Deployment chain (Owner, 2026-10-20): Ethereum Sepolia (11155111).** The research below originally recommended Unichain Sepolia. That recommendation is superseded. Current addresses are in `docs/contracts/networks.md` and `prd.md` §9.

**Theme:** Active Management & Curation ("Curated Liquidity")
**Window:** Hookathon Nov 16 – Dec 3, 2026 · Demo Day Dec 11, 2026 · Today: Oct 17, 2026
**Constraints from the owner:** testnet only, zero upfront cost, front end required, 100% working end-to-end, highly original, technically deep, "something Uniswap is looking for", no copying of existing hook ideas.

---

## 0. Executive summary

**Recommendation: build "Brinson" — a Uniswap v4 hook that turns a single pool into an on-chain multi-manager fund.**

Depositors put capital into one vault. Any number of *pods* (human curators, automated strategies, or AI agents) compete to manage that capital inside the pool. The hook — because it sits in the swap path and owns every position — is the auditor: at every epoch it measures each pod's **excess return over a passive liquidity twin on the same flow and same price path**, promotes pods that beat passive liquidity, demotes and slashes pods that don't, pays performance fees only above a high-water mark, and re-allocates capital by verified track record. New managers start in **shadow mode**: zero depositor capital, but their virtual positions are scored on *live* order flow using Uniswap v4's own fee-growth accounting, so they earn their first allocation by proof rather than by reputation.

Why this beats the field:

| Judging criterion (weight) | Why Brinson scores |
|---|---|
| Original idea (30%) | No existing hook, vault, or protocol allocates capital across competing liquidity managers using an **on-chain, oracle-free, adverse-selection-adjusted attribution** computed by the pool itself. "Shadow pods" (paper-trading on live flow via v4 `feeGrowthInside`) are new. The product is the on-chain analogue of a multi-manager "pod shop" (Millennium/Citadel model) — literally the "Wall Street-caliber portfolio management" the theme asks for — with accountability that TradFi can't offer. |
| Unique execution (25%) | Uses v4 primitives most entrants won't touch: hook-owned per-pod positions (salted), `beforeAddLiquidity` gating for a curated-only pool, a truncated geometric-mean oracle maintained in `afterSwap`, exact per-pod attribution from v4 position accounting, closed-form passive twin, Brinson–Fachler attribution (allocation vs. selection effect) on the front end, and a replay harness that scores pods on thousands of real swaps. |
| Impact (20%) | Addresses the two live problems in the theme's own source material: (1) the measured **active–passive gap** — passive LPs are structurally extracted by active LPs in concentrated-liquidity pools (arXiv 2609.37963, Sept 2026); (2) **curator accountability** — the Nov 2025 Stream/xUSD collapse showed curated vaults rely on trust and post-hoc blame (Re7, MEV Capital haircuts). Brinson makes curation permissionless *and* accountable, and it is a reusable primitive: attach the hook, and any pool becomes a fund. |
| Functionality (15%) | Everything runs on Ethereum Sepolia with free infra. The design was chosen so that the core scoring is cheap and exact (an epoch-level identity replaces per-swap work). |
| Presentation (10%) | One-sentence pitch: *"The pool that hires, audits, promotes and fires its own liquidity managers."* The demo has a visible villain (a greedy narrow-range pod picked off by toxic flow) and a hero (a shadow pod that earns promotion). |

The remainder of this document shows the research behind this, the alternatives considered, the second adversarial pass that found flaws in the first pass, and the feasibility/timeline analysis. The PRD (`prd.md`) specifies the product.

---

## 1. Research pass 1 — the landscape

### 1.1 The Hookathon itself

Facts (atrium.academy, blog.atrium.academy):

- UHI11 is the 4th 2026 cohort; theme "Active Management & Curation". Hookathon Nov 16 – Dec 3; Demo Day Dec 11. Judges have included VCs (Variant, a16z, Dragonfly, USV) and researchers. Uniswap Foundation is title sponsor; each cohort has had ≥ $15k in prizes; partner prizes have been ~$1,000–1,500 each (e.g., Lambda won $1,000 Uniswap theme + $1,500 Reactive).
- Binary gates: public repo (correct branch), ≤5-min human-voice video, valid v4 hook, code written during the window, README listing partner integrations and where they live, no copied code, tests **or** a front end (we will ship both).
- The theme's five suggested directions are the rubric the theme prize will be scored against: vault/token-gated modules; curated LP networks (copy-trading for LP); auto-rebalancing from off-chain signals/oracles/ML; performance fees, backtesting, migration; **reputation-weighted curation where top performers gain AUM**.
- Partner sponsors for UHI11 are **not yet announced** publicly. Sponsors in 2026 cohorts: Reactive Network (UHI8, UHI9), Unichain (UHI8), Chainlink (VRF used by UHI10's "Wick"), plus historical EigenLayer, Circle, Arbitrum, Flaunch, Fhenix, Ink, Across. Plan: build with Unichain + Pyth + ERC-8004 as zero-cost integrations, and keep Reactive Network / Chainlink as drop-in optional modules to activate once the sponsor list is known.

What recent winners look like (the bar):

| Cohort | Winner | What made it win |
|---|---|---|
| UHI10 | **Hindsight** | Ex-post fee: refundable bond, checked 15s later on Unichain flashblocks; re-priced on 55,822 real mainnet swaps. Empirical, mechanism-first. |
| UHI10 | **Markout** | Pool keeps 24s of its own price memory; spot lane + batch lane; reversion insurance. Microstructure vocabulary. |
| UHI10 | **Wick** | Candle auction with Chainlink VRF close block; uniform clearing price. Clever, partner-integrated. |
| UHI10 (alumni) | **HYDRA** | MEV recapture into permanent liquidity; invariant fuzzing + Halmos symbolic proof + CI grep guards; 10,000-block simulation. Verification as a feature. |
| UHI9 | **Lambda** | LVR ⇋ perp funding identity; hedges on Hyperliquid via Reactive; honest about pivots in README. |
| UHI9 | **ybAMM** | YieldBasis L=2 on one Euler credit account; "IL cancels in the algebra". |
| UHI8 | **Proven Protocol** | KPI-vested LP locks tracked in `afterSwap`; Reactive risk scoring. |

Patterns: (1) a single sharp mechanism with a one-line thesis, (2) research vocabulary used correctly (markout, LVR, adverse selection), (3) evidence — replays on real swap data, simulations, invariants/proofs, (4) a memorable name, (5) partner integrations that are load-bearing, not decorative, (6) honest limitations sections.

### 1.2 The theme, decoded — and what the competition will build

Reading the brief literally, the median submission will be: *an ERC-4626-style vault + a "curator" role that sets a range + a performance fee + a leaderboard page*, possibly with a Chainlink/Pyth trigger that recenters the range. Several will add copy-trading (follow a wallet's LP moves). A few will do "AI agent manages the range". These are all variations of **"trust a manager, measure PnL afterwards"**. They will be hard to distinguish from Arrakis/Gamma/Steer-lite, and judges will have seen the pattern.

The unclaimed, higher-value ground is the *last* bullet of the brief — "reputation-weighted curation where top performers gain increased AUM" — done **rigorously**: who measures performance, how is it made un-gameable, how does capital actually move, and how do new managers get in without a brand.

### 1.3 The incumbents: active LP management today

| Product | How allocation/strategy is decided | Scoring of managers | Notes |
|---|---|---|---|
| **Arrakis** (v4 hooks live, $50M+ TVL) | Arrakis' own off-chain engine; private hook; dynamic fees; "price convergence" | None (Arrakis is the manager) | Closed, single-manager |
| **Gamma** | Gamma-run vaults; limit-order hook | None | Single-manager |
| **Bunni v2** | LP picks a Liquidity Density Function; autonomous rebalancing; am-AMM fee-right auction; rehypothecation | None | Strategy = parametric shape; manager rights auctioned (fees), not earned |
| **Steer Smart Pools** | Strategy "bundles" (NFTs) run off-chain by keepers; 5% perf fee to bundle owner | None on-chain; users pick | Closest "strategy marketplace"; selection is manual |
| **Charm Alpha Vaults** | Open-source passive rebalancing (base + limit order) | — | Single rule |
| **Uniswap Labs ALF / DualPoolHook** (audited Jul 2026) | Owner-configured JIT buckets; ERC-4626 rehypothecation; URC-4 `IALFHook` quoting | — | Signals Uniswap's direction: hooks that *own and shape* liquidity, report TVL (URC-3), and are router-quotable |
| **Yearn V3 allocator vaults** | `DebtAllocator` target ratios set by managers/off-chain DOA optimizer | Off-chain | Allocation is a role, not a verified measure |
| **Morpho / Euler curated vaults** | Curator + allocator roles; caps and queues | Off-chain reputation | $6B+ in curated TVL; the "curator" model the theme borrows from |
| **Hyperliquid user vaults** | Leader trades; 5% skin in the game; 10% perf fee above HWM | Public fills; followers judge | Copy-trading archetype |
| **LP Agent "Copy LP"** (Robinhood Chain v3/v4) | Off-chain copier mirrors a leader wallet's LP moves | Leaderboard off-chain | Pure copy-trading for LP |
| **AlphaEngine** (UHI6; Fhenix/EigenLayer) | Strategists submit encrypted strategies; AVS simulates and ranks; winners get capital | Off-chain AVS attestation | Prior art for "strategy competition"; privacy-centric, off-chain scored |
| **AgentFloat** (X Layer testnet) | Shadow strategy registry; an off-chain "brain" posts scores; owner-gated promote | Off-chain, owner-posted | Prior art for "shadow strategies" — but scoring is off-chain and trusted |
| **Lockstep** | Agents post collateral (ERC-8210) to attract investor capital; swap-only | Deterministic end-of-term evaluator | Collateral-backed agents, not LP management |
| **AutoVaults / DMMF** (arXiv 2507.00978) | Framework paper: multi-manager fund with validated strategies and performance-sensitive reallocation | Conceptual | No implementation; not AMM-specific |

Conclusion: **nobody allocates among competing LP managers using an on-chain, verifiable, adverse-selection-aware measure computed by the venue itself**, and nobody lets managers earn capital through zero-risk shadow performance scored by the protocol.

### 1.4 What Uniswap is signalling it wants

- **Hooks Product Strategy** (Uniswap Foundation): LP profitability, LVR mitigation/redistribution, dynamic fees, vault automation, rehypothecation, security tooling.
- **Hook Design Lab cohort 0**: JIT, dynamic fees, rehypothecation.
- **Uniswap Labs ALF + URC-2/3/4** (2026): standardising hooks that own liquidity and must report TVL/effective liquidity (`IHookStats`) and be quotable by routers. A hook that *owns positions on behalf of a vault* is now a first-class pattern at Uniswap Labs; Brinson is a natural extension (competing managers instead of a single owner-configured distribution) and stays router-compatible because it uses no return deltas.
- **Unichain**: 200ms flashblocks, cheap gas; Unichain-specific prizes have appeared (UHI8) and UHI10's winner Hindsight was built around Unichain flashblocks.
- **Uniswap Developer Platform/API** events for UHI builders — a free quote API we can use in the front end's swap panel (optional).

### 1.5 The research frontier that matters for this theme

1. **LVR** (Milionis, Moallemi, Roughgarden, Zhang): LP loss vs. a rebalancing portfolio scales with σ²; fees recapture part; dynamic fees and better pricing reduce it.
2. **am-AMM** (Adams, Moallemi, Reynolds, Robinson, 2024): auction the pool-manager role; Bunni implements it for fee rights. Key idea we borrow: *manager rights are a scarce thing that should be assigned by a mechanism*. We assign them by verified performance instead of rent.
3. **"Not All LPs Are Equal: The Active–Passive Gap"** (arXiv 2609.37963, Sept 2026): markout-based decomposition of pool P&L into active vs. passive components; **passive LPs systematically underperform the pool aggregate in v3/v4**, widest at 5 bps tiers and on Ethereum; introduces (a) a swap-level markout attributed by liquidity share and (b) an "infinitesimal passive LP" benchmark computed from the price path alone. This is the scientific basis for both *why* passive capital should delegate and *how* to score managers.
4. **τ-reset / dynamic LP strategies** (arXiv 2505.15338): ML-optimised rebalancing gives 13–23% more fees than uniform in backtests but IL dominates risk — i.e., naive "auto-rebalancing" is not automatically good; you need measurement.
5. **Curation as infrastructure** (kpk / DefiLlama research, 2026): the winning curator model is "bounded authority enforced by rules", automated exits, caps — not discretionary managers. Brinson's *mandates* encode exactly this.
6. **ERC-8004 Trustless Agents** (live on mainnet Jan 2026; deployed on Unichain Sepolia at the vanity `0x8004…` addresses): portable identity + reputation registries for agents. Pods can be agents; Brinson can publish verified reputation.

### 1.6 Technical primitives verified (v4-core / v4-periphery)

- Hooks can own positions: inside `unlockCallback` the hook calls `poolManager.modifyLiquidity` and becomes the position owner; position key = `keccak256(owner, tickLower, tickUpper, salt)` → one position per (pod, bucket) via salts. (OpenZeppelin `BaseCustomAccounting`, Uniswap `DualPoolHook` use this.)
- `beforeAddLiquidity` / `beforeRemoveLiquidity` can restrict LPing to `sender == address(this)` → a curated-only pool; the hook's own calls pass because the hook is `msg.sender` to the PoolManager.
- `StateLibrary.getFeeGrowthInside(manager, poolId, tickLower, tickUpper)` returns live per-unit-liquidity fee growth for *any* range — exact when both ticks are initialised (feeGrowthOutside is only tracked for initialised ticks). A dust position (1 wei of liquidity) initialises ticks → **virtual positions can be scored exactly by the core's own accounting**.
- Full-range position fee growth = `feeGrowthGlobal` → a full-range passive twin's fee income is exact and free to compute.
- `afterSwap` can record `(timestamp, tick)` observations → geometric-mean TWAP with per-block truncation (Uniswap's truncated-oracle design), no external oracle needed for scoring.
- Dynamic LP fee can be updated by the hook via `updateDynamicLPFee` (for the optional "fee steward" add-on).
- No return-delta permissions are needed → standard routers/quoters/`StateView` work unchanged; the pool stays routable.

### 1.7 Zero-cost testnet stack verified

| Need | Choice | Evidence |
|---|---|---|
| Chain | **Ethereum Sepolia** (11155111), RPC `https://ethereum-sepolia-rpc.publicnode.com`, explorer `sepolia.etherscan.io` | Owner decision 2026-10-20; was the fallback row below |
| v4 addresses | PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`, PositionManager `0x429ba70129df741B2Ca2a85BC3A2a3328e5c09b4`, StateView `0xe1dd9c3fa50edb962e442f60dfbc432e24537e4c`, Quoter `0x61b3f2011a92d183c7dbadbda940a7555ccf9227`, Universal Router `0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b`, PoolSwapTest `0x9b6b46e2c869aa39918db7f52f5557fe577b6eee` | Uniswap docs |
| Gas | Ethereum Sepolia faucets (Alchemy, QuickNode, Google Cloud) | see `docs/contracts/networks.md` |
| Oracle | **Pyth** on Unichain Sepolia `0x2880aB155794e7179c9eE2e38200202908C17B43`, **sponsored** ETH/USD, USDC/USD, BTC/USD… feeds (1h heartbeat / 1% deviation pushed on-chain for free); Hermes API free | Pyth docs |
| Agent reputation | **ERC-8004** registries on Unichain Sepolia: Identity `0x8004A818…BD9e`, Reputation `0x8004B663…8713`, Validation `0x8004Cb1B…4272` | erc-8004-contracts PR #55 |
| Automation (optional) | **Reactive Network Lasna** supports Unichain Sepolia as origin+destination; callback proxy `0x9299472A6399Fd1027ebF067571Eb3e3D7837FC4`; lREACT via faucet (send Sepolia ETH) | dev.reactive.network |
| Fallback chain | none — Ethereum Sepolia is the deployment chain (PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`) | |
| Tooling | Foundry, `v4-template`, OpenZeppelin `uniswap-hooks` (credited library), Next.js + wagmi/viem + RainbowKit on Vercel free tier, public RPC | |
| Historical swap data for backtests | `eth_getLogs` on free public RPCs (Unichain mainnet `https://mainnet.unichain.org`, or Base/Ethereum public nodes) → JSON | |

Everything above is free. The only cost is the owner's time.

---

## 2. Candidate ideas considered

Scored 1–5 on Originality / Execution / Impact / Feasibility / Theme-fit.

| # | Idea | O | E | I | F | T | Verdict |
|---|---|---|---|---|---|---|---|
| A | **Curator vault + perf fee + leaderboard** (the median entry) | 1 | 2 | 3 | 5 | 4 | Reject: indistinguishable from Arrakis/Steer-lite |
| B | **Copy-LP hook** (followers mirror a leader's positions via `ISubscriber`) | 2 | 3 | 3 | 4 | 5 | Reject: LP Agent/YieldAgent already ship it; follower still trusts the leader |
| C | **Auction-managed curation** (pods bid rent for the right to manage pooled capital, am-AMM-style) | 3 | 4 | 3 | 3 | 4 | Partial: am-AMM is known (Bunni). Keep *bonded* pods but assign rights by verified performance, not rent |
| D | **Mandate NFTs** (Investment-Policy-Statement as hook-enforced constraints; transferable mandates) | 3 | 3 | 3 | 4 | 4 | Absorb: becomes Brinson's *mandate* layer |
| E | **ZK-verified backtests as admission** (Brevis/AVS proves a strategy's historical performance) | 4 | 4 | 3 | 2 | 4 | Reject for MVP: heavy infra, trusted prover service, weak "why a hook"; note as future |
| F | **Futarchy allocation** (prediction market on which pod outperforms sets weights) | 5 | 3 | 2 | 2 | 3 | Reject: needs market participants; demo would be hollow |
| G | **Shadow pods** (paper-trading on live flow via fee-growth accounting; promotion by proof) | 5 | 4 | 4 | 4 | 5 | Absorb: Brinson's admission mechanism |
| H | **Multi-manager pod shop with on-chain attribution and auto-reallocation** | 5 | 5 | 5 | 3–4 | 5 | **Selected core** |
| I | **Fee steward** (top-scored pod earns the right to set the pool's dynamic fee) | 4 | 3 | 3 | 5 | 3 | Optional add-on |
| J | **Rebalance netting** (pods' opposite rebalances cross internally at TWAP) | 3 | 4 | 3 | 3 | 3 | Optional add-on |

Brinson = H + G + D (+ C's bonding), with I/J as optional modules.

---

## 3. The recommended project — Brinson

### 3.1 One paragraph

Brinson is a Uniswap v4 hook that makes a pool *curated-only* and runs a multi-manager fund inside it. Depositors receive vault shares. Managers ("pods") register with a bond and publish a **shape** — up to three weighted tick ranges — within a hook-enforced **mandate** (minimum width, maximum churn, anti-JIT hold time, swap-size and price-deviation limits). The hook owns every position (one salted position per pod-bucket), so it can value each pod exactly. At each epoch boundary it computes, for every pod, the **microstructure P&L** (value at the epoch-end reference price minus the HODL value of the pod's epoch-start inventory — which equals the sum of the pod's swap-level markouts to epoch close) and subtracts the same quantity for a **full-range passive twin** with the same starting capital on the same price path and the same fee growth. That difference, ξ, is the pod's captured *active–passive gap*. ξ feeds an asymmetric EWMA score; the score drives capital weights (bounded moves per epoch, caps, probation floor), performance fees above a high-water mark, demotion, and bond slashing. Managers enter as **shadow pods** with virtual positions scored by the same math (fees from `feeGrowthInside` on dust-initialised ticks), and are promoted to real capital when their score clears a bar for *k* epochs. The reference price is the hook's own truncated geometric-mean TWAP — no external oracle is needed for scoring. Pods may use any signal they like (Pyth, realized vol from the hook, ML, a human in a UI) — the hook only measures outcomes.

### 3.2 Why it must be a hook

1. **Gating**: only `beforeAddLiquidity`/`beforeRemoveLiquidity` can make a pool curated-only, which makes attribution exact and keeps outside JIT from skimming the vault's flow.
2. **Custody and attribution**: hook-owned, salted positions give per-pod fee accounting from v4 core for free; no indexer, no trusted scorer.
3. **Oracle-free scoring**: `afterSwap` observations give a manipulation-resistant reference price that lives with the pool.
4. **Shadow scoring**: `getFeeGrowthInside` on hook-initialised ticks is only reliable from inside the system that controls those ticks.
5. **Enforcement**: the hook is the only party that can move pod liquidity, so mandates (anti-JIT hold, width, churn) are *physically* enforced, not policy.
6. **Routability**: no return deltas → the curated pool remains a normal v4 pool for routers, quoters and `StateView`. This is a selling point against JIT-vault designs (which need ALF quoting).

### 3.3 Mapping to the theme's five bullets

| Theme bullet | Brinson |
|---|---|
| Vault-managed / token-gated modules; curators control parameters and LP access | Curated-only pool; pods bonded; mandates; optional depositor allow-list |
| Curated LP networks (copy-trading for LP) | Depositors follow *the allocator*, which follows verified performance; optional "conviction" share class to follow one pod |
| Auto-rebalance from off-chain signals / oracles / ML | Reference pods: realized-vol pod (hook-native signal), Pyth-anchored pod (oracle trigger), agent pod (off-chain model); human pod (UI) |
| Performance fees, backtesting, migration | HWM performance fees in shares; shadow mode = forward-testing on live flow; Foundry replay harness on real swap data = backtesting; capital migrates between pods without depositors moving |
| Reputation-weighted curation; top performers gain AUM | The allocator; optional ERC-8004 reputation export |

### 3.4 The scoring mathematics (the part that makes it rigorous)

Let the numeraire be currency1 (quote). Let P be the price of currency0 in currency1, P_e the epoch-end reference price (hook TWAP), P_s the epoch-start reference price.

**Pod value** at a reference price: V_p(P) = idle1 + idle0·P + Σ_b [y_b(L_b, P) + x_b(L_b, P)·P] + fees owed, with (x_b, y_b) the standard concentrated-liquidity amounts of bucket b at price P.

**Epoch microstructure P&L** of pod p (per unit of pod capital, flows handled by unitisation):
α_p = V_p(P_e) − [x_p^s·P_e + y_p^s], where (x_p^s, y_p^s) are the pod's total token amounts at epoch start.

*Identity:* because a pod's token amounts only change through swaps against its liquidity (and fees), α_p equals the sum over the epoch's swaps of the pod's swap-level markout to the epoch-close price — the same object the active–passive-gap paper attributes "by liquidity share". This collapses per-swap attribution into two valuations per pod per epoch: cheap and exact.

**Passive twin**: a full-range position with the same starting value, L_t = V_p(P_s) / (2√P_s). Its epoch P&L is closed-form:
α_t = L_t·[ΔfeeGrowthGlobal0·P_e + ΔfeeGrowthGlobal1]/2^128 − L_t·(√P_e − √P_s)²/√P_s.

**Excess**: ξ_p = (α_p − α_t) / V_p(P_s). Positive ξ means the pod captured more than passive liquidity would have from the identical flow and price path. Wash-trading cannot buy ξ: wash volume raises the twin's fees too, and the washer pays the full fee while receiving at most its liquidity share.

**Score**: s_p ← (1−β)·s_p + β·(ξ_p − λ·max(0, −ξ_p)). Asymmetric so that lottery-ticket pods (very narrow ranges that look great until the first move) are punished.

**Allocation**: raw_p = max(s_p − s_floor, 0) + ε for live pods past probation; w_p ∝ raw_p, capped at w_max, with per-epoch movement bounded by δ_max of TVL. Shadow pods have w = 0 and virtual capital.

**Fees / accountability**: perf fee = φ·max(0, I_p − HWM_p)·(pod value)/I_p paid in newly minted shares; demotion if s_p < s_demote for k epochs; slash σ of bond to the vault if the trailing-window ξ sum < ξ_slash; promotion from shadow if s_p ≥ s_promote and n_p ≥ n_min.

**Brinson–Fachler attribution** (front end + view function): vault excess over passive = Σ_p (1/N)·ξ_p (selection: did pods beat passive on average?) + Σ_p (w_p − 1/N)·ξ_p (allocation: did the allocator over-weight the right pods?). The product is named for this decomposition.

### 3.5 Demo storyline (for the owner's ≤5-min video)

1. Problem (30s): passive LPs lose to active LPs (cite the gap paper); curated vaults blew up on trust in Nov 2025.
2. Brinson in one sentence; the vault page.
3. Five pods: Wide (control), Vol-adaptive, Pyth-anchored, Human (set live in the UI), Greedy-narrow (the villain). One Shadow candidate.
4. Start the flow simulator (retail noise + an arbitrageur trading the pool toward Pyth's ETH/USD). Watch the greedy pod's ξ go negative as it gets picked off; watch the vol pod widen.
5. Close epoch: leaderboard updates, capital moves (bounded), greedy pod demoted and slashed, performance fee minted to the vol pod, shadow pod promoted.
6. Attribution chart: allocation vs. selection effect; vault vs. passive twin.
7. Backtest page: the same hook replayed on 20k+ real Unichain mainnet swaps; the allocator converges to the best pod.
8. Close on "any pool can become a fund by attaching one hook".

---

## 4. Research pass 2 — attacking pass 1

I re-ran the research adversarially: looked for prior art I had missed, checked every technical assumption, and stress-tested the economics. Findings and the design changes they forced:

### 4.1 Prior art I under-weighted initially

| Found | Overlap | Differentiation (now explicit in the PRD/README) |
|---|---|---|
| **AgentFloat** (X Layer testnet): shadow strategy registry, scores, promotion | "Shadow strategies" | AgentFloat's scores are posted by an off-chain, owner-gated "brain"; promotion is owner-gated; it routes idle out-of-range capital to yield. Brinson computes shadow scores **on-chain from v4 fee-growth accounting**, promotion is rule-based, and the object scored is LP shape quality against a passive twin. Credit it in README. |
| **AlphaEngine** (UHI6): strategists compete for LP capital; AVS ranks | "Strategy competition for LP capital" | Privacy-first (FHE), off-chain AVS simulation and attestation, generic yield routing to Base. Brinson is oracle-free, on-chain, AMM-shape-specific, and makes accountability (bond/slash/HWM) first-class. Credit it. |
| **AutoVaults / DMMF** (arXiv 2507.00978) | Multi-manager fund concept, performance-sensitive reallocation | Conceptual framework, not AMM-specific, relies on external validators/prediction markets. Cite as motivation. |
| **Lockstep** (ERC-8183/8210) | Collateral-backed agents attracting capital | Spot-trading agents with deterministic end-of-term evaluation; no LP, no attribution vs passive. |
| **LP Agent / YieldAgent** | Copy-LP, follow vaults | Off-chain copiers; follower trusts leader; no scoring. |
| **Peapods MetaVaults, Yearn V3 allocator** | Allocating across "pods"/strategies | Governance- or role-set ratios; no verified performance measure. |
| **Bunni am-AMM** | Manager-rights mechanism | Auctioned fee-setting rights; Brinson assigns *capital* by verified skill. Optional fee-steward add-on must be positioned as "earned, not rented". |
| **Uniswap DualPoolHook (ALF)** | Hook-owned bucketed liquidity + vault shares | Owner-configured static distribution, JIT; no competition, no scoring. Brinson must **write its own bucket/share code** (originality rule) and cite ALF as a pattern reference only. |

Net: the originality claim holds, but it must be stated precisely (Section 0) and the README must credit AgentFloat and AlphaEngine.

### 4.2 Technical assumptions that were wrong or incomplete in pass 1

1. *"`getFeeGrowthInside` works for any range."* Only exactly for **initialised** ticks. Fix: shadow pods mint dust positions (1 wei liquidity) to initialise their bucket ticks; burn on shape change. Cost: 2 `modifyLiquidity` per bucket per change; acceptable.
2. *"Per-swap attribution per pod."* Too expensive (N pods × M buckets of math per swap). Fix: the epoch identity (§3.4) makes per-swap work unnecessary. `afterSwap` only writes one oracle observation and updates a realized-vol accumulator.
3. *"Proportional two-token deposits like PoolVault."* Poor UX and it leaks the pool price into share minting. Fix: deposits are valued at the TWAP and sit as **pending** vault capital until the epoch boundary, then allocated; withdrawals are instant from pending/idle first and pro-rata from pods otherwise. This also makes pod accounting flow-free within an epoch (pro-rata removal scales a pod's HODL baseline exactly).
4. *"Epoch close in one transaction."* Fine for ≤ 8 pods × 3 buckets on an L2 (≈ 3–5M gas worst case) but must be designed for chunking. Fix: cap pods at 8 and buckets at 3 in MVP; keep a two-phase (`closeEpoch` → `settlePod` → `openEpoch`) path as an optional module.
5. *"Chainlink feeds on Unichain Sepolia."* Not confirmed. Fix: Pyth sponsored feeds are confirmed on Unichain Sepolia; Chainlink becomes optional and only if it is a UHI11 sponsor.
6. *"Name: Tenure."* A Solana token-hook named "Tenure" launched Oct 15, 2026 on Bordrless. Fix: **Brinson** (no DeFi collision found; apt — Brinson–Fachler attribution is the industry standard for decomposing a multi-manager fund's active return).
7. *Rules on pre-Hookathon code.* Allowed, but "a portion must be newly written during the window" and originality is binary. Fix: pre-window work = research, spec, spikes in a `spikes/` branch, math libraries with tests, front-end scaffold, data fetchers; core hook + allocator + integration + deployment inside the window, with a README "what was built when" section.

### 4.3 Economic / security flaws found and the mitigations adopted

| Flaw | Mitigation |
|---|---|
| Epoch-end price manipulation to inflate a pod's valuation | Reference price is a truncated geometric-mean TWAP over a window (per-block tick cap); all pods are marked at the same price, so ranking is less sensitive; reallocation is bounded per epoch (δ_max) so the payoff from a one-off manipulation is capped; deposits are delayed to the boundary |
| Wash trading to pump fees | ξ is relative to the twin, which earns from the same volume; the washer pays 100% of the fee and receives ≤ its liquidity share; protocol fee leaks value; a mandate caps per-epoch swap volume by pods themselves |
| JIT between pods (one pod snipes another's flow) | Mandate: a shape cannot change within H blocks of the last change; the hook never removes a pod's liquidity in the block it was added |
| "Lottery" pods (ultra-narrow ranges) | Downside-asymmetric score; min width mandate; bond slashing |
| Self-dealing rebalance swaps against the pool | Pod rebalance swaps are size-capped per epoch and must execute within D bps of the TWAP |
| Share inflation / first-depositor attack | Virtual-shares offset (ERC-4626 style) and a dead-address seed at vault init |
| Shadow pod scores are approximate (marginal-LP assumption: virtual liquidity would have changed the price path) | Document as a known limitation (same caveat as the paper's infinitesimal benchmark); promotion requires n_min epochs and a margin; shadow pods also pay virtual swap costs when they "rebalance" |
| Depositors leaving mid-epoch escape performance fees | Fees crystallise at epoch close (standard practice); optional exit fee module |
| Reentrancy via ERC-20 callbacks or the pool itself | Transient reentrancy guard on entry points; hook callbacks only accept `PoolManager`; `unlockCallback` only accepts `PoolManager` and self-originated payloads |
| Keeper liveness (who closes epochs on testnet?) | Anyone can call `closeEpoch` after `epochEnd`; repo ships a keeper; optional Reactive cron |
| Price of currency0 in a pool where the "quote" is currency0 | Numeraire is configurable per vault at init (`quoteIsCurrency1`) |

### 4.4 Judge-skepticism test

- *"Isn't this just a vault?"* The vault is the wrapper; the product is the **auditor + allocator inside the pool**. Nothing comparable can be built outside a hook without a trusted indexer.
- *"Why not just pick the best manager?"* Because track records are gameable and un-normalised. ξ normalises for the price path (the HODL subtraction) and for the flow (the twin's fees) — that is the point of markout-based evaluation.
- *"Is the twin the right benchmark?"* It is the paper's "infinitesimal passive LP" made exact; the PRD allows a second twin (uniform ±W% range) as an option.
- *"Will capital churn kill returns?"* Bounded δ_max and probation floors; rebalances at boundaries only; a replay on real data will show turnover.
- *"Why would curators join?"* Permissionless entry via shadow mode, no brand needed, fees above HWM, ERC-8004-portable reputation.

---

## 5. Feasibility

### 5.1 Scope sizing

Core Solidity (estimate): `BrinsonHook` (~700 lines), `ShapeLib`/`TwinLib`/`ScoreLib`/`OracleLib` (~500), pod strategy adapters (~200), tests (~2,000, incl. fuzz/invariants/replay). Off-chain TS: keeper + strategies + flow simulator + data fetcher (~800). Front end: Next.js, 8 pages (~2,500). This is a 5–6-week solo build with the spikes done first; the window (18 days) is enough for the core if the spikes have retired the risks.

### 5.2 Timeline (today Oct 17 → Demo Day Dec 11)

| Dates | Phase | Output |
|---|---|---|
| Oct 17–26 | Spec + spikes | This analysis, PRD, repo from `v4-template`, faucets, mock tokens, spike A (hook-owned salted positions + pro-rata burn), spike B (dust-tick `feeGrowthInside` shadow accounting), spike C (truncated TWAP lib), gas numbers |
| Oct 27–Nov 15 | Pre-window build (allowed, documented) | Pure math libs + unit/fuzz tests, front-end scaffold and design system, flow simulator, historical swap fetcher + JSON, strategy agent skeletons, CI |
| Nov 16–27 | **Hookathon core** | `BrinsonHook` + allocator + pod lifecycle + shadow pods + fees/slashing; scenario + invariant tests; deploy to Unichain Sepolia; keeper live; front end wired |
| Nov 28–Dec 1 | Hardening + evidence | Replay backtest on ≥ 20k real swaps, gas snapshots, attribution views, ERC-8004 export, README with integration map, optional modules if green |
| Dec 2–3 | Submission | Video (owner), final deploy, tag release branch, submission form |
| Dec 4–11 | Demo Day prep | Rehearsed 5-min live demo, backup recording, Q&A notes |

Cut lines, in order, if behind: (1) conviction share class, (2) Reactive cron, (3) fee steward, (4) backtest page in UI (keep CLI output), (5) agent pod (keep vol + Pyth + human + greedy + shadow).

### 5.3 Risk register

| Risk | P | I | Response |
|---|---|---|---|
| Hook-owned position + settlement bugs | M | H | Spike A first; reuse OZ `BaseCustomAccounting` patterns (credited); invariant tests on delta settlement |
| Gas blow-up at epoch close | M | M | Pod/bucket caps; chunked path optional |
| Public RPC rate limits during demo | M | M | Local Anvil fork fallback for the video; cache reads in the front end |
| Faucet drought | L | M | Claim daily from Oct 20; bridge Sepolia ETH |
| Sponsor list announced late | H | L | Optional modules are drop-in; README section templated |
| Solo-dev time | H | H | Cut lines above; MVP by Nov 27 |

---

## 6. Positioning statement

**Brinson** — *the pool that hires, audits, promotes and fires its own liquidity managers.* A Uniswap v4 hook that turns any pool into an accountable multi-manager fund: managers prove themselves in shadow on live flow, earn capital by beating passive liquidity on the pool's own measure, get paid only above a high-water mark, and get slashed when they underperform. Depositors never pick a manager.

Alternative names kept in reserve: **Mandate**, **Podium**, **Steward**, **Sortino**.

---

## 7. Sources consulted (primary)

- Atrium Academy: sponsors page (dates, themes), "Uniswap Hook Incubator: 2025 Wrapped" (theme text, winner examples), Alumni Newsletter #5 (UHI8), X/LinkedIn posts for UHI9/UHI10 winners (Hindsight, Markout, Wick, HYDRA, Lambda, ybAMM, Proven, VolVantage, LiquidShield, SentinelPeg, IntentLP, Mochi Yield, Veritas).
- Uniswap: v4 docs (hooks, unlock/deltas, flash accounting, Unichain addresses/network info), `v4-core` (`StateLibrary.getFeeGrowthInside`, `Pool.sol`, `Position.sol`, `PoolManager.sol`), `v4-periphery` (`Notifier`, `GeomeanOracle`, `TruncGeoOracle`), `v4-hooks-public` (ALF `DualPoolHook`, `PoolVault`, `IALFHook`, `IHookStats`; audits), governance forum URC-2/3/4, "Hooks Product Strategy Goals", "Hook Design Lab", truncated-oracle and PoS-oracle blog posts, "When Uniswap v3 returns more fees for passive LPs".
- OpenZeppelin `uniswap-hooks` (`BaseCustomAccounting`).
- Research: a16z "LVR"; am-AMM (arXiv 2403.03367); "Not All LPs Are Equal: The Active–Passive Gap" (arXiv 2609.37963); "Dynamic Liquidity Provision… τ-reset" (arXiv 2505.15338); "Decentralised Multi-Manager Fund Framework / AutoVaults" (arXiv 2507.00978); Heimbach et al. "Risks and Returns of Uniswap V3 LPs".
- Curation: Morpho docs (MetaMorpho, liquidity curation, security considerations), kpk/DefiLlama "Curation as an Infrastructure Layer", Protos/Chorus One/Silo coverage of the Nov 2025 Stream/xUSD incident, Yearn V3 `DebtAllocator`/DOA docs, Hyperliquid vault mechanics, Peapods MetaVaults.
- Products/prior art: Arrakis, Gamma, Bunni v2, Steer, Charm, LP Agent, YieldAgent, Lockstep, AlphaEngine (repo + Fhenix case study), AgentFloat (architecture.md), Hook Atlas.
- Infra: Pyth EVM addresses + sponsored feeds (Unichain Sepolia), ERC-8004 contracts (Unichain Sepolia PR #55; explorer), Reactive Network origins/destinations + Lasna faucet, QuickNode Unichain faucet.
