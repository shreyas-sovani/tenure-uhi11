# HUMAN-TODO-A (Owner ticks boxes; agent A re-checks each session)

## Open

- [ ] H0.2 · Branch protection on `main` · PENDING-HUMAN · raised at step H0.2 by A
      What you need to do: (private free-tier repos may not support protection; if yours does) enable protection on `main`: no force-push, no deletion, require CI `contracts` + `web` checks.
      Command: `gh api -X PUT repos/shreyas-sovani/tenure-uhi11/branches/main/protection --input protection.json`
      Default applied meanwhile: agents never force-push or rebase `main`; merges are local `--no-ff` after `make ci` / `pnpm ci` is green, pushed to origin.
      After completion run: nothing (informational)
## Done

