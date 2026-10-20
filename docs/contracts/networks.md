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
| Deployment file | `deployments/ethereum-sepolia.json` (written by `make -C contracts deploy-sepolia`, not created yet) |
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
