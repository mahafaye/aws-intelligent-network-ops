resource "aws_networkfirewall_rule_group" "ml_blocked_ips" {
  capacity = 1000
  name     = "${var.project_name}-ml-blocked-ips"
  type     = "STATEFUL"

  rule_group {
    rules_source {
      rules_string = <<-RULES
        drop ip any any -> $HOME_NET any (msg:"ML auto-blocked IP"; sid:9000001; rev:1;)
      RULES
    }
    rule_variables {
      ip_sets {
        key = "HOME_NET"
        ip_set { definition = ["10.0.0.0/8"] }
      }
    }
  }
  tags = { Name = "${var.project_name}-ml-blocked-ips" }
}

resource "aws_networkfirewall_rule_group" "threat_detection" {
  capacity = 500
  name     = "${var.project_name}-threat-detection"
  type     = "STATEFUL"

  rule_group {
    rules_source {
      rules_string = <<-RULES
        alert tcp any any -> $HOME_NET 22 (msg:"SSH brute force"; flow:to_server; threshold:type threshold, track by_src, count 5, seconds 60; sid:9000002; rev:1;)
        alert tcp any any -> $HOME_NET any (msg:"Port scan detected"; flags:S; threshold:type threshold, track by_src, count 20, seconds 10; sid:9000003; rev:1;)
        drop tcp any any -> $HOME_NET 23 (msg:"Telnet blocked"; sid:9000004; rev:1;)
        alert tcp any any -> $HOME_NET 3389 (msg:"RDP attempt"; sid:9000005; rev:1;)
      RULES
    }
    rule_variables {
      ip_sets {
        key = "HOME_NET"
        ip_set { definition = ["10.0.0.0/8"] }
      }
    }
  }
  tags = { Name = "${var.project_name}-threat-detection" }
}

resource "aws_networkfirewall_firewall_policy" "main" {
  name = "${var.project_name}-policy"
  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]
    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.ml_blocked_ips.arn
    }
    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.threat_detection.arn
    }
  }
  tags = { Name = "${var.project_name}-policy" }
}

resource "aws_cloudwatch_log_group" "firewall_alerts" {
  name              = "/aws/network-firewall/${var.project_name}/alerts"
  retention_in_days = 30
  tags              = { Name = "${var.project_name}-firewall-alerts" }
}
