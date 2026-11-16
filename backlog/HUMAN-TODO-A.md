# HUMAN-TODO-A (Owner ticks boxes; agent A re-checks each session)

## Open

- [ ] H5.1 verify · Sourcify the Sepolia hook · PENDING-HUMAN · raised at A5.1
      What you need to do: a Sourcify job was submitted for the hook and the result did not come back in this session. Check https://sourcify.dev/server/v2/verify/4cb9af61-1f20-46a9-9a9f-c0853a6ce605 and, if it failed, verify `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` plus the modules in `deployments/ethereum-sepolia.json`. Constructor args are PoolManager `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543`, the VolBand program, and the ledger, strategy, league, and view modules in that file. Etherscan still needs an API key.
      After completion run: nothing (informational)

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

