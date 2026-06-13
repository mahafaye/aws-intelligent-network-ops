output "firewall_policy_arn" { value = aws_networkfirewall_firewall_policy.main.arn }
output "firewall_arn" { value = "arn:aws:network-firewall:us-east-1:${var.vpc_id}:firewall/${var.project_name}" }
output "ml_blocked_ips_arn" { value = aws_networkfirewall_rule_group.ml_blocked_ips.arn }
