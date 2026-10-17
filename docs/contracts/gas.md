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
| `CreatePoolTest:test_CreatePool_HappyPath` | 1,354,053 |
| `LedgerTest:test_DepositWithdraw_RoundTrip` | 1,856,933 |
| `ExclusivityTest:test_Exclusivity_ExternalAddReverts` | 2,042,869 |
| `RollTest:test_Roll_IsPermissionlessAndEmits` | 1,278,029 |
| `SettleTest:test_Settle_OncePerEpoch` | 556,727 |
| `ValuationHookTest:test_BeforeSwap_GasAtMost25k` | 1,261,212 |
| `VolHookTest:test_AfterSwap_VolGasDeltaAtMost10k` | 1,280,140 |

`TenureHook` runtime size is 15,216 bytes (limit 24,576).
