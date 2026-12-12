# demo4 / CinemaBooking: Shared Contracts

Single source of truth for values that more than one person depends on.
**Change a value only through an MR**, and tag everyone whose part uses it.

`TBD` = not decided yet; the owner in brackets fills it in.

---

## 1. Team and ownership

| Person   | Area                                                    | Terraform folder(s)                                  |
| -------- | ------------------------------------------------------- | ---------------------------------------------------- |
| Yuliana  | GKE + application, GCP project owner, integration       | `terraform/gcp/gke`                                |
| Yaroslav | Cross-cloud network (VPCs, VPN, firewall)               | `terraform/aws/network`, `terraform/gcp/network` |
| Arsen    | GitLab server, GitLab Manager, Spot runner ASG          | `terraform/aws/gitlab`, `terraform/aws/gitlab-runner` |
| Angelina | CI/CD: ECR, `.gitlab-ci.yml`, GitLab → GCP auth      | `terraform/aws/ecr`                                |
| Arseniy  | AlloyDB, backups, DB secrets                            | `terraform/gcp/alloydb`                            |
| Diana    | Monitoring: Prometheus, Grafana, alerts, external check | `terraform/gcp/monitoring`                         |
| Ilariia  | Logging: ELK (ECK), log shippers, snapshots to S3       | `terraform/gcp/logging`                            |

Folders other than `network` are proposals; owners confirm or rename.

---

## 2. Clouds and regions

|                   | AWS                                           | GCP                                                     |
| ----------------- | --------------------------------------------- | ------------------------------------------------------- |
| Account / project | `513002790318`                              | `uats-005-infra`                                      |
| Region            | `eu-central-1` (Frankfurt)                  | `europe-central2` (Warsaw)                            |
| Zones             | `eu-central-1a`, `eu-central-1b`          | regional subnet; GKE node zones: TBD (Yuliana)          |
| Access            | Per-person IAM role, assumed from own account | Per-person IAM roles on the project, granted by Yuliana |

---

## 3. Naming, tags and labels

- Resource name prefix: `demo4-`
- **AWS tags** (via provider `default_tags`): `Project = demo4-cinemabooking`, `Owner = <name>`, `ManagedBy = Terraform`
- **GCP labels** (via provider `default_labels`, lowercase only): `project = demo4-cinemabooking`, `owner = <name>`, `managed-by = terraform`
- Test instances: name starts with `demo4-test` 

---

## 4. Network ranges

| Range                                 | CIDR                                                             | Owner              |
| ------------------------------------- | ---------------------------------------------------------------- | ------------------ |
| AWS VPC                               | `10.10.0.0/16`                                                 | Yaroslav           |
| AWS private subnets (runners)         | `10.10.0.0/24` (1a), `10.10.1.0/24` (1b)                     | Yaroslav           |
| AWS public subnets (NAT, GitLab)      | `10.10.100.0/24` (1a), `10.10.101.0/24` (1b)                 | Yaroslav           |
| GCP GKE subnet (nodes)                | `10.20.0.0/20`                                                 | Yaroslav           |
| GKE pods (secondary)                  | `10.24.0.0/14`                                                 | Yaroslav           |
| GKE services (secondary)              | `10.28.0.0/20`                                                 | Yaroslav           |
| GKE control plane                     | `172.16.0.0/28` (only if peering-based cluster, see section 8) | Yuliana / Yaroslav |
| AlloyDB Private Service Access        | `10.30.0.0/20`                                                 | Yaroslav           |
| VPN tunnel inside ranges              | 4 × `169.254.x.x/30`, TBD (Yaroslav)                          | Yaroslav           |

**Runner source range** (for GCP firewall and GKE authorized networks): `10.10.0.0/24`, `10.10.1.0/24`.

Do not create anything that overlaps these ranges.

---

## 5. BGP / VPN

| Side | Component                               | ASN       |
| ---- | --------------------------------------- | --------- |
| AWS  | Virtual Private Gateway                 | `64512` |
| GCP  | VPN Cloud Router (`demo4-vpn-router`) | `64513` |

