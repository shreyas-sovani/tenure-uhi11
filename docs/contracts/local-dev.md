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

Restart anvil before `make local` when you need those addresses to match a previous run. PoolManager, the
routers, and the modules are created from account #0, so their addresses follow that account's nonce. The hook
is CREATE2 via `0x4e59b44847b379578588920cA78FbF26c0B4956C`, mined for
`BEFORE_INITIALIZE | BEFORE_ADD_LIQUIDITY | BEFORE_SWAP | AFTER_SWAP`. Its address changes when the module
addresses in the constructor args change.

The script deploys `EngineModule`, `LedgerModule`, `StrategyModule`, `ViewModule`, and `LeagueModule`.
`STRATEGY` and `LEAGUE` are immutables on the hook. `settle` does not forward; it runs on the hook. The JSON
records only the hook. Linking `LeagueModule` changes the CREATE2 hook address.

Demo pool: exclusive, tick spacing 10, base fee 3000 (dynamic-fee flag on the key), epoch length 600 seconds,
`kTwap` 16, quote = USDC, sensor reserve `1e6` of each token, no creator seed. `DEFAULT` is strategy id 1,
stage Funded, managed by `VolBandProgram` with `(k=3, horizon=3600, tau=0.5, minHalf=600, maxHalf=6000, core=10000)`
in WAD / ticks. Each of anvil accounts 0–4 is minted 1,000 WETH and 2,000,000 USDC, approves the hook, and
deposits 5 WETH + 10,000 USDC.

```bash
source <(jq -r '"HOOK=\(.hook)\nPID=\(.defaultPoolId)"' deployments/local.json)
cast call "$HOOK" "getPool(bytes32)" "$PID" --rpc-url http://127.0.0.1:8545
cast call "$HOOK" "sharesOf(uint256,address)(uint256)" 1 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 \
  --rpc-url http://127.0.0.1:8545
```

`getPool` returns the stored config. Outside `modifyLiquidity` on this pool reverts `ExclusivePool`.
`roll` then `settle(defaultStrategyId)` writes one observation; `getHistory` and `getLadderProgress` read it.
A second `settle` in that epoch reverts `AlreadyObserved`. `settle` also accepts a Shadow strategy,
writes `aum = 0`, crystallizes a Funded strategy's performance fee in new shares when `R` is above its high-water mark, and applies ladder transitions (retire at `nMax`, Seeded→Funded, freeze, and a one-time slash of bonded shares). `unbond` releases that lock after the cooldown. `postBond`
turns an eligible Shadow into Seeded. `fastTrack` is curator-only. `registerStrategy` opens a Shadow strategy after pulling `bondReg` of the quote token,
seeds virtual inventory, and mints a 1-wei sensor per leg. `submitTarget` applies an EIP-712 target signed by that
strategy's manager or operator (`DOMAIN_SEPARATOR` / `intentDigest` match viem `hashTypedData`). `poke`
asks `VolBandProgram` on `DEFAULT` for a new range and does nothing when the program reverts or the
spot is still inside the tau band. `depositLeague` / `withdrawLeague` / `rebalanceLeague` / `getLeague` and
`switchStrategy` / `previewSwitch` are live. `queueTarget` stores a signed target and does not reshape. The next
swap applies at most one queued id. If that apply reverts, later swaps skip that id and the target stays stored.
`reapply(id)` applies it with the caller's gas, or reverts `NothingQueued`. The salt search hashes the hook init
code once (`contracts/script/HookSalt.sol`), so `make local` does not copy the creation code on every attempt.
Which entry points are live is listed in `docs/contracts/interface-v1.md`. The Ethereum Sepolia hook already
deployed at `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` is older bytecode: `reapply` there still reverts
`NotImplemented`.

Tokens are `MockERC20` with a public `faucet(uint256)` (≤ 1,000,000 whole tokens per call) and an open
`mint(address,uint256)` for local scripts.

Other targets (`make -C contracts <t>`): `build test test-deep snapshot snapshot-check sizes export-abi ci rename`.
`make local` also runs `export-abi`. `export-abi` writes `abi/TenureHook.json` from the implementation artifact
with `ITenureHook` state mutability applied (reads stay `view`). `make rename NAME=Foo` rewrites `PROJECT_NAME`
in `contracts/src/Constants.sol` and the `@title` lines.
