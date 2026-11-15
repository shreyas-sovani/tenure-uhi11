# Contract gas

Source: `contracts/.gas-snapshot`, profile `ci` (`FOUNDRY_PROFILE=ci forge snapshot`). CI checks it with
`forge snapshot --check --tolerance 5`. Regenerate with `make -C contracts snapshot`.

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
| `CreatePoolTest:test_CreatePool_HappyPath` | 1,355,110 |
| `LedgerTest:test_DepositWithdraw_RoundTrip` | 1,860,433 |
| `ExclusivityTest:test_Exclusivity_ExternalAddReverts` | 2,046,027 |
| `RollTest:test_Roll_IsPermissionlessAndEmits` | 1,279,060 |
| `SettleTest:test_Settle_OncePerEpoch` | 602,009 |
| `ValuationHookTest:test_BeforeSwap_GasAtMost25k` | 1,262,243 |
| `VolHookTest:test_AfterSwap_VolGasDeltaAtMost10k` | 1,281,171 |
| `IntentHookTest:test_SubmitTarget_OperatorAppliesAndReplayReverts` | 1,263,921 |
| `IntentLibTest:test_Eip712_DigestMatchesFixture` | 660,810 |
| `ProgramTest:test_Poke_RecentersDefaultWhenOutsideTauBand` | 1,726,999 |
| `ShadowTest:test_Shadow_MatchesRealTwinUnderFlow` | 34,306,467 |
| `LadderHookTest:test_PostBond_NotYetThenEligible` | 2,716,850 |
| `LadderLibTest:test_Ladder_Fixtures` | 22,001,712 |
| `FeeHookTest:test_Funded_CrystallizesFeeInShares` | 4,838,045 |
| `FeeLibTest:test_Fee_Fixtures` | 6,877,313 |
| `BondTest:test_Bond_LockedUntilUnbond` | 3,202,757 |
| `BondTest:test_invariant_SlashBounded_AndNavPerShareRises` | 3,675,168 |
| `LeagueHookTest:test_DepositWithdraw_RoundTripConservesNav` | 1,918,370 |
| `LeagueHookTest:test_Rebalance_MovesOffDefaultWhenScoreIsPositive` | 7,266,723 |
| `SwitchTest:test_Switch_ConservesInventory_NoSwap_PreviewClose` | 5,273,471 |

`TenureHook` runtime size is 16,207 bytes. `LeagueModule` is 18,714 bytes. `LedgerModule` is 22,218 bytes. `StrategyModule` is 15,521 bytes. The limit is 24,576. Nothing exceeds it, so the libraries stay internal and the deploy scripts do not link them.