- AWS Customer Gateways must use `bgp_asn = 64513`.
- GCP Cloud Router advertises: all subnets + GKE control-plane range.
- AWS private route tables receive GCP routes via VGW route propagation.

---

## 6. Terraform state

| Cloud | Bucket                                       | Locking                             |
| ----- | -------------------------------------------- | ----------------------------------- |
| AWS   | `demo4-cinemabooking-tfstate-eu-central-1` | S3 native (`use_lockfile = true`) |
| GCP   | `demo4-cinemabooking-tfstate-gcp`          | GCS built-in                        |

| Block       | Key / prefix                                                                   | Owner    |
| ----------- | ------------------------------------------------------------------------------ | -------- |
| AWS network | `aws/network/terraform.tfstate`                                              | Yaroslav |
| GCP network | `demo4/gcp/network`                                                          | Yaroslav |
| Others      | `aws/<folder>/terraform.tfstate` or `demo4/gcp/<folder>`, TBD (each owner) | —       |

- One state per block; never `terraform apply` someone else's folder.
- Share values only through `outputs` + `terraform_remote_state`.
- Terraform `>= 1.10`, AWS provider `~> 6.0`, Google provider `~> 7.0`.

---

## 7. Network outputs

**`aws/network`**: `vpc_id`, `vpc_cidr`, `public_subnet_ids`, `private_subnet_ids`, `nat_public_ips`, `vpn_gateway_id`

**`gcp/network`**: `network_id`, `network_name`, `subnet_id`, `subnet_name`, `pods_range_name`, `services_range_name`, `nat_name`, `psa_range_name`, `ha_vpn_gateway_id`, `ha_vpn_gateway_ips`, `vpn_router_name`

Example (GKE reading GCP network):

```hcl
data "terraform_remote_state" "network" {
  backend = "gcs"
  config = {
    bucket = "demo4-cinemabooking-tfstate-gcp"
    prefix = "demo4/gcp/network"
  }
}
```

---

## 8. Kubernetes

| Item                        | Value                                                                     | Owner   |
| --------------------------- | ------------------------------------------------------------------------- | ------- |
| Cluster name                | TBD                                                                       | Yuliana |
| Control-plane endpoint type | TBD: PSC-based (IP from GKE subnet) or peering-based (`172.16.0.0/28`)  | Yuliana |
| Private endpoint IP         | TBD                                                                       | Yuliana |
| Authorized networks         | runner source range (section 4)                                           | Yuliana |
| Namespaces                  | `app`, `monitoring`, `logging`                                      | all     |
| Common labels on workloads  | `app.kubernetes.io/name`, `app.kubernetes.io/part-of = cinemabooking` | all     |

---

## 9. CI/CD and registries

| Item                     | Value                                                    | Owner    |
| ------------------------ | -------------------------------------------------------- | -------- |
| GitLab URL               | `http://3.64.115.190` (Elastic IP)                       | Arsen    |
| Runner security group(s) | `sg-04ad6a64d9c00996b` (`aws/gitlab-runner` output `runner_sg_id`); egress all (covers GKE API over VPN) | Arsen    |
| Runner IAM role (ECR)    | `arn:aws:iam::513002790318:role/demo4-gitlab-runner-role` (output `runner_role_arn`); ECR push/pull on `demo4-*` until repo names are set | Arsen    |
| ECR registry URL         | `513002790318.dkr.ecr.eu-central-1.amazonaws.com`      | Angelina |
| ECR repository name(s)   | TBD                                                      | Angelina |
| GitLab → GCP auth       | Workload Identity Federation, TBD details                | Angelina |
| ECR pull secret in GKE   | name TBD                                                 | Angelina |

---

## 10. Data and secrets

| Item                                  | Value    | Owner   |
| ------------------------------------- | -------- | ------- |
| AlloyDB cluster / instance name       | TBD      | Arseniy |
| DB connection secret (Secret Manager) | name TBD | Arseniy |
| AlloyDB backup bucket                 | TBD      | Arseniy |
| Prometheus long-term storage bucket   | TBD      | Diana   |
| ELK snapshot bucket (S3)              | TBD      | Ilariia |

Secrets are never committed. Store them in Secret Manager / GitLab CI variables and reference them by name here.
