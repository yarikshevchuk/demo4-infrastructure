# Log retention (ILM)

Filebeat writes to the data stream `filebeat-<version>` and uses the ILM policy `filebeat`.
We overwrite that policy with our own rules.

- **hot:** rollover to a new backing index every day or when a primary shard reaches 1 GB
- **delete:** remove an index 7 days after its rollover (older logs stay in S3 snapshots for 30 days)

Run in **Kibana → Management → Dev Tools**.

## Create / update the policy

```
PUT _ilm/policy/filebeat
{
  "policy": {
    "phases": {
      "hot": {
        "actions": {
          "rollover": {
            "max_age": "1d",
            "max_primary_shard_size": "1gb"
          }
        }
      },
      "delete": {
        "min_age": "7d",
        "actions": {
          "delete": {}
        }
      }
    }
  }
}
```

## Verify

```
GET _ilm/policy/filebeat
GET _data_stream/filebeat-*
GET filebeat-*/_ilm/explain
GET _cat/indices/.ds-filebeat-*?v&s=index
```
- `_data_stream` shows `"ilm_policy": "filebeat"`
- `_ilm/explain` shows the phase and age of each backing index, and any `ERROR` step

## Manual rollover (demo)

```
POST filebeat-9.5.0/_rollover
GET _cat/indices/.ds-filebeat-*?v&s=index
```
A new backing index `...-000002` appears and new events go there.

## After S3 snapshots are configured

Make ILM wait for a fresh snapshot before deleting an index. Apply **only after** the SLM policy
`nightly-snapshots` exists (see `snapshots-s3.md`), otherwise the delete step fails.

```
PUT _ilm/policy/filebeat
{
  "policy": {
    "phases": {
      "hot": {
        "actions": {
          "rollover": {
            "max_age": "1d",
            "max_primary_shard_size": "1gb"
          }
        }
      },
      "delete": {
        "min_age": "7d",
        "actions": {
          "wait_for_snapshot": {
            "policy": "nightly-snapshots"
          },
          "delete": {}
        }
      }
    }
  }
}
```
