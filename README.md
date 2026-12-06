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
- `controllers/`: contains core system components, like the ingress, DNS management, and storage classes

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

Initially, I ran pi-hole with TCP and UDP ports exposed by ingress-nginx, but I switched to pi-hole pod in host network mode with host ports. This was necessary for two reasons:

- DNS expects the port 53, so they need to be available at the host IP
- Host ports with host networking preserves the source IPs of the devices in my network that send DNS requests

Thus, the current configuration looks something like this:

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: server
  namespace: pi-hole
spec:
  # ...
  template:
    # ...
    spec:
      hostNetwork: true
      containers:
        - name: server
          image: pihole/pihole:latest
          env:
            # ...
            # use a custom port for the webserver
            - name: FTLCONF_webserver_port
              value: "10080"
          ports:
            - name: dns-tcp
              containerPort: 53
              # ensure that port 53 is available, see above
              hostPort: 53
              protocol: TCP
            - name: dns-udp
              containerPort: 53
              # ensure that port 53 is available, see above
              hostPort: 53
              protocol: UDP
            - name: http
              # this port gets routed via NGINX
              containerPort: 10080
              # pick a port that is not exposed on the host!
              hostPort: 10080
              protocol: TCP
# ...
```

## Home Assistant

The Home Assistant setup is mostly based on the [Home Assistant in Kubernetes the simple way](https://blog.quadmeup.com/2025/04/07/how-to-run-home-assistant-in-kubernetes/) guide.

To integrate Matter, I run the [Matter.js server](https://github.com/matter-js/matterjs-server) as a separate deployment because the container-based setup of Home Assistant [does not support Add-Ons](https://www.home-assistant.io/installation/#about-installation-types). It uses a dedicated persistent volume for the Matter fabric. See the [Matter.js Docker documentation](https://github.com/matter-js/matterjs-server/blob/main/docs/docker.md) for server details.

I integrated Thread using an external border router. I am using a [Tado Bridge X](https://shop.tado.com/en/products/bridge-x) and so far, it has worked flawlessly.

## Paperless-ngx

The Paperless-ngx setup is mostly based on the [Docker Compose](https://github.com/paperless-ngx/paperless-ngx/blob/dev/docker/compose/docker-compose.sqlite.yml) file and the [official Docker Compose setup guide](https://docs.paperless-ngx.com/setup/#docker) of the project.

### Backups and restore

- **Backups:** Full [document-exporter](https://docs.paperless-ngx.com/administration/#backup) ZIPs at 01:00 Europe/Berlin, including documents, thumbnails, settings, and database contents. Completed archives are kept for 14 days; cleanup runs only after a successful export.
- **Browsable export:** A separate CronJob refreshes it at 02:00 Europe/Berlin using the configured filenames. Treat it as read-only; document changes and deletions propagate.
- **Nextcloud:** `paperless-ngx-sync` is synced every five minutes to `/paperless`, with ZIPs in `backups/` and browsable files in `export/`. Incomplete backup staging is excluded.

Allow space for 14 full backups plus temporary export files. Exports may contain plaintext mail credentials; restrict access and periodically test recovery.

To restore, download a ZIP and use the exact Paperless version from its `metadata.json`. Prepare an isolated instance with empty database and media, ingestion and sync disabled, then run:

```sh
kubectl -n paperless-ngx cp ./paperless-backup.zip <restore-pod>:/tmp/paperless-backup.zip -c paperless-ngx
kubectl -n paperless-ngx exec <restore-pod> -c paperless-ngx -- document_importer /tmp/paperless-backup.zip
```

Verify the restore before switching over. Regenerate API tokens; they are not exported. Recover Kubernetes manifests and secrets separately from Git and the password safe.

## LLM Gateway

`apps/llm-gateway/` runs a [LiteLLM](https://docs.litellm.ai/) proxy as the abstraction layer between the models and the consuming tools (paperless-ngx, hermes-agent). Apps point at one OpenAI-compatible endpoint — `http://gateway.llm-gateway.svc.cluster.local:4000/v1` in-cluster, or `https://llm.berlin.bruegner.com` through the ingress — and request a logical model group instead of a concrete provider model.

