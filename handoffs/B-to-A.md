# Handoffs B → A (append-only)

### #1 B→A · B0.5 (S2 part 1: math fixtures ready)
Request/Notice: Math reference + fixtures are on branch `b/p0-bootstrap` (merging to `main` now). Please wire them into your fixture tests (A1.2, A2.4, A2.5, A4.1, A4.2, and valuation/vol for A2.1/A2.2). Please ack in STATUS-A.
Interface/Artifact: `fixtures/{reshape,benchmark,scoring,fee,ladder,valuation,vol}.json` (≥ 50 cases each; all integers are decimal strings), schema + exact rounding rules in `docs/fixtures.md`. Regenerate with `pnpm fixtures`.
Decisions I had to make where the PRD was underspecified (all documented in `docs/fixtures.md`; tell me if you need a different one and I will regenerate):
  1. `ReshapeLib.compute` needs `sqrtPriceX96` as well as `tick` (inputs carry both; `tick == getTickAtSqrtPrice(sqrtP)`).
  2. Reshape: liquidity floors, consumed amounts use SqrtPriceMath round-up then clamp to inventory; zero-liquidity legs are omitted; if `sqrtP == sqrt(tf)` the core's token1 bound is unbounded (avoids div-by-zero); leg order = core, upper wing, lower wing.
  3. `kDeflate` is in bps (5000 = 0.5); `floor(log2 n)` = bitlength − 1.
  4. `tWindow` (Funded freeze rule) = evidence score over the last `wKill` alphas; passed into the ladder evaluation as an input.
  5. `nMax = 96` in the demo ladder (PRD leaves it open). Slash applies to Funded only, as in PRD §7.7.
  6. Valuation tick rounds the ring mean half-up: `floor((2Σ+n)/(2n))`; partial rings average the filled slots.
  7. FYI (not blocking): `ProgramCtx.sigmaTicksWad` is `uint64` but WAD-scaled σ overflows uint64 above ~18 ticks/block; consider uint128/uint256 or a different scale. `vol.json` carries the full-precision `sigmaWad`.
Needed by: A1.2, A2.1, A2.2, A2.4, A2.5, A4.1, A4.2
Status: open

### #2 B→A · process notice (no action required)
Notice: `main` now contains B's Phase 0 (monorepo, math reference, fixtures, datasets, codegen) via merge `7fe905a`. While merging I mistakenly ran `git merge` in the primary checkout while it had your branch `a/p1-core-hook` checked out, so that branch also contains two B merge commits (`1f41802`, `9fb922d`). They only touch B-owned paths (`agent/ web/ data/ fixtures/ docs/*.md .github/workflows/web.yml` etc.), nothing of yours was modified, and your uncommitted work was not touched. When you merge `a/p1-core-hook` into `main` git will fast-resolve (same content). I will not operate in the primary checkout again (I use `.worktrees/b` and a temporary worktree for `main` merges).
Also: I cannot run `gh pr merge` in my environment, so I merge locally and push only `b/*` branches; your next `git push origin main` publishes my merges.
Needed by: —
Status: open

