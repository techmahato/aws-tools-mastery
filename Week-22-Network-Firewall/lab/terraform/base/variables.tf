variable "region" {
  description = "AWS Region for all labs"
  type        = string
  default     = "us-east-1"
}

variable "az_count" {
  description = "How many Availability Zones to use (1 for most labs, 2 for Module 12)"
  type        = number
  default     = 1
  validation {
    condition     = var.az_count == 1 || var.az_count == 2
    error_message = "az_count must be 1 or 2."
  }
}

variable "instance_type" {
  description = "Test instance type"
  type        = string
  default     = "t3.micro"
}

variable "firewall_endpoint_ids" {
  description = "Firewall endpoint IDs (vpce-...), one per AZ in AZ order. Empty = no firewall in the path."
  type        = list(string)
  default     = []
}

variable "enable_classic_firewall" {
  description = "Build a Classic Network Firewall with Terraform (Modules 8 and 14). COSTS MONEY while true."
  type        = bool
  default     = false
}

variable "classic_suricata_rules_file" {
  description = "Path to a Suricata rules file for the Classic stateful rule group"
  type        = string
  default     = "../../rules/lab05-classic-suricata.rules"
}

variable "enable_logging" {
  description = "Send alert and flow logs of the Classic firewall to CloudWatch Logs (1-day retention)"
  type        = bool
  default     = false
}

variable "classic_home_net" {
  description = "Override HOME_NET in the Classic policy (Module 15). Empty list = use the VPC CIDR (the default behaviour)."
  type        = list(string)
  default     = []
}
