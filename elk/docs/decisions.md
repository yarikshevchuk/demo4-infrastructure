# Design decisions

## Stack and placement

| # | Decision | Why |
|---|---|---|
| 1 | ECK + Elasticsearch + Kibana + Filebeat, no Logstash | Filebeat processors and ingest pipelines cover all processing; Logstash (JVM) is heavy for this volume. ECK automates deployment, TLS and credentials |
| 2 | ELK runs in the shared `main-pool`, isolated with requests/limits (no dedicated node pool) | 2 nodes × ~16 GB, ELK needs ~3.5 GB. A separate pool adds cost without real benefit. Requests guarantee memory for ES and Kibana |
| 3 | Single Elasticsearch node, 1 primary shard, 0 replicas | Log volume is megabytes per day, a shard is sized for tens of GB. Cluster stays green. Durability comes from S3 snapshots |
| 4 | `node.store.allow_mmap: false` instead of an init container for `vm.max_map_count` | No privileged containers or node kernel changes. Performance impact is negligible at this volume |
| 5 | Disk: `standard-rwo` (balanced PD), 20 Gi | Cluster default StorageClass; enough headroom for 7 days of logs |
| 6 | Deploy logging before the application is ready | Infrastructure is verified on system logs; application logs are picked up automatically once it is deployed |

## Collection and processing

| # | Decision | Why |
|---|---|---|
| 7 | Node-level agent (Filebeat DaemonSet on every node) | No application code changes, fewer resources than sidecars, ES outages do not affect the application. New nodes are covered automatically |
| 8 | Processing in Filebeat: CRI parsing, Kubernetes metadata, JSON decoding into `app.*` | Logs arrive structured; Kibana can filter by pod, namespace and application fields |
| 9 | Drop `kubernetes.node.labels` and `namespace_labels` | ~40 identical GKE fields per event: disk and noise, no value |
| 10 | Do not read `fluentbit-gke` logs (`exclude_files` at input) | GKE's own logging agent produced ~50% of all events. Excluding at input means the files are never read (no CPU/memory/network) |
| 11 | Keep `event-exporter-gke` logs | Kubernetes events (OOMKilled, image pull errors, scheduling) are valuable for debugging |

## Retention and backups

| # | Decision | Why |
|---|---|---|
| 12 | ILM: rollover daily or at 1 GB, delete 7 days after rollover | A week of searchable "hot" logs; the disk never fills up |
| 13 | SLM: nightly snapshot to S3, keep 30 days (min 5, max 50) | One month archive in cheap storage. `min_count` keeps backups even if snapshots stop for a while |
| 14 | ILM `wait_for_snapshot` before delete | Logs are never deleted from the cluster before a copy exists in S3 |
| 15 | S3 over HTTPS through the internet, dedicated IAM user limited to one bucket | Simpler than routing through the site-to-site VPN. Least privilege. Backups in another cloud survive the loss of the GCP project |
| 16 | Restore test into renamed indices | Proves the backup works without touching live data |

## Security and access

| # | Decision | Why |
|---|---|---|
| 17 | `cluster-admin` via Kubernetes RBAC instead of IAM `container.admin` | ECK needs full in-cluster rights, but the cluster itself cannot be deleted or modified from GCP with this binding |
| 18 | Secrets only in Kubernetes Secrets, created with commands; `.gitignore` for secrets | Nothing sensitive in Git |
| 19 | Read-only ES user `grafana` (role `grafana_logs_reader`) | Grafana never gets the superuser password and cannot change or delete anything (verified with a 403 write test) |
| 20 | Users and roles as code via ECK file realm | Declarative: the user is recreated automatically with the cluster |
| 21 | Grafana datasource as a labeled Secret picked up by the Grafana sidecar | No passwords passed between people; datasource appears automatically when Grafana starts |
| 22 | Grafana verifies the ES certificate with the ECK CA (no "skip TLS verify") | Traffic is encrypted and the server is authenticated |
| 23 | Kibana via the shared `main-gateway` on `/kibana`, HTTPS listener only (`sectionName: https`) | One entry point for the project; the route was applied only after HTTPS was enabled on the Gateway, so passwords are never sent in plain text |

## Observations

- Within a day of exposing the application, the logs showed automated scans of the public IP
  (e.g. requests for `/Bin/ScreenConnect.ClientSetup.msi`) — a practical argument for HTTPS and Gateway hardening.
- Two log pipelines run in parallel: Filebeat → ELK and GKE fluentbit → Google Cloud Logging.
  Disabling Cloud Logging could save resources (team decision).
- `stderr` ≠ errors: Kubernetes components and many apps write all messages to stderr.
