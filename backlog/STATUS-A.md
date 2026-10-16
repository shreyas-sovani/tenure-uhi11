# STATUS-A (append-only)

## Session 1 · A
### A0.0 — Repo preparation: DONE
Pass proof:
```
$ git log --oneline | head -1       -> (see below, commit on main)
$ git check-ignore .env             -> .env
$ git ls-files | grep -c "^.env$"   -> 0
handoff #1 "A0.0 done — B may start" written in handoffs/A-to-B.md
```
