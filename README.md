# Headscale on AWS (Terraform)

Self-hosted [Headscale](https://github.com/juanfont/headscale) control plane for Tailscale clients on AWS:
one Graviton EC2 instance running Headscale behind Caddy (automatic Let's Encrypt TLS), an embedded
DERP relay with STUN, state on a separate encrypted EBS volume with daily DLM snapshots, and admin
access through SSM Session Manager (no SSH). About $20/month on-demand in eu-central-1 (November 2026).

## Requirements

- Terraform 1.10 or newer
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) with the
  [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html),
  used to open a shell on the server
- AWS credentials that can create VPC, EC2, Elastic IP, EBS, DLM, Route 53, CloudWatch and IAM resources
- A Route 53 public hosted zone for the domain you want to use

## Quick start

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # set hosted_zone_name, domain_name, acme_email
terraform init
terraform apply
```

The server installs itself on first boot, so give it a few minutes after `apply` finishes. Wait until
the health check answers:

```bash
until curl -fsS https://headscale.example.com/health; do sleep 10; done
```

If it never does, look at `/var/log/headscale-bootstrap.log` on the server. Then open a shell on it
and create a user and a key:

```bash
$(terraform output -raw ssm_session_command)

# on the server
sudo headscale users create alice
sudo headscale preauthkeys create --user 1 --reusable --expiration 24h
```

Then on a client:

```bash
sudo tailscale up --login-server https://headscale.example.com --authkey <KEY>
```

## Layout

| File | Purpose |
| --- | --- |
| `terraform/network.tf` | VPC, internet gateway, public subnet |
| `terraform/security.tf` | Security group: 80/tcp, 443/tcp, 3478/udp |
| `terraform/iam.tf` | Instance role for SSM |
| `terraform/compute.tf` | EC2, Elastic IP, EBS data volume (`prevent_destroy`) |
| `terraform/dns.tf` | Route 53 A record |
| `terraform/backup.tf` | DLM daily snapshots |
| `terraform/monitoring.tf` | CloudWatch auto-reboot alarm |
| `terraform/templates/` | Bootstrap script, Headscale config, Caddyfile |
| `docs/day-2-operations.md` | Upgrades, restores, access policy, subnet routers |

Changing a variable that affects the bootstrap (e.g. `headscale_version`) replaces the instance;
the data volume is reattached, so nodes, keys and policies are kept.

Upgrades, restores, access policies and subnet routers are covered in
[docs/day-2-operations.md](docs/day-2-operations.md).

## State

By default Terraform keeps state on your machine. For anything beyond a test, use the S3 backend
commented out in `terraform/versions.tf` and keep `terraform.tfstate` and `terraform.tfvars` out of
version control (the included `.gitignore` does this).

## Teardown

`terraform destroy` fails on purpose at first: the data volume has `prevent_destroy` set so it cannot
be deleted by accident. To remove everything, take the volume out of Terraform's state, destroy the
rest, then delete the volume yourself. **This permanently deletes your nodes, keys and policies.**

```bash
export AWS_REGION=eu-central-1   # the region you deployed to
VOLUME_ID=$(terraform output -raw data_volume_id)

terraform state rm aws_ebs_volume.data
terraform destroy
aws ec2 delete-volume --volume-id "$VOLUME_ID"
```

The daily snapshots are not deleted either, and they keep costing money. List them, then delete the
ones you don't need:

```bash
aws ec2 describe-snapshots --owner-ids self --filters "Name=volume-id,Values=$VOLUME_ID" \
  --query 'Snapshots[].[SnapshotId,StartTime]' --output table
aws ec2 delete-snapshot --snapshot-id snap-0abc...
```

## License

[MIT-0](LICENSE). Use the code for anything, with no attribution required.
