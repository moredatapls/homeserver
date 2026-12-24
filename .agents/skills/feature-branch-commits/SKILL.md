---
name: feature-branch-commits
description: 'Never commit directly on main — all changes must be committed to a feature or fix branch. Use whenever the agent is about to commit changes in this repository: create or switch to a feature/fix branch first, then commit there.'
---

# Feature Branch Commits

Direct commits to `main` are forbidden. Every change — no matter how small — goes through a feature or fix branch so `main` only ever contains reviewed, committed work.

## Rules for the agent

1. **Check the current branch before committing.** Run `git branch --show-current` (or `git status`) first.
2. **If already on `main`, create a branch before staging anything.** Pick a descriptive name:
   - `feat/<short-description>` for new functionality or manifests (e.g. `feat/llm-gateway-rules`).
   - `fix/<short-description>` for corrections (e.g. `fix/paperless-backup-cronjob`).
   - Use kebab-case, keep it short, and describe the change, not the file.
3. **Branch from an up-to-date base.** Prefer branching from the latest `main` (`git fetch origin && git checkout -b <branch> origin/main`) unless the user explicitly wants to branch elsewhere.
4. **The upstream branch is never `main`.** When pushing a feature/fix branch, its upstream must be a same-named branch on the remote (`git push -u origin <branch>`), never `main`. Never push or merge to `main` on the user's behalf unless explicitly asked. Leave merging to the user or a PR.
5. **One branch per logical change.** If the user asks for unrelated work mid-session, ask whether it belongs in the current branch or a new one.

## Checklist before committing

- [ ] `git branch --show-current` does not return `main`.
- [ ] The branch name follows `feat/` or `fix/` convention.
- [ ] The branch's upstream is a same-named branch on the remote (never `main`).
- [ ] The commit contains only files related to the change.