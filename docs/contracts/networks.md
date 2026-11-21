# Networks

The default deployment chain is **Ethereum Sepolia (11155111)**. The Owner set this on 2026-10-20
(`backlog/DECISIONS.md`). Anvil (31337) is the local chain. Base Sepolia (84532) is only the ERC-8004 sink.

Re-verify the v4 addresses on
[Uniswap's deployment list](https://developers.uniswap.org/docs/protocols/v4/deployments) before sending a transaction.

| | Ethereum Sepolia |
|---|---|
| Chain id | `11155111` |
| RPC | `https://ethereum-sepolia-rpc.publicnode.com` (`ETH_SEPOLIA_RPC` / `NEXT_PUBLIC_ETH_SEPOLIA_RPC`) |
| Explorer | `https://sepolia.etherscan.io` |
| Deployment file | `deployments/ethereum-sepolia.json` |
| PoolManager | `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` |
| PositionManager | `0x429ba70129df741B2Ca2a85BC3A2a3328e5c09b4` |
| StateView | `0xe1dd9c3fa50edb962e442f60dfbc432e24537e4c` |
| Quoter | `0x61b3f2011a92d183c7dbadbda940a7555ccf9227` |
| Universal Router | `0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b` |
| PoolSwapTest | `0x9b6b46e2c869aa39918db7f52f5557fe577b6eee` |
| PoolModifyLiquidityTest | `0x0c478023803a644c94c4ce1c1e7b9a087e411b0a` |
| Permit2 | `0x000000000022D473030F116dDEE9F6B43aC78BA3` |

Faucets: [Alchemy](https://www.alchemy.com/faucets/ethereum-sepolia),
[QuickNode](https://faucet.quicknode.com/ethereum/sepolia),
[Google Cloud](https://cloud.google.com/application/web3/faucet/ethereum/sepolia).

The files `data/unichain_ethusdc_*.json` are historical Unichain mainnet swaps used as replay input.
They are not the deployment chain.

Deployed hook: `0x58bE4CEA138541a235a6064fA5030590Ac1328c0`. The low 14 bits are `0x28c0`
(`beforeInitialize`, `beforeAddLiquidity`, `beforeSwap`, `afterSwap`). Pool
`0x66fde799c9b706dff46d6f335e90228d0c846df5fa1e85ba5528dafdb470ccb1` is exclusive mock WETH/USDC,
quote = USDC, epoch 600 seconds, DEFAULT strategy id 1. Strategies 2–4 are VolBand variants. Strategies
5–6 are intent-managed. Strategy 7 is the far range. `getPool` answers on the public Sepolia RPC.
`nextStrategyId` is 15 after the fast-pool run below. The hook and `VolBandProgram`
`0x83ee93675B62c350bc0783224138181bB6ED4c1f` are full Sourcify matches on chain 11155111.
`PythBandProgram` `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` is deployed, is a full Sourcify match, and is not a strategy program on the hook.
At block 12,181,055 (timestamp 1,795,254,240) ETH/USD `publishTime` on Pyth Core `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` is still 1,795,203,067, which is 51,173 seconds old. The product pool spot tick is 199680 and `maxOffset` is 2000. That stored price centers near tick 202595, so `poke` would not emit `TargetApplied`. `nextStrategyId` is 15.
The other modules were edited after this deploy, so their current source is not this bytecode.
`deployments/ethereum-sepolia.json` includes PoolSwapTest
`0x9B6b46e2c869aa39918Db7f52f5557FE577B6eEe` (the address in the table above) so flow can read it from that file.
The remaining module Sourcify entries are in `backlog/HUMAN-TODO-A.md`.

A second pool, `0x30e9365ae6633b80ef0f14e2920a65139f6e8905189a5108b23ac8ba70c7f9ae`, uses the same
hook and mocks with tick spacing 1 and a 60-second epoch (`n1 = n2 = 1`, `wKill = 2`). It exists so
promotions, a performance fee, a gain with no fee, a freeze, and a slash can be shown without waiting
on the 600-second product ladder. `make -C contracts e2e` drives that pool. `make -C contracts e2e-fees`
is the swap follow-up; `./scripts/e2e-fees.sh gain` uses the flow wallet. A settle on this pool used
3,438,291 gas, so a 3M gas limit reverts. Strategy 13 crystallized a fee and then froze. Strategy 14's
Seeded settle had positive alpha and no fee. Details are in `backlog/STATUS-A.md`.

## Base Sepolia

Chain id `84532`. RPC used for the deploy: `https://base-sepolia-rpc.publicnode.com`. Deployment file
`deployments/base-sepolia.json`. This stack is the ERC-8004 sink. It is not the Ethereum Sepolia product pool.

| | |
|---|---|
| PoolManager | `0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408` |
| Identity | `0x8004A818BFB912233c491871b3d84c89A494BD9e` |
| Reputation | `0x8004B663056A597Dffe9eCcC1965A193B7388713` |
| Hook | `0x035882428cC28EFFdD94Fe6693E103C0E670e8c0` |
| StrategyModule | `0x284E754D6fa3eEB734dFEf4EFaCe1AA110e1b6A2` |
| Sink | `0x63634289880D5ab9D74f43FA7Dc196c1F0605989` |
| WETH | `0x483F26FA0a2470B90f7cBe37D95Ae0223837D726` |
| USDC | `0x6719F298F544c688999819d13A34E871E723f4d9` |
| Pool | `0xc39fa9dcea38609ac27216f302eab36c4e602e42665dfa8ae717a898d1430d5c` |

The hook's low 14 bits are `0x28c0`. Code size 18,240. The pool is exclusive mock WETH/USDC, quote = USDC,
tick spacing 10, epoch 600 seconds, `dirFeeMaxBps` 0, DEFAULT strategy id 1. Agent `10730` is strategy 2.
`fastTrack` then `postBond` (`0x46aeed764503c2841391f8e98eeef7a27045cde9b2435ddb2113bade31309bff`) wrote
one reputation log: tag1 `tenure`, tag2 `promoted`, value decimals 18, value 0. The row is on
`https://erc-8004.quicknode.com/agents/base-sepolia/10730`. The explorer's score formula excludes the tag
`tenure`, so the row is visible and marked excluded.

An earlier hook, `0xeb0D64512a69986CD158B3bD0D21B14eed4B28C0`, and strategy module
`0xE7B9fA64129461325298e23BdDc09cCc48Cd8dEf` are on this chain with the old 100,000 gas stipend and no
pool. Do not point a client at them. `deployments/base-sepolia.json` names the hook and strategy module
that forwarded 300,000 gas.
