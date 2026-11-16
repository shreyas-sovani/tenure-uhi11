# HUMAN-TODO-A (Owner ticks boxes; agent A re-checks each session)

## Open

- [ ] H5.1 modules · Sourcify the Sepolia modules other than VolBandProgram · PENDING-HUMAN · raised at A5.1
      What you need to do: the hook and `VolBandProgram` are full Sourcify matches. Ledger, strategy, league, views, and engine were edited after the Sepolia deploy, so the current source is not that bytecode. Etherscan still needs an API key. Do not expect a match from the current tree.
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

- [x] H5.1 hook · Sourcify match for the Sepolia hook · checked 2026-11-16
      Job `4cb9af61-1f20-46a9-9a9f-c0853a6ce605` completed. `0x58bE4CEA138541a235a6064fA5030590Ac1328c0` on chain 11155111 is `match` for creation and runtime, verified at 2026-11-15T18:43:17Z.
- [x] H5.1 program · Sourcify match for VolBandProgram · checked 2026-11-16
      `0x83ee93675B62c350bc0783224138181bB6ED4c1f` is `match` for creation and runtime. Job `ec29181a-18b5-459d-bdf8-c966ffad0eca`. The source file is unchanged since the Sepolia deploy.
- [x] H6.0-Pyth program · Sourcify match for the deployed PythBandProgram · checked 2026-11-16
      `0xe4cF174a2d79a06075Fc0CECa1e01A9d42865005` is a creation and runtime match. Job `92bd056a-8e05-4308-8ddf-d51788ce173b`. The live poke is still open because the stored ETH/USD publish time is older than 60 seconds.
- [x] H5.1 operator · Two manager keys · done 2026-11-16
      Strategy 2 operator `0xeBfb8604220D876C9B4A62aa4f995A2688c91112` (`setOperator` `0x7e65761985871387cfc103fd7604927cec209ce65344e103df007b86bebeb68d`, funded 0.2 ETH in `0x53a614176ab52a02bab62c362955dd1904b25cf0296962437845e18200a761bd`).
      Strategy 3 operator `0x67520fDDbca3dFA4aB7a1312f57a125D82e7e242` (`setOperator` `0x1302511ac1987298e60d85230dd888b3f2066c6ad561d8bc599651b8f654b88e`, funded 0.2 ETH in `0x281a5f2b186de70736e252d364e1aa44d787b2227fe31363587e27f19c90abab`).
      The keys are `OPERATOR_PRIVATE_KEY` and `OPERATOR2_PRIVATE_KEY` in the local `.env` only.

