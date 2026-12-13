<div align="center">
  <br/>
  <img style="width: 100%;" src="https://github.com/moredatapls/homeserver/blob/main/img/logo-min.png">
  <br/>
</div>

# The Server

My server is a HP N54L ProLiant Microserver. This [blog post](https://blog.brianewell.com/hp-n54l-microserver/) breaks down its features.

It's running Ubuntu Server 24.04 LTS. I setup a software RAID 1 ([mdadm](https://linux.die.net/man/8/mdadm)).

I run Kubernetes using [k0s](https://k0sproject.io/). It was extremely easy to install. I didn't use the single-node installation, but wanted to retain the option to later extend my cluster with additional nodes:

```sh
sudo k0s install controller --enable-worker --no-taints
```

So far, I didn't have to customize any of k0s's default settings.

Since I am just running a single-node cluster, volumes are currently mounted directly on the host. I might change this later and attach my NAS instead.

# Flux Setup

## Repo

The repo contains the following directories:

- `apps/`: contains all the user-facing apps that get deployed inside the cluster
- `clusters/berlin/`: contains the core Flux setup of my server at home
- `infrastructure/`: contains the backing services like ingress, DNS management, and monitoring
- `docs/`: detailed documentation for the services above
- `.github/skills/`: agent skills that encode the conventions of this repo

## Bootstrapping

* Install FluxCD using [GitHub bootstrapping](https://fluxcd.io/flux/installation/bootstrap/github/):
  ```sh
  flux bootstrap github \
    --owner=moredatapls \
    --repository=homeserver \
    --branch=main \
    --personal \
    --path=clusters/berlin
  ```
* Install the SOPS secret (from the password safe): `kubectl apply -f sops-gpg.yaml`
* Complete the prerequisites of the [Tailscale K8s installation](https://tailscale.com/kb/1236/kubernetes-operator#prerequisites)

## SOPS

The cluster setup uses SOPS to encrypt keys. This way, they can safely be pushed to the GitHub repo. Flux then decrypts the secrets during reconcilation inside the cluster.

Follow [this guide](https://fluxcd.io/flux/guides/mozilla-sops/) to setup SOPS. The following command was used to generate the GPG key:

```sh
export KEY_NAME="prod.berlin.bruegner.com"
export KEY_COMMENT="flux secrets"

gpg --batch --full-generate-key <<EOF
%no-protection
Key-Type: 1
Key-Length: 4096
Subkey-Type: 1
Subkey-Length: 4096
Expire-Date: 0
Name-Comment: ${KEY_COMMENT}
Name-Real: ${KEY_NAME}
EOF
```

When reinstalling the cluster, the SOPS secret can be recovered from the password safe and installed: `kubectl apply -f sops-gpg.yaml`.

New secrets can be encrypted using the public key in the clusters directory:

```sh
sops encrypt --in-place path/to/secret.yaml
```

The Kustomization that installs the secrets has to reference the SOPS decryption provider:

```yaml
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: my-app
  namespace: flux-system
spec:
  # ...
  decryption:
    provider: sops
    secretRef:
      name: sops-gpg
```

# Apps

## Ingress-NGINX, External-DNS, Cert-Manager

I am running Ingress-NGINX in NodePort mode because I don't want to manage a load balancer - at least for now. This is sufficient for now as I am running a single-node cluster.

I had to configure a few things in the ingress values to get this to work:

```yaml
controller:
  # we want to use the host network for our ingresses
  hostNetwork: true
  # run a single controller pod per node, NodePort services won't work otherwise
  kind: DaemonSet
  service:
    # bind ports on the node (allows us to use ports 80, 443 etc.) and we don't need to run a load balancer
    type: "NodePort"
    # register external IPs of the host network, this is required for external-dns to create correct DNS records
    externalIPs:
      # IP of the node where Kubernetes is running, this needs to be a static IP
      - "192.168.178.104"
```

Furthermore, to get DNS to work, I have to add the hostnames of all ingresses to the DNS rebind protection exclusion list in my FritzBox. By default, FritzBoxes block DNS requests that point to its own network.

My domains are registered with IONOS, but DNS is managed at Hetzner Cloud. They a great (and free) DNS service with official support for external-dns and cert-manager:

- [external-dns-hetzner-webhook](https://github.com/hetzner/external-dns-hetzner-webhook)
- [cert-manager-webhook-hetzner](https://github.com/hetzner/cert-manager-webhook-hetzner)

## Pi-Hole

The Pi-Hole setup is mostly based on the [Pi-Hole auf Kubernetes](https://www.trion.de/news/2025/01/26/pi-hole-kubernetes.html) article.

To bind the port 53 on my Ubuntu server, I had to disable `systemd-resolved`. I followed [this guide](https://mattei.io/network/ubuntu/ipv6/2024/05/19/ubuntu-24-04-disable-systemd-resolved-stub-listener.html) to disable the service.

Initially, I ran pi-hole with TCP and UDP ports exposed by ingress-nginx, but I switched to the pi-hole pod in host network mode with host ports. This was necessary because DNS expects port 53 to be available at the host IP, and host networking preserves the source IPs of the devices that send DNS requests.

## Home Assistant

The Home Assistant setup is mostly based on the [Home Assistant in Kubernetes the simple way](https://blog.quadmeup.com/2025/04/07/how-to-run-home-assistant-in-kubernetes/) guide.

To integrate Matter, I run the [Matter.js server](https://github.com/matter-js/matterjs-server) as a separate deployment because the container-based setup of Home Assistant [does not support Add-Ons](https://www.home-assistant.io/installation/#about-installation-types). It uses a dedicated persistent volume for the Matter fabric. See the [Matter.js Docker documentation](https://github.com/matter-js/matterjs-server/blob/main/docs/docker.md) for server details.

I integrated Thread using an external border router. I am using a [Tado Bridge X](https://shop.tado.com/en/products/bridge-x) and so far, it has worked flawlessly.

## Paperless-ngx

The Paperless-ngx setup is mostly based on the [Docker Compose](https://github.com/paperless-ngx/paperless-ngx/blob/dev/docker/compose/docker-compose.sqlite.yml) file and the [official Docker Compose setup guide](https://docs.paperless-ngx.com/setup/#docker) of the project.

## LLM Gateway

`apps/llm-gateway/` runs a [LiteLLM](https://docs.litellm.ai/) proxy as the abstraction layer between the models and the consuming tools (paperless-ngx, hermes-agent). Apps point at one OpenAI-compatible endpoint — `http://gateway.llm-gateway.svc.cluster.local:4000/v1` in-cluster, or `https://llm.berlin.bruegner.com` through the ingress — and request a logical model group instead of a concrete provider model.

The gateway config (`litellm-config` ConfigMap) defines the groups. A group can back multiple deployments; the router fails over from a failing deployment to the next healthy one in the same group, with cooldowns benching a broken backend. The `coding` group is backed by two deployments: the Mac-hosted model (LM Studio at `http://192.168.178.93:1234/v1`, listed first) and Scaleway Generative APIs (`deepseek-v4-flash-0731`) as the cloud fallback. Local-first ordering makes the gateway prefer the Mac while it is healthy and fall back to Scaleway when it is down or slow. Switching between providers is then a config change, not a consumer change.

The deployment is stateless (no database); credentials live in the `credentials` secret (SOPS-encrypted: the Scaleway base URL, the Scaleway API key, and the gateway master key). The NetworkPolicy allows egress to kube-dns, the Mac's LM Studio port on the LAN, and HTTPS to the public internet.

Consumers: paperless-ngx reads its endpoint and model from plain env values in the deployment (the `ai-credentials-gateway` secret only carries the API key); hermes-agent uses the `custom:gateway` provider with `OPENAI_BASE_URL`/`OPENAI_API_KEY` from `hermes-h-secrets`. See [docs/llm-gateway.md](docs/llm-gateway.md) for the full configuration and consumer details.

## Monitoring

Flux deploys monitoring from [infrastructure/monitoring](infrastructure/monitoring/kustomization.yaml):

- **Prometheus and Grafana:** kube-prometheus-stack includes dashboards for Kubernetes workloads, kubelet/cAdvisor container usage, node CPU, memory, filesystems, disk I/O, and networking. Grafana's database is persistent, so dashboards created in the UI survive restarts.
- **Node exporter:** includes the mdadm collector reading `/proc/mdstat`. The **Berlin / RAID and Kubernetes Events** dashboard shows active/required disks and failures. SMART health and hardware RAID controllers are not covered.
- **Alloy:** a single collector accepts application OTLP metrics and watches Kubernetes events across all namespaces. Events are stored as JSON logs in Loki, not reduced to metric counts. Pod stdout logs and application traces are not collected.
- **Loki:** a single process with filesystem storage, without extra cache or gateway services. Prometheus and Loki retain seven days. Event collection starts when Alloy runs; this is not a Kubernetes audit log, and restarts may replay recent events.

See [docs/monitoring.md](docs/monitoring.md) for the first-deployment steps, volume permission handling, application metrics setup, and verification.

## Tailscale

The Tailscale operator runs in the cluster and manages a `Connector` named `berlin`, which advertises the home network (`192.168.178.0/24`) and the default routes into the tailnet. The operator's API server proxy runs in `noauth` mode; the OAuth client credentials live in the SOPS-encrypted `operator-oauth` secret.

## Hermes Agent

`apps/hermes-agent-h/` deploys [Hermes](https://github.com/moredatapls/hermes-agent), a personal AI agent, in tenant isolation mode (`hermes-h`). Its dashboard is served at `https://h.hermes.berlin.bruegner.com` behind ingress-nginx with cert-manager TLS. Hermes talks to the LLM gateway (the `coding` model group) via `OPENAI_BASE_URL`/`OPENAI_API_KEY` from the `hermes-h-secrets` secret, and agent-created pods run in a separate workspace namespace with baseline Pod Security Admission.

## Backups

Pi-hole, Home Assistant, and Paperless-ngx back up to Nextcloud, which serves as the off-node copy: nightly Pi-hole Teleporter archives, Home Assistant native backups plus daily Matter.js volume archives, and Paperless-ngx document exports. Archives are retained for 14 days. See [docs/backups.md](docs/backups.md) for the full backup and restore procedures.

