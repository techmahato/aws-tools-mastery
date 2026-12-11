# Lab 10 (Module 14): a least-privilege "rule author" role.
# A rule author may READ everything about Network Firewall and EDIT rule groups
# tagged Project=nfw-course. They may NOT delete firewalls, change policies,
# turn off logging or remove delete protection.
#
# No account ID is written in this file: it is looked up at run time.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project = "nfw-course"
    }
  }
}

data "aws_caller_identity" "me" {}
data "aws_partition" "current" {}

locals {
  acct   = data.aws_caller_identity.me.account_id
  part   = data.aws_partition.current.partition
  nfw    = "arn:${local.part}:network-firewall:${var.region}:${local.acct}"
  logarn = "arn:${local.part}:logs:${var.region}:${local.acct}:log-group:/nfw-course/*"
}

# Who may wear this "hat"? Any IAM identity in THIS account that is itself
# allowed sts:AssumeRole (your admin user/role is). Not the root user.
resource "aws_iam_role" "rule_author" {
  name                 = "nfw-lab-rule-author"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:${local.part}:iam::${local.acct}:root" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "rule_author" {
  name = "nfw-rule-author"
  role = aws_iam_role.rule_author.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadEverythingAboutNetworkFirewall"
        Effect   = "Allow"
        Action   = ["network-firewall:Describe*", "network-firewall:List*"]
        Resource = "*"
      },
      {
        Sid    = "EditOnlyCourseRuleGroups"
        Effect = "Allow"
        Action = ["network-firewall:UpdateRuleGroup"]
        Resource = [
          "${local.nfw}:stateful-rulegroup/*",
          "${local.nfw}:stateless-rulegroup/*",
          "${local.nfw}:firewall-rulegroup/*",
          "${local.nfw}:ips-rulegroup/*"
        ]
        Condition = {
          StringEquals = { "aws:ResourceTag/Project" = "nfw-course" }
        }
      },
      {
        Sid      = "ReadCourseLogs"
        Effect   = "Allow"
        Action   = ["logs:FilterLogEvents", "logs:GetLogEvents", "logs:DescribeLogStreams"]
        Resource = local.logarn
      },
      {
        Sid    = "NeverTheseEvenIfSomethingElseAllowsIt"
        Effect = "Deny"
        Action = [
          "network-firewall:DeleteFirewall",
          "network-firewall:DeleteFirewallPolicy",
          "network-firewall:DeleteRuleGroup",
          "network-firewall:UpdateFirewallDeleteProtection",
          "network-firewall:UpdateLoggingConfiguration",
          "network-firewall:AssociateFirewallPolicy",
          "network-firewall:DisassociateSubnets"
        ]
        Resource = "*"
      }
    ]
  })
}

output "role_arn" {
  value = aws_iam_role.rule_author.arn
}
