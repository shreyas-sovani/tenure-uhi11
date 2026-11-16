# HUMAN-TODO-A (Owner ticks boxes; agent A re-checks each session)

## Open

- [ ] H5.1 modules · Sourcify the Sepolia modules other than VolBandProgram · PENDING-HUMAN · raised at A5.1
      What you need to do: the hook and `VolBandProgram` are full Sourcify matches. Ledger, strategy, league, views, and engine were edited after the Sepolia deploy, so the current source is not that bytecode. Etherscan still needs an API key. Do not expect a match from the current tree.
      After completion run: nothing (informational)

- [ ] H5.1 operator · Fund a distinct manager key · PENDING-HUMAN · raised after B→A #48
      What you need to do: strategies 2–7 use the deployer `0xFeAf5C921996FC53f4DEf35e181E766e6D74690A` as manager and operator. That address has 0.0079 ETH, which cannot fund two `tenure manager` loops for 2 hours. `OPERATOR_PRIVATE_KEY` is unset. A new key also has to be set with `setOperator` and given Sepolia ETH. The deployer cannot receive a plain ETH transfer (EIP-7702).
      After completion run: set `OPERATOR_PRIVATE_KEY` in the local `.env` (never commit it) and `setOperator` on strategies 2 and 3.

- [ ] H0.2 · Branch protection on `main` · PENDING-HUMAN · raised at step H0.2 by A
      What you need to do: (private free-tier repos may not support protection; if yours does) enable protection on `main`: no force-push, no deletion, require CI `contracts` + `web` checks.
      Command: `gh api -X PUT repos/shreyas-sovani/tenure-uhi11/branches/main/protection --input protection.json`
      Default applied meanwhile: agents never force-push or rebase `main`; merges are local `--no-ff` after `make ci` / `pnpm ci` is green, pushed to origin.
      After completion run: nothing (informational)

- [ ] H6.0-Base · Live Base Sepolia deploy · PENDING-HUMAN · raised at A6.6
      What you need to do: deploy the stack on Base Sepolia (chain 84532). That needs >= 0.2 ETH on Base Sepolia. Planned addresses from the PRD, not yet deployed: PoolManager `0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408`, Identity `0x8004A818BFB912233c491871b3d84c89A494BD9e`, Reputation `0x8004B663056A597Dffe9eCcC1965A193B7388713`. Do not write `deployments/base-sepolia.json` until that deploy happens.
      After completion run: record the deployed addresses.

- [ ] H6.0-Pyth · Live Sepolia Hermes poke · PENDING-HUMAN · raised at A6.5
      What you need to do: push `updatePriceFeeds` for ETH/USD on Pyth Core `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21`. That needs >= 0.1 ETH on a key that can pay for the update. The current deployer is short and cannot receive a plain ETH transfer (EIP-7702). B6.3 owns the Hermes push. The program is view-only.
      After completion run: keeper poke once a fresh price is on the contract.

## Done

- [x] H5.1 hook · Sourcify match for the Sepolia hook · checked 2026-11-16
      Job `4cb9af61-1f20-46a9-9a9f-c0853a6ce605` completed. `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` on chain 11155111 is `match` for creation and runtime, verified at 2026-11-15T18:43:17Z.
- [x] H5.1 program · Sourcify match for VolBandProgram · checked 2026-11-16
      `0x83ee93675B62c350bc0783224138181bB6ED4c1f` is `match` for creation and runtime. Job `ec29181a-18b5-459d-bdf8-c966ffad0eca`. The source file is unchanged since the Sepolia deploy.

