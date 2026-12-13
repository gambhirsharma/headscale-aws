output "server_url" {
  description = "Pass this to tailscale up --login-server."
  value       = "https://${var.domain_name}"
}

output "public_ip" {
  description = "Elastic IP of the Headscale server."
  value       = aws_eip.headscale.public_ip
}

output "instance_id" {
  description = "EC2 instance ID."
  value       = aws_instance.headscale.id
}

output "data_volume_id" {
  description = "EBS volume holding /var/lib/headscale."
  value       = aws_ebs_volume.data.id
}

output "ssm_session_command" {
  description = "Open a root shell on the server without SSH."
  value       = "aws ssm start-session --region ${var.aws_region} --target ${aws_instance.headscale.id}"
}
