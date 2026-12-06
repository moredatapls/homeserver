---
name: podman-local-containers
description: 'Prefer Podman over Docker for local container operations on this machine. Use whenever the agent runs, builds, or inspects containers locally (testing images, spinning up scratch services, validating manifests with throwaway containers).'
---

# Podman for Local Containers

This machine has both Docker Desktop (`Docker.app`, context `desktop-linux`) and Podman (`podman-machine-default`, applehv). **Prefer Podman** for all local container work — the Docker daemon is often not running and starting it is slow/unreliable.

## Rules for the agent

1. **Use `podman` directly**, not `docker`:
   ```sh
   podman run -d --name <scratch> -p 4000:4000 ... docker.io/<image>:<tag>
   podman ps -a
   podman logs <scratch>
   podman rm -f <scratch>
   ```
2. **Ensure the machine is up first** if a command fails with a connection error:
   ```sh
   podman machine start   # idempotent; safe to run before the first container op
   ```
3. **Do not start Docker Desktop.** Do not use `open -a Docker`, `docker context use`, or `DOCKER_HOST` workarounds. Only fall back to `docker` if Podman genuinely cannot do something needed (rare) — say why.
4. **Clean up scratch containers** (`podman rm -f`) and images pulled only for testing when the task ends, unless the user wants them kept.
5. **Name scratch containers explicitly** (`--name llm-gw-test` style) so cleanup is targeted; never rely on name-based killing of unrelated processes.

## Checklist

- [ ] Container commands went through `podman`.
- [ ] `podman machine start` run if the machine was down.
- [ ] Scratch containers/images removed at task end.