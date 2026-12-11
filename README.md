<div align="center">

# ☁️ AWS Tools Mastery

**Learning AWS in public, one service a week: from the basics to production depth.**

Free notes, hands-on labs (Terraform + AWS CLI), cheat sheets and interview Q&A for anyone preparing for a DevOps or Cloud role.

[![CI](https://github.com/techmahato/aws-tools-mastery/actions/workflows/ci.yml/badge.svg)](https://github.com/techmahato/aws-tools-mastery/actions/workflows/ci.yml)
[![Code: MIT](https://img.shields.io/badge/code-MIT-blue.svg)](LICENSE)
[![Notes: CC BY 4.0](https://img.shields.io/badge/notes-CC%20BY%204.0-lightgrey.svg)](https://creativecommons.org/licenses/by/4.0/)
[![Last commit](https://img.shields.io/github/last-commit/techmahato/aws-tools-mastery)](https://github.com/techmahato/aws-tools-mastery/commits/main)
[![Stars](https://img.shields.io/github/stars/techmahato/aws-tools-mastery?style=social)](https://github.com/techmahato/aws-tools-mastery/stargazers)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

**Now learning:** AWS Network Firewall · **Weeks done:** 0 / 22 · **Next up:** IAM

[Progress](#progress) · [Featured course](#featured-aws-network-firewall-week-22) · [How to use](#how-to-use-this-repo) · [Cost warning](#%EF%B8%8F-cost-warning-please-read-before-running-any-lab) · [Contributing](#contributing)

</div>

---

## Why this repo exists

I'm Arvind ([Tech Mahato](https://github.com/techmahato), [techmahato.com](https://techmahato.com)), a DevOps and Cloud engineer in the making. This repo is my open notebook: every week I pick one AWS service, learn it from the basics up to production depth, write it down, and build it hands-on with the AWS CLI and Terraform.

I'm sharing it for two reasons:

1. **To show my work.** Recruiters, teams and students can see how I learn, what I've built, and how deep I go.
2. **To help others.** If you're learning AWS too, use these notes, labs and interview questions for free.

**Who it's for:** people who know the AWS basics and want production-level understanding, engineers preparing for DevOps or Cloud interviews, and anyone studying for AWS certifications.

> ⭐ **Star the repo** to follow along as a new service lands each week, and **Watch → Custom → Releases** to get notified.

### Learning with an AI mentor

I study with Claude acting as a senior AWS DevOps mentor that adapts to how I learn. The setup is open, so you can reuse it:

- [`CLAUDE.md`](CLAUDE.md): how the mentor works in this repo
- [`.claude/skills/aws-devops-mentor/SKILL.md`](.claude/skills/aws-devops-mentor/SKILL.md): the mentor's teaching rules
- [`templates/LEARNER-PROFILE.template.md`](templates/LEARNER-PROFILE.template.md): copy it to `LEARNER-PROFILE.md` (git-ignored) to make the mentor learn your style

Notes are AI-assisted and reviewed by me as I work through them.

## Progress

| Week | Service | Status | Notes |
|---|---|---|---|
| 22 | **AWS Network Firewall** | 📘 Learning (notes ready) | [Week-22-Network-Firewall](Week-22-Network-Firewall/) |
| 01 | IAM | ⏳ Planned | |
| 02 | VPC | ⏳ Planned | |
| 03 | EC2 | ⏳ Planned | |
| 04 | S3 | ⏳ Planned | |
| 05 | EBS / EFS | ⏳ Planned | |
| 06 | ELB + Auto Scaling | ⏳ Planned | |
| 07 | Route 53 | ⏳ Planned | |
| 08 | RDS | ⏳ Planned | |
| 09 | DynamoDB | ⏳ Planned | |
| 10 | Lambda | ⏳ Planned | |
| 11 | API Gateway | ⏳ Planned | |
| 12 | CloudWatch | ⏳ Planned | |
| 13 | CloudTrail | ⏳ Planned | |
| 14 | SNS / SQS | ⏳ Planned | |
| 15 | ECR / ECS | ⏳ Planned | |
| 16 | EKS | ⏳ Planned | |
| 17 | CodePipeline / CodeBuild | ⏳ Planned | |
| 18 | CloudFormation | ⏳ Planned | |
| 19 | Terraform on AWS | ⏳ Planned | |
| 20 | Secrets Manager / KMS | ⏳ Planned | |
| 21 | Cost management | ⏳ Planned | |

Full plan and reasoning: [ROADMAP.md](ROADMAP.md). Week 22 came first because I wanted to start with it.

## Featured: AWS Network Firewall (Week 22)

A from-zero-to-production course in 17 modules, 11 labs and a capstone.

| Start here | What it is |
|---|---|
| [00-course-outline.md](Week-22-Network-Firewall/00-course-outline.md) | The full course map |
| [modules/](Week-22-Network-Firewall/modules/) | M00 setup and cost safety → M16 capstone and interview prep |
| [01-concepts.md](Week-22-Network-Firewall/01-concepts.md) | Concepts on one page |
| [02-architecture.md](Week-22-Network-Firewall/02-architecture.md) | Architecture summary |
| [03-hands-on-lab.md](Week-22-Network-Firewall/03-hands-on-lab.md) | Index of all labs |
| [04-cheatsheet.md](Week-22-Network-Firewall/04-cheatsheet.md) | CLI commands and common mistakes |
| [05-interview-qa.md](Week-22-Network-Firewall/05-interview-qa.md) | Interview questions with answers |
| [lab/](Week-22-Network-Firewall/lab/) | Terraform, AWS CLI scripts and Suricata rule files |

Topics covered: networking basics, VPC routing for firewalls, firewall endpoints, policies, stateless and stateful rule groups, Suricata rules, managed threat-intel rules, logging, TLS inspection, centralized and distributed production architectures, IAM and IaC, troubleshooting.

## How each week is organized

Every week follows the same layout (a blank copy is in [`templates/Week-NN-Service/`](templates/Week-NN-Service/)):

```
Week-NN-<Service>/
  01-concepts.md      what it is, why it exists, pricing and limits
  02-architecture.md  how it fits with other services (Mermaid diagrams)
  03-hands-on-lab.md  step-by-step labs: Console, CLI and Terraform
  04-cheatsheet.md    commands, key settings, common mistakes
  05-interview-qa.md  interview and exam questions with answers
  lab/                scripts, Terraform, policies
  notes.md            my own questions and notes
```

## How to use this repo

- **To learn:** read a week's `01-concepts.md`, then follow the modules or labs in order.
- **To revise or prep for interviews:** jump to `04-cheatsheet.md` and `05-interview-qa.md`.
- **To run the labs:** follow Module 0 of the week (setup and cost safety) first. Labs are designed for AWS CloudShell, a sandbox account, and the AWS CLI v2 / Terraform.

## ⚠️ Cost warning (please read before running any lab)

Some services here are **not** in the Free Tier. AWS Network Firewall, for example, bills per firewall endpoint per hour plus per GB processed, and NAT gateways also bill hourly. A forgotten lab can cost real money.

- Use a separate sandbox account with an **AWS Budget alert** set up.
- Every lab ends with a **cleanup** section. Always run it.
- For Week 22, run `lab/scripts/nfw-cost-check.sh` after every lab to confirm nothing is left running.
- Check current pricing on the AWS pricing pages; prices change.

## Disclaimer

- These are personal learning notes, not official AWS documentation. Always check the [AWS docs](https://docs.aws.amazon.com/) for the latest behavior, limits and pricing.
- Some lab code was checked against the AWS docs but not yet run end-to-end. If something fails, please open an issue.
- You run the labs in your own AWS account at your own risk and cost.
- Not affiliated with or endorsed by Amazon Web Services. AWS and the AWS service names are trademarks of Amazon.com, Inc. or its affiliates.

## Contributing

Found a mistake or have a better explanation? Read [CONTRIBUTING.md](CONTRIBUTING.md), then open an issue or a pull request. Questions are welcome in [Discussions](https://github.com/techmahato/aws-tools-mastery/discussions). Please follow the [Code of Conduct](CODE_OF_CONDUCT.md), and report leaked secrets privately as described in [SECURITY.md](SECURITY.md).

If this repo helped you, a ⭐ helps others find it.

## Connect

Follow the journey: [GitHub @techmahato](https://github.com/techmahato) · [techmahato.com](https://techmahato.com)

## License

- Code (Terraform, scripts, rule files): [MIT](LICENSE)
- Notes and written content: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (share and adapt with credit)
