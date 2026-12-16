# CinemaBooking DR Kit

Prepared for a **separate, non-production DR environment** in GCP.

## Known project values

- GCP project: `uats-005-infra`
- Region / zone: `europe-central2` / `europe-central2-a`
- Production GKE: `uats-005-gke` (never targeted by this kit)
- DR GKE: `uats-005-dr-test`
- Velero bucket: `uats-005-infra-velero-backups`
- Latest known backup: `velero-daily-app-20261213030024`
- App namespace in source backup: `app`
- Production app image last observed: `513002790318.dkr.ecr.eu-central-1.amazonaws.com/demo4-cinema-booking:d780a56f`

## Safety model

1. Terraform creates a **new VPC, subnet, GKE cluster, dedicated node identity and Velero identity**.
2. Terraform state uses a new GCS object key: `dr-test/terraform.tfstate`.
3. Velero is configured for read-only access to the existing backup bucket.
4. Restore is restricted to the `app` namespace and excludes Secrets and Deployments.
5. The restored app is not started automatically. A separate deployment step requires an explicitly supplied DR database endpoint and credentials.
6. No command targets, patches, scales, or deletes resources in the production cluster.

This is a DR **starter implementation**, not a claim that every production dependency is captured. The backup described in the project notes contains Kubernetes resources from `app` and `gateway`; it is not a full cluster, database, monitoring, or network backup.

## Folder structure

- `terraform/`: isolated DR network, GKE, Workload Identity and Velero bucket read access.
- `config/dr.env.example`: values to review before applying.
- `scripts/`: PowerShell preflight, Terraform, Velero, validation and timing scripts.
- `k8s/`: optional DR-only app deployment template and monitoring starter.

## Prerequisites

Install and authenticate:
- Google Cloud CLI (`gcloud`)
- Terraform >= 1.5
- `kubectl`
- Helm 3
- Velero CLI compatible with the Velero server version (install separately)
- AWS CLI only if the image must be pulled from ECR

Authenticate with the intended GCP account:
```powershell
gcloud auth login
gcloud config set project uats-005-infra
gcloud auth application-default login
```

Check account:
```powershell
gcloud auth list
gcloud config list
```

## Before Terraform

1. Copy `config/dr.env.example` to `config/dr.env`.
2. Review all values, especially `DR_STATE_BUCKET`. The existing state bucket is known, but the dedicated DR state key must be new.
3. Ensure the GCS state bucket exists and your identity can create/read objects.
4. Ensure the account has permissions to create Compute networks, GKE, service accounts and IAM bindings.
5. Ensure the required APIs are enabled.
6. Run `scripts/00-preflight.ps1`.
7. Run `scripts/10-terraform-plan.ps1` and inspect the plan. Do not apply until the plan contains only `dr-*` resources and the `uats-005-dr-test` cluster.

## Execution sequence

```powershell
Copy-Item .\config\dr.env.example .\config\dr.env
.\scripts\00-preflight.ps1
.\scripts\10-terraform-plan.ps1
# Inspect terraform\plan.out carefully.
.\scripts\11-terraform-apply.ps1
.\scripts\20-connect-cluster.ps1
.\scripts\30-install-velero.ps1
.\scripts\31-check-backups.ps1
.\scripts\32-restore-app-safe.ps1
```

The safe restore imports non-secret app configuration and service resources only. It deliberately does not restore Secrets or Deployments. This avoids accidentally starting pods with production DB credentials or changing production data.

After reviewing the original app chart/source and identifying its required Secret keys:
1. Create a **separate DR database** from a verified SQL dump.
2. Create a DR-only Kubernetes Secret in namespace `app`.
3. Deploy the application using the team's Helm chart or a reviewed DR manifest.
4. Create a DR-only ingress / Gateway route and validate the endpoint.

## Database restore

The existing SQL dump was not yet proven valid. Before using it:
- verify gzip integrity;
- inspect the dump header / SQL format;
- confirm the export completed successfully from the CronJob logs;
- create a separate DR database/cluster;
- restore only into that DR target.

Do not put DB passwords in Git, `.tfvars`, shell history, chat, or this kit. Use Secret Manager or secure environment variables.

## Terraform state

The backend is configured as:
- bucket: `demo4-cinemabooking-tfstate-gcp`
- prefix: `dr-test/terraform`

This is a new state path and does not reuse any production state key. Terraform state may contain sensitive values; do not print or commit it.

## RTO / RPO

The exercise start time from the prior session was recorded as `2026-12-13 13:32:02 +02:00`. `scripts/90-start-timer.ps1` can start a new measured run if repeating the exercise. The final RTO is measured only when the DR application endpoint passes validation. RPO requires checking the data timestamp in the restored database; backup filename time alone is not sufficient.

## Important unknowns to resolve before app cutover

- Whether the image tag `d780a56f` still exists and AWS ECR access works.
- The exact application Helm chart / values and Secret key names.
- A separate DR AlloyDB target and restore permissions.
- The production app's exact Service port and readiness URL.
- Whether the Velero bucket IAM policy permits object reads by the DR Velero identity.
- Whether the backup's resource list includes the Service and ConfigMaps needed by the app.
