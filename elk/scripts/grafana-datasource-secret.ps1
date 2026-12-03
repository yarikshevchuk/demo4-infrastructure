# Creates the Grafana datasource "Elasticsearch logs" as a Secret in namespace monitoring.
# The Grafana sidecar (kube-prometheus-stack) loads Secrets labeled grafana_datasource=1 automatically.
# Password and CA certificate are read from the cluster; nothing sensitive is printed or stored in Git.
#
# Run from the elk directory:
#   powershell -ExecutionPolicy Bypass -File .\scripts\grafana-datasource-secret.ps1

$ErrorActionPreference = "Stop"

function Get-SecretValue([string]$Name, [string]$Namespace, [string]$Key) {
    $escapedKey = $Key -replace '\.', '\.'
    $b64 = kubectl get secret $Name -n $Namespace -o jsonpath="{.data.$escapedKey}"
    if (-not $b64) { throw "Secret $Namespace/$Name has no key '$Key' (or it is empty)" }
    return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
}

$password = Get-SecretValue "grafana-es-user" "logging" "password"
$caCert   = Get-SecretValue "logs-es-http-certs-public" "logging" "ca.crt"

# Indent every CA line by 8 spaces so it fits the YAML block below
$caIndented = ($caCert.Trim() -split "`r?`n" | ForEach-Object { "        $_" }) -join "`n"

$datasource = @"
apiVersion: 1
datasources:
  - name: Elasticsearch logs
    uid: elasticsearch-logs
    type: elasticsearch
    access: proxy
    url: https://logs-es-http.logging.svc:9200
    basicAuth: true
    basicAuthUser: grafana
    jsonData:
      index: "filebeat-*"
      timeField: "@timestamp"
      logMessageField: message
      tlsAuthWithCACert: true
    secureJsonData:
      basicAuthPassword: "$password"
      tlsCACert: |
$caIndented
"@

$tmpFile = Join-Path $env:TEMP "elasticsearch-logs.yaml"
try {
    [IO.File]::WriteAllText($tmpFile, $datasource.Replace("`r`n", "`n"))

    kubectl create secret generic grafana-datasource-elasticsearch -n monitoring `
        --from-file="elasticsearch-logs.yaml=$tmpFile" `
        --dry-run=client -o yaml | kubectl apply -f -

    kubectl label secret grafana-datasource-elasticsearch -n monitoring grafana_datasource=1 --overwrite
}
finally {
    Remove-Item $tmpFile -ErrorAction SilentlyContinue
}

Write-Host "Done: Secret monitoring/grafana-datasource-elasticsearch (label grafana_datasource=1)"
