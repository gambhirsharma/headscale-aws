variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "eu-central-1"
}

variable "name" {
  description = "Name prefix for every resource."
  type        = string
  default     = "headscale"
}

variable "hosted_zone_name" {
  description = "Existing public Route 53 hosted zone, e.g. example.com."
  type        = string
}

variable "domain_name" {
  description = "FQDN clients use to reach Headscale, e.g. headscale.example.com. Must be inside hosted_zone_name."
  type        = string
}

variable "acme_email" {
  description = "Email address Let's Encrypt uses for certificate expiry notices."
  type        = string
}

variable "headscale_version" {
  description = "Headscale release to install, without the leading v."
  type        = string
  default     = "0.29.7"
}

variable "architecture" {
  description = "CPU architecture. Must match instance_type: arm64 for Graviton (t4g), amd64 for x86 (t3)."
  type        = string
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "amd64"], var.architecture)
    error_message = "architecture must be arm64 or amd64."
  }
}

variable "instance_type" {
  description = "EC2 instance type. t4g.small handles hundreds of nodes; t4g.micro is fine for a homelab."
  type        = string
  default     = "t4g.small"
}

variable "ubuntu_release" {
  description = "Ubuntu LTS release for the AMI lookup."
  type        = string
  default     = "24.04"
}

variable "vpc_cidr" {
  description = "CIDR block for the dedicated VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "data_volume_size" {
  description = "Size in GiB of the EBS volume that holds /var/lib/headscale."
  type        = number
  default     = 10
}

variable "snapshot_retention_count" {
  description = "How many daily snapshots of the data volume to keep."
  type        = number
  default     = 14
}

variable "magic_dns_base_domain" {
  description = "Base domain for MagicDNS names (host.<base>). Must differ from domain_name."
  type        = string
  default     = "tailnet.internal"
}

variable "dns_nameservers" {
  description = "Upstream DNS resolvers pushed to clients."
  type        = list(string)
  default     = ["1.1.1.1", "1.0.0.1"]
}

variable "use_tailscale_derp" {
  description = "Also offer Tailscale's public DERP relays as fallbacks next to your own."
  type        = bool
  default     = true
}
