# Logging / ELK (KAN-26)

Centralized logging for the `uats-005-gke` cluster: every container log is collected,
enriched with Kubernetes metadata, stored in Elasticsearch, viewed in Kibana and Grafana,
and backed up to AWS S3.

```
Pod stdout/stderr ─▶ /var/log/containers on the node
                       │
                       ▼
                 Filebeat (DaemonSet, every node)
                 parse CRI · add k8s metadata · decode JSON · drop noise
                       │
                       ▼
                 Elasticsearch (ECK, 1 node, 20Gi PVC)
                 data stream filebeat-* · ILM: rollover 1d, delete after 7d
                   │              │                    │
                   ▼              ▼                    ▼
                Kibana        Grafana             S3 snapshots (SLM)
              (/kibana)   (read-only user)        nightly, kept 30d
```

## Components

| Component | Kind | Namespace | Notes |
|---|---|---|---|
| ECK operator | StatefulSet | `elastic-system` | Manages Elasticsearch, Kibana, Filebeat |
| Elasticsearch `logs` | `Elasticsearch` (ECK) | `logging` | 1 node, 2Gi RAM, 20Gi `standard-rwo` disk |
| Kibana | `Kibana` (ECK) | `logging` | Served under `/kibana` |
| Filebeat | `Beat` (ECK), DaemonSet | `logging` | One pod per node |
| Grafana datasource | Secret with label `grafana_datasource=1` | `monitoring` | Picked up by the Grafana sidecar |

## Repository layout

| Path | Purpose |
|---|---|
| `manifests/05-grafana-reader-role.yaml` | Read-only ES role for Grafana (applied first: ES references it) |
| `manifests/10-elasticsearch.yaml` | Elasticsearch cluster |
| `manifests/11-kibana.yaml` | Kibana |
| `manifests/12-kibana-httproute.yaml` | Public HTTPS route via `main-gateway` |
| `manifests/13-filebeat.yaml` | Filebeat + RBAC |
| `scripts/grafana-datasource-secret.ps1` | Creates the Grafana datasource Secret |
| `docs/ilm.md` | Retention policy (Kibana Dev Tools requests) |
| `docs/grafana.md` | Grafana user and datasource setup |
| `docs/snapshots-s3.md` | Backups to S3 (pending AWS bucket) |
| `docs/decisions.md` | Design decisions and reasoning |

## Deploy

Prerequisites: `kubectl` connected to the cluster, `cluster-admin` RBAC (needed by ECK), namespace `logging`.

```powershell
# 1. ECK operator (check https://www.elastic.co/downloads/elastic-cloud-kubernetes for the latest version)
kubectl create -f https://download.elastic.co/downloads/eck/3.4.1/crds.yaml
kubectl apply  -f https://download.elastic.co/downloads/eck/3.4.1/operator.yaml

# 2. Grafana reader role and user (password generated locally, never committed)
kubectl apply -f manifests/05-grafana-reader-role.yaml
$GrafanaPass = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 24 | ForEach-Object {[char]$_})
kubectl create secret generic grafana-es-user -n logging --type=kubernetes.io/basic-auth `
  --from-literal=username=grafana --from-literal=password=$GrafanaPass --from-literal=roles=grafana_logs_reader

# 3. Elasticsearch and Kibana
kubectl apply -f manifests/10-elasticsearch.yaml
kubectl apply -f manifests/11-kibana.yaml
kubectl get elasticsearch,kibana -n logging          # wait for HEALTH green

# 4. Retention policy: run docs/ilm.md in Kibana Dev Tools

# 5. Filebeat
kubectl apply -f manifests/13-filebeat.yaml

# 6. Public HTTPS access to Kibana
kubectl apply -f manifests/12-kibana-httproute.yaml

# 7. Grafana datasource
powershell -ExecutionPolicy Bypass -File .\scripts\grafana-datasource-secret.ps1
```

## Access

Kibana: **https://136-68-49-91.sslip.io/kibana** (user `elastic`)

```powershell
# Local access without the Gateway: http://localhost:5601/kibana
kubectl port-forward svc/kibana-kb-http 5601 -n logging

# Password of the elastic user
kubectl get secret logs-es-elastic-user -n logging -o go-template="{{.data.elastic | base64decode}}"
```

## Status

| Part | Status |
|---|---|
| Elasticsearch, Kibana, Filebeat | ✅ Running |
| ILM retention | ✅ Applied |
| Kibana dashboard "Cluster logs overview" | ✅ Created |
| Grafana datasource | ✅ Created |
| Kibana public HTTPS route | ✅ https://136-68-49-91.sslip.io/kibana |
| S3 snapshots | ⏳ Waiting for the AWS bucket and IAM user |
| Application dashboards | ⏳ Waiting for the CinemaBooking deployment (JSON logs) |

## Troubleshooting

```powershell
kubectl get pods -n logging -o wide
kubectl describe pod <pod> -n logging
kubectl logs <pod> -n logging --tail=50          # the last "Exiting:" / "error" line explains crashes
kubectl get events -n logging --sort-by=.lastTimestamp
```
