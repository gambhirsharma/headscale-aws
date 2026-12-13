# Latest official Canonical Ubuntu LTS AMI, published by AWS in SSM.
data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/${var.ubuntu_release}/stable/current/${var.architecture}/hvm/ebs-gp3/ami-id"
}

# Static public IPv4 address. It survives instance replacement, so DNS and
# the DERP map never change.
resource "aws_eip" "headscale" {
  domain = "vpc"

  tags = { Name = var.name }
}

# All Headscale state (SQLite DB, Noise and DERP private keys) lives on this
# volume, mounted at /var/lib/headscale. The instance itself is disposable.
resource "aws_ebs_volume" "data" {
  availability_zone = aws_subnet.public.availability_zone
  size              = var.data_volume_size
  type              = "gp3"
  encrypted         = true

  tags = {
    Name     = "${var.name}-data"
    Snapshot = "${var.name}-data" # picked up by the DLM policy in backup.tf
  }

  lifecycle {
    prevent_destroy = true
  }
}

locals {
  headscale_config = templatefile("${path.module}/templates/config.yaml.tftpl", {
    domain_name           = var.domain_name
    public_ipv4           = aws_eip.headscale.public_ip
    aws_region            = var.aws_region
    magic_dns_base_domain = var.magic_dns_base_domain
    dns_nameservers       = var.dns_nameservers
    use_tailscale_derp    = var.use_tailscale_derp
  })

  caddyfile = templatefile("${path.module}/templates/Caddyfile.tftpl", {
    domain_name = var.domain_name
    acme_email  = var.acme_email
  })

  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    headscale_version = var.headscale_version
    architecture      = var.architecture
    # NVMe devices expose the EBS volume ID (without the dash) as their serial.
    data_volume_serial = replace(aws_ebs_volume.data.id, "-", "")
    headscale_config   = base64encode(local.headscale_config)
    caddyfile          = base64encode(local.caddyfile)
  })
}

resource "aws_instance" "headscale" {
  ami                    = data.aws_ssm_parameter.ubuntu_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.headscale.id]
  iam_instance_profile   = aws_iam_instance_profile.headscale.name

  user_data                   = local.user_data
  user_data_replace_on_change = true

  # Burstable instances default to "unlimited" credits on t4g/t3. "standard"
  # caps the bill: the instance is throttled instead of charged for bursts.
  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  maintenance_options {
    auto_recovery = "default" # move to healthy hardware on host failure
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = var.name }

  lifecycle {
    # A new Ubuntu AMI should not silently replace the server on the next
    # apply. Roll it deliberately: terraform apply -replace=aws_instance.headscale
    ignore_changes = [ami]
  }
}

resource "aws_eip_association" "headscale" {
  instance_id   = aws_instance.headscale.id
  allocation_id = aws_eip.headscale.id
}

resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.headscale.id

  # Stop Headscale cleanly before the volume is pulled during a replacement.
  stop_instance_before_detaching = true
}
