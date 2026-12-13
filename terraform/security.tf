resource "aws_security_group" "headscale" {
  name        = var.name
  description = "Headscale control plane, DERP relay and STUN"
  vpc_id      = aws_vpc.this.id

  tags = { Name = var.name }
}

# HTTP: Let's Encrypt HTTP-01 challenge, captive-portal check, redirect to HTTPS.
resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.headscale.id
  description       = "HTTP (ACME challenge and redirect)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# HTTPS: Tailscale control protocol and the embedded DERP relay.
resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.headscale.id
  description       = "HTTPS (control plane and DERP)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# STUN for the embedded DERP server: helps clients find their public address.
resource "aws_vpc_security_group_ingress_rule" "stun" {
  security_group_id = aws_security_group.headscale.id
  description       = "STUN for NAT traversal"
  ip_protocol       = "udp"
  from_port         = 3478
  to_port           = 3478
  cidr_ipv4         = "0.0.0.0/0"
}

# No SSH rule: administration goes through SSM Session Manager.

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.headscale.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
