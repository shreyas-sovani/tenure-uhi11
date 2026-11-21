# Deploy the web app on Vercel

Production: https://tenure-chi-five.vercel.app

Project `tenure`, root directory `web`, Node.js 24.x. The install command enables Corepack and runs `pnpm install --frozen-lockfile` from the repo root. The build command is `pnpm --filter @tenure/web build`. Production and preview env: `NEXT_PUBLIC_CHAIN_ID=11155111`, `NEXT_PUBLIC_ETH_SEPOLIA_RPC=https://ethereum-sepolia-rpc.publicnode.com`, `NEXT_PUBLIC_VERCEL=1`.

The app is `web/` (Next.js 15). It reads `deployments/*.json` at build time via `pnpm gen` (`prebuild`).

## Env

| Name                                   | Value                                                      |
| -------------------------------------- | ---------------------------------------------------------- |
| `NEXT_PUBLIC_CHAIN_ID`                 | `11155111`                                                 |
| `NEXT_PUBLIC_ETH_SEPOLIA_RPC`          | `https://ethereum-sepolia-rpc.publicnode.com`              |
| `NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID` | optional; without it the app uses the injected wallet only |
| `NEXT_PUBLIC_MOCK`                     | unset in production                                        |
| `NEXT_PUBLIC_VERCEL`                   | `1` (hides the local flow controls)                        |

## Clicks

1. Import the GitHub repo. Root directory: `web`. Framework: Next.js. Install command: `pnpm i`. Build: `pnpm --filter @tenure/web build`.
2. If the installer runs from the repo root, set the root to the repository root instead and the build command to `pnpm --filter @tenure/web build`. The lockfile is at the root.
3. Add the env vars above. Production and preview.
4. Deploy.

Until that project exists, the local production path is:

```bash
pnpm --filter @tenure/web build
pnpm --filter @tenure/web start
```

`pnpm gen:readme` fills the README URL when `deployments/vercel.json` contains `{ "url": "https://…" }`.
