---
name: readme-creation
description: 'Write or restructure the README and docs in this repository. Use when creating, editing, or reviewing README.md, docs/*.md, or deciding where new documentation belongs. The README is a human-consumable rough overview only; detailed procedures go into docs/ or skills.'
---

# README Creation

## Structure

The README is a rough overview for humans, not a runbook. Keep it to three top-level sections:

- `# The Server`: hardware, OS, and cluster bootstrap (k0s, RAID, storage conventions)
- `# Flux Setup`: repo layout, bootstrapping, and SOPS
- `# Apps`: one `##` section per deployed app or backing service, each a short prose overview

Rules:

- Start with the centered logo header (`<div align="center">` with `img/logo-min.png`).
- One `##` section per app, in deployment order (ingress/DNS first, then user-facing apps, then infrastructure services like monitoring and backups).
- Each app section is a few paragraphs of prose: what it is, why it is configured this way, and links to the upstream guide it is based on. No step-by-step procedures.
- No TODOs section; track open work in issues instead.
- Keep code blocks minimal: only configuration snippets that explain a non-obvious decision (e.g. hostNetwork, hostPort choices).

## Where detail goes

- **Operational procedures** (first deployment steps, restore procedures, verification commands, budget/operations notes): `docs/<topic>.md`, linked from the README section with one line.
- **Reusable workflows for agents**: `.agents/skills/<name>/SKILL.md` (`.claude/skills` is a symlink to it) (see existing skills for the frontmatter format: `name` plus a single-quoted `description`).
- The README links to docs and skills; docs and skills never duplicate the README's overview text.

## Consistency checks

Before committing, verify:

- Every directory mentioned in the `## Repo` section exists in the repo, and every top-level directory is mentioned.
- Every app under `apps/` has a README section (or is intentionally omitted).
- Relative links resolve: README → `docs/`, `docs/` → `../.agents/skills/`, and anchor links point to existing headings.
- Hostnames, IPs, ports, and image tags in the README match the actual manifests under `apps/` and `infrastructure/`.