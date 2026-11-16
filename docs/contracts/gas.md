# Contract gas

Source: `contracts/.gas-snapshot`, profile `ci`. CI checks it with
`forge snapshot --check --tolerance 5 --no-match-path 'test/replay/*' --nmt '^invariant_'`.
Regenerate with `make -C contracts snapshot`. Invariant tests are left out of that file.
Forge 1.5.1 reports a diff for those lines even when the runs, calls, and reverts match.

Callback budgets are measured around the hook call itself. The table below is the gas of the whole test,
which includes deployment and setup, so it is an upper bound on the user-facing transaction rather than
the marginal cost of one storage write.

## Callback budgets

| Op | Bound | Test |
|---|---|---|
| `beforeSwap` when it only records the block-open tick | ≤ 25,000 | `test_BeforeSwap_GasAtMost25k` |
| `afterSwap` realized-vol step, above a no-op `afterSwap` | ≤ 10,000 | `test_AfterSwap_VolGasDeltaAtMost10k` |
| `roll` | within 5% between 1 and 50 strategy ids; invariant ≤ 80,000 | `test_Roll_IsO1_WithManyStrategies`, `invariant_RollBounded` |

## Representative tests (profile ci)

| Test | Gas |
|---|---|
| `CreatePoolTest:test_CreatePool_HappyPath` | 1,356,029 |
| `LedgerTest:test_DepositWithdraw_RoundTrip` | 1,899,950 |
| `ExclusivityTest:test_Exclusivity_ExternalAddReverts` | 2,101,183 |
| `RollTest:test_Roll_IsPermissionlessAndEmits` | 1,282,056 |
| `SettleTest:test_Settle_OncePerEpoch` | 679,383 |
| `ValuationHookTest:test_BeforeSwap_GasAtMost25k` | 1,271,764 |
| `VolHookTest:test_AfterSwap_VolGasDeltaAtMost10k` | 1,290,956 |
| `IntentHookTest:test_SubmitTarget_OperatorAppliesAndReplayReverts` | 1,319,707 |
| `IntentLibTest:test_Eip712_DigestMatchesFixture` | 660,810 |
| `ProgramTest:test_Poke_RecentersDefaultWhenOutsideTauBand` | 1,838,208 |
| `ShadowTest:test_Shadow_MatchesRealTwinUnderFlow` | 35,147,048 |
| `LadderHookTest:test_PostBond_NotYetThenEligible` | 2,757,490 |
| `LadderLibTest:test_Ladder_Fixtures` | 22,001,712 |
| `FeeHookTest:test_Funded_CrystallizesFeeInShares` | 5,049,930 |
| `FeeLibTest:test_Fee_Fixtures` | 6,877,313 |
| `BondTest:test_Bond_LockedUntilUnbond` | 3,292,036 |
| `BondTest:test_invariant_SlashBounded_AndNavPerShareRises` | 3,796,249 |
| `LeagueHookTest:test_DepositWithdraw_RoundTripConservesNav` | 1,958,230 |
| `LeagueHookTest:test_Rebalance_MovesOffDefaultWhenScoreIsPositive` | 7,941,081 |
| `SwitchTest:test_Switch_ConservesInventory_NoSwap_PreviewClose` | 5,761,707 |

`TenureHook` runtime size is 18,240 bytes. `LeagueModule` is 18,714 bytes. `LedgerModule` is 22,712 bytes. `StrategyModule` is 17,982 bytes. The limit is 24,576. Nothing exceeds it, so the libraries stay internal and the deploy scripts do not link them.
