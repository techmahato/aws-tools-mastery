# AWS Network Firewall: Course Outline (from zero to production)

> Source: `aws tools/AWS Network Firewall/network-firewall-developer-guide.pdf` (AWS Network Firewall Developer Guide, 597 pages, generated 10 Dec 2026).
> "Guide pp." = page numbers printed in the guide's footer and table of contents (not the PDF viewer's page counter: add 13, so guide p. 1 = PDF page 14).
> Status: **notes ready** (10 Dec 2026). Every module below links to its full notes in `modules/`. Lab files are in `lab/`. Start with [Module 0](modules/M00-setup-and-cost-safety.md).
> If a detail in this outline and a module file differ, the module file is the up-to-date version.

---

## Why this course exists (real-world picture)

A fintech company runs 40 VPCs. Auditors ask: "Can a hacked EC2 instance send customer data to any website on the internet?" Security groups can't answer that, because they only know IPs and ports, not domain names or attack signatures. So the company puts **AWS Network Firewall** at the VPC edge: outbound traffic may only go to `*.amazonaws.com`, the payment partner's API and the OS package mirrors. Everything else is dropped and logged. Known malware callbacks are blocked by AWS-managed threat rules.

By the end of this course you can design, build, operate and troubleshoot that setup, and explain it in an interview and to your own students.

## Learning goals

1. Explain networking basics a firewall depends on: packets, the 5-tuple, TCP state, NAT, DNS, TLS/SNI.
2. Explain where Network Firewall sits next to Security Groups, NACLs, WAF and Route 53 DNS Firewall, and when to pick each.
3. Build the routing so traffic really goes through the firewall (and avoid asymmetric routing).
4. Write firewall policies and rules: Next Generation policies (recommended for new firewalls), Classic stateless/stateful rules, and Suricata rules.
5. Operate it: logging, metrics, managed threat rules, TLS inspection, troubleshooting, cost control, and Terraform.

## Prerequisites check

| Needed | Where it's covered |
|---|---|
| CIDR, subnets, ports, TCP vs UDP | Module 1 (from scratch, as you asked) |
| VPC, route tables, IGW, NAT gateway | Module 2 (refresher; also Week 02 of the roadmap) |
| IAM basics, AWS CLI configured with a non-root user | Module 0 |
| Terraform basics | Helpful from Module 4; full IaC in Module 14 |

---

## Cost rules for every lab (read before Module 4)

