---
name: pin-tool-versions
description: 'Always pin an exact version of tools used in workflows, scripts, and manifests to reduce supply-chain risk. Use whenever the agent writes or edits CI workflows, install steps, or scripts that invoke external tools.'
---

# Pin Tool Versions

Unpinned tool references (`@v4`, `:latest`, `@latest`, bare package names) are a supply-chain risk: an upstream tag or release can be moved or compromised and will silently flow into this repo. Everything the agent writes must be pinned to an exact version.

## Rules

1. **GitHub Actions uses pinned versions.**
   - Actions: reference a full commit SHA with the version in a comment:
     `uses: actions/checkout@<full-sha> # v4`
     (tags like `@v4` are mutable — a tag can be moved to point at malicious code).
   - If a SHA is not feasible, pin at least to the exact major.minor version (`@v4.2`) and never a floating tag (`@v4`, `@main`, `@master`).
   - Bump the SHA only via a deliberate review (dependabot or an explicit PR); never silently drift to a newer major.

2. **Install steps pin versions too.**
   - `npm`: `npm install --save-exact pkg@1.2.3` or commit a `package-lock.json` / `npm-shrinkwrap.json` and use `npm ci`.
   - `pip`: `pip install pkg==1.2.3` (or a `requirements.txt` with `pkg==1.2.3`), and hash entries in a lockfile when present.
   - `apt`: pin versions and review security updates before upgrading.
   - `cargo`, `gem`, `go`, `pipx`, etc.: use exact version specifications (`=x.y.z`, lockfiles, `--locked`).

3. **Do not silently increase major versions.** Upgrading a tool's major version is a deliberate change with review (tests lockstep with code), not a drive-by "latest" bump.

4. **Check for existing pinning conventions before editing.** If the repo already pins differently (e.g. SHA only, or lockfiles), follow the established pattern.

## Practical notes

- Dependabot / Renovate can present these updates as "chore" PRs; treat them as supply-chain-relevant and review the diff, per the dependency-management skill.
- Disabling hooks, dropping lockfiles, or using `--no-save`/`--no-lockfile` broadens the attack surface — avoid them.

## Checklist before committing

- [ ] No tool reference without a pinned exact version (SHA or exact version, not a floating tag).
- [ ] Lockfiles / manifests committed alongside code that installs tools.
- [ ] No patch-level "just latest" changes introduced that would bump a major version.