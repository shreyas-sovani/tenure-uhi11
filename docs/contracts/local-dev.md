# Local development pipeline

```bash
anvil &                      # chain id 31337
make -C contracts local      # deploys the full stack, writes deployments/local.json, exports ABIs
```

`make local` runs `contracts/script/LocalDemo.s.sol` with anvil account #0 (public test key) and
`--broadcast`. Override with `RPC_LOCAL=... ANVIL_KEY=...`. The script also broadcasts from anvil
accounts 0–4 (the public default keys): it creates a WETH/USDC pool (tick spacing 10, base fee 3000,
epoch length 600, quote = USDC), mints mock balances to those five EOAs, and deposits
10,000 USDC + 5 WETH into `DEFAULT` from each. Output `deployments/local.json`:

```json
{ "chainId": 31337, "poolManager": "0x…", "poolSwapTest": "0x…", "poolModifyLiquidityTest": "0x…",
  "hook": "0x…", "weth": "0x…", "usdc": "0x…", "defaultPoolId": "0x…", "defaultStrategyId": 1, "blockDeployed": 0 }
```

Addresses are deterministic for a fresh anvil + account #0. Tokens are `MockERC20` with a public
`faucet(uint256)` (≤ 1,000,000 whole tokens per call) and an open `mint(address,uint256)` for local scripts.

Other targets (`make -C contracts <t>`): `build test test-deep snapshot snapshot-check sizes export-abi ci rename`.
`make rename NAME=Foo` rewrites `PROJECT_NAME` in `contracts/src/Constants.sol` and the `@title` lines.