Network Firewall is **not** in the Free Tier. Prices checked 10 Dec 2026 on the [pricing page](https://aws.amazon.com/network-firewall/pricing/), US East (N. Virginia):

| Item | Price | What it means for a learner |
|---|---|---|
| Firewall endpoint | **$0.395 per hour per AZ** | 1 AZ for 2 hours ≈ $0.80. **Forgotten for a month ≈ $288.** |
| Traffic processed | $0.065 per GB | Lab traffic is tiny, a few cents |
| Secondary endpoint (VPC endpoint association) | $0.158 per hour per AZ | Only in Module 5 |
| Advanced inspection (TLS) | Extra hourly charge per endpoint (region-based) | Only in Module 11, keep it short |
| NAT gateway in the same path | NAT hourly + processing waived for traffic the firewall processes | Nice cost saver to know for interviews |
| EC2 test instances | t3.micro / t4g.micro | Free Tier eligible if your account still has it |
| Logs | CloudWatch Logs ingestion + storage | Keep retention at 1 day in labs |

**Lab rules (no exceptions):**
- One AZ, one firewall, one region (us-east-1) unless the lab is about multi-AZ.
- Budget for the whole course if you follow the plan: **about $10-20**.
- Create an **AWS Budget alert at $10** in Module 0 before any firewall exists.
- Every lab ends with a cleanup section and a "verify nothing is left" CLI check (`aws network-firewall list-firewalls`, NAT gateways, Elastic IPs, EC2).
- Prefer Terraform from Module 4 onwards so `terraform destroy` removes everything in one command.
- Finish a lab in one sitting. Don't leave a firewall running overnight.

---

## Course map

| # | Module | Level | Guide pp. | Hands-on |
|---|---|---|---|---|
| 0 | [Course setup and cost safety](modules/M00-setup-and-cost-safety.md) | Basic | 30-31 | Budget alert, CloudShell + lab kit (free) |
| 1 | [Networking and firewall fundamentals](modules/M01-networking-fundamentals.md) | Basic | 4-5 (concepts) + external basics | See packets, DNS and TLS SNI in CloudShell (free) |
| 2 | [AWS VPC networking for firewalls](modules/M02-vpc-networking-for-firewalls.md) | Basic | 18, 56-59 | Build the lab VPC with Terraform (free, no firewall yet) |
| 3 | [What AWS Network Firewall is and where it fits](modules/M03-what-is-network-firewall.md) | Basic | 1-8 | Console tour (free) |
| 4 | [How it works: components, routing, first firewall](modules/M04-how-it-works-first-firewall.md) | Basic → Medium | 9-29, 32-41 | **Lab 1**: first firewall, block a domain |
| 5 | [Firewalls and firewall endpoints in depth](modules/M05-firewalls-and-endpoints.md) | Medium | 60-99 | **Lab 2**: protections, "only new flows", flow capture |
| 6 | [Firewall policies (Next Generation and Classic)](modules/M06-firewall-policies.md) | Medium | 134-166 | **Lab 3**: monitor mode, default actions, Drop vs Reject |
| 7 | [Rule groups for Next Generation policies](modules/M07-ng-rule-groups.md) | Medium | 167-206 | **Lab 4**: egress allowlist by domain |
| 8 | [Classic rule groups and Suricata rules](modules/M08-classic-rules-and-suricata.md) | Medium → Advanced | 206-280 | **Lab 5**: Classic firewall in Terraform, Suricata rules |
| 9 | [Managed rule groups and threat intelligence](modules/M09-managed-rule-groups.md) | Medium | 281-314 | **Lab 6**: AWS managed threat rules, safe test |
| 10 | [Logging and monitoring](modules/M10-logging-and-monitoring.md) | Medium | 438-515 | **Lab 7**: alert + flow logs, Logs Insights, alarm |
| 11 | [TLS inspection](modules/M11-tls-inspection.md) | Advanced | 336-367 | **Lab 8**: decrypt outbound HTTPS, block a URL path |
| 12 | [Production architectures](modules/M12-production-architectures.md) | Advanced | 19-29, 78-82, 331-335, 388-392 | **Lab 9**: 2-AZ firewall + asymmetric routing break-and-fix |
| 13 | [Newer features](modules/M13-newer-features.md) | Advanced | 49-55, 100-133, 315-330, 368-387 | Optional labs, reading-first |
| 14 | [Security, IAM and Infrastructure as Code](modules/M14-security-iam-iac.md) | Medium | 393-437, 546-552 | **Lab 10**: least-privilege rule author role, drift |
| 15 | [Troubleshooting and operations](modules/M15-troubleshooting-operations.md) | Advanced | 516-545, 553-557 | **Lab 11**: five break-and-fix exercises |
| 16 | [Capstone and interview prep](modules/M16-capstone-interview-prep.md) | All | whole guide | **Capstone** + 35 interview questions |

---

## Module details

### Module 0: Course setup and cost safety
- **Real-world hook:** the "$300 surprise bill" story: an engineer tests a firewall on Friday and forgets it.
- **Lessons:** 0.1 How the course works · 0.2 IAM user/role for labs (no root) · 0.3 AWS CLI profile · 0.4 Budget alarm + Cost Explorer tag filter (`Project=nfw-course`)
- **Guide:** Setting up (pp. 30-31)
- **Hands-on:** create budget, tag policy, verify `aws network-firewall list-firewalls` works. Cost: $0.

### Module 1: Networking and firewall fundamentals (from scratch)
- **Real-world hook:** reading one line of a firewall log: `src 10.0.1.25:51514 → 142.250.x.x:443 TCP, SNI=google.com, action=drop`. By the end of the module every field makes sense.
- **Lessons:**
  - 1.1 What a network packet is (headers vs payload), OSI/TCP-IP layers in plain words
  - 1.2 IP addresses, CIDR, private vs public ranges
  - 1.3 Ports and protocols: TCP, UDP, ICMP; the **5-tuple** (src IP, src port, dst IP, dst port, protocol)
  - 1.4 TCP three-way handshake and connection state (SYN, SYN-ACK, ACK, FIN, RST)
  - 1.5 What a firewall is: **stateless vs stateful**, allow/deny/drop/reject, default-deny
  - 1.6 Firewall generations: packet filter → stateful → next-gen firewall (NGFW) → IDS/IPS
  - 1.7 NAT, DNS and why firewalls care about domain names
  - 1.8 HTTPS/TLS basics: certificates, ClientHello, **SNI**, why encrypted traffic is hard to inspect
  - 1.9 Suricata in one page: the open-source IPS engine Network Firewall uses
- **Guide:** Network Firewall concepts and state table (pp. 4-5), Suricata intro (p. 1). Most of this module is foundation material the guide assumes you know.
- **Hands-on (free):** `tcpdump`/Wireshark on your machine: see a TCP handshake, a DNS query, a TLS ClientHello with SNI.

### Module 2: AWS VPC networking for firewalls
- **Real-world hook:** why "I created a firewall but nothing is blocked" is the #1 beginner issue: traffic never went through it.
- **Lessons:** 2.1 VPC, subnets, AZs · 2.2 Route tables and longest-prefix match · 2.3 Internet gateway, NAT gateway · 2.4 **Ingress routing** (gateway route tables / edge association) · 2.5 Security Groups vs NACLs (stateful vs stateless again, now in AWS) · 2.6 The "firewall subnet" pattern
- **Guide:** Configuring your VPC: subnets, route tables, transit gateway attachments (pp. 56-59); Route table configurations (p. 18)
- **Hands-on:** build the course lab VPC with Terraform: public subnet, firewall subnet, protected subnet, one EC2. No firewall yet. Cost: ~$0 (t3.micro Free Tier).

### Module 3: What AWS Network Firewall is and where it fits
- **Real-world hook:** layered defense at a bank: Shield/WAF at the edge, Network Firewall at the VPC perimeter, SGs on each instance, DNS Firewall on DNS.
- **Lessons:** 3.1 What it is and what it protects (IGW, NAT, TGW, VPN, Direct Connect traffic) · 3.2 Resources: firewall, firewall policy, rule group, TLS inspection config · 3.3 Concepts glossary (endpoint, state table, flows) · 3.4 **Next Generation vs Classic policies** · 3.5 Comparison table: SG vs NACL vs Network Firewall vs WAF vs DNS Firewall vs 3rd-party NGFW · 3.6 Pricing, quotas, regions
- **Guide:** What is Network Firewall? (pp. 1-3), Resources (p. 3), Concepts (pp. 4-5), Policy versions (p. 5), Accessing (pp. 5-7), Pricing/quotas/resources (pp. 7-8)
- **Hands-on:** console tour + CLI read-only commands. Cost: $0.

### Module 4: How it works and your first firewall
- **Real-world hook:** a startup blocks all outbound traffic except to its SaaS vendors in one afternoon.
- **Lessons:** 4.1 Firewall components · 4.2 High-level implementation steps · 4.3 Traffic flow with a Next Generation policy (firewall engine then IPS engine) · 4.4 Traffic flow with a Classic policy (stateless then stateful) · 4.5 Route table configurations · 4.6 **Asymmetric routing** and how to avoid it · 4.7 Single-zone IGW architecture walkthrough
- **Guide:** How Network Firewall works (pp. 9-18), Asymmetric routing (pp. 18-19), Single zone IGW example (pp. 20-25), Getting started with a Next Generation policy (pp. 32-41); compare with Classic getting started (pp. 42-48)
- **Lab 1:** deploy one firewall in one AZ, route the protected subnet through it, block `example.com`, allow everything else, prove it with `curl` from EC2, then clean up. **Cost: ~$1 (2 hours).** Cleanup: guide pp. 41 + `terraform destroy`.

### Module 5: Firewalls and firewall endpoints in depth
- **Lessons:** 5.1 Firewall considerations and settings (delete/subnet/policy change protection) · 5.2 VPC endpoint associations (one firewall, many VPCs) and ownership scenarios · 5.3 Create/update/delete firewalls · 5.4 Transit gateway-attached firewalls (intro) · 5.5 **Flow operations**: capture and flush flows · 5.6 Endpoint failure troubleshooting
- **Guide:** Firewalls and firewall endpoints (pp. 60-77), TGW-attached firewalls (pp. 78-82), Flow operations (pp. 83-88), Troubleshooting endpoint failures (pp. 89-99)
- **Lab 2:** turn protections on/off, change "only new flows", run a flow capture and a flow flush. VPC endpoint associations are explained, not built. **Cost: ~$1.**

### Module 6: Firewall policies
- **Lessons:** 6.1 Next Generation policy: the two engines, settings, policy mode (incl. monitor mode) · 6.2 Default action, policy sections, embedded rules, signature ID uniqueness · 6.3 Stream exception policy · 6.4 Classic policy settings: stateless default actions, stateful rule order (**strict vs action order**), stream exception options · 6.5 Managing policies (create, update, version)
- **Guide:** Next Generation policies (pp. 134-155), Classic policies (pp. 155-166)
- **Lab 3:** monitor mode first, then enforce; change the default action and compare Drop vs Reject. (Strict vs action order is practised in Lab 5.) **Cost: ~$1.**

### Module 7: Rule groups for Next Generation policies
- **Real-world hook:** the egress allowlist that auditors love (only approved domains leave the VPC).
- **Lessons:** 7.1 Common rule group settings · 7.2 Create/update/delete rule groups · 7.3 Firewall rule groups (domains, IPs, ports, protocols) · 7.4 IPS rule groups · 7.5 Rule group capacity (dynamic in NG)
- **Guide:** Rule groups for Next Generation policies (pp. 168-206)
- **Lab 4:** outbound allowlist: allow `*.amazonaws.com`, the OS package repo and GitHub; deny everything else; test with `curl`, `dnf`/`apt`. **Cost: ~$1.**

### Module 8: Classic rule groups and Suricata rules
- **Lessons:** 8.1 Stateful rule options: domain lists, 5-tuple, Suricata-compatible rules · 8.2 Rule variables (`HOME_NET`, `EXTERNAL_NET`) and IP set references · 8.3 Writing Suricata rules (actions, flow keywords, `tls.sni`, `http.host`) · 8.4 Stateless rules and actions (pass, drop, forward to stateful) · 8.5 Capacity planning · 8.6 Unsupported Suricata features and caveats · 8.7 Best practices
- **Guide:** Rule groups for Classic (pp. 206-276), Limitations and caveats (pp. 276-279), Best practices (p. 280)
- **Lab 5:** write 6 Suricata rules (block by SNI, alert on HTTP user-agent, drop SSH to the internet, allow only TLS 1.2+, etc.), deploy, test, read the alerts. **Cost: ~$1.**

### Module 9: Managed rule groups and threat intelligence
- **Lessons:** 9.1 Active threat defense rule groups and indicators · 9.2 Domain and IP managed rule groups · 9.3 Threat signature rule groups, copying rules, update notifications (SNS) · 9.4 AWS Marketplace partner rule groups (pricing, sync states) · 9.5 False positives and alert mode
- **Guide:** Using managed rule groups (pp. 281-314)
- **Lab 6:** add AWS managed malware/botnet domain lists in alert mode, generate a test hit, switch to drop. **Cost: ~$1.** Marketplace rules: read-only (they cost extra).

### Module 10: Logging and monitoring
- **Real-world hook:** the SOC asks "which instance tried to reach a crypto-mining pool at 02:13?" Your logs must answer in 5 minutes.
- **Lessons:** 10.1 Log types: alert, flow, TLS · 10.2 Log contents field by field · 10.3 Destinations: S3, CloudWatch Logs, Firehose · 10.4 Encryption with customer keys · 10.5 EventBridge events · 10.6 CloudTrail for API calls · 10.7 CloudWatch metrics and dimensions · 10.8 Built-in monitoring dashboard and traffic reports
- **Guide:** Logging and monitoring (pp. 438-515)
- **Lab 7:** send alert + flow logs to CloudWatch (1-day retention), Logs Insights queries, a CloudWatch alarm on `DroppedPackets`. **Cost: ~$1.50.**

### Module 11: TLS inspection
- **Real-world hook:** malware hides inside HTTPS; a hospital decrypts outbound traffic to stop data theft (and the privacy trade-offs that come with it).
- **Lessons:** 11.1 How TLS inspection works (inbound vs outbound) · 11.2 Considerations and connection resets · 11.3 Certificates: server certs (inbound), CA cert (outbound), revocation checks, AWS Private CA · 11.4 Configuration settings and session holding · 11.5 TLS inspection with a NG policy (two rules per domain, domain lists, monitor mode) · 11.6 TLS logging
- **Guide:** TLS inspection configurations (pp. 336-367)
- **Lab 8:** outbound inspection with a self-signed CA imported into ACM (free) instead of AWS Private CA (which costs hundreds per month). **Cost: ~$2 (advanced inspection has its own hourly rate). Keep under 1 hour.**

### Module 12: Production architectures
- **Lessons:** 12.1 Multi-AZ with IGW (one endpoint per AZ, AZ-affinity routing) · 12.2 IGW + NAT gateway pattern · 12.3 Centralized inspection VPC with Transit Gateway (appliance mode, avoiding asymmetric drops) · 12.4 Distributed vs centralized vs combined models · 12.5 Sharing policies/rule groups with AWS RAM across accounts · 12.6 Tagged resource groups (rules that follow tags)
- **Guide:** Architecture examples (pp. 19-29), TGW-attached firewalls (pp. 78-82), Tagged resource groups (pp. 331-335), Sharing resources (pp. 388-392), TGW troubleshooting (p. 522)
- **Lab 9:** 2-AZ firewall; break one route to see asymmetric routing, then fix it with Terraform. NAT gateway and TGW centralized models: diagrams and explanation. **Cost: ~$2-3 (2 endpoints).**

### Module 13: Newer features (2025-2026)
These are recent and change fast; we read the guide first and only lab what's cheap.
- 13.1 **NAT/Proxy firewall** (explicit forward proxy with NAT) – pp. 49-55, 100-114
- 13.2 **Automated Internet Firewall** via Network Security Manager (preview pricing) – pp. 115-133
- 13.3 **Context-aware rules** (match on security groups, resource context) – pp. 315-330
- 13.4 **Resolved IP validation** with Route 53 Resolver DNS Firewall (anti domain-spoofing) – pp. 368-379
- 13.5 **Container associations** (ECS/EKS dynamic IPs) – pp. 380-387
- **Labs:** optional, one at a time, each with its own cost note.

### Module 14: Security, IAM and Infrastructure as Code
- **Lessons:** 14.1 Data protection and encryption at rest (KMS) · 14.2 IAM for Network Firewall: identity-based and resource-based policies, managed policies, service-linked role · 14.3 Least-privilege roles for a "firewall admin" vs "rule author" · 14.4 Private API access with VPC endpoints · 14.5 Resource tagging · 14.6 Terraform module for the whole stack, CloudFormation equivalent
- **Guide:** Security (pp. 393-437), Resource tagging (pp. 546-547), REST API (pp. 548-552)
- **Lab 10:** Classic firewall stack in Terraform + a least-privilege "rule author" IAM role (tag-based), and see the drift problem. **Cost: ~$1.**

### Module 15: Troubleshooting and operations
- **Lessons:** 15.1 General issues (endpoint creation fails, unsupported AZ, asymmetric routing check) · 15.2 Latency, drops and how scaling works · 15.3 Logging issues · 15.4 Rule issues (`HOME_NET` with managed rules, drop rule not working, strict order surprises) · 15.5 NG policy issues (traffic dropped without a deny rule, monitor mode) · 15.6 TLS issues · 15.7 Quotas
- **Guide:** Troubleshooting (pp. 516-545), Quotas (pp. 553-557)
- **Lab 11:** break-and-fix: 5 pre-broken setups (wrong route, missing return route, `HOME_NET` wrong, rule order, logging off). **Cost: ~$1.50.**

### Module 16: Capstone and interview prep
- **Capstone:** "Secure egress for a 3-tier app": multi-AZ firewall, domain allowlist, managed threat rules, logs + alarm, all in Terraform, with an architecture diagram and a one-page runbook. **Cost: ~$3 if done in one sitting.**
- **Interview prep:** 30+ questions (design, routing, rules, troubleshooting, cost). Each module also ends with its own questions.
- **Teaching kit:** how to explain Network Firewall to a student in 5 minutes, with one diagram.

---

## Every module will include

1. Real-world example first, then the concept (why before how)
2. Diagram (Mermaid) where routing or flow matters
3. Hands-on steps: Console → CLI → Terraform
4. Cost warning and cleanup with a verify step
5. 5-10 interview questions with answers
6. "How to explain this to a student" note
7. A short quiz; results go into `LEARNER-PROFILE.md`

## Folder plan

```
Week-22-Network-Firewall/
  00-course-outline.md      # this file
  modules/
    M00-setup-and-cost-safety.md
    M01-networking-fundamentals.md
    ... one file per module ...
  lab/                      # Terraform, Suricata rule files, test scripts
  01-concepts.md            # filled at the end as revision summary
  02-architecture.md
  03-hands-on-lab.md        # index of all labs
  04-cheatsheet.md
  05-interview-qa.md
  notes.md                  # your own notes and questions
```

## Suggested pace
About 2-3 weeks at a comfortable pace: Modules 0-3 (foundations, no cost) in the first few sessions, Modules 4-10 (core, labs) next, Modules 11-16 (advanced) last. We go faster or slower based on how each session goes.
