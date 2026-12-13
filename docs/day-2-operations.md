# Headscale on AWS: day 2 operations

Because state lives on its own volume, most maintenance comes down to two steps: change a variable, run `terraform apply`. Expect 2–3 minutes of control-plane downtime for each replacement. Existing peer-to-peer WireGuard tunnels keep working while the control plane is down. Only new logins and network changes wait.

## Upgrading Headscale

1. Read the [release notes](https://github.com/juanfont/headscale/releases). Headscale migrates its database on startup, and you cannot downgrade.
2. Take a snapshot first:

   ```bash
   aws ec2 create-snapshot --volume-id "$(terraform output -raw data_volume_id)" \
     --description "pre-upgrade $(date +%F)"
   ```
3. Set `headscale_version` in `terraform.tfvars`, then run `terraform apply`. The user data changes, so Terraform replaces the instance and reattaches the volume.

Newer Headscale releases often need newer Tailscale clients. Upgrade the clients too.

## Patching the OS

Ubuntu installs security updates every day through `unattended-upgrades`, which is on by default. To move to a fresh AMI, run:

```bash
terraform apply -replace=aws_instance.headscale
```

## Restoring from a snapshot

1. Create a volume from the snapshot, in the same AZ as the subnet:

   ```bash
   aws ec2 create-volume --snapshot-id snap-0abc... --availability-zone eu-central-1a \
     --volume-type gp3 --encrypted \
     --tag-specifications 'ResourceType=volume,Tags=[{Key=Name,Value=headscale-data},{Key=Snapshot,Value=headscale-data}]'
   ```
2. Point Terraform at the new volume:

   ```bash
   terraform state rm aws_ebs_volume.data
   terraform import aws_ebs_volume.data vol-0new...
   ```
3. Run `terraform apply`. The volume ID changes, which changes the user data, so the instance is replaced and boots on the restored data. Delete the old volume once you are happy.

## Access control with grants

With no policy loaded, every node can reach every other node. Headscale supports Tailscale's policy format, and the docs recommend **grants** over the older ACLs. In Headscale policies, users are written with a trailing `@`.

```json
// policy.hujson
{
  "groups": {
    "group:admins": ["alice@"]
  },
  "tagOwners": {
    "tag:aws-router": ["group:admins"],
    "tag:web": ["group:admins"]
  },
  "grants": [
    { "src": ["group:admins"], "dst": ["*"], "ip": ["*"] },
    { "src": ["autogroup:member"], "dst": ["tag:web"], "ip": ["80", "443"] }
  ],
  "autoApprovers": {
    "routes": { "10.0.0.0/16": ["tag:aws-router"] }
  }
}
```

The policy lives in the database, so you apply it without a redeploy:

```bash
sudo headscale policy check -f policy.hujson
sudo headscale policy set -f policy.hujson
```

## Reaching private VPC resources through a subnet router

Here the tailnet pays off on AWS. You can reach RDS, ElastiCache or private EC2 from your laptop without a bastion host or a public endpoint. Run a small instance (a `t4g.nano` is enough) in the VPC you want to reach, install Tailscale on it, and advertise the VPC CIDR:

```bash
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-tailscale.conf
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf
sudo tailscale up --login-server https://headscale.example.com --authkey <KEY> \
  --advertise-routes=10.0.0.0/16 --advertise-tags=tag:aws-router
```

The `autoApprovers` block in the policy above approves the route. Without it, approve it by hand:

```bash
sudo headscale nodes list-routes
sudo headscale nodes approve-routes --identifier <NODE_ID> --routes 10.0.0.0/16
```

Linux clients must opt in with `tailscale set --accept-routes`. Tailscale SNATs subnet traffic by default, so you do not need to turn off the EC2 source/destination check. The same instance can serve as an exit node with `--advertise-exit-node`.

## Monitoring and logs

- **Logs:** `journalctl -u headscale -f` and `journalctl -u caddy -f`.
- **Metrics:** Prometheus metrics are at `http://127.0.0.1:9090/metrics` on the instance. Scrape them over the tailnet, or ship them to CloudWatch with the CloudWatch agent.
- **Uptime:** a Route 53 health check on `https://<domain>/health`, wired to an SNS email alarm, warns you before your users notice.

## Hardening checklist

- [ ] Add an OIDC provider (Google, Entra ID, Keycloak, Authentik) under `oidc:` so people sign in with SSO instead of pre-auth keys. Put the client secret in SSM Parameter Store and read it with `client_secret_path`.
- [ ] Set `node.expiry: 180d` so personal devices must log in again, as Tailscale SaaS does.
- [ ] Write a grants policy (above) instead of the allow-all default.
- [ ] Move Terraform state to the S3 backend with `use_lockfile = true`.
- [ ] Add IPv6 (a dual-stack VPC plus an AAAA record). Headscale recommends dual-stack.
- [ ] Copy snapshots to a second region with AWS Backup if the tailnet is business-critical.
- [ ] Set an AWS Budgets alert on the account.
- [ ] Optional web UI: [Headplane](https://github.com/tale/headplane) is a community-built admin UI for Headscale. Expose it only on the tailnet.
