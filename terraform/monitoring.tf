# Host-level failures (StatusCheckFailed_System) are handled by the
# instance's auto_recovery setting. This alarm covers the guest OS: if the
# instance stops answering its own status check, reboot it.
resource "aws_cloudwatch_metric_alarm" "instance_check" {
  alarm_name          = "${var.name}-instance-status-check"
  alarm_description   = "Reboot ${var.name} when the instance status check fails"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  dimensions = {
    InstanceId = aws_instance.headscale.id
  }

  alarm_actions = ["arn:${data.aws_partition.current.partition}:automate:${var.aws_region}:ec2:reboot"]
}
