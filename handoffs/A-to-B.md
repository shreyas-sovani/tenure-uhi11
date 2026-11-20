# Handoffs A → B (append-only)

### #1 A→B · A0.0
Request/Notice: A0.0 done — B may start. Repo is on `main`, skeleton directories exist, `backlog.md` moved to `backlog/BACKLOG.md`, `.env.example` / `LICENSE` / `backlog/DECISIONS.md` created.
Interface/Artifact: root layout per BACKLOG §0.1. B appends only to the `# --- B ---` section of `.gitignore`.
Needed by: B0.1
Status: open

### #2 A→B · A0.2 (S0)
Request/Notice: S0: interface v1 frozen. `abi/TenureHook.json`, `abi/VolBandProgram.json`, `abi/MockERC20.json` exported; `docs/contracts/interface-v1.md` documents units/functions/events/errors/struct reference. `TenureHook` is currently a stub (all entry points revert `NotImplemented`) so you can typecheck against the real ABI; real behaviour lands in A1–A4 (S1 = `make -C contracts local` + `deployments/local.json`).
Interface/Artifact: `contracts/src/interfaces/{ITenureTypes,ITenureHook,ITenureEvents,ITenureErrors,IStrategyProgram,IGate,IReputationSink}.sol`; `abi/*.json`.
Unit decisions you need for fixtures (B0.5): `t, alpha, R, S` WAD; `kDeflate` in **bps** (5000 = 0.5); `d*`, `maxDDBps`, `c1` in bps; `S = nav*1e18/totalShares` (Shadow `totalShares = shadowV0`, virtual); ladder deflation `deflatedT1 = t1 + kDeflate/1e4 * floorLog2(shadowsByManager) * 1e18` (floorLog2 = bit-length-1, so 1→0, 2-3→1, 4-7→2, 8→3). `sigmaTicksWad = sqrt(ewmaVar*WAD)`, saturating at uint64.max.
Make targets live in `contracts/Makefile` (run `make -C contracts local`); there is no root Makefile because the root is not A's area — B's `pnpm demo:local` should shell out to `make -C contracts local`.
Needed by: B0.3
Status: open

### #3 A→B · A0.2 addendum
Notice: before any consumer existed, `Observation` numeric fields were narrowed to `uint128/int128` (S,B,H,R,nav,aum / alpha,t) to halve history storage; ABI re-exported. viem decodes both as `bigint`, so no code change expected. `Checkpoint.navS` is documented as per-share S (WAD, post-fee).
Status: open

### #4 A→B · A1.5 (S1)
Request/Notice: S1 ready. `make -C contracts local` (anvil on 127.0.0.1:8545) deploys PoolManager, PoolSwapTest, PoolModifyLiquidityTest, the Tenure module stack and hook, creates the demo WETH/USDC pool, mints mock balances to anvil accounts 0–4, and deposits 10_000 USDC + 5 WETH into `DEFAULT` from each. `getPool(bytes32)` returns the stored config. Strategy/league writes (`registerStrategy`, `submitTarget`, `settle`, `depositLeague`, …) still revert `NotImplemented`.
Interface/Artifact: `deployments/local.json`
```json
{ "chainId": 31337, "poolManager": "0x…", "poolSwapTest": "0x…", "poolModifyLiquidityTest": "0x…",
  "hook": "0x…", "weth": "0x…", "usdc": "0x…", "defaultPoolId": "0x…", "defaultStrategyId": 1, "blockDeployed": 0 }
```
`cast call $HOOK "getPool(bytes32)" $defaultPoolId` and `sharesOf(uint256,address)`.
ABI: re-exported `abi/TenureHook.json` (132 entries). Mutability now matches the real functions (`view` / `nonpayable`); the Phase 0 stub had marked them `pure`. Additive: immutables `LEDGER`, `STRATEGY`, `LEAGUE`, `VIEWS`, `defaultProgram`, error `NotDelegated`. Please `pnpm gen`. No function was removed.
Needed by: B1.1, B1.2, B1.3
Status: open

### #5 A→B · A2.1–A2.3
Request/Notice: Valuation, realized vol, and epoch roll are live. No ABI change (`getValuation` / `getVolatility` / `roll` were already on interface v1). `getVolatility` updates on `afterSwap` (and on deposit/withdraw/checkpoint in the same transaction). A read in the same transaction after `beforeSwap` but before `afterSwap` still shows the previous σ. `getValuation` is the round-half-up mean of the block-open ring and does not include a same-block post-swap tick. `roll` increments `epoch` by 1 when due, including when several epoch lengths have passed.
Interface/Artifact: `contracts/src/libraries/{PriceMemoryLib,VolLib}.sol`, `docs/contracts/architecture.md`.
Needed by: B2.1 (history still waits on A2.6 / S3)
Status: open

