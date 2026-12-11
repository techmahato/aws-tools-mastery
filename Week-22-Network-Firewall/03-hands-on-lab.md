# AWS Network Firewall: All Labs (index)

> Run every lab in **AWS CloudShell** (us-east-1) with the lab kit in `~/lab` (setup: [Module 0](modules/M00-setup-and-cost-safety.md)).
> **Golden rule:** a firewall bills **$0.395/hour per AZ** from the moment it exists. Finish each lab in one sitting, run its cleanup, then `./nfw-cost-check.sh`.

| Lab | Module | What you do | Cost (approx.) | Builds with | Cleanup command |
|---|---|---|---|---|---|
| 0 | [M00](modules/M00-setup-and-cost-safety.md) | Budget alert, CloudShell, Terraform, lab kit | free | console + CLI | n/a |
| VPC | [M02](modules/M02-vpc-networking-for-firewalls.md) | Lab VPC, subnets, routes, test instance | free tier | Terraform `base` | `terraform destroy` (end of course) |
| 1 | [M04](modules/M04-how-it-works-first-firewall.md) | First NG firewall, block a domain | ~$1 | `nfw-ng-up.sh lab01` | `nfw-ng-down.sh lab01` |
| 2 | [M05](modules/M05-firewalls-and-endpoints.md) | Protections, only-new-flows, flow capture | ~$1 | `nfw-ng-up.sh lab02` | `nfw-ng-down.sh lab02` |
| 3 | [M06](modules/M06-firewall-policies.md) | Monitor vs enforce, default actions | ~$1 | `nfw-ng-up.sh` + `nfw-ng-set.sh` | `nfw-ng-down.sh lab03` |
| 4 | [M07](modules/M07-ng-rule-groups.md) | Domain allowlist + IPS rules | ~$1 | `nfw-ng-up.sh lab04` | `nfw-ng-down.sh lab04` |
| 5 | [M08](modules/M08-classic-rules-and-suricata.md) | Classic firewall, Suricata rules | ~$0.60 | Terraform `classic.tf` | `terraform apply -var enable_classic_firewall=false` |
| 6 | [M09](modules/M09-managed-rule-groups.md) | AWS managed threat rules | ~$1 | `MANAGED=... nfw-ng-up.sh lab06` | `nfw-ng-down.sh lab06` |
| 7 | [M10](modules/M10-logging-and-monitoring.md) | Logs, Logs Insights, alarm, CloudTrail | ~$1.50 | `nfw-ng-up.sh lab07` | delete alarm + `nfw-ng-down.sh lab07` |
| 8 | [M11](modules/M11-tls-inspection.md) | Outbound TLS inspection | ~$1-2 | console | see module (delete TLS config, cert, key) |
| 9 | [M12](modules/M12-production-architectures.md) | 2 AZs, asymmetric routing break-and-fix | ~$2-3 | `nfw-ng-up.sh lab09` | `nfw-ng-down.sh lab09` + `az_count=1` |
| opt. | [M13](modules/M13-newer-features.md) | NAT/Proxy, Automated Internet Firewall, resolved IP | varies | guide steps | guide Step 5 |
| 10 | [M14](modules/M14-security-iam-iac.md) | Rule-author IAM role, drift | ~$1 | Terraform `base` + `iam-rule-author` | `terraform destroy` (iam) + classic off |
| 11 | [M15](modules/M15-troubleshooting-operations.md) | Five break-and-fix exercises | ~$1-1.50 | `nfw-lab11-break.sh` | classic off |
| Capstone | [M16](modules/M16-capstone-interview-prep.md) | Secure egress for a 3-tier app (2 AZs) | ~$3 | `nfw-ng-up.sh capstone` | delete alarm + `nfw-ng-down.sh capstone` |

After **every** lab:

```bash
cd ~/lab/scripts && ./nfw-cost-check.sh      # all tables empty = nothing from the course is billing
```
