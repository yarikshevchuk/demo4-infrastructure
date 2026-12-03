# Grafana → Elasticsearch

Grafana (kube-prometheus-stack, namespace `monitoring`) reads logs directly from Elasticsearch
using a dedicated **read-only** user, not the `elastic` superuser.

| Item | Where | In Git |
|---|---|---|
| Role `grafana_logs_reader` | `manifests/05-grafana-reader-role.yaml` | ✅ |
| User `grafana` + password | Secret `logging/grafana-es-user` (created with kubectl) | ❌ |
| Wiring into Elasticsearch | `auth:` block in `manifests/10-elasticsearch.yaml` | ✅ |
| Grafana datasource | Secret `monitoring/grafana-datasource-elasticsearch` (created by script) | ❌ |

Role privileges (as required by the Grafana Elasticsearch datasource):
- cluster: `monitor`
- indices `filebeat-*`: `read`, `view_index_metadata`

## 1. Role and user

```powershell
kubectl apply -f manifests/05-grafana-reader-role.yaml

$GrafanaPass = -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 24 | ForEach-Object {[char]$_})
$GrafanaPass.Length    # must be 24

kubectl create secret generic grafana-es-user -n logging --type=kubernetes.io/basic-auth `
  --from-literal=username=grafana --from-literal=password=$GrafanaPass `
  --from-literal=roles=grafana_logs_reader --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f manifests/10-elasticsearch.yaml
```
File realm users are reloaded without restarting Elasticsearch.

## 2. Verify the user

`GET _security/role/grafana_logs_reader` in Dev Tools returns `{}`: the role API only lists roles
created through the API, not file-based roles. Test by logging in as `grafana` instead.

```powershell
# separate window
kubectl port-forward svc/logs-es-http 9200 -n logging

# working window
$p = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl get secret grafana-es-user -n logging -o jsonpath='{.data.password}')))
curl.exe -k -u "grafana:$p" https://localhost:9200/_security/_authenticate      # roles: grafana_logs_reader
curl.exe -k -u "grafana:$p" "https://localhost:9200/filebeat-*/_count"          # read: OK
curl.exe -k -u "grafana:$p" -X PUT https://localhost:9200/hack-test             # write: 403 security_exception
```

## 3. Datasource

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\grafana-datasource-secret.ps1
kubectl get secret grafana-datasource-elasticsearch -n monitoring --show-labels   # grafana_datasource=1
```

The Grafana datasource sidecar must stay enabled (`grafana.sidecar.datasources.enabled`, default `true`).

| Setting | Value |
|---|---|
| URL | `https://logs-es-http.logging.svc:9200` |
| Auth | Basic, user `grafana` |
| TLS | ECK CA certificate (`logs-es-http-certs-public`) |
| Index | `filebeat-*` |
| Time field | `@timestamp` |
| Message field | `message` |

Check in Grafana: Connections → Data sources → **Elasticsearch logs** → Test;
Explore → Query type **Logs** → `kubernetes.namespace:app`.

## Troubleshooting

| Error | Cause |
|---|---|
| `401 Unauthorized` | Wrong password or `auth:` block not applied |
| `403 security_exception` | Role not loaded: check `_authenticate` |
| `x509: certificate signed by unknown authority` | CA certificate missing in the datasource |
| `no such host` | URL must be `logs-es-http.logging.svc` |
