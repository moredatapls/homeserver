---
name: repo-local-tmp-dir
description: 'Use a temporary directory inside the repository for scratch files instead of /tmp. Use whenever the agent needs to write temp files (downloads, fetched pages, probe outputs, scratch artifacts) during any task in this repository.'
---

# Repo-Local Temp Directory

Scratch space lives **inside the repo**, never in `/tmp`. The environment may be shared with other users and `/tmp` is not reliably scoped or visible to all tooling.

## Rules for the agent

1. **Create a tmp dir in the repo root** (e.g. `.tmp/`) at the start of a task that needs scratch files:
   ```sh
   mkdir -p .tmp
   ```
2. **Write all temp artifacts there** — fetched pages, downloaded files, probe outputs, scratch copies. Never `/tmp`, `TMPDIR`, or absolute system temp paths.
3. **Clean up when done.** Remove the scratch files (or `.tmp/` if it ends up empty) at the end of the task so nothing is left dirty in `git status`.
4. **Keep it out of git** — add `.tmp/` to `.gitignore` if not already ignored, so scratch files never show up as untracked noise or get committed accidentally.

## Checklist

- [ ] Scratch writes went to `<repo>/.tmp/`, not `/tmp`.
- [ ] `.tmp/` is gitignored.
- [ ] Scratch files removed at task end.