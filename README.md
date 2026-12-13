# Headscale on AWS (Terraform)

Self-hosted [Headscale](https://github.com/juanfont/headscale) control plane for Tailscale clients on AWS:
one Graviton EC2 instance running Headscale behind Caddy (automatic Let's Encrypt TLS), an embedded
DERP relay with STUN, state on a separate encrypted EBS volume with daily DLM snapshots, and admin
access through SSM Session Manager (no SSH). About $20/month on-demand in eu-central-1 (November 2026).

## Requirements

- Terraform 1.10 or newer
- AWS credentials that can create VPC, EC2, Elastic IP, EBS, DLM, Route 53, CloudWatch and IAM resources
- A Route 53 public hosted zone for the domain you want to use

## Quick start

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # set hosted_zone_name, domain_name, acme_email
terraform init
terraform apply

curl https://headscale.example.com/health
$(terraform output -raw ssm_session_command)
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

## License

[MIT-0](LICENSE). Use the code for anything, with no attribution required.
