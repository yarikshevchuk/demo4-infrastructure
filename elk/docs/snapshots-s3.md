# Backups: Elasticsearch snapshots to AWS S3 (KAN-39)

**Status:** IAM user `uats-005-ilaria-snapshots-user` with policy `elk-snapshots_bucket` created by the AWS owner.

Flow: AWS keys → Kubernetes Secret → ES keystore (ECK `secureSettings`) → S3 snapshot repository
→ nightly SLM policy → restore test.

## AWS side (requested from the AWS owner)

**Bucket** (example name `uats-005-elk-snapshots`, region `eu-central-1`):
- Block all public access: on
- Encryption: SSE-S3
- Versioning: off
- **No lifecycle rules** — Elasticsearch manages deletion; external deletion corrupts the repository

**IAM user** `elk-snapshots`, programmatic access only, policy limited to this bucket:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetBucketLocation", "s3:ListBucketMultipartUploads", "s3:ListBucketVersions"],
      "Resource": "arn:aws:s3:::uats-005-elk-snapshots"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"],
      "Resource": "arn:aws:s3:::uats-005-elk-snapshots/*"
    }
  ]
}
```

## 1. Region

`s3.client.default.region` in `manifests/10-elasticsearch.yaml` must match the bucket region.

## 2. Credentials

Enter the keys with `Read-Host` so they never appear in the PowerShell history or in any file:
```powershell
$ak = Read-Host "AWS access key"
$sk = Read-Host "AWS secret key"
kubectl create secret generic es-s3-credentials -n logging `
  --from-literal=s3.client.default.access_key=$ak `
  --from-literal=s3.client.default.secret_key=$sk
Remove-Variable ak, sk
```
Then uncomment `secureSettings` in `manifests/10-elasticsearch.yaml` and apply it.

## 3. Repository (Kibana Dev Tools)

```
PUT _snapshot/s3-backups
{
  "type": "s3",
  "settings": {
    "bucket": "uats-005-elk-snapshots",
    "base_path": "elk"
  }
}

POST _snapshot/s3-backups/_verify
```

## 4. Nightly snapshots (SLM)

```
PUT _slm/policy/nightly-snapshots
{
  "schedule": "0 30 1 * * ?",
  "name": "<logs-snap-{now/d}>",
  "repository": "s3-backups",
  "config": {
    "indices": ["filebeat-*"],
    "include_global_state": false
  },
  "retention": {
    "expire_after": "30d",
    "min_count": 5,
    "max_count": 50
  }
}
```
Schedule is UTC: 01:30 UTC = 03:30 Kyiv.

## 5. First snapshot now

```
POST _slm/policy/nightly-snapshots/_execute
GET _cat/snapshots/s3-backups?v
```

## 6. Restore test (under a new name, live data untouched)

```
POST _snapshot/s3-backups/<SNAPSHOT_ID>/_restore
{
  "indices": "filebeat-*",
  "include_global_state": false,
  "rename_pattern": "(.+)",
  "rename_replacement": "restored-$1"
}

GET filebeat-*/_count
GET restored-filebeat-*/_count

DELETE _data_stream/restored-filebeat-*
```

## 7. Then

Enable `wait_for_snapshot` in the ILM policy (`ilm.md`).
