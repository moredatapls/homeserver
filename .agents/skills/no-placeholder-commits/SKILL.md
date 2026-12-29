---
name: no-placeholder-commits
description: 'Never commit placeholder values that are expected not to work — e.g. "<SCALEWAY_API_KEY>" template keys, dummy passwords, stub endpoints, or example model ids. Use when a task creates or edits manifests/config/secrets and any value is a placeholder; stop before committing and instruct the user to insert the real values.'
---

# No Placeholder Commits

Placeholders are scaffolding for the agent's own work, not content for Git history. A committed placeholder that "will be filled in later" ships broken config to Flux: pods roll out with dummy credentials, fail at runtime, and the failure is only discovered on the cluster.

## What counts as a placeholder

- Template values like `<SCALEWAY_API_KEY>`, `<LITELLM_MASTER_KEY>`, `CHANGE_ME`, `TODO`, `xxx`.
- Dummy keys/passwords/tokens written by the agent "so the file parses" (e.g. `api-key: "any"` when a real key is required for the app to work).
- Stub endpoints, model ids, or hostnames chosen as guesses pending verification.
- Empty or commented-out blocks that only exist so a later step can fill them in.

## Rules for the agent

1. **Track every placeholder you introduce.** Before committing, list all files/keys where a value is not final and not verified against a real source (repo conventions, docs, live catalog, user input).
2. **Do not commit with placeholders still in place.** Instead, stop before the commit and instruct the user to insert the missing values: name each file, key, and what the value must be (and where to obtain it — password safe, Scaleway console, LM Studio, etc.).
3. **Ask for the values when possible.** If the user can supply them interactively (or points at where they live), use `ask_user` instead of only reporting.
4. **Distinguish placeholders from intentional plain values.** A value that is *final* — e.g. an API key that legitimately accepts any string because the gateway ignores it — is not a placeholder; document why in a comment so future readers know it is deliberate.
5. **After the user confirms** the values are inserted, re-check the files (structure only — never decrypt SOPS-encrypted ones) and then commit.

## Checklist before committing

- [ ] Grep the changed files for `<`, `CHANGE_ME`, `TODO`, dummy values you wrote.
- [ ] Every remaining value is final and verified, or the user has been told exactly what to fill in.
- [ ] The commit message / handoff lists any values the user must insert before merge.