The gateway config (`litellm-config` ConfigMap) defines the groups. A group can back multiple deployments; the router fails over from a failing deployment to the next healthy one in the same group, with cooldowns benching a broken backend. Today the `coding` group is backed by Scaleway Generative APIs (`deepseek-v4-flash-0731`). To route through the Mac-hosted model instead, add a second entry for the same `model_name` with `api_base` pointing at LM Studio (e.g. `http://192.168.178.93:1234/v1`) — local-first ordering makes the gateway prefer it while it is healthy and fall back to Scaleway when it is down or slow. Switching between providers is then a config change, not a consumer change.

The deployment is stateless (no database); credentials live in `scaleway-credentials` (SOPS-encrypted: the Scaleway API key and the optional gateway master key). The NetworkPolicy allows egress to kube-dns, the Mac's LM Studio port on the LAN, and HTTPS to the public internet.

Consumers: paperless-ngx reads its endpoint and model from plain env values in the deployment (the `ai-credentials-gateway` secret only carries the API key); hermes-agent uses the `custom:gateway` provider with `OPENAI_BASE_URL`/`OPENAI_API_KEY` from `hermes-h-secrets`.

## Backups

Nextcloud is the off-node copy for the configured application backups:

- Pi-hole: Teleporter archives are created nightly at 03:00 Europe/Berlin on `pi-hole-backups` and retained for 14 days. After a successful backup, the same job syncs to `/pi-hole/backups`, excluding incomplete staging directories. It requires `nextcloud-credentials` in the `pi-hole` namespace with `url`, `username`, and `password` keys. Restore an archive with `pihole-FTL --teleporter <archive>` inside the Pi-hole container.
- Home Assistant's native backups and daily Matter.js volume archives are stored on `home-assistant-backups` and synced daily to `/home-assistant/backups`. Matter archives are retained locally for 14 days and are file-level copies of the live Matter.js volume.
- Paperless-ngx: see [backups and restore](#backups-and-restore) above.

Sync propagates deletions; Nextcloud versioning and trash retention are managed separately. Rebuild the cluster from Git and Flux, then restore application data. Restore Matter archives to the matching server volume and format. No etcd, full-cluster, or other PVC backups are configured.

## Monitoring

Flux deploys monitoring from [infrastructure/monitoring](infrastructure/monitoring/kustomization.yaml):

- **Prometheus and Grafana:** kube-prometheus-stack includes dashboards for Kubernetes workloads, kubelet/cAdvisor container usage, node CPU, memory, filesystems, disk I/O, and networking. Grafana's database is persistent, so dashboards created in the UI survive restarts.
- **Node exporter:** includes the mdadm collector reading `/proc/mdstat`. The **Berlin / RAID and Kubernetes Events** dashboard shows active/required disks and failures. SMART health and hardware RAID controllers are not covered.
- **Alloy:** a single collector accepts application OTLP metrics and watches Kubernetes events across all namespaces. Events are stored as JSON logs in Loki, not reduced to metric counts. Pod stdout logs and application traces are not collected.
- **Loki:** a single process with filesystem storage, without extra cache or gateway services. Prometheus and Loki retain seven days. Event collection starts when Alloy runs; this is not a Kubernetes audit log, and restarts may replay recent events.

### First deployment

The volumes use `/mnt/data/monitoring` on `alderaan`, matching the existing local-storage convention. Before deploying, run on that node:

```sh
sudo install -d -o 472 -g 472 -m 0770 /mnt/data/monitoring/grafana
sudo install -d -o 0 -g 0 -m 0750 /mnt/data/monitoring/alloy
```

Host-path volumes do not reliably apply `fsGroup` ownership. Prometheus runs as UID 1000/GID 2000, Grafana as UID 472, Loki as UID 10001, and Alloy uses its image's default root user. Recheck ownership requirements when upgrading.

Loki needs no manual directory preparation: `DirectoryOrCreate` creates a missing host directory, then its `volume-permissions` init container repairs ownership to UID/GID 10001 and grants owner read/write access (plus directory traversal) before each pod starts. This also repairs restored data with different ownership or restrictive permissions. Only the init container runs as root, with CHOWN, DAC_OVERRIDE, and FOWNER capabilities and only the Loki data volume mounted; Loki itself remains non-root. Recovery still requires the `/mnt/data` filesystem to be mounted on `alderaan`. Recursive permission repair may take time on large volumes. Inspect it with `kubectl -n monitoring logs loki-0 -c volume-permissions`.

Prometheus also needs no manual directory preparation. Its `volume-permissions` init container repairs the data volume's `prometheus-db` subdirectory to UID 1000/GID 2000 before startup, including existing WAL, blocks, and query-tracker files. It uses the same restricted root capabilities as Loki's initializer; Prometheus remains non-root. The existing PVC and metrics are preserved. Inspect initialization with `kubectl -n monitoring logs prometheus-monitoring-prometheus-0 -c volume-permissions`.

**Volume permission failures:** `hostPath.type: DirectoryOrCreate` creates missing directories with the kubelet's ownership (normally root) and mode 0755. Binding a PVC does not change those permissions, and the hostPath plugin does not apply `fsGroup` ownership changes. This caused Loki to fail with `mkdir /var/lib/loki/rules: permission denied` and Prometheus with `open /prometheus/queries.active: permission denied`. A manual host-side `chown` fixes only the current directory; it is not sufficient for recovery onto fresh storage or a restore with different ownership. The init containers make the repair part of each pod startup instead.

After reconciliation, check the `volume-permissions` init-container logs and wait for the StatefulSet rollout, then verify application readiness and that the permission errors are gone. Do not delete PVCs, replace data with `emptyDir`, disable security contexts, or run the application as root to bypass this issue. These initializers repair permissions, not missing backups, a read-only filesystem, or a missing host mount. Grafana and Alloy still follow the separate preparation requirements above. The reusable diagnosis and implementation workflow is in the [hostPath volume permissions skill](.github/skills/hostpath-volume-permissions/SKILL.md).

After committing and pushing the manifests, Flux deploys `infra-monitoring`. Grafana is available at **https://grafana.berlin.bruegner.com**, with the existing NGINX ingress and Let's Encrypt issuer. Add this hostname to the FritzBox DNS rebind exceptions if needed. Anonymous access and signup are disabled. The chart generates a random initial admin password; retrieve it locally without putting it in Git:

```sh
kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 --decode; printf '\n'
```

Log in as `admin`, then change the password in Grafana. The generated Secret is a bootstrap credential; the persistent Grafana database holds subsequent password changes. Keep ingress restricted to trusted networks where possible. Prometheus, Loki, and Alloy have ClusterIP services only and no application authentication; applications in trusted cluster namespaces can reach them unless another NetworkPolicy prevents it. Do not expose their ports externally.

### Application metrics

For an application with an OpenTelemetry metrics SDK/exporter, set:

```yaml
env:
  - name: OTEL_SERVICE_NAME
    value: my-app
  - name: OTEL_RESOURCE_ATTRIBUTES
    value: service.namespace=my-namespace,service.instance.id=my-instance
  - name: OTEL_EXPORTER_OTLP_METRICS_ENDPOINT
    value: http://alloy.monitoring.svc.cluster.local:4318/v1/metrics
  - name: OTEL_EXPORTER_OTLP_METRICS_PROTOCOL
    value: http/protobuf
  - name: OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE
    value: cumulative
  - name: OTEL_METRIC_EXPORT_INTERVAL
    value: "60000"
```

Use a unique `service.instance.id` per running instance (for example, the pod UID via the Downward API). SDK support for environment variables varies; instrumentation and a metrics exporter must actually be enabled. For gRPC use endpoint `http://alloy.monitoring.svc.cluster.local:4317` and protocol `grpc`, without `/v1/metrics`. Cumulative temporality is required by the configured Prometheus conversion; delta metrics need a delta-to-cumulative processor before export.

Alloy batches metrics, converts them to Prometheus format, and remote-writes them to Prometheus. The service identity maps to `job` and `instance`; other resource attributes are available through `target_info`, rather than being copied onto every sample. Avoid unbounded attributes such as request IDs, user IDs, or raw URLs. Build dashboards against the provisioned **Prometheus** datasource, using the exported metric names (dots become underscores, counters may receive a `_total` suffix).

Prometheus discovers ServiceMonitors/PodMonitors across namespaces when labeled `release: monitoring`. This supports apps exposing a Prometheus scrape endpoint instead of OTLP.

### Budget and operations

Collection and rule evaluation run every 60 seconds. The stack requests approximately 1.3 GiB RAM and has aggregate container memory limits around 3.5 GiB, not a guarantee of actual consumption. Individual CPU limits, bounded collector queues, and Loki query concurrency limit contention. Grafana requests 256 MiB, has a 768 MiB container limit, and uses a 512 MiB Go soft memory limit to leave headroom for non-heap allocations; the soft limit is not a cap on total memory. Prometheus has a 1 GiB memory limit; increase it or reduce series/cardinality if it OOMs. Watch actual CPU/RAM after deployment before expanding collection.

Grafana's dashboard and datasource sidecars each request 96 MiB and have a 256 MiB limit, separate from the main Grafana container. The dashboard sidecar previously OOM-killed at 96 MiB while loading dashboards; increasing the main Grafana container's limit does not fix a sidecar OOM. The pinned chart shares `sidecar.resources` across both sidecars. Dashboard discovery is limited to ConfigMaps in `monitoring`. After rollout, use `kubectl -n monitoring top pods --containers` and inspect `grafana-sc-dashboard` restart counts and termination reasons to verify stability; a BackOff event alone does not establish the termination reason.

Volumes reserve 25 GiB for Prometheus, 10 GiB for Loki, 2 GiB for Grafana, and 1 GiB for Alloy's remote-write WAL and event positions. Prometheus retains up to 18 GB of blocks, plus WAL/head data, or seven days, whichever comes first. Host-path capacities are not filesystem quotas; Loki retention and Alloy's one-hour WAL retention are time-based, so monitor free disk space. Volumes use `Retain`, but they are not backed up. Export important custom dashboards to Git or back up Grafana's database separately.

Control-plane targets for etcd, scheduler, controller-manager, and kube-proxy are disabled because k0s does not expose them using kubeadm defaults. API server, kubelet, and CoreDNS targets still require live verification. Default recording/alert rules are installed, but Alertmanager and notification delivery are disabled; this setup does not send RAID or outage notifications. A monitoring stack on the same host cannot report a total host failure while it is offline.

### Verification

Check reconciliation, pods, claims, and resource usage:

```sh
flux get kustomizations infra-monitoring
flux get helmreleases -n monitoring
kubectl -n monitoring get pods,pvc
kubectl -n monitoring top pods
kubectl -n monitoring port-forward svc/monitoring-prometheus 9090:9090
```

`kubectl top` requires metrics-server. At http://localhost:9090/targets, check node-exporter, kube-state-metrics, kubelet/cAdvisor, API server, CoreDNS, and Alloy. In Grafana Explore, verify `up`, `node_memory_MemAvailable_bytes`, `container_cpu_usage_seconds_total`, `kube_pod_info`, and `node_md_disks`. Compare mdadm series with `cat /proc/mdstat` on the host; no mdadm series means the collector sees no arrays, not that RAID is healthy.

Select Loki in Explore and query `{cluster="berlin", job="kubernetes-events"} | json`. To generate a harmless test event:

```sh
kubectl -n monitoring create event monitoring-smoke-test --for=service/loki --reason=MonitoringSmokeTest --type=Normal --message='Monitoring event pipeline test'
```

Send a metric from an instrumented application, then confirm its series in Prometheus and that `otelcol_receiver_accepted_metric_points` increases on Alloy's scraped telemetry. Verify the application's unique `job`/`instance` identity and look for export failures in Alloy logs. These live checks are required before considering the deployment healthy.

## TODOs

* Switch to Gateway API from Ingress-NGINX