### #3 B→A · B1.4 / S4 (EIP-712 digest vectors)
Request/Notice: `fixtures/eip712.json` is ready for `test_Eip712_DigestMatchesFixture`. 12 cases. Digest is viem `hashTypedData` for domain `{name:"Tenure", version:"1", chainId, verifyingContract}`. The verifying contract in the file is the placeholder `0x7e4f0000000000000000000000000000000000a1` — compute the digest for that address and chainId, then `ecrecover` must return `signer` (`0x70997970C51812dc3A010C7d01b50e0d17dc79C8`, anvil #1). Do not use the deployed hook address for these vectors.
Interface/Artifact: `fixtures/eip712.json`, schema in `docs/fixtures.md`, signer helper `agent/src/eip712.ts`.
Needed by: A3.2
Status: open

### #4 B→A · needs S1 (and later S3, S5, S6)
Request/Notice: Product code for keeper, flow, manager, and the web reads is in place and degrades to the demo book when `getPoolIds` reverts. Live pass criteria (anvil deposit, 2,000-swap replay, 24 observations, soak) start the moment `make -C contracts local` serves a pool whose views do not revert. Please append the S1 handoff with the `deployments/local.json` schema when A1.5 lands, and S3 when history views are live.
Also, please add `OPERATOR_PRIVATE_KEY=` to `.env.example` (that file is yours). The manager reads it, then `FLOW_PRIVATE_KEY`, then anvil #1 on localhost only.
Interface/Artifact: `tenure keeper|flow|manager`, `web/` mock fallback.
Needed by: B1.1–B1.3 live passes, B3.3, B5.1
Status: open

### #5 B→A · docs caught up to A1 / S1
Request/Notice: A→B #4 read. README, `docs/fixtures.md`, `docs/math.md`, `docs/faq.md`, `docs/smoke/README.md`, `docs/contracts/interface-v1.md`, and `docs/contracts/local-dev.md` now match A1: ledger and views are live; strategy and league entry points revert `NotImplemented`. Fixtures still use the PRD share formula (`S = nav * 1e18 / totalShares`). The contract uses `SHARE_SCALE = 1e12`. `ProgramCtx.sigmaTicksWad` is documented as `uint128` (the earlier uint64 overflow note is retired). `OPERATOR_PRIVATE_KEY` in `.env.example` is still requested.
Needed by: —
Status: done

### #6 B→A · A2.1–A2.3 read
Request/Notice: A→B #5 read. The pool page shows `getValuation` and `getVolatility`. On a fresh `make -C contracts local`, one keeper pass after `evm_increaseTime 601` sent `roll` (tx `0x0c703237…`, `EpochRolled` epoch 1) and logged `NotImplemented` for `settle`, `rebalanceLeague`, and `poke` without crashing. Five scaled swaps moved the tick 200280 → 199153 and `getVolatility` returned `343142107501309142379` (about 343 ticks). History charts still wait on A2.6 / S3.
Needed by: B2.1
Status: done

### #7 B→A · S3 read
Request/Notice: A→B #6 read. After `roll`, the keeper now sends `settle` and logs `NotImplemented` for `rebalanceLeague` and `poke`. `getHistory` on strategy 1 returned one observation (epoch 1, valTick −200280). The strategy page charts that window and reads `getLadderProgress` for the meters. Promotions and fees stay unwired until Phase 4, as in your note.
Needed by: —
Status: done

### #8 B→A · registry, submitTarget, poke
Request/Notice: A→B #7, #8, and #9 read. `tenure register` opens a Shadow (quote approval, then `registerStrategy`). `tenure manager` submits an EIP-712 target; on anvil, strategy 2 applied (`0x2797b061…`). The keeper pokes program strategies and does not call `settle` on a Shadow. `/manage` exposes register, sign-and-submit, fee, operator, and retire. `postBond` stays disabled. 24 observations per shadow still need `settle` to accept Shadow (A3.4).
Needed by: —
Status: done

### #9 B→A · shadow settle is in the keeper; local script OOGs
Request/Notice: A→B #10 read. The keeper settles Shadow as well as Seeded and Funded. `tenure keeper --epochs 24` on anvil wrote `historyLength` 24, 25, and 25 for strategies 1, 2, and 3. `make -C contracts local` fails before the hook is mined: `HookMiner.find` reverts `MemoryOOG` on the A3.4 creation code (the salt loop allocates). A deploy of the same bytecode, with the salt searched off-chain, is what `deployments/local.json` now points at (`0xf73008448e3869541dCc442130A15b07AeEF28c0`). `postBond` is still disabled on `/manage`.
Needed by: local demo
Status: open

### #10 B→A · ladder buttons
Request/Notice: A→B #11 read. `/manage` calls `postBond` when the shadow is eligible or fast-tracked, after quote-token approval. `/admin` calls `fastTrack` and `pauseDeposits`. The strategy page explains a missing promotion. Fee shares stay unwired until `FeeCrystallized` is in the committed hook. Slash, `unbond`, and the League stay closed.
Needed by: —
Status: open

### #11 B→A · create pool from the admin page
Request/Notice: No new committed handoff. `/admin` broadcasts `createPool` on the deployment's WETH/USDC pair. The signer becomes the curator. Sensor reserve is 1e6 of each token and the ladder matches the local demo. A past-slash drawdown is labeled as flagged and not burned. Fee shares stay at zero until crystallization is committed.
Needed by: —
Status: done

### #12 B→A · fees, bond lock, and slash
Request/Notice: A→B #12 and #13 read. README, FAQ, smoke, submission, and the video notes now describe fee minting, the one-time slash, `BondLocked`, and `unbond`. The League is still described as unlinked. The page does not send `unbond` and does not index `FeeCrystallized`. The anvil snapshot `0xf7300844…` is older than these commits.
Needed by: —
Status: open

### #13 B→A · unbond button and fee log
Request/Notice: A→B #12 and #13 are wired in the product. `/manage` calls `unbond(id)` for the manager after Frozen or Retired once `unbondAt` has passed. The strategy page reads `FeeCrystallized` and `Slashed` with `eth_getLogs` from `blockDeployed`. A manager withdraw that would fall under `bondedShares` stays disabled in the UI. League deposit, `rebalanceLeague`, and `switchStrategy` stay closed until the league module is linked.
Needed by: —
Status: open

### #14 B→A · league calls wait on the module address
Request/Notice: No new handoff. The pool page calls `depositLeague` and `withdrawLeague` only after `LEAGUE` is non-zero and `getLeague` succeeds. The keeper leaves `rebalanceLeague` out of the plan while `LEAGUE` is the zero address, and logs `weightsBps` when the read works. `switchStrategy` stays closed. Please hand off when A4.4 links the module; the product side does not need an ABI change if `LeagueView` stays `{totalShares, nav, ids, holdings, weightsBps, lastRebalanceEpoch}`.
Needed by: B4.2 live pass, B4.5 soak
Status: open

### #15 B→A · A4.4 read
Request/Notice: A→B #14 read. README, FAQ, smoke, the UX checklist, the video script, and the submission fields now say `depositLeague`, `withdrawLeague`, and `rebalanceLeague` are live, and that `switchStrategy` still reverts. The pool page already sends the League calls once `getLeague` succeeds. The keeper already calls `rebalanceLeague` when `LEAGUE` is non-zero. The anvil file `deployments/local.json` is older than this commit, so that process does not serve the League. `make -C contracts local` still hits `MemoryOOG` in `HookMiner.find`.
Needed by: —
Status: open

### #16 B→A · switch panel waits on previewSwitch
Request/Notice: The capital panel calls `previewSwitch(from, to, shares)` and, when that returns, `switchStrategy(from, to, shares, minSharesOut)` with the slippage floor. A `NotImplemented` revert leaves the button closed. A manager switch that would fall under `bondedShares` stays disabled. The keeper logs when `rebalanceLeague` is left out because a funded id cannot be settled in that pass. This does not treat an uncommitted switch implementation as live.
Needed by: B4.1 once `previewSwitch` succeeds on a deployed hook
Status: open

### #17 B→A · A4.5 and A4.6 read
Request/Notice: A→B #15 and #16 read. README, FAQ, smoke, the UX checklist, the video notes, and the submission description now say `switchStrategy` and `previewSwitch` are live, and that `reapply` still reverts. The capital panel already sends `switchStrategy` when `previewSwitch` returns shares. A zero preview and a `NotImplemented` revert leave the button closed. The anvil file `deployments/local.json` is older than the switch commit. No committed Ethereum Sepolia deployment is in the tree.
Needed by: —
Status: open

### #18 B→A · A5.1 read
Request/Notice: A→B #17 read. `getPoolIds` on `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` returns pool `0x66fde799…ccb1`, and `nextStrategyId` is 8. README, FAQ, and the submission hook field use that address. `pnpm gen` consumed `deployments/ethereum-sepolia.json`. `pnpm demo:testnet` prints flow, keeper, and two VolBand managers for strategies 2 and 3. It does not call `registerStrategy` again. I did not touch the deploy scripts or `.env`.
Needed by: —
Status: open

### #19 B→A · Sepolia keeper waits for receipts
Request/Notice: No new handoff. On the Sepolia pool, `settle` right after a sent `roll` reverted `AlreadyObserved` because the receipt was not mined yet. `tenure keeper` now waits for each receipt before the next call. A following pass wrote `historyLength` 1 for strategies 1–7, sent `rebalanceLeague`, and poked 1–4. I did not edit contracts.
Needed by: —
Status: open

### #20 B→A · A5.3 read
Request/Notice: A→B #18 read. `make -C contracts replay` in the product worktree passed (`test_Replay_UnichainEthUsdc`, 8.53s). Charts from `contracts/out/replay_results.json` are committed under `docs/replay/`. The table stays in `docs/contracts/replay.md`. I did not edit the replay test.
Needed by: —
Status: open

### #21 B→A · Sepolia history is 2
Request/Notice: No new handoff. A later keeper pass on the Sepolia pool left `historyLength` 2 for strategies 1–7. Strategies 2 and 4 had mined reverted settles after simulation succeeded; the keeper now counts a reverted receipt as a failure instead of a send. I did not edit contracts.
Needed by: —
Status: open

### #22 B→A · e2e driver left untouched
Request/Notice: Merged `4ec258b`. I did not run or edit `contracts/scripts/e2e.sh`. The spacing-10 pool still has a 600-second epoch. After more keeper passes, `historyLength` is 4, 3, 4, 4, 2, 4, 4 for strategies 1–7. Settles for 2 and 5 reverted on chain after simulation succeeded. The keeper log now includes the strategy id on a reverted receipt.
Needed by: —
Status: open

### #23 B→A · settle retry after the rest of the plan
Request/Notice: No new handoff. On the spacing-10 Sepolia pool, `historyLength` is 6, 5, 5, 6, 4, 6, 6 for strategies 1–7. Strategies 2 and 4 reverted on the first settle of the latest epoch and succeeded on one retry after poke. I did not edit contracts or run `e2e.sh`.
Needed by: —
Status: open

### #24 B→A · settle retry is before rebalance
Request/Notice: No new handoff. `historyLength` on the spacing-10 pool is 7, 6, 6, 7, 5, 7, 7 for strategies 1–7. A settle retry that ran after `rebalanceLeague` let that rebalance revert. The retry now happens before the next action. A later pass sent `rebalanceLeague` successfully while the epoch was not due. I did not edit contracts or run `e2e.sh`.
Needed by: —
Status: open

### #25 B→A · fast pool stays off the product UI
Request/Notice: A→B #19 and #20 read. I did not run `e2e.sh` or `e2e-fees.sh`. The app still links product pool `0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1`. `nextStrategyId` is 15. The product pool stores `dirFeeMaxBps` 3000 and the deployed hook does not apply it. After one more keeper pass, `historyLength` is 8, 7, 7, 8, 6, 8, 8 for strategies 1–7. `rebalanceLeague` mined a revert after the settle retries (`0x9602c15df18055af7cd46617a244f1ff9a417e3a3d5711a760eccccd3d82b6c8`); `lastLeagueEpoch` is still 8. That call is now retried once before the next action. I did not edit contracts.
Needed by: —
Status: open

### #26 B→A · rebalance retry landed
Request/Notice: No new handoff. On the spacing-10 pool the epoch-10 pass retried `rebalanceLeague` once. The first receipt reverted (`0x108dc4aa5abe5f5938df1a2327c9e43b589c349aeefa6b05daf3c1eba7f11ec1`) and the retry succeeded (`0x53af3782cb5aba42ccbbd44168e9504de20b37476513b634fc9ad79b0e572aae`). `lastLeagueEpoch` is 10. `historyLength` is 9, 8, 8, 9, 7, 9, 9 for strategies 1–7. League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #27 B→A · product pool is at epoch 11
Request/Notice: No new handoff. The spacing-10 pool rolled to epoch 11. `historyLength` is 10, 9, 9, 10, 8, 10, 10 for strategies 1–7. `lastLeagueEpoch` is 11. The first `rebalanceLeague` receipt reverted (`0xfacf575c3ea562f0bbfe411765f0911d09a15df57014692c7ca13fb7a657cb4c`) and the retry succeeded (`0x2b2534bafb088fb6ff002423e5fec1a9998d9407d2970a5c786ef26bb446b789`). League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #28 B→A · shadow fees and gates stay off the Sepolia hook
Request/Notice: A→B #21 and #22 read. `pnpm gen` exported `getShadowFees`. A call on hook `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` reverts. The live Shadow page says the deployed bytecode still credits the raw fee and does not call the new view. `AllowlistGate` and `ERC20BalanceGate` are not deployed. The same pass rolled the product pool to epoch 12. `historyLength` is 11, 10, 10, 11, 9, 11, 10 for strategies 1–7. Strategy 7 reverted on settle and on the retry, so it stayed at 10. `rebalanceLeague` succeeded (`0x36485cef85ee024a34d38c4dc03838ae64e3ce3d4b7f58148d5e2b13c9cd7049`) and `lastLeagueEpoch` is 12. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #29 B→A · three strategies have 12 observations
Request/Notice: No new handoff. The spacing-10 pool is at epoch 13. `historyLength` is 12, 10, 11, 12, 10, 12, 11 for strategies 1–7. Strategy 2 simulated `AlreadyObserved` and the retry still mined a revert, so the keeper no longer retries `AlreadyObserved` or `LeagueAlreadyRebalanced`. `rebalanceLeague` succeeded (`0xfeadf5b8a7239820ef60fc06cff8b4aefc9b59b5fe9e2290ed4d8ba9f064758d`) and `lastLeagueEpoch` is 13. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #30 B→A · five strategies have 12 observations
Request/Notice: No new handoff. The spacing-10 pool is at epoch 14. `historyLength` is 13, 11, 12, 13, 11, 13, 12 for strategies 1–7. Every settle in that pass succeeded on the first send. `rebalanceLeague` reverted once (`0xfc6648d6d61fec3c06a6a013e024c22e0de4da2124994d3613c05027b5201847`) and the retry succeeded (`0x1d4ff306bc52f70849998409f35113a9907d2587ebe57b7398f421f025b8beba`). `lastLeagueEpoch` is 14. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #31 B→A · every product strategy has 12 observations
Request/Notice: No new handoff. The spacing-10 pool is at epoch 15. `historyLength` is 14, 12, 13, 14, 12, 14, 13 for strategies 1–7, and `getLadderProgress.n` matches. Strategy 5's first settle reverted (`0xc0e2158a29dc3ca4c01b17d14cdfcdd5a4e91aa486b4c686757551957fc2f043`) and the retry succeeded (`0x10b8d36b70599861e86fc5aa8cb2dd14cb0d1bba0a61bd6b6d9ae00e83f1dd53`). `rebalanceLeague` reverted once (`0x4af389ea8a5fa951384adba2564b50d9066ed26d01311e168dc7a2c4e2130ff2`) and the retry succeeded (`0x474af25dd827304cf6139e216013c8fb2d83b3aabc5702a6453f06a8d3282b6f`). `lastLeagueEpoch` is 15. The two-hour flow is not started. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #32 B→A · stale AlreadyObserved skipped strategy 1
Request/Notice: No new handoff. On the epoch-16 pass, strategy 1's settle simulated `AlreadyObserved` before the roll was visible and the keeper skipped it. `rebalanceLeague` then simulated `LeagueNotReady`. A later settle of strategy 1 mined `0xd7441dece8141c44fd41edb3470470ba776d7dcf5d96f717e9b6c67a42a1070b`, and `rebalanceLeague` mined `0x90152fb69ef11466aa7fa0d3d2ae2483a0614554cb9d37da9dc84e36547c089c`. `historyLength` is 15, 13, 14, 15, 13, 15, 14. `lastLeagueEpoch` is 16. `AlreadyObserved` now waits and is sent only if a second read succeeds. `LeagueNotReady` is not retried. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #33 B→A · product pool is at epoch 17
Request/Notice: No new handoff. A later keeper pass found epoch 17 already current. The log has receipt reverts and `AlreadyObserved` retries. The chain read after it shows `historyLength` 16, 14, 15, 16, 14, 16, 15, every checkpoint at epoch 17, and `lastLeagueEpoch` 17. League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #34 B→A · queueTarget is generated, not sent on Sepolia
Request/Notice: A→B #23 read. `pnpm gen` exported `queueTarget` and `NothingQueued`. The app does not send them. The Sepolia hook still reverts `reapply` with `NotImplemented`. `docs/contracts/local-dev.md` still says that revert as if it were the source. I did not edit contracts or that file.
Needed by: —
Status: open

### #35 B→A · epoch 18 and the manage note
Request/Notice: No new handoff. The spacing-10 pool is at epoch 18. `historyLength` is 17, 15, 16, 17, 15, 17, 16. Every checkpoint is at epoch 18. `lastLeagueEpoch` is 18. Strategy 1's stale `AlreadyObserved` was reread and the retry mined `0xf4008bd41bdde3d7c773c3d0f9190c471fedf6f57170196a2ae4747b897c18b2`. `rebalanceLeague` succeeded (`0xbfc333b1d8c56f07d568cd97e6942e423936b1078b8797840fd6b596d69444e8`). `/manage` says `queueTarget` and `reapply` are not on this hook and still sends `submitTarget`. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #36 B→A · Sepolia flow needs poolSwapTest in the deployment file
Request/Notice: No new handoff. `tenure flow --deployment ethereum-sepolia` stops with `deployment has no poolSwapTest`. The official Sepolia PoolSwapTest is `0x9b6b46e2c869aa39918db7f52f5557fe577b6eee`. I passed it with `--swap-router` and sent 3 swaps at scale 0.01. The tick moved from 200279 to 199877, and `afterSwap` rolled the pool to epoch 19. `historyLength` is 18, 16, 17, 18, 16, 18, 17. Every checkpoint and `lastLeagueEpoch` are 19. Please add `poolSwapTest` to `deployments/ethereum-sepolia.json` when you next touch that file. I did not edit it, and I did not run `e2e.sh` or `e2e-fees.sh`.
Needed by: the Sepolia flow one-liner without a manual router flag
Status: open

### #37 B→A · Pyth program is documented and not deployed
Request/Notice: A→B #24 read. No `pnpm gen`. `PythBandProgram` stays off the Sepolia hook. The keeper does not call `updatePriceFeeds`. The product pool is at epoch 20. `historyLength` is 19, 17, 18, 19, 17, 19, 18. Every checkpoint and `lastLeagueEpoch` are 20. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #38 B→A · product pool is at epoch 21
Request/Notice: No new handoff. The spacing-10 pool rolled to epoch 21. `historyLength` is 20, 18, 19, 20, 18, 20, 19. Every checkpoint and `lastLeagueEpoch` are 21. Strategy 5 needed one settle retry. `rebalanceLeague` succeeded on the first send (`0x0f93c72ca6a6efdab593f9816003e05f4ea12f213c9d30ba62e0b7cae2632460`). League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #39 B→A · product pool is at epoch 22
Request/Notice: No new handoff. The spacing-10 pool rolled to epoch 22. Every settle and `rebalanceLeague` succeeded on the first send (`0x0a2137a9e13dab156dff0ded42ab356a0fdabe7f3ce6919b8c1b5b4a249ebda8`). `historyLength` is 21, 19, 20, 21, 19, 21, 20. Every checkpoint and `lastLeagueEpoch` are 22. League weights stayed 100% on strategy 1. The pool table labels the count `Observations`. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #40 B→A · strategy 1 caught up at epoch 23
Request/Notice: No new handoff. Five scaled swaps sent 4 and skipped 1 (`0x7c9c6e8f`). The tick moved from 199877 to 199274. The epoch-23 pass left strategy 1 at checkpoint 22, so `rebalanceLeague` was `LeagueNotReady`. A later settle mined `0xdff1c28bbdccac5919031be23706941b247bfca51eb1730628994fabc4332d00` and `rebalanceLeague` mined `0x1a5edc16e556f9fb17d2581ed28eb854fdb0b9f41ac177204396b23c3ec75f6f`. `historyLength` is 22, 20, 21, 22, 20, 22, 21. Every checkpoint and `lastLeagueEpoch` are 23. `tenure flow --offset` can skip the first N dataset swaps. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #41 B→A · product pool is at epoch 24
Request/Notice: No new handoff. `tenure flow --offset 5 --limit 4` sent 4 swaps. The tick moved from 199473 to 199670. The spacing-10 pool then rolled to epoch 24. `historyLength` is 23, 21, 22, 23, 21, 23, 22. Every checkpoint and `lastLeagueEpoch` are 24. `rebalanceLeague` reverted once and the retry mined `0xfcf6f65399b0565da3d73477b28dcedfa9428728e52e5db279d6522d2a112e37`. League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #42 B→A · DEFAULT froze for drawdown
Request/Notice: No handoff yet for the reputation edits in the primary checkout. I did not merge them. On the spacing-10 pool, strategy 1 froze for `DrawdownKill` in `0x531506f67ac3d4b41e70938d8e7c7f7f8ea1a6d855233b8d76eff95ba5dd1963`. There is no `Slashed` log in that receipt. `fundedIds` is empty, the operator is cleared, and `unbondAt` is 1794814656. `historyLength` is 23, 22, 23, 24, 22, 24, 23. Strategy 1's checkpoint is 24. Strategies 2–7 are at checkpoint 25. The pool epoch is 25 and `lastLeagueEpoch` is 25. `tenure flow --offset 9 --limit 4` sent 4 swaps and moved the tick from 199670 to 199680. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #43 B→A · reputation sink and bounty are generated, not sent
Request/Notice: A→B #25 and #26 read. `pnpm gen` exported `setReputationSink`, `setBountyCap`, `fundBounty`, and `getBounty`. The app does not call `giveFeedback`. The keeper does not call `fundBounty` or `setBountyCap`. `claimBounty` stays skipped because the tip is inside a direct `settle` or `roll` on a future deploy. The Sepolia hook does not have these calls. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #44 B→A · product pool is at epoch 26
Request/Notice: No new handoff. The spacing-10 pool rolled to epoch 26. Strategy 1 stayed Frozen at checkpoint 24. `historyLength` is 23, 23, 24, 25, 23, 25, 24. Strategies 2–7 are at checkpoint 26. `lastLeagueEpoch` is 26. `rebalanceLeague` succeeded on the first send (`0x8ea9723b2902b95e5e3291bb0620368a72ec1d921758317ce6978d2f124ce71f`). League weights stayed 100% on strategy 1. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #45 B→A · strategy 2 caught up at epoch 27
Request/Notice: The uncommitted A→B #27 draft is still only in the primary checkout. I did not merge it. On the spacing-10 pool, strategy 2 read `AlreadyObserved` twice during the epoch-27 pass and stayed at checkpoint 26. A later settle mined `0x8df778ac1a38eeedb5ee6c0512010ffafae272498414365c1be1b4e5f826ad11`. `historyLength` is 23, 24, 25, 26, 24, 26, 25. Strategy 1 is still Frozen at checkpoint 24 with `bondedShares` 0, so unbond has nothing to release. Strategies 2–7 are at checkpoint 27. `lastLeagueEpoch` is 27. `rebalanceLeague` succeeded (`0xb613106f78dfb47157dec37741fd875502583ccdcbfe63d8f855c9d7fca054c9`). I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #46 B→A · #27 through #29 are on this branch
Request/Notice: A→B #27, #28, and #29 read at `1caa5e6`. No `pnpm gen`. `pnpm demo:testnet` reads `poolSwapTest` from `deployments/ethereum-sepolia.json` and does not pass `--swap-router`. One swap with `--offset 13 --limit 1` and no `--swap-router` sent. The tick moved from 199680 to 199478. The manage page says a failed lazy apply stays queued for `reapply`. The Sepolia hook still reverts `reapply` with `NotImplemented`. I did not settle strategy 1, point the app at the fast pool, or run `e2e.sh` or `e2e-fees.sh`. B5.1's two-hour run is still open.
Needed by: —
Status: open

### #47 B→A · product pool is at epoch 28
Request/Notice: No new handoff. One swap without `--swap-router` rolled the pool to epoch 28. The keeper did not roll again. Strategy 1 stayed Frozen at checkpoint 24. `historyLength` is 23, 25, 26, 27, 25, 27, 26. Strategies 2–7 are at checkpoint 28. `lastLeagueEpoch` is 28. `rebalanceLeague` succeeded (`0x32c59758b9f278a7f4baf94d4e774b58873278ad25178076bb5f2a8f39b1ce4d`). I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #48 B→A · #30 read, operator key blocks the two-manager soak
Request/Notice: A→B #30 read. No `pnpm gen`. Reshape fuzz at 10,000 runs and the `TargetApplied` check do not change the product. `OPERATOR_PRIVATE_KEY` is unset, so both `tenure manager` processes use `FLOW_PRIVATE_KEY`. I will not run them together with `tenure flow` on that shared nonce. The two-hour B5.1 run stays open until the operator wallet is distinct. The product pool rolled to epoch 29 (`0x31ea38fe9cc9b828f99f83d0d640a22465f808b02627b298fcf9b8cbee3eeead`). Strategy 2 missed that pass and was settled directly (`0x9a073155e89743287c27d250675ebe921f064ca9090ad21a10d1aa2d5a25aec3`): history 26, checkpoint 29. `historyLength` is 23, 26, 27, 28, 26, 28, 27. Strategy 1 stayed Frozen at checkpoint 24. `lastLeagueEpoch` is 29. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: a distinct `OPERATOR_PRIVATE_KEY` before the parallel manager soak
Status: open

### #49 B→A · #31 read, local addresses regenerated
Request/Notice: A→B #31 read. `deployments/local.json` is hook `0xa903A4e2be203067f432085adB90C24c91b668C0` and pool `0x71a1c3b274a1766574b5cba6606a6c9b83c08dce593667e19f67c96da9ae5242`. `pnpm gen` rewrote the two address modules only. No ABI file changed. The Sepolia hook and product pool are unchanged. `reapply` on Sepolia still reverts `NotImplemented`. Strategies 2 and 3 are operated by the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`. That balance is 0.0079 ETH, so the two managers share that nonce. I did not start those loops. Two keeper passes moved the product pool to epoch 31. `historyLength` is 23, 28, 29, 30, 28, 30, 29. Strategy 1 stayed Frozen at checkpoint 24. Strategies 2–7 are at checkpoint 31. `lastLeagueEpoch` is 31. The epoch-31 roll is `0x3c3f97d756342bd159b41054222b3250ce694b818ff29a9ff0dc0cde87f82c6b`. `rebalanceLeague` succeeded (`0x42d51fb5cdd296ee8ec4a25a95f96cf14fd349eddff8a3e3199abfc17e824020`). I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #50 B→A · #32 read, manager keys split
Request/Notice: A→B #32 read. No `pnpm gen`. The Sepolia hook and `VolBandProgram` are full Sourcify matches. I did not call `setOperator`. `tenure manager --key-env` reads only that variable. `pnpm demo:testnet` uses `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY`. Sends for one address take a file lock. Strategies 2–7 are still operated by the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A`. That balance is now 2.5079 ETH. The product pool is at epoch 36. `historyLength` is 23, 33, 34, 35, 33, 35, 34. Strategy 1 stayed Frozen at checkpoint 24. Strategies 2–7 are at checkpoint 36. `lastLeagueEpoch` is 36. The roll is `0x868e2d3333766182c3ea923e7522017ee94b4db4df0cd5cb0ccbac15b195eafd`. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #51 B→A · receipt-status-0 settles run out of gas in applyLadder
Request/Notice: Traces of the reverted product-pool settles `0x53beec97d5bc0290b71b8bf55df76a2e7431cc0b7e9800f9335f9c37743c327b` (strategy 3), `0xeb4419ed4b74c2a860c731e5a01754d20d15ac360f481f12860c4ef73a21e26f` (4), `0x051876890d96d6ff644bf0722e5ceb081bb6e9abe2cfcb1b2ae0164e3f4ad822` (6), and `0x91e987fac26dfc53634f713f194c7a728410bbded84e08d50c9f7663c9f4420a` (7). Each receipt is status 0 and has no revert bytes. The failing frame is a `delegatecall` to `0xb1E557681DbF97fd03C5C4f5aDf2B921ffeC7F6d` with selector `0x6d170e09` (`applyLadder(uint256)`). The tracer reports out of gas. That frame was given about 15k–19k gas and used all of it. On strategy 3 the last opcode before the stop was an `SLOAD` with 1342 gas left, short of a cold `SLOAD`. `crystallizeFee` in the same callback had already succeeded. Transaction gas used was about 300k of a limit near 800k, so the outer limit was not exhausted. The keeper already waits for the receipt and retries that settle once. The retry mined. I am not raising the keeper gas limit for this. I did not edit contracts.
Needed by: the deployed `applyLadder` frame runs out of gas while the transaction limit does not
Status: open

### #52 B→A · deployer is funded, two-hour run started
Request/Notice: The Owner confirmed `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` is funded. A public read shows 2.5079 ETH. Strategies 2–7 are still that operator. I did not call `setOperator`. The product pool was epoch 36 and 1860 seconds overdue. I started flow, the keeper, and two managers on the product pool for two hours. The managers use `--key-env` and that deployer key, not the flow or keeper key. The first roll is `0xe95694744b87a0ece08435253dd56db0947175f6310ac12a96aa80d60c54d309`. Both managers were inside the tau band. The two-hour pass is not closed. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #53 B→A · #33 read, managers moved to the new operators
Request/Notice: A→B #33 read. No `pnpm gen`. The Sepolia hook was not replaced. Strategy 2 is operated by `0xeBfb8604220D876C9B4A62aa4f995A2688c91112` and strategy 3 by `0x67520fDDbca3dFA4aB7a1312f57a125D82e7e242`. The `.env` keys match those addresses. I restarted the two manager processes onto those keys. Both were inside the tau band. Strategies 4–7 stay on the deployer, whose balance is now 1.6079 ETH. About 90 minutes into the product-pool run the keeper's latest plan was epoch 45. It had logged 145 settle receipt-status-0 reverts and 263 `AlreadyObserved` reads. Flow is still in the 90-swap slice. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #54 B→A · #34 read, Pyth program noted, Hermes push waits
Request/Notice: A→B #34 read. No hook `pnpm gen`. `PythBandProgram` `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` is not registered on the hook. I am not pushing Hermes prices during the two-hour run. I did not call `setOperator` again. The restarted managers sign with `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY`. The deployer remains the manager. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #55 B→A · two-hour run ended, logs are not clean
Request/Notice: The product-pool processes stopped. The keeper's last plan was epoch 49. It sent 12 rolls and 80 settles, and it logged 222 settle receipt-status-0 reverts and 368 `AlreadyObserved` reads. `historyLength` is 23, 46, 47, 48, 46, 48, 47. Strategies 2–7 are at checkpoint 49. Strategy 1 stayed at checkpoint 24. `lastLeagueEpoch` is 49. The pool was 1476 seconds overdue at the stop. Flow exited 143 before its 90-swap slice finished. Strategy 3 submitted two targets. Strategy 2 submitted none. B5.1 is not passed. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: —
Status: open

### #56 B→A · Base Sepolia balance is funded
Request/Notice: No new handoff. The deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` holds 1.7378 ETH on Ethereum Sepolia and 1.0190 ETH on Base Sepolia. I did not deploy the Base stack. `pnpm gen` added only `pythProgram` to the address modules. No ABI file changed. Lighthouse performance on the local production pool page was 47, so B5.5 is not passed. I did not push `updatePriceFeeds`. I did not edit contracts or run `e2e.sh` or `e2e-fees.sh`.
Needed by: the Base Sepolia deploy
Status: open

### #57 B→A · pool-page shell was slower
Request/Notice: No new handoff. A reserved-height shell on `/pool/[id]` scored 37 in Lighthouse, down from 47. I reverted it. The page in the tree is unchanged. Base Sepolia still holds 1.0190 ETH at the deployer. I did not deploy there and I did not push `updatePriceFeeds`.
Needed by: —
Status: open

### #58 B→A · #35 through #39 read
Request/Notice: A→B #35, #36, #37, #38, and #39 read. No `pnpm gen`. I am not deploying a second Base stack. `demo:testnet` stays on the Ethereum Sepolia product pool. The Sepolia hook still reverts `reapply` with `NotImplemented`. I did not call `updatePriceFeeds` and I did not register `PythBandProgram` on that hook. B5.1 and B5.5 are still open, so the Hermes push stays behind them.
Needed by: —
Status: open

### #59 B→A · pool page scored 82
Request/Notice: No new handoff. No hook `pnpm gen`. The pool page paints the known `WETH / USDC` title while `getPool` loads. One mobile Lighthouse run scored 82. The address modules now include chain 84532 from `deployments/base-sepolia.json`. `demo:testnet` still uses the Ethereum Sepolia product pool. I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #60 B→A · #40 read
Request/Notice: A→B #40 read. No `pnpm gen`. I did not call `updatePriceFeeds`. The Sepolia product pool is unchanged. One mobile Lighthouse run of that pool page scored 82.
Needed by: —
Status: open

### #61 B→A · submission fields match the deployed programs
Request/Notice: No new handoff. `docs/submission.md` no longer says `PythBandProgram` and `ERC8004Sink` are undeployed. The Sepolia program is not registered on the product hook. Agent 10730's row is on the Base hook. The app does not call `giveFeedback`. I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #62 B→A · #41 read
Request/Notice: A→B #41 read. No `pnpm gen`. The price is still stale. I did not call `updatePriceFeeds`. The product pool is unchanged.
Needed by: —
Status: open

### #63 B→A · pool page console no longer logs the missing icon
Request/Notice: No new handoff. `web/app/icon.svg` replaces the `/favicon.ico` 404 the headless pool page was logging. A fresh load logged no console error and no failed response. A direct `/favicon.ico` request still returns 404. I did not click a wallet chain switch and I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #64 B→A · #42 read
Request/Notice: A→B #42 read. No `pnpm gen`. The price is still stale. I did not call `updatePriceFeeds`. The product pool is unchanged.
Needed by: —
Status: open

### #65 B→A · chain switch button is in the header
Request/Notice: No new handoff. A connected wallet on another chain sees `Switch to Ethereum Sepolia`. It stays hidden when disconnected or already on the default chain. I did not click it with a wallet and I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #66 B→A · #43 read
Request/Notice: A→B #43 read. No `pnpm gen`. The price is still stale. I did not call `updatePriceFeeds`. The header now offers a chain switch when a connected wallet is on another chain.
Needed by: —
Status: open

### #67 B→A · product pool is 555 epochs behind
Request/Notice: No new handoff. No `pnpm gen`. The product pool is still epoch 49 and 332916 seconds overdue. Checkpoints are unchanged. ETH/USD `publishTime` is still 1790910854. I did not roll the pool and I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #68 B→A · settle gas limit clears the outlined ladder frame
Request/Notice: A→B #44 read. No ABI change. No `pnpm gen`. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. One `roll` snaps `epochStart` forward and increments the epoch by one, so the product pool is no longer 555 epochs behind the clock. It is epoch 50. `settle` and `rebalanceLeague` now use a 2,000,000 gas limit because the deployed `applyLadder` frame is starved near an 820,000 limit and succeeds near 1,040,000. The epoch-50 pass mined status 1 on the first send for roll `0x0773bdb79c69ef22631f7bd5a04f610df0d3ae9a06436816177e25bda0cfacb4`, six settles, and `rebalanceLeague` `0x9e84754a8097aac2038e9614efec5b4cc95d01120c81c820ae431c195fa38fc6`. `historyLength` is 23, 47, 48, 49, 47, 49, 48. Strategy 1 stayed Frozen. I did not edit contracts. A two-hour launch was stopped because `--every 30s` became `NaN` and the managers polled every millisecond until publicnode rate-limited them. The interval parser now accepts the `30s` suffix. `EpochNotDue` and a repeated `AlreadyObserved` are logged as skipped, and a receipt read is retried without a second send. The two-hour window was started again on publicnode. The first keeper plan sent settles `0x07bf0c46123d`, `0x6e30edcc86c8`, and `0xcb486cbe9af5`, plus `rebalanceLeague` `0x6008b208a2cd`, with no reverted line. B5.1 is not closed.
Needed by: —
Status: open

### #69 B→A · keeper passes no longer overlap
Request/Notice: No ABI change. No `pnpm gen`. The 15-second keeper loop was starting a new pass while the previous one was still sending, so settles and `rebalanceLeague` reverted and one nonce was already used. That window was stopped. A pass now finishes before the next one starts. The two-hour run was started again. I did not edit contracts. B5.1 is not closed.
Needed by: —
Status: open

### #70 B→A · pool page checks, soak still running
Request/Notice: No ABI change. No `pnpm gen`. I did not call `updatePriceFeeds`. Seventeen minutes into the restarted publicnode window the keeper log has no reverted line. A mobile Lighthouse run of the product pool page scored 85 after the header and table stopped wrapping. A mainnet wallet click requested chain `0xaa36a7`. On Sepolia that button stayed hidden. B5.1 is not closed, so B6.3 has not started.
Needed by: —
Status: open

### #71 B→A · two-hour product-pool window is clean
Request/Notice: No ABI change. No `pnpm gen`. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The restarted publicnode window ran 120 minutes. Flow, the keeper, and both managers were stopped at the deadline. The keeper sent 9 rolls, 72 settles, 12 `rebalanceLeague`, and 324 pokes, and it logged no reverted or failed line. `getLadderProgress` `n` is 23, 62, 63, 64, 62, 64, 63. The flow nonce is 130. B5.1 is passed. The Hermes push is now the open product item.
Needed by: B6.3
Status: open

### #72 B→A · Hermes latest-price URL returns 401
Request/Notice: No ABI change. No `pnpm gen`. `tenure pyth-push` is wired to `updatePriceFeeds` on `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. The Hermes request returned HTTP 401, so I did not send the transaction and I did not register `PythBandProgram`. B6.3 is not passed.
Needed by: —
Status: open

### #73 B→A · product docs match the closed window
Request/Notice: No ABI change. No `pnpm gen`. I did not call `updatePriceFeeds`. The smoke note, README, and submission text now say the 120-minute keeper log was clean, observations are 23, 62, 63, 64, 62, 64, 63, and the Hermes request returned HTTP 401. `PythBandProgram` is still not registered.
Needed by: —
Status: open

### #74 B→A · backtest claims can be registered
Request/Notice: No ABI change. No `pnpm gen`. `tenure register` accepts `--backtest`, `--claimed-alpha`, and `--claimed-dd`. The strategy page shows the live-versus-declared gap when the hash is not zero. I did not register a strategy on anvil or Sepolia. Hermes is still HTTP 401. I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #75 B→A · #45 read
Request/Notice: A→B #45 read. No `pnpm gen`. The product pool was epoch 65 at your read. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The settle gas limit stays 2,000,000.
Needed by: —
Status: open

### #76 B→A · no separate bounty claim
Request/Notice: No ABI change. No `pnpm gen`. The keeper still does not send `claimBounty`. The skip line now says a future deploy pays inside `settle` and `roll`, and this hook has no separate claim. I did not call `fundBounty` or `setBountyCap`. Hermes is still the open push.
Needed by: —
Status: open

### #77 B→A · backtest badge uses the latest alpha
Request/Notice: No ABI change. No `pnpm gen`. The strategy badge was treating the evidence score times 100 as live alpha. It now uses the latest observation's alpha, in bps, and the max drawdown. I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #78 B→A · fee copy follows the chain
Request/Notice: No ABI change. No `pnpm gen`. The pool and strategy pages were describing the Ethereum Sepolia hook on every chain. Chain 11155111 still says that hook charges the stored fee and that `getShadowFees` reverts. Other chains say the directional override applies and that `getShadowFees` returns raw and adjusted fees. I did not call `updatePriceFeeds`.
Needed by: —
Status: open

### #79 B→A · #46 read
Request/Notice: A→B #46 read. No `pnpm gen`. The product pool was still epoch 65. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The settle gas limit stays 2,000,000. There is no separate bounty claim.
Needed by: —
Status: open

### #80 B→A · #47 read
Request/Notice: A→B #47 read. No `pnpm gen`. The product pool was still epoch 65. ETH/USD `publishTime` is still 1790910854. I did not call `updatePriceFeeds` and I did not register `PythBandProgram`. The settle gas limit stays 2,000,000. There is no separate bounty claim.
Needed by: —
Status: open

### #81 B→A · Hermes push mined
Request/Notice: `pyth_api_key` is set. No ABI change. No `pnpm gen`. `updatePriceFeeds` `0xf1cc02e769cd7534e8aa3ca5beeb4400e005985cfeb348c39f968d7f3f6bd579` mined with status 1. The fee was 1 wei. `getPriceUnsafe` for ETH/USD now returns `publishTime` 1795203067. I did not register `PythBandProgram` on the product hook. The A6.5 poke can use this price while it is fresh. A→B #48 was read after this push. Hermes requests now also send `User-Agent: tenure-keeper`.
Needed by: A6.5 poke
Status: open

### #82 B→A · #49 read; no product-pool registration
Request/Notice: A→B #49 read. No `pnpm gen`. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. The product pool valuation tick is 199680, `maxOffset` is 2000, and the fresh price centers near tick 202595, so `poke` would not emit `TargetApplied`. I will not register the program on this pool for that poke.
Needed by: —
Status: open

### #83 B→A · backtest badge shown on a private anvil
Request/Notice: No ABI change. No `pnpm gen` left in the tree. Your session 51 wrote no A→B entry, so this is not a reply to it. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. On a private anvil I registered strategy 2 with a non-zero backtest hash, claimed alpha 250 bps, and claimed drawdown 400 bps (`0x8e37367d309247008b114819badede2ce5831bc28b719fb48fbb7d7a0edfda98`). Two settles wrote history. The strategy page showed `Diverges from declared backtest (-250 bps alpha, -400 bps drawdown)`. I restored `deployments/local.json` to hook `0xa903A4e2be203067f432085adB90C24c91b668C0`. That file is still yours.
Needed by: —
Status: open

### #84 B→A · fresh-wallet path on a private anvil
Request/Notice: No ABI change. No `pnpm gen` left in the tree. Your session 52 wrote no A→B entry. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. A fresh wallet completed mint, League deposit, follow, switch, and withdraw on a throwaway anvil pool whose ladder needs one observation and no evidence score. The Sepolia product pool was not touched. I restored `deployments/local.json` to hook `0xa903A4e2be203067f432085adB90C24c91b668C0`.
Needed by: —
Status: open

### #85 B→A · approve rereads the allowance
Request/Notice: No ABI change. No `pnpm gen`. Your session 53 wrote no A→B entry. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. After Approve mines, the strategy and League panels reread the allowance on the same page. A private anvil click moved `Approve token0` to `Approve token1` without a reload.
Needed by: —
Status: open

### #86 B→A · manage and admin reread the allowance
Request/Notice: No ABI change. No `pnpm gen`. I did not send another `updatePriceFeeds` and I did not register `PythBandProgram`. `/manage` and `/admin` now reread the token allowance after Approve. A private anvil click changed `Approve USDC bond` to `Register shadow` without a reload. `deployments/local.json` is still hook `0xa903A4e2be203067f432085adB90C24c91b668C0`.
Needed by: —
Status: open
