# Classic Network Firewall built 100% with Terraform (Modules 8, 10 and 14).
# Only created when enable_classic_firewall = true.
# COST: $0.395 per hour per AZ while it exists. Turn it off with:
#   terraform apply -var enable_classic_firewall=false

resource "aws_networkfirewall_rule_group" "classic" {
  count    = var.enable_classic_firewall ? 1 : 0
  name     = "nfw-lab-classic-suricata"
  type     = "STATEFUL"
  capacity = 100
  rules    = file("${path.module}/${var.classic_suricata_rules_file}")
}

resource "aws_networkfirewall_firewall_policy" "classic" {
  count = var.enable_classic_firewall ? 1 : 0
  name  = "nfw-lab-classic-policy"

  firewall_policy {
    # Stateless engine: send every packet to the stateful (Suricata) engine.
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]

    # Stateful engine: default "action order" (pass -> drop -> reject -> alert).
    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.classic[0].arn
    }

    # Optional HOME_NET override (Module 15). Not set = the firewall's VPC CIDR.
    dynamic "policy_variables" {
      for_each = length(var.classic_home_net) > 0 ? [1] : []
      content {
        rule_variables {
          key = "HOME_NET"
          ip_set {
            definition = var.classic_home_net
          }
        }
      }
    }
  }
}

resource "aws_networkfirewall_firewall" "classic" {
  count               = var.enable_classic_firewall ? 1 : 0
  name                = "nfw-lab-classic"
  firewall_policy_arn = aws_networkfirewall_firewall_policy.classic[0].arn
  vpc_id              = aws_vpc.lab.id
  delete_protection   = false # lab only: lets terraform destroy remove it

  dynamic "subnet_mapping" {
    for_each = aws_subnet.firewall
    content {
      subnet_id = subnet_mapping.value.id
    }
  }
}

# ---------------- Logging (Module 10) ----------------

resource "aws_cloudwatch_log_group" "alert" {
  count             = var.enable_classic_firewall && var.enable_logging ? 1 : 0
  name              = "/nfw-course/classic/alert"
  retention_in_days = 1
}

resource "aws_cloudwatch_log_group" "flow" {
  count             = var.enable_classic_firewall && var.enable_logging ? 1 : 0
  name              = "/nfw-course/classic/flow"
  retention_in_days = 1
}

resource "aws_networkfirewall_logging_configuration" "classic" {
  count        = var.enable_classic_firewall && var.enable_logging ? 1 : 0
  firewall_arn = aws_networkfirewall_firewall.classic[0].arn

  logging_configuration {
    log_destination_config {
      log_destination      = { logGroup = aws_cloudwatch_log_group.alert[0].name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }
    log_destination_config {
      log_destination      = { logGroup = aws_cloudwatch_log_group.flow[0].name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "FLOW"
    }
  }
}
