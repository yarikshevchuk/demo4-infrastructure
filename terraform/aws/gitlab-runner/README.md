# aws/gitlab-runner

GitLab Runner Manager (one EC2 in a private subnet) plus a Spot runner
Auto Scaling group driven by the `docker-autoscaler` executor and the
fleeting AWS plugin. The ASG sits at 0 instances and scales up per job;
gitlab-runner, not Terraform, owns its desired capacity.

State: `aws/gitlab-runner/terraform.tfstate`. Reads remote state from
`aws/network` (VPC, private subnets) and `aws/gitlab` (`gitlab_url`,
`gitlab_server_sg_id`, `gitlab_key_name`).

## Bootstrap

1. `aws/network` and `aws/gitlab` are applied, and GitLab is reachable.
2. As a GitLab admin, create a **Legacy** personal access token with the
   scopes `create_runner` and `read_api`, with a short expiry.
   - `create_runner`: `POST /user/runners`.
   - `read_api`: the provider checks the token with `GET /user` on start
     and refreshes the runner with `GET /runners/:id` on every plan.
     Without it, the plan fails with `403 insufficient_scope`.
3. Export it in your shell. Never put it in tfvars:

   ```sh
   export TF_VAR_gitlab_token='glpat-...'
   ```

4. Plan and apply:

   ```sh
   terraform init
   terraform plan -out=runner.plan
   terraform apply runner.plan && rm runner.plan
   ```

   A plan file stores input variables in plain text, so it holds the PAT.
   Delete it, and never commit it.
5. Revoke the PAT. Mint a new one for the next change to the runner.

The Manager's cloud-init takes about 2 minutes. It reads the runner token
from SSM (`/demo4/gitlab/runner-token`) at boot, so the token is never in
user_data.

## Verify

```sh
# Runner online
curl -s -H "PRIVATE-TOKEN: $TF_VAR_gitlab_token" \
  "$(terraform -chdir=../gitlab output -raw gitlab_url)/api/v4/runners/$(terraform output -raw gitlab_runner_id)" | jq .status

# While a job runs: one Spot instance in the ASG
aws ec2 describe-instances \
  --filters Name=tag:aws:autoscaling:groupName,Values=demo4-gitlab-runners Name=instance-state-name,Values=pending,running \
  --query 'Reservations[].Instances[].[InstanceId,InstanceType,InstanceLifecycle]' --output table

# About 20 min (idle_time) after the last job: back to 0
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names demo4-gitlab-runners \
  --query 'AutoScalingGroups[0].[DesiredCapacity,length(Instances)]'
```

Smoke-test job (tags `spot`; the runner also takes untagged jobs):

```yaml
spot-check:
  tags: [spot]
  image:
    name: amazon/aws-cli:latest
    entrypoint: [""]
  script:
    - aws sts get-caller-identity --query Arn --output text
    - aws ecr get-login-password --region eu-central-1 | wc -c
```

## Access and logs

The Manager has no public IP. Use the GitLab server as a jump host:

```sh
ssh-add <demo4-gitlab-server key>
ssh -A -J ubuntu@<gitlab EIP> ubuntu@$(terraform output -raw manager_private_ip)
```

- Install log: `/var/log/gitlab-manager-install.log`. The same lines are in
  `aws ec2 get-console-output --instance-id <id> --latest`.
- Runner: `sudo journalctl -u gitlab-runner`. A healthy start logs
  `plugin initialized ... version=v1.4.0`.
- Runner instances have no SSH key. The Manager pushes a temporary key to
  them through EC2 Instance Connect.

## Changing the Manager

cloud-init runs user_data only once, so the Manager is rebuilt on any
change to `templates/manager_user_data.sh.tftpl` or its inputs
(`user_data_replace_on_change`). It is stateless, so that is safe, but a
job running at that moment is lost. Apply when no pipelines are running.

New Canonical AMIs are ignored by the Manager (`ignore_changes = [ami]`).
To move it to the latest AMI on purpose:

```sh
terraform apply -replace=aws_instance.manager
```

The launch template does follow the latest AMI: each plan after a new
Canonical build adds a launch template version, and new runners use it.

If the GitLab server's Elastic IP is ever recreated (for example by
destroying `aws/gitlab`), `gitlab_url` changes: re-apply this stack and
the Manager is rebuilt with the new URL.

## Rotating the runner token

Needs a PAT with `create_runner`, `read_api` and `manage_runner` (deleting
the old runner calls `DELETE /runners/:id`).

```sh
terraform apply -replace=gitlab_user_runner.this
```

This registers a new runner, writes its token to SSM, deletes the old
runner and rebuilds the Manager (`replace_triggered_by`) so it reads the
new token.

## Destroy

Same PAT scopes as rotation. Destroy only while the ASG has no instances
(no running jobs): runner instances are scale-in protected, which can
block deleting the group.

## Known limits

- GitLab runs on plain HTTP: the PAT and the runner token cross the
  network unencrypted. HTTPS is out of scope for now.
- Every job on this runner gets the runner role through IMDS (hop limit
  2), so it can push to every repository matched by
  `ecr_repository_arns`, which by default is `demo4-*`. Narrow it once
  the ECR repository names are in CONTRACTS.md.
- Spot: if AWS reclaims an instance mid-job, the job fails. Use `retry`
  in CI for jobs that matter.
- The console log shows `SSM Agent unable to acquire credentials`. The
  Ubuntu AMI ships the SSM agent, but Session Manager is not used here.
  This is harmless.
