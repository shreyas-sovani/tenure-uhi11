# Contract gas (A2.7)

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
| `CreatePoolTest:test_CreatePool_HappyPath` | 1,355,084 |
| `LedgerTest:test_DepositWithdraw_RoundTrip` | 1,858,421 |
| `ExclusivityTest:test_Exclusivity_ExternalAddReverts` | 2,044,093 |
| `RollTest:test_Roll_IsPermissionlessAndEmits` | 1,279,060 |
| `SettleTest:test_Settle_OncePerEpoch` | 556,727 |
| `ValuationHookTest:test_BeforeSwap_GasAtMost25k` | 1,262,243 |
| `VolHookTest:test_AfterSwap_VolGasDeltaAtMost10k` | 1,281,171 |
| `IntentHookTest:test_SubmitTarget_OperatorAppliesAndReplayReverts` | 511,089 |
| `IntentLibTest:test_Eip712_DigestMatchesFixture` | 660,810 |
| `ProgramTest:test_Poke_RecentersDefaultWhenOutsideTauBand` | 1,725,065 |
| `ProgramTest:test_Default_PokeSurvivesRandomSwaps` | 64,608,006 |

`TenureHook` runtime size is 15,336 bytes. `StrategyModule` runtime size is 6,765 bytes. The limit is 24,576.
