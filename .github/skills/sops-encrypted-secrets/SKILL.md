---
name: sops-encrypted-secrets
description: 'Handle SOPS-encrypted secrets in this repository (files with a `sops:` block and ENC[AES256_GCM,...] values, e.g. secret-hermes.yaml, secret-ai-credentials.yaml). Use when reading, editing, creating, or encrypting any secret manifest, or when a secret value needs to change. Never decrypt or modify encrypted secrets directly — always tell the user to do it.'
---

# SOPS-Encrypted Secrets

This repo encrypts secret values with SOPS (`.sops.yaml`: `encrypted_regex: ^(data|stringData)$`, one GPG key, FP `CA5041D30E6B1755A06AD223242A7AC1A18F40E8`). The private key lives in the password-safe and may not be available to the agent.

## Identify encrypted files

A file is SOPS-encrypted when its values look like `ENC[AES256_GCM,data:...` and/or it contains a top-level `sops:` block with `mac`, `pgp`, and `version`. Files without those markers are plain (e.g. the unencrypted `-local` secrets holding LAN/non-secret values).

## Rules for the agent

1. **Never decrypt.** Do not run `sops decrypt`, `sops --decrypt`, or any equivalent — on disk, in a pipe, or via temp files.
2. **Never modify encrypted files directly.** No edits to an encrypted file's plaintext values, no re-encrypting after hand-editing, no rewriting the `sops:` block. Editing by hand breaks the MAC and silently corrupts the file for Flux decryption.
3. **Never read plaintext values out of them** — not via `kubectl get secret ... -o jsonpath` on a decrypted live object either; treat encrypted manifests as opaque. Structure (keys, names, namespaces) may be read from the encrypted file itself.
4. **Never touch Kubernetes Secrets directly.** Do not `kubectl get secret`, `kubectl describe secret`, or list/dump secret data in-cluster to read or verify values — that is a decryption bypass. Read the repo manifests instead; if live values must be checked, tell the user to do it themselves.
5. **Always tell the user to modify them.** When a secret value must change or be added:
   - Name the exact file and keys involved.
   - Give the user the edit procedure: decrypt/edit/encrypt locally (`sops <file>` edits in place with the private key, or `sops decrypt` → edit → `sops encrypt --in-place <file>`), or use a live cluster decrypt only if the user chooses to do that themselves.
   - Report what changed and let the user apply it; do not attempt workarounds (e.g. guessing values from other sources).
6. **New secrets:** create new secret files in **plain** form (no `sops:` block) so Flux can apply them, then tell the user to encrypt with `sops encrypt --in-place <file>` before merging — unless the file holds only non-secret LAN values, in which case it stays plain by convention.
7. **Convention reminder:** unencrypted `-local` secret = LAN/non-secret values; anything with a real credential goes in a SOPS-encrypted file.

## Checklist when a task touches secrets

- [ ] Classify each manifest: plain vs encrypted (markers above).
- [ ] Plain → edit freely.
- [ ] Encrypted → stop, report the required change to the user, and let them perform the decrypt/edit/encrypt cycle.