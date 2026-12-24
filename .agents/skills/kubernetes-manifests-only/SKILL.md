---
name: kubernetes-manifests-only
description: 'Work on Kubernetes manifests in this repository without touching the live cluster. Use when creating, editing, or validating Flux/kubectl YAML (apps/, clusters/, infrastructure/). Never test against a live cluster — validate offline and hand runtime verification to the user.'
---

# Kubernetes Manifests Only

This repo is a Flux GitOps repo for a single-node k0s cluster (`alderaan`). The agent may have `kubectl` access to the live cluster, but **the live cluster is off-limits for the agent** — it is shared with other users and must not be probed or tested against.

## Rules for the agent

1. **No live-cluster reads.** Do not run `kubectl get/describe/logs/explain/top`, `helm status`, `flux diff`/`flux replay` against a connected cluster, or any equivalent — including `-o yaml` inspections of running objects. Treat the repo YAML as the single source of truth.
2. **No live-cluster writes.** No `kubectl apply/create/delete/patch/edit`, no `helm install/upgrade`, no `flux reconcile`. Flux reconciles from git after merge; that is the deploy path.
3. **Local testing is allowed.** The agent may spin things up locally to test behavior — plain containers (`docker`/`podman run`), or a local Kubernetes installation (kind/k3s/k3d/minikube) with its own kubectl context. The rule is: never point `kubectl` at the *live* cluster; a local throwaway cluster or container is fine.
4. **Validate offline (or locally):**
   - `kubectl apply --dry-run=client -f <file>` (client-side schema validation only; `--dry-run=server` hits the live cluster and is *not* allowed).
   - `yq` / YAML parse checks, and structural review against sibling apps in the repo.
   - Compare shapes with existing manifests (`apps/`, `clusters/berlin/apps.yaml`) rather than live state.
5. **Hand runtime verification to the user.** After implementing, report the exact commands the user should run themselves:
   - `kubectl -n <ns> get pods`, `rollout status`, log checks.
   - End-to-end functional tests (e.g. curl against a Service/Ingress).
   - Failover / behavioral tests.

## Checklist before finishing a manifest task

- [ ] All new/edited YAML passes client-side dry-run or parse validation.
- [ ] No per-app `kustomization.yaml` added unless the app intentionally needs one (repo convention: Flux applies every YAML in the path).
- [ ] A short "verify on cluster" section is written for the user with concrete commands.