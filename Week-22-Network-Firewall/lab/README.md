# Lab kit: AWS Network Firewall course

Upload this `lab` folder to **AWS CloudShell** as `lab.zip` and unzip it to `~/lab` (steps in Module 0). Then `chmod +x ~/lab/scripts/*.sh`.

| Folder | What's inside |
|---|---|
| `terraform/base/` | Lab VPC (1 or 2 AZs), firewall + protected subnets, route tables incl. IGW edge, test instances (SSM, no SSH), optional Classic firewall (`classic.tf`) |
| `terraform/iam-rule-author/` | Lab 10: least-privilege "rule author" role |
| `scripts/` | `nfw-ng-up.sh`, `nfw-ng-set.sh`, `nfw-ng-rules.sh`, `nfw-ng-down.sh` (Next Generation firewalls via AWS CLI), `nfw-lab11-break.sh` (Lab 11), `nfw-cost-check.sh` (run after every lab) |
| `rules/` | Rule files used by the labs (`.rules` = Suricata-style text, `.json` = domain lists) |

Safety:
- No account IDs, keys or passwords are stored in any file. Scripts look up the account at run time.
- Everything is tagged `Project=nfw-course`. Log groups use 1-day retention.
- Firewalls are created **without** delete protection so cleanup is easy (in production: turn it on).
- Not tested end-to-end by the author tool: Terraform files and Next Generation CLI flags were checked against the developer guide, not run. If a command fails, read the error, check `aws network-firewall <command> help`, and note the fix in `../notes.md`.
