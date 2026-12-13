# Monitoring

Flux deploys monitoring from [infrastructure/monitoring](../infrastructure/monitoring/kustomization.yaml):

- **Prometheus and Grafana:** kube-prometheus-stack includes dashboards for Kubernetes workloads, kubelet/cAdvisor container usage, node CPU, memory, filesystems, disk I/O, and networking. Grafana's database is persistent, so dashboards created in the UI survive restarts.
- **Node exporter:** includes the mdadm collector reading `/proc/mdstat`. The **Berlin / RAID and Kubernetes Events** dashboard shows active/required disks and failures. SMART health and hardware RAID controllers are not covered.
- **Alloy:** a single collector accepts application OTLP metrics and watches Kubernetes events across all namespaces. Events are stored as JSON logs in Loki, not reduced to metric counts. Pod stdout logs and application traces are not collected.
- **Loki:** a single process with filesystem storage, without extra cache or gateway services. Prometheus and Loki retain seven days. Event collection starts when Alloy runs; this is not a Kubernetes audit log, and restarts may replay recent events.

## First deployment

The volumes use `/mnt/data/monitoring` on `alderaan`, matching the existing local-storage convention. Before deploying, run on that node:

```sh
sudo install -d -o 472 -g 472 -m 0770 /mnt/data/monitoring/grafana
sudo install -d -o 0 -g 0 -m 0750 /mnt/data/monitoring/alloy
```

Host-path volumes do not reliably apply `fsGroup` ownership. Prometheus runs as UID 1000/GID 2000, Grafana as UID 472, Loki as UID 10001, and Alloy uses its image's default root user. Recheck ownership requirements when upgrading.

Loki needs no manual directory preparation: `DirectoryOrCreate` creates a missing host directory, then its `volume-permissions` init container repairs ownership to UID/GID 10001 and grants owner read/write access (plus directory traversal) before each pod starts. This also repairs restored data with different ownership or restrictive permissions. Only the init container runs as root, with CHOWN, DAC_OVERRIDE, and FOWNER capabilities and only the Loki data volume mounted; Loki itself remains non-root. Recovery still requires the `/mnt/data` filesystem to be mounted on `alderaan`. Recursive permission repair may take time on large volumes. Inspect it with `kubectl -n monitoring logs loki-0 -c volume-permissions`.

Prometheus also needs no manual directory preparation. Its `volume-permissions` init container repairs the data volume's `prometheus-db` subdirectory to UID 1000/GID 2000 before startup, including existing WAL, blocks, and query-tracker files. It uses the same restricted root capabilities as Loki's initializer; Prometheus remains non-root. The existing PVC and metrics are preserved. Inspect initialization with `kubectl -n monitoring logs prometheus-monitoring-prometheus-0 -c volume-permissions`.

**Volume permission failures:** `hostPath.type: DirectoryOrCreate` creates missing directories with the kubelet's ownership (normally root) and mode 0755. Binding a PVC does not change those permissions, and the hostPath plugin does not apply `fsGroup` ownership changes. This caused Loki to fail with `mkdir /var/lib/loki/rules: permission denied` and Prometheus with `open /prometheus/queries.active: permission denied`. A manual host-side `chown` fixes only the current directory; it is not sufficient for recovery onto fresh storage or a restore with different ownership. The init containers make the repair part of each pod startup instead.

After reconciliation, check the `volume-permissions` init-container logs and wait for the StatefulSet rollout, then verify application readiness and that the permission errors are gone. Do not delete PVCs, replace data with `emptyDir`, disable security contexts, or run the application as root to bypass this issue. These initializers repair permissions, not missing backups, a read-only filesystem, or a missing host mount. Grafana and Alloy still follow the separate preparation requirements above. The reusable diagnosis and implementation workflow is in the [hostPath volume permissions skill](../.github/skills/hostpath-volume-permissions/SKILL.md).

After committing and pushing the manifests, Flux deploys `infra-monitoring`. Grafana is available at **https://grafana.berlin.bruegner.com**, with the existing NGINX ingress and Let's Encrypt issuer. Add this hostname to the FritzBox DNS rebind exceptions if needed. Anonymous access and signup are disabled. The chart generates a random initial admin password; retrieve it locally without putting it in Git:

```sh
kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 --decode; printf '\n'
```

Log in as `admin`, then change the password in Grafana. The generated Secret is a bootstrap credential; the persistent Grafana database holds subsequent password changes. Keep ingress restricted to trusted networks where possible. Prometheus, Loki, and Alloy have ClusterIP services only and no application authentication; applications in trusted cluster namespaces can reach them unless another NetworkPolicy prevents it. Do not expose their ports externally.

## Application metrics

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

## Budget and operations

Collection and rule evaluation run every 60 seconds. The stack requests approximately 1.3 GiB RAM and has aggregate container memory limits around 3.5 GiB, not a guarantee of actual consumption. Individual CPU limits, bounded collector queues, and Loki query concurrency limit contention. Grafana requests 256 MiB, has a 768 MiB container limit, and uses a 512 MiB Go soft memory limit to leave headroom for non-heap allocations; the soft limit is not a cap on total memory. Prometheus has a 1 GiB memory limit; increase it or reduce series/cardinality if it OOMs. Watch actual CPU/RAM after deployment before expanding collection.

Grafana's dashboard and datasource sidecars each request 96 MiB and have a 256 MiB limit, separate from the main Grafana container. The dashboard sidecar previously OOM-killed at 96 MiB while loading dashboards; increasing the main Grafana container's limit does not fix a sidecar OOM. The pinned chart shares `sidecar.resources` across both sidecars. Dashboard discovery is limited to ConfigMaps in `monitoring`. After rollout, use `kubectl -n monitoring top pods --containers` and inspect `grafana-sc-dashboard` restart counts and termination reasons to verify stability; a BackOff event alone does not establish the termination reason.

Volumes reserve 25 GiB for Prometheus, 10 GiB for Loki, 2 GiB for Grafana, and 1 GiB for Alloy's remote-write WAL and event positions. Prometheus retains up to 18 GB of blocks, plus WAL/head data, or seven days, whichever comes first. Host-path capacities are not filesystem quotas; Loki retention and Alloy's one-hour WAL retention are time-based, so monitor free disk space. Volumes use `Retain`, but they are not backed up. Export important custom dashboards to Git or back up Grafana's database separately.

Control-plane targets for etcd, scheduler, controller-manager, and kube-proxy are disabled because k0s does not expose them using kubeadm defaults. API server, kubelet, and CoreDNS targets still require live verification. Default recording/alert rules are installed, but Alertmanager and notification delivery are disabled; this setup does not send RAID or outage notifications. A monitoring stack on the same host cannot report a total host failure while it is offline.

## Verification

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