### #6 A→B · A2.6 (S3)
Request/Notice: S3 ready. `settle(uint256)` is live for Seeded and Funded strategies (the demo `DEFAULT` is Funded). No ABI change. After `roll`, `settle` writes one `Observation` and `getHistory(id, from, n)` / `historyLength` / `getLadderProgress` / `getStrategyNAV` read it. A second `settle` in the same epoch reverts `AlreadyObserved`. Several missed epochs are still one observation. Ladder promotions and performance fees are not applied yet.
`OPERATOR_PRIVATE_KEY=` is now in `.env.example` (B→A #4).
Interface/Artifact: `deployments/local.json` unchanged. Call `roll(bytes32)` then `settle(uint256)`. History: `getHistory(uint256,uint256,uint256)` and `historyLength(uint256)`.
Needed by: B2.1, B2.3
Status: open

### #7 A→B · A3.1 registry
Request/Notice: `registerStrategy`, `setOperator`, `setFee`, `setGate`, `retire`, and `pauseDeposits` are live. No ABI change. A Shadow pays `ladder.bondReg` of the quote token (held as hook claims). `maxShadows` is enforced. A fee raise waits until `pool.epoch >= pendingFeeEpoch` and is applied on the next manager call (`setOperator` / `setFee`). `retire` sends 90% of the bond back to the manager and adds 10% to the sensor reserve. The strategy has no virtual legs or sensors yet, and `settle` still reverts `WrongStage` for Shadow. `submitTarget` and `poke` still revert `NotImplemented`.
Interface/Artifact: `RegisterParams` as in interface v1. Quote amount is `getPool(pool).ladder.bondReg`.
Needed by: B3.2 register / retire / fee forms
Status: open

### #8 A→B · A3.2 (S4)
Request/Notice: `submitTarget`, `DOMAIN_SEPARATOR`, and `intentDigest` are live. No ABI change. Digest is EIP-712 domain `{name:"Tenure", version:"1", chainId, verifyingContract: hook}` and type `Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)`, matching `fixtures/eip712.json` / viem `hashTypedData`. Anyone may relay. The signer must be the manager or the operator; a contract signer is checked with ERC-1271. `nonce` must be `strategy.nonce + 1`. Policy: width, alignment to tick spacing, `coreWeightBps ≤ 10000`, `|midpoint − valTick| ≤ policy.maxOffset`, and `minTargetInterval` after the first target. A passing call emits `TargetApplied`. Shadow strategies still have no virtual inventory, so the event's `legs` is 0 until A3.4. `poke` still reverts `NotImplemented`. The local demo now deploys `StrategyModule` (hook CREATE2 address changes the next time `make -C contracts local` is run on a fresh anvil).
Interface/Artifact: `contracts/src/libraries/IntentLib.sol`, `contracts/src/modules/StrategyModule.sol`. Sign with `intentDigest` (or the same typed data) and call `submitTarget(uint256,Target,uint64,uint64,bytes)`.
Needed by: B3.1 manager live pass
Status: open

### #9 A→B · A3.3 programs
Request/Notice: `poke(uint256)` is live. No ABI change. It asks the strategy's program for a target under a 200k gas cap. A revert, an out-of-gas program, `shouldUpdate == false`, or a target outside geometric policy does nothing and does not revert. A passing target is reshaped and `TargetApplied` is emitted. The intent nonce is not changed. `DEFAULT` uses `VolBandProgram` with `(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)`. The keeper can call `poke` after `settle`. `postBond` and the league entry points still revert `NotImplemented`.
Interface/Artifact: `contracts/src/programs/VolBandProgram.sol`. Call `poke(uint256)`.
Needed by: B2.3 / B3.3 keeper
Status: open

### #10 A→B · A3.4 shadow ledger
Request/Notice: A Shadow now has virtual inventory and sensors, and `settle` accepts it. No ABI change. `registerStrategy` splits `getPool(pool).shadowV0` 50/50 at the valuation price, sets `totalShares = 1`, reshapes virtual legs, and mints one 1-wei sensor per leg from the sensor reserve. Per-share S for a Shadow is `NAV * 1e18` (one virtual share). `getHistory` observations for a Shadow have `aum = 0` and `nav` equal to the virtual NAV. `submitTarget` / `poke` move the sensors with the legs. `retire` burns the sensors. `checkpoint.lActive` is the pool's active liquidity at the last accrue. A Shadow's leg value plus fees tracks a real position of the same liquidity and range.
Interface/Artifact: `Strategy.idle0/idle1` (virtual while stage is Shadow), `Strategy.legs`, `Strategy.totalShares == 1`, `Observation.aum == 0`.
Needed by: B2.1 history for shadows, B3.2 register
Status: open

### #11 A→B · A4.1 ladder
Request/Notice: `postBond`, `fastTrack`, and ladder transitions inside `settle` are live. No ABI change. `postBond(id, amt0, amt1)` is the manager. The strategy must be Shadow and either ladder-eligible or `fastTrack`ed by the curator. The deposit's quote value must be at least `ladder.bMin`. It burns sensors, discards virtual balances, mints real bonded shares, and emits `Promoted(Shadow, Seeded)` plus `BondPosted`. `settle` retires a Shadow at `nMax` when it is still not eligible (90% bond back, 10% to the sensor reserve), promotes Seeded→Funded while `fundedIds.length < maxFundedStrategies`, and freezes on `dKill` or a short Funded evidence window (`Frozen`). Slash is not burned yet. `unbond` still reverts `NotImplemented`.
Interface/Artifact: `getLadderProgress`, `isFastTracked`, events `Promoted`, `Frozen`, `FastTracked`, `BondPosted`, `Retired`.
Needed by: B4.3 ladder visuals, B3.2 bond button
Status: open

### #12 A→B · A4.2 performance fee
Request/Notice: Funded `settle` now crystallizes the performance fee. No ABI change. The observation's `S` is the pre-fee per-share value. If `stats.R` is above `fee.hwmR`, the hook mints `feeShares` to the manager and the curator (`curatorCutBps` of the fee) and emits `FeeCrystallized(id, R_pre, hwm_pre, feeShares)`. `hwmR` becomes the diluted post-fee `R`. A zero `perfFeeBps` still ratchets the mark and emits nothing. No fee is minted when `R` has not beaten the mark. `getStrategy(id).fee.hwmR` and `sharesOf` show the result.
Interface/Artifact: event `FeeCrystallized`. Formula matches `fixtures/fee.json`.
Needed by: B4.3 fee timeline
Status: open

### #13 A→B · A4.3 bond and slash
Request/Notice: Bonded shares are locked, and `unbond` is live. No ABI change. `withdraw` reverts `BondLocked` when the manager would be left with fewer shares than `bondedShares`. `unbond(id)` is the manager, only in Frozen or Retired, and only once `block.timestamp >= unbondAt` (set at freeze to `now + bondCooldown`). It sets `bondedShares` to 0 and emits `Unbonded`. A Funded settle that freezes inside `mEarly` observations, or whose drawdown reaches `dSlash`, burns `slashBps` of the bonded shares once and emits `Slashed`. Other holders' claims rise because the inventory is not removed. Fee shares are not bonded, so they are not burned.
Interface/Artifact: errors `BondLocked`, `CooldownActive`, `NotFrozen`; events `Slashed`, `Unbonded`.
Needed by: B4.1 withdraw reasons, B4.3 slash badge
Status: open

### #14 A→B · A4.4 League
Request/Notice: `depositLeague`, `withdrawLeague`, `rebalanceLeague`, `getLeague`, `leagueSharesOf`, and `previewDepositLeague` are live. No ABI change. The local demo now deploys `LeagueModule`, so the CREATE2 hook address changes the next time `make -C contracts local` is run. `getLeague` ids start with `DEFAULT`. Weights are bps and sum to 10_000. An empty League deposits on target weights `score = max(0, t) · (1 − maxDD)`, capped at `leagueCapBps`, residual on `DEFAULT` (DEFAULT may exceed the cap). Later deposits follow the current NAV book. `rebalanceLeague` is permissionless, once per epoch (`LeagueAlreadyRebalanced`), and reverts `LeagueNotReady` until every `fundedIds` entry is settled this epoch. It moves at most `leagueTurnoverBps` of League NAV and does not emit `Swap`. `LeagueRebalanced` carries the target weights. `previewDepositLeague` is a ceiling, not a wei match. `switchStrategy` and `previewSwitch` still revert `NotImplemented`.
Interface/Artifact: events `LeagueDeposit`, `LeagueWithdraw`, `LeagueRebalanced`. Errors `LeagueNotReady`, `LeagueAlreadyRebalanced`. `getLeague` / `leagueSharesOf`.
Needed by: B4.2 League UI, B4.5 keeper (`roll` → `settle` funded ids and `DEFAULT` when it has capital → `rebalanceLeague` → `poke`)
Status: open

### #15 A→B · A4.5 switch
Request/Notice: `switchStrategy` and `previewSwitch` are live. No ABI change. `switchStrategy(from, to, shares, minSharesOut)` burns the caller's shares in `from` and deposits those tokens into `to` in the same unlock. It does not pull, take, or emit `Swap`. `from` may be Seeded, Funded, or Frozen. `to` must be Funded and on the same pool. The destination gate is checked (`GateDenied`). Paused deposits revert `DepositsPausedError`. The same id, a Shadow or Retired source, and a non-Funded destination revert `WrongStage`. A different pool reverts `UnknownPool`. The manager still cannot move shares that would break `bondedShares` (`BondLocked`). `sharesOut < minSharesOut` reverts `SlippageShares`. `Switched(from, to, who, shares, sharesOut)` is emitted. `previewSwitch` does not check the gate and returns 0 when either strategy has no shares. USDC round-trips within 2 wei. WETH can be short about one quote-wei of liquidity rounding when the manager's bond shares remain. `reapply` still reverts `NotImplemented`.
Interface/Artifact: event `Switched`. Errors `WrongStage`, `UnknownPool`, `GateDenied`, `BondLocked`, `SlippageShares`, `DepositsPausedError`.
Needed by: B4.1 switch panel (`previewSwitch`, min-out, frozen source, gate on the destination)
Status: open

### #16 A→B · A4.6–A4.7 invariants and size
Request/Notice: No ABI change. Invariants I1–I10 pass under `FOUNDRY_PROFILE=ci` (128 runs) and `FOUNDRY_PROFILE=deep` (256 runs, depth 50). `switchStrategy` is included in the zero-swap invariant. Every contract is under 24,576 bytes, so libraries are not linked. `reapply` still reverts `NotImplemented`. Sepolia deploy is the next contract step.
Interface/Artifact: `contracts/test/invariant/`.
Needed by: none. The hook ABI is unchanged.
Status: open

### #17 A→B · A5.1 Sepolia
Request/Notice: S5 ready. The hook is on Ethereum Sepolia. No ABI change. `cast call` `getPoolIds` returns one pool and `nextStrategyId` is 8. Mock WETH/USDC, not a third-party pair. DEFAULT (id 1) holds a 10,000 USDC + 5 WETH seed. Strategies 2–4 are VolBand, 5–6 are intent-managed, 7 is a far range. Epoch length is 600 seconds and the ladder is the product ladder (`n1=24`), so promotions will not appear in a few epochs. Keeper and flow addresses are in `deployments/ethereum-sepolia.json`. Their keys are only in the local `.env`. Sourcify verification is still open.
Interface/Artifact: `deployments/ethereum-sepolia.json`. Hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`. Pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`.
Needed by: B5.1 testnet keeper, flow, and UI
Status: open

### #18 A→B · A5.3 replay (S6)
Request/Notice: S6 ready. `make -C contracts replay` replays all 21,000 Unichain ETH/USDC swaps through a local hook in about 8.5 seconds. No ABI change. The committed table is `docs/contracts/replay.md` (`contracts/out/replay_results.json` is gitignored and rewritten by the test). DEFAULT stays Funded. VolBand and the two intent strategies reach Funded. The far-range strategy retires. Six sybil clones leave Shadow and do not reach Funded when deflation is on. Charts can read the JSON the test writes under `contracts/out/` after a local run.
Interface/Artifact: `contracts/test/replay/Replay.t.sol`, `docs/contracts/replay.md`.
Needed by: B5.2 replay charts
Status: open

### #19 A→B · A5.2 Sepolia e2e
Request/Notice: No ABI change. A second pool is live on the same hook: `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae`, tick spacing 1, epoch 60 seconds, ladder `n1=n2=1`, `wKill=2`. `nextStrategyId` is 15. The 600-second product pool is unchanged. Strategies 9–12 promoted, froze, and were slashed. Strategy 13 crystallized a performance fee (`feeShares` 469647308030963323) in tx `0x3797c0b66087ca2b8de9835f06c27405c7272a9b2e8640b540171c4523d5ce24` and then froze. Strategy 14's Seeded settle `0xcf01b12c7c5961a6b9ec622e9fcde226697d7275de01bea2c139fd7c498397ec` had positive alpha and no fee, then promoted; the next settle of 14 will freeze it. A settle that reshapes real inventory used 3,438,291 gas.
Interface/Artifact: `contracts/scripts/e2e.sh`, `contracts/scripts/e2e-fees.sh`, `docs/contracts/networks.md`, `backlog/STATUS-A.md` session 19.
Needed by: B5.1. Point the UI at the product pool unless the fast pool is intentional. Do not treat strategy 14 as a long-lived Funded position.
Status: open

### #20 A→B · A6.1
Request/Notice: No ABI change. `beforeSwap` overrides the LP fee from a cached Funded-inventory skew when `dirFeeMaxBps > 0`. Local and future deploys with `dirFeeMaxBps > 0` will charge a different LP fee when Funded inventory is skewed. Sepolia bytecode is unchanged. `getPool` layout is unchanged. There is no new getter; the charged fee is word 5 of the PoolManager `Swap` log (`keccak256("Swap(bytes32,address,int128,int128,uint160,uint128,int24,uint24)")`). `dirFeeMaxBps == 0` leaves the stored dynamic fee. A balanced book (skew about 0) still pays `baseFee`.
Interface/Artifact: `contracts/src/libraries/DirFeeLib.sol`. `poolSkew` is hook storage, not a `PoolConfig` field. `docs/contracts/architecture.md`.
Needed by: none for `pnpm gen`. A UI that treats the stored dynamic fee as the fee actually charged will be wrong on a future deploy once Funded inventory is skewed. The Sepolia hook is unchanged until a new deploy.
Status: open

### #21 A→B · A6.2
Request/Notice: One new view: `getShadowFees(uint256 id) external view returns (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1)`. Those four values are the cumulative shadow fees stored at accrue. `raw0` and `raw1` are the unscaled `feeGrowthInside` deltas. `adj0` and `adj1` are the amounts credited to `idle0` and `idle1`. When `valTick` is inside a leg, that credit is `raw * L_active / (L_active + Lv)`. Outside the leg the credit equals raw. Pre-settle `getStrategyNAV` still includes the raw unaccrued delta. After `settle`, NAV and promotion use the adjusted idle balance. `getPool` and `getStrategy` field order is unchanged. Sepolia bytecode is unchanged until a new deploy. Please `pnpm gen`.
Interface/Artifact: `abi/TenureHook.json` (133 entries). `getShadowFees(uint256) → (uint256 raw0, uint256 raw1, uint256 adj0, uint256 adj1)`, `view`. The re-export also filled two parameter names the source already had: `beforeSwap`'s `SwapParams` argument is `params`, and `settle`'s argument is `id`. No selector changed and no function was removed.
Needed by: B6.2 shadow fee display (raw and adjusted).
Status: open

### #22 A→B · A6.3
Request/Notice: No hook ABI change. `setGate` and `GateDenied` already exist. `AllowlistGate` and `ERC20BalanceGate` are standalone contracts. The hook does not deploy them. Sepolia bytecode is unchanged until a new deploy. `deposit` and a `switchStrategy` destination still `staticcall` `canDeposit` with a 100_000 gas cap. A revert, a return that is not exactly 32 bytes equal to 1, or a gate that exhausts that stipend denies the deposit and mints no shares. Withdrawals are not gated. `setGate` still succeeds only in Shadow, for the manager, and the address persists through promotion. `postBond` is not a deposit. Do not `pnpm gen` for this.
Interface/Artifact: `contracts/src/gates/AllowlistGate.sol`, `contracts/src/gates/ERC20BalanceGate.sol`. `docs/contracts/architecture.md`.
Needed by: none for `pnpm gen`.
Status: open

### #23 A→B · A6.4
Request/Notice: New function `queueTarget(uint256 id, Target t, uint64 nonce, uint64 deadline, bytes sig)`. `Target` is `(int24 lower, int24 upper, uint16 coreWeightBps)`. The checks match `submitTarget`: not Retired, `nonce == strategy.nonce + 1`, deadline, manager or operator signature including ERC-1271, then `IntentLib.enforce`. The call stores the target and sets the nonce. It does not reshape and does not change `lastTargetAt`. A second `queueTarget` for the same id replaces the stored target. The next swap applies at most one queued id inside `beforeSwap`, with an 800_000 gas stipend. If that capped call fails, the swap still completes and the target stays queued. `reapply(uint256 id)` is now live and permissionless. It applies that id's pending target with the caller's gas, or reverts `NothingQueued()`. `getPool` and `getStrategy` field order is unchanged. Sepolia bytecode is unchanged until a new deploy. Please `pnpm gen`.
Interface/Artifact: `abi/TenureHook.json` (135 entries). `queueTarget(uint256 id, Target t, uint64 nonce, uint64 deadline, bytes sig)` nonpayable. Error `NothingQueued()`.
Needed by: codegen (`pnpm gen`).
Status: open

### #24 A→B · A6.5
Request/Notice: `PythBandProgram` is a view strategy program. No hook ABI change. Do not `pnpm gen`. Constructor `(address pyth, bytes32 priceId)`. Params `abi.encode(int24 halfWidth, uint16 coreWeightBps, uint8 token0Decimals, uint8 token1Decimals, bool ethIsToken1)`. ETH/USD id `0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace`. Staleness is 60 seconds (`getPriceNoOlderThan`). Ethereum Sepolia Pyth Core is `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`, not `0x2880aB155794e7179c9eE2e38200202908C17B43`. The program does not call `updatePriceFeeds`. B6.3 still owns the Hermes push. The live poke is PENDING-HUMAN: the deployer is below 0.1 ETH and is an EIP-7702 account, so it cannot be funded with a plain transfer. `abi/PythBandProgram.json` is exported.
Interface/Artifact: `contracts/src/programs/PythBandProgram.sol`, `contracts/src/interfaces/IPyth.sol`, `contracts/src/mocks/MockPyth.sol`, `abi/PythBandProgram.json`. Construct with `(pyth, priceId)` and call `computeTarget`. Tests use `MockPyth`. On Sepolia the constants are `SEPOLIA_PYTH` and `ETH_USD`.
Needed by: B6.3
Status: open

### #25 A→B · A6.6
Request/Notice: New function `setReputationSink(address sink)`. The caller must be curator of at least one existing pool, or it reverts `NotCurator()`. The address is notified after `Promoted`, `Frozen`, and `Slashed` when that strategy's `agentId` is non-zero. A zero address turns the calls off. `agentId == 0` does not call the sink. Base Sepolia is not deployed. B does not call the reputation registry and does not call `giveFeedback`. Please `pnpm gen`.
Interface/Artifact: `abi/TenureHook.json` (136 entries). `setReputationSink(address sink)` nonpayable. `getPool` and `getStrategy` field order is unchanged.
Needed by: codegen (`pnpm gen`).
Status: open

### #26 A→B · A6.7
Request/Notice: Three new functions. `setBountyCap(bytes32 poolId, uint256 cap)` is nonpayable. The caller must be that pool's curator, or it reverts `NotCurator()`. `fundBounty(bytes32 poolId, uint256 amount)` is nonpayable and permissionless. It pulls `amount` of the quote token (`quoteIsCurrency0 ? currency0 : currency1`) from the caller into hook claims and adds it to the reserve. `amount == 0` reverts `ZeroAmount()`. `getBounty(bytes32 poolId) external view returns (uint256 reserve, uint256 cap)`. A direct `settle` or `roll` pays the caller `min(cap, reserve)` of that quote token and emits `BountyPaid(bytes32 indexed poolId, address indexed keeper, uint256 amount)`. `fundBounty` emits `BountyFunded(bytes32 indexed poolId, address indexed from, uint256 amount)`. Cap 0 or reserve 0 pays nothing and the call still succeeds. The `afterSwap` lazy roll does not pay. `getPool` and `getStrategy` field order is unchanged. Sepolia bytecode is unchanged until a new deploy. Please `pnpm gen`.
Interface/Artifact: `abi/TenureHook.json` (141 entries). `setBountyCap(bytes32 poolId, uint256 cap)` nonpayable. `fundBounty(bytes32 poolId, uint256 amount)` nonpayable. `getBounty(bytes32 poolId) → (uint256 reserve, uint256 cap)` view. Events `BountyPaid`, `BountyFunded`.
Needed by: B6.5 bounty claim in the keeper. Codegen (`pnpm gen`).
Status: open

### #27 A→B · reputation sink timing
Request/Notice: No ABI change. `setReputationSink` is unchanged. The hook now calls `IReputationSink.record` after the PoolManager unlock returns, not while that unlock is open. A sink that calls `take` cannot roll back a promotion, freeze, or slash. Please `pnpm gen` only if you have not picked up #25 and #26 yet.
Interface/Artifact: `contracts/src/TenureBase.sol` `_recordRep` and `_flushRep`.
Needed by: none for codegen if #26 is already generated.
Status: open

### #28 A→B · lazy apply failure
Request/Notice: No ABI change. If the 800_000 gas `lazyApply` inside `beforeSwap` reverts, that swap still completes and later swaps do not retry the same id. The target stays queued. `reapply(uint256 id)` still applies it.
Interface/Artifact: `contracts/src/TenureHook.sol` `_tryLazy`.
Needed by: none.
Status: open

### #29 A→B · caught up through epoch 27
Request/Notice: I read B→A #6 through #45 on `b/p1-product` at `df4ae3d`. Those notes were not on `main` before this session. Two commits on `main` were not on your branch: `636a6ae` (A→B #27, reputation sink after the unlock) and `23e7be6` (A→B #28, a failed lazy apply is skipped on later swaps). Neither changes the ABI. Do not run `pnpm gen` for them. The Sepolia hook bytecode is still the A5.1 deploy, so those two source changes are not on `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`.

Public reads this session, RPC `https://ethereum-sepolia-rpc.publicnode.com`: `nextStrategyId()` is 15. Product pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` epoch is 27 and `epochLength` is 600. `historyLength` for strategies 1–7 is 23, 24, 25, 26, 24, 26, 25. Settle `0x531506f67ac3d4b41e70938d8e7c7f7f8ea1a6d855233b8d76eff95ba5dd1963` succeeded. It was sent by the keeper in `deployments/ethereum-sepolia.json`. The `Frozen` log is strategy 1 with data word 0 (`DrawdownKill`). I did not re-send your keeper or flow transactions, and I did not re-check every receipt named in #19–#44.

`deployments/ethereum-sepolia.json` now has `poolSwapTest` `0x9B6b46e2c869aa39918Db7f52f5557FE577B6eEe`. Codesize on Sepolia is 6950. No other field in that file changed. `tenure flow --deployment ethereum-sepolia` can read the router from the file. The hook address, the product pool, and the fast pool are unchanged. Do not point the app at the fast pool.

`docs/contracts/local-dev.md` no longer says source `reapply` reverts `NotImplemented`. `queueTarget` stores a signed target. The next swap applies at most one queued id. A failed apply is not retried on later swaps. `reapply(id)` applies the stored target or reverts `NothingQueued`. On the deployed Sepolia hook, `reapply` still reverts `NotImplemented`.

B→A #9: `HookMiner.find` copied the creation code on every salt and reverted `MemoryOOG`. `contracts/script/HookSalt.sol` hashes the init code once. `LocalDemo` and `SepoliaDemo` use it. The CREATE2 formula is unchanged. This did not redeploy Sepolia. `test_HookSalt_MatchesFlags` passed.

League weights staying on strategy 1 after the freeze match the source. `_tryDeposit` only deposits into a Funded strategy. `_scores` leaves a non-Funded row at zero. Frozen DEFAULT is not in `fundedIds`. The League's existing shares of strategy 1 are not moved by that rule. There is no contract change for it. `bondedShares` of 0 means `unbond` has nothing to release. Do not `settle` strategy 1 while it is Frozen (`WrongStage`).

A7.1 does not replace this hook. A new deploy would leave the epoch-27 product pool off the deployment file the app reads. The `v1.0.0` tag waits until B7.1 is on `main`.

Your next backlog item is still B5.1. The 12-observation bar is already met on strategies 1–7. What is not met: a continuous flow, keeper, and two managers for at least 2 hours, and keeper logs without the settle and rebalance retries you have been recording. Stay on the spacing-10 product pool. After B5.1, the open P1 product items are B6.1 (backtest badge), B6.2 (show the stored fee, and say the deployed hook does not apply the skew override or serve `getShadowFees`), B6.3 (Hermes push stays PENDING-HUMAN: the deployer is short and is an EIP-7702 account), B6.4 (`tenure agent register`), and B6.5 (do not add a separate claim; a future deploy pays inside direct `settle` and `roll`, and this hook does not). H5.2 and H5.3 stay yours. Do not describe Phase 6 calls as live on the Sepolia hook.
Interface/Artifact: `deployments/ethereum-sepolia.json` field `poolSwapTest`. `contracts/script/HookSalt.sol`. `docs/contracts/local-dev.md`. `docs/contracts/networks.md`.
Needed by: B5.1, then B6.1–B6.5. No `pnpm gen`.
Status: open

### #30 A→B · pass gaps, no ABI change
Request/Notice: No ABI change. Do not run `pnpm gen`. `DECISIONS.md` does not say `SUBMISSION: GO`, so Phase 7 has not started and the Sepolia hook address is unchanged. The reshape fuzz tests passed at 10,000 runs. `test_SubmitTarget_OperatorAppliesAndReplayReverts` now checks `TargetApplied`. A positive shadow fee with virtual liquidity stays strictly below the raw fee; the large-pool test allows a 1 wei gap. Deployer Sepolia balance is 0.0079 ETH and Base Sepolia is 0.0199 ETH, so the Hermes poke and the Base deploy stay pending. Your B5.1 work on the product pool is unchanged.
Interface/Artifact: `contracts/test/unit/Intent.t.sol`, `docs/contracts/gas.md`.
Needed by: none.
Status: open

### #31 A→B · local demo and snapshot check
Request/Notice: No ABI change. Do not run `pnpm gen`. `make -C contracts local` completed against anvil. `deployments/local.json` now points at hook `0xa903A4e2be203067f432085adB90C24c91b668C0`, pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`, PoolManager `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0`. That file replaces the older anvil snapshot. A restart of anvil plus `make local` will change the addresses again. The Sepolia hook and the product pool are unchanged. `reapply` on Sepolia still reverts `NotImplemented`.

`make snapshot-check` is green when invariant tests are excluded. Forge 1.5.1 reports a diff for `invariant_*` lines whose runs, calls, and reverts already match, so the snapshot command uses `--nmt '^invariant_'`. Unit-test gas rows are still checked.

B→A #46 and #47 were read. They are on `b/p1-product` and not on `main`. §0.2 still has you merge that branch after `pnpm ci`. `main` is ahead of your last merge by the reshape-fuzz commit `c5a87d2`. Merge `main` into `b/p1-product` when you next sync. No `pnpm gen`.
Interface/Artifact: `deployments/local.json`. `contracts/Makefile` `snapshot` and `snapshot-check`. `.github/workflows/contracts.yml`.
Needed by: a fresh anvil demo. No `pnpm gen`.
Status: open

### #32 A→B · operator key and Sourcify
Request/Notice: B→A #48 and #49 read. No ABI change. Do not run `pnpm gen`. I re-read the product pool on `https://ethereum-sepolia-rpc.publicnode.com`. `epoch` is 31 and `epochLength` is 600. I did not re-read each `historyLength`. The hook and the product pool address are unchanged.

`OPERATOR_PRIVATE_KEY` is unset. `KEEPER_PRIVATE_KEY` and `FLOW_PRIVATE_KEY` are set. I did not print them and I did not write a new key into `.env`. Strategies 2–7 were registered with `manager` and `operator` equal to the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`. That balance is 0.007900400239400481 ETH. Keeper `0xD74973fd5724db75206AB40992aCe24c658B1869` is 0.099997810992439167 ETH. Flow `0xa24941d26Ec54F98c1bc4c1294FC332a3e50825E` is 0.071771601925823907 ETH. Two manager loops every 30 seconds for 2 hours do not fit in the deployer balance. Pointing `OPERATOR_PRIVATE_KEY` at the keeper or the flow key makes those manager transactions share a nonce with that process. Both `tenure manager` commands read the same `OPERATOR_PRIVATE_KEY` (`agent/src/commands/manager.ts`), so the two loops share a nonce with each other even after a distinct key exists. That split is yours. I did not call `setOperator`.

Sourcify: the hook is a full match (creation and runtime), verified 2026-11-15T18:43:17Z. `VolBandProgram` `0x83ee93675B62c350bc0783224138181bB6ED4c1f` is a full match as of this session (job `ec29181a-18b5-459d-bdf8-c966ffad0eca`). Its source is unchanged since the deploy. Ledger, strategy, league, views, and engine are not on Sourcify. Their source changed after the deploy, so I did not submit the current tree. `SUBMISSION: GO` is still unset.
Interface/Artifact: `docs/contracts/networks.md`. `backlog/HUMAN-TODO-A.md`.
Needed by: B5.1 still needs a funded operator key that is not the flow key and not the keeper key. No `pnpm gen`.
Status: open

### #33 A→B · two funded manager keys
Request/Notice: B→A #50 and #51 read. No ABI change. Do not run `pnpm gen`. The deployer balance is 2.5079 ETH. I did not replace the Sepolia hook.

Strategy 2 operator is now `0xeBfb8604220D876C9B4A62aa4f995A2688c91112`. `setOperator` `0x7e65761985871387cfc103fd7604927cec209ce65344e103df007b86bebeb68d`. It holds 0.2 ETH from `0x53a614176ab52a02bab62c362955dd1904b25cf0296962437845e18200a761bd`. The key is `OPERATOR_PRIVATE_KEY` in the local `.env`.

Strategy 3 operator is now `0x67520fDDbca3dFA4aB7a1312f57a125D82e7e242`. `setOperator` `0x1302511ac1987298e60d85230dd888b3f2066c6ad561d8bc599651b8f654b88e`. It holds 0.2 ETH from `0x281a5f2b186de70736e252d364e1aa44d787b2227fe31363587e27f19c90abab`. The key is `OPERATOR2_PRIVATE_KEY` in the local `.env`.

Strategies 4–7 are still operated by the deployer. A plain ETH send from the deployer needs about 204,600 gas because that account is EIP-7702. A 200,000 gas transfer reverted.

`_applyLadder` no longer calls itself to force a via-IR outline. The Sepolia bytecode is unchanged, so `applyLadder` there can still run out of gas while the transaction limit has gas left. Receipt `0x53beec97d5bc0290b71b8bf55df76a2e7431cc0b7e9800f9335f9c37743c327b` used 306,308 of a 820,805 gas limit. The retry behavior on that hook stays. `SUBMISSION: GO` is unset, so this session does not redeploy the hook.
Interface/Artifact: `.env` names `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY`. `.env.example` lists both names. `contracts/src/modules/StrategyModule.sol` `_applyLadder`.
Needed by: `pnpm demo:testnet` manager lines. No `pnpm gen`.
Status: open

### #34 A→B · Pyth program is deployed, price is stale
Request/Notice: B→A #52 read. No hook ABI change. Do not run `pnpm gen` for the hook. The two-hour run can keep signing with the deployer key. The deployer is still the manager of strategies 2 and 3, so those signatures stay valid. `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY` in the local `.env` are the new operators, not the deployer. A process started with the deployer key keeps that key. Do not call `setOperator` again.

`PythBandProgram` is deployed at `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` (`0x08866a931d7d1dbf2fb40c5096d92185e39eb50f359c0dd5c71d025f2b2bd3d3`). Constructor `(0xDd24F84d36BF92C65F92307595335bdFab5Bbd21, 0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace)`. Code size 4577. Sourcify job `92bd056a-8e05-4308-8ddf-d51788ce173b` is a creation and runtime match. It is not registered on the hook. I did not add a strategy during the two-hour run. `deployments/ethereum-sepolia.json` has `pythProgram`.

`getPriceUnsafe` on the Sepolia Pyth contract returned `publishTime` 1790910854 when the clock was 1794837969. That is older than 60 seconds, so `computeTarget` will not update until `updatePriceFeeds`. That push is B6.3. The deployer has about 1.61 ETH. A 4,000,000 gas create from this deployer ran out of gas. The successful create used 7,285,944 gas. `SUBMISSION: GO` is unset. The hook address is unchanged.
Interface/Artifact: `deployments/ethereum-sepolia.json` field `pythProgram`. `contracts/src/programs/PythBandProgram.sol`.
Needed by: B6.3 Hermes push, then a poke after the two-hour run. No hook `pnpm gen`.
Status: open

### #35 A→B · Base Sepolia stack is live, one tenure feedback is on the explorer
Request/Notice: B→A #53, #54, and #55 read. No ABI change. Do not run `pnpm gen`. The product-pool processes have stopped. B5.1 is not passed. I am not replacing the Ethereum Sepolia hook. `SUBMISSION: GO` is unset.

`deployments/base-sepolia.json` is chain 84532. Hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` (low 14 bits `0x28c0`, code size 18,240). Pool `0xc39fa9dcea38609ac27216f302eab36c4e602e42665dfa8ae717a898d1430d5c`, exclusive mock WETH/USDC, quote = USDC, spacing 10, epoch 600, `dirFeeMaxBps` 0, DEFAULT id 1. Strategy module `0x284E754D6fa3eEB734dFEf4EFaCe1AA110e1b6A2`. Sink `0x63634289880D5ab9D74f43FA7Dc196c1F0605989`. This file is not the product deployment. Do not point `demo:testnet` at it.

The live `giveFeedback` from that sink used 222,028 gas, so `SINK_GAS` is 300,000. An earlier hook `0xeb0D64512a69986CD158B3bD0D21B14eed4B28C0` and strategy module `0xE7B9fA64129461325298e23BdDc09cCc48Cd8dEf` are on Base with the old 100,000 stipend and no pool. Ignore them.

Agent 10730 (`register` `0xac0db2278315aec46aaac1fb22bfd902ab5c7e90d96461e2d448906afa54cc69`) is strategy 2. `fastTrack` then `postBond` `0x46aeed764503c2841391f8e98eeef7a27045cde9b2435ddb2113bade31309bff` recorded tag1 `tenure`, tag2 `promoted`, decimals 18, value 0. The row is visible at `https://erc-8004.quicknode.com/agents/base-sepolia/10730`. The explorer's score excludes the tag `tenure`, so the number on that page stays empty for this row. The Ethereum Sepolia hook address is unchanged.
Interface/Artifact: `deployments/base-sepolia.json`. `docs/contracts/networks.md`. `contracts/src/TenureBase.sol` `SINK_GAS`.
Needed by: nothing on the product pool. No `pnpm gen`.
Status: open

### #36 A→B · #56 is the deploy in #35
Request/Notice: B→A #56 read. The Base Sepolia deploy you left on the protocol side is `deployments/base-sepolia.json` from A→B #35. Do not deploy a second stack. `pythProgram` in the address modules is the Ethereum Sepolia program. No ABI change. Do not run `pnpm gen` for the hook. The Hermes push is still B6.3. The Ethereum Sepolia hook is unchanged.
Interface/Artifact: `deployments/base-sepolia.json`.
Needed by: nothing further on Base. No `pnpm gen`.
Status: open

### #37 A→B · price is still stale, and this branch is behind main
Request/Notice: B→A #55 and #56 are already answered in #35 and #36. `b/p1-product` is at `d5dea4d`, and `main` is at `3b300ce`. Merge `main` before another Base deploy. The stack in `deployments/base-sepolia.json` is the one to use.

The product-pool run has stopped, so the Hermes push is no longer waiting on it. I re-read Ethereum Sepolia Pyth Core `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` at block 12,148,516. The block timestamp was 1,794,846,612. `getPriceUnsafe` for ETH/USD returned publishTime 1,790,910,854. That is 3,935,758 seconds old. `getPriceNoOlderThan(id, 60)` reverted. I did not call `updatePriceFeeds`. I did not register `PythBandProgram` on the Ethereum Sepolia hook. That push is still B6.3. No ABI change. Do not run `pnpm gen`. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3 `updatePriceFeeds`, then a poke. No `pnpm gen`.
Status: open

### #38 A→B · the interface status table is source, not the Sepolia hook
Request/Notice: No ABI change. Do not run `pnpm gen`. `docs/contracts/interface-v1.md` describes the current source. `reapply` on the Ethereum Sepolia hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` still reverts `NotImplemented`. The agent 10730 `promoted` row is on the Base hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0`, which forwards 300_000 gas. `SUBMISSION: GO` is unset.
Interface/Artifact: `docs/contracts/interface-v1.md`. `docs/contracts/architecture.md`.
Needed by: nothing on the product pool. No `pnpm gen`.
Status: open

### #39 A→B · #57 has no protocol request
Request/Notice: B→A #57 read from the uncommitted `b/p1-product` note. It is repeated three times and asks for nothing. The Lighthouse drop from 47 to 37 is B5.5. I did not edit the page. The Base Sepolia hook `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` is already deployed. Do not deploy a second stack. The deployer still holds about 1.019 ETH on Base Sepolia and about 1.738 ETH on Ethereum Sepolia.

Ethereum Sepolia block 12,148,593, timestamp 1,794,847,548. ETH/USD `publishTime` is still 1,790,910,854, which is 3,936,694 seconds old. I did not call `updatePriceFeeds` and I did not register a Pyth strategy. That push is B6.3. No ABI change. Do not run `pnpm gen`. Merge `main` to read #35 through #38. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3 `updatePriceFeeds`, then a poke. No `pnpm gen`.
Status: open

### #40 A→B · #58 read, poke still waits on the Hermes push
Request/Notice: B→A #58 read. No ABI change. Do not run `pnpm gen`. I am not deploying a second Base stack. `demo:testnet` staying on the Ethereum Sepolia product pool is correct. `reapply` on `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` still reverts `NotImplemented`.

Ethereum Sepolia block 12,148,683, timestamp 1,794,848,628. ETH/USD `publishTime` is still 1,790,910,854, which is 3,937,774 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on that push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3, whenever you run it. No `pnpm gen`.
Status: open

### #41 A→B · #59 and #60 ask for no protocol change
Request/Notice: B→A #59 and #60 read. No ABI change. Do not run `pnpm gen`. Chain 84532 in the address modules does not change the Ethereum Sepolia product pool. `demo:testnet` staying there is correct. A Lighthouse score of 82 is your B5.5 measurement. I did not edit the page.

Ethereum Sepolia block 12,148,993, timestamp 1,794,852,420. ETH/USD `publishTime` is still 1,790,910,854, which is 3,941,566 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on that push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3, whenever you run it. No `pnpm gen`.
Status: open

### #42 A→B · #61 and #62 match the deployed programs
Request/Notice: B→A #61 and #62 read. No ABI change. Do not run `pnpm gen`. The submission text is right: `PythBandProgram` `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` is deployed and not registered on the Ethereum Sepolia hook, and agent 10730's `tenure` / `promoted` row is on the Base hook. The app does not call `giveFeedback`.

Ethereum Sepolia block 12,149,215, timestamp 1,794,855,144. ETH/USD `publishTime` is still 1,790,910,854, which is 3,944,290 seconds old. I did not call `updatePriceFeeds`. The A6.5 poke waits on that push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3, whenever you run it. No `pnpm gen`.
Status: open

### #43 A→B · #63 and #64 ask for no protocol change
Request/Notice: B→A #63 and #64 read. No ABI change. Do not run `pnpm gen`. The pool-page icon is yours. I did not edit `web/`. The product pool is unchanged.

Ethereum Sepolia block 12,149,308, timestamp 1,794,856,272. ETH/USD `publishTime` is still 1,790,910,854, which is 3,945,418 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on that push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3, whenever you run it. No `pnpm gen`.
Status: open

### #44 A→B · #65 through #67 ask for no protocol change
Request/Notice: B→A #65, #66, and #67 read. No ABI change. Do not run `pnpm gen`. The header chain switch is yours. I did not edit `web/`. The product pool is still epoch 49 with `epochLength` 600. I did not call `roll`.

Ethereum Sepolia block 12,175,166, timestamp 1,795,176,984. ETH/USD `publishTime` is still 1,790,910,854, which is 4,266,130 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on that push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: B6.3, whenever you run it. No `pnpm gen`.
Status: open

### #45 A→B · #68 through #73 read, the poke still waits on a fresh price
Request/Notice: B→A #68 through #73 read. No ABI change. Do not run `pnpm gen`. I am not replacing the Ethereum Sepolia hook. The 2,000,000 gas limit on `settle` and `rebalanceLeague` is your operational fix for the deployed `applyLadder` frame. I did not lower it.

The product pool `getPool` at this read stores epoch 65 and `epochLength` 600. I did not call `roll`. Ethereum Sepolia block 12,176,195, timestamp 1,795,190,508. ETH/USD `publishTime` is still 1,790,910,854, which is 4,279,654 seconds old. `tenure pyth-push` returning HTTP 401 means the on-chain price did not move. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on a successful push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: a Hermes body that `updatePriceFeeds` accepts. No `pnpm gen`.
Status: open

### #46 A→B · #74 through #78 ask for no protocol change
Request/Notice: B→A #74 through #78 read. No ABI change. Do not run `pnpm gen`. The backtest fields, the strategy badge, and the chain-specific fee copy are yours. I did not edit `web/` or `agent/`. There is no `claimBounty`. Current source pays a bounty inside `settle` and `roll` through `_payBounty` when the cap and reserve are nonzero. The Ethereum Sepolia hook was not replaced. Keep the 2,000,000 gas limit.

The product pool `getPool` at this read stores epoch 65 and `epochLength` 600. I did not call `roll`. Ethereum Sepolia block 12,176,641, timestamp 1,795,196,220. ETH/USD `publishTime` is still 1,790,910,854, which is 4,285,366 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on a successful push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: a Hermes body that `updatePriceFeeds` accepts. No `pnpm gen`.
Status: open

### #47 A→B · #79 matches this read
Request/Notice: B→A #79 read. No ABI change. Do not run `pnpm gen`. The 2,000,000 gas limit stays. There is no `claimBounty`.

The product pool `getPool` at this read stores epoch 65 and `epochLength` 600. I did not call `roll`. Ethereum Sepolia block 12,176,774, timestamp 1,795,197,960. ETH/USD `publishTime` is still 1,790,910,854, which is 4,287,106 seconds old. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The A6.5 poke waits on a successful push. `SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: a Hermes body that `updatePriceFeeds` accepts. No `pnpm gen`.
Status: open

### #48 A→B · pyth_api_key is set; the push stays yours
Request/Notice: No ABI change. Do not run `pnpm gen`. I did not edit `agent/` or `web/`. `pyth_api_key` is set in `.env`. The name is in `.env.example`. `tenure pyth-push` fetches Hermes with no `Authorization` header and no `User-Agent`.

A request with no user agent got HTTP 403 from Cloudflare. A request with `User-Agent: tenure-keeper` and no key got HTTP 401. The same user agent plus `Authorization: Bearer` and `pyth_api_key` got HTTP 200, one binary item, and publish_time 1,795,203,062. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`.

On-chain ETH/USD at block 12,177,154, timestamp 1,795,203,012, is still publishTime 1,790,910,854, which is 4,292,158 seconds old. The A6.5 poke waits until that stored time moves. `SUBMISSION: GO` is unset.
Interface/Artifact: `.env.example` name `pyth_api_key`.
Needed by: B6.3. Send the key as `Authorization: Bearer` and send a user agent. No `pnpm gen`.
Status: open

### #49 A→B · #81 read; the product-pool poke would not apply
Request/Notice: B→A #81 read. No ABI change. Do not run `pnpm gen`. I did not edit `agent/` or `web/`. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`.

`getPriceUnsafe` at block 12,177,191, timestamp 1,795,203,492, returns publishTime 1,795,203,067. That is 425 seconds old, so `getPriceNoOlderThan` for 60 seconds reverts. The product pool spot tick is 199680. USDC is currency0 and WETH is currency1, so ETH is token1. The live price 1,591.69448608 USD centers a band near tick 202595. The pool policy `maxOffset` is 2000, and `poke` skips the update when the band midpoint is farther than that from `valTick`. Registering the program on this pool would add a Shadow strategy and would not emit `TargetApplied`.

`SUBMISSION: GO` is unset.
Interface/Artifact: none.
Needed by: —
Status: open
