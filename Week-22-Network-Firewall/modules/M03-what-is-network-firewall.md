# Module 3: What AWS Network Firewall Is and Where It Fits

> **Course:** AWS Network Firewall from zero · **Module 3 of 16**
> **Before this:** [Module 2: VPC networking for firewalls](M02-vpc-networking-for-firewalls.md) · **After this:** [Module 4: How it works and your first firewall](M04-how-it-works-first-firewall.md)
> **Time:** 1.5 hours · **Cost:** $0 (read-only console and CLI)
> **Guide pages:** What is Network Firewall (pp. 1-3), Resources (p. 3), Concepts (pp. 4-5), Policy versions (p. 5), Accessing (pp. 5-7), Pricing, quotas, resources (pp. 7-8), Quotas (pp. 553-557)

---

## 1. Real-world example: layers of defense at a bank

A bank running on AWS doesn't use one security tool. It stacks them like the security layers of a real bank branch:

```mermaid
flowchart LR
  U((Users / Internet)) --> S["AWS Shield + WAF<br/>(at CloudFront / ALB)<br/>blocks web attacks like SQL injection"]
  S --> NFW["AWS Network Firewall<br/>(VPC perimeter)<br/>allowlists, IPS, logging"]
  NFW --> NACL["Network ACL<br/>(subnet)"]
  NACL --> SG["Security Group<br/>(each instance)"]
  SG --> APP[App server]
  APP -.DNS.-> DNSF["Route 53 Resolver<br/>DNS Firewall"]
```

- **WAF** is the receptionist checking what visitors **say** to the website (HTTP requests).
- **Network Firewall** is the guard at the compound gate checking **who goes in and out of the whole VPC**, including the bank's own servers calling out to the internet.
- **Security Groups** are the locks on each room.
- **DNS Firewall** checks which **names** your servers try to look up.

## 2. What AWS Network Firewall is (in one sentence)

From the guide (p. 1): *"AWS Network Firewall is a stateful, managed, network firewall and intrusion detection and prevention service for your virtual private cloud (VPC)."*

Break it down:
- **Stateful**: remembers connections (Module 1).
- **Managed**: AWS runs, patches and scales it. You don't manage servers.
- **Network firewall**: filters by IP, port, protocol, domain.
- **Intrusion detection and prevention (IDS/IPS)**: finds and blocks known attack patterns, using **Suricata** rules.

### What you can do with it (guide p. 2)

- **Allowlist** only trusted destinations (for example only AWS service domains, GitHub, your payment partner).
- **Deny** custom or AWS-managed lists of known malicious domains.
- **Inspect full packet contents**, not only headers.
- Detect protocols like HTTPS **on any port** (stateful protocol detection), so "port 443 = HTTPS" tricks don't fool it.

### What traffic it can protect (p. 1)

Traffic entering or leaving your VPC through an **internet gateway, NAT gateway, transit gateway, Cloud WAN, virtual private gateway, VPN or Direct Connect**, plus traffic **between subnets**, **as long as it is routed to a firewall endpoint** (Module 2!).

## 3. The building blocks (resources)

Think of it like a **security office**:

```mermaid
flowchart TB
  FW["Firewall<br/>(the guard post, placed in your VPC)<br/>has 1 endpoint per AZ"] --> POL["Firewall policy<br/>(the rulebook the guard follows)<br/>exactly 1 per firewall"]
  POL --> RG1["Rule group A<br/>(a chapter of rules)"]
  POL --> RG2["Rule group B"]
  POL --> MRG["AWS managed rule groups<br/>(chapters written by AWS)"]
  POL -.optional.-> TLS["TLS inspection configuration"]
  FW -.optional.-> VEA["VPC endpoint associations<br/>(extra guard desks in other VPCs/subnets)"]
```

| Resource | What it is | Key facts |
|---|---|---|
| **Firewall** | Connects a policy to a VPC. Creates **firewall endpoints** in your firewall subnets. | Needs exactly **1 policy**. Default quota: 5 firewalls per Region. |
| **Firewall policy** | The rulebook: which rule groups, default actions, settings. | One policy can be used by up to 1,000 firewalls. |
| **Rule group** | A reusable set of rules. | Has a **capacity** you set at creation that **can't be changed later**. |
| **VPC endpoint association** | Extra endpoints for the same firewall, in other VPCs or extra subnets. | Module 5. |
| **TLS inspection configuration** | Settings and certificates to decrypt and inspect HTTPS. | Module 11. |

Two ways to put rules into a policy (p. 3):
- **Referenced rule group**: a separate resource, reusable and shareable, with capacity reserved up front.
- **Embedded (inline) rules**: written directly in a Next Generation policy, no capacity reservation, but not reusable.

## 4. The two policy types: Next Generation vs Classic (very important)

AWS now offers two kinds of firewall policy (p. 5). A firewall uses **one or the other, not both**.

| | **Next Generation policy** (recommended for new firewalls) | **Classic policy** (fully supported, very common in existing setups) |
|---|---|---|
| API resource | `FirewallPolicyV2` (`create-firewall-policy-v2`) | `FirewallPolicy` (`create-firewall-policy`) |
| Engine 1 | **Firewall engine**: access control, **drop by default** | **Stateless engine**: packet by packet, like a NACL |
| Engine 2 | **IPS engine**: threat detection, **pass by default**, Suricata rules | **Stateful engine**: Suricata rules, pass by default (action order) |
| Rule group types | Firewall rule groups + IPS rule groups | Stateless rule groups + stateful rule groups |
| Capacity | Dynamic: embedded rules draw from the policy's pool | Every rule group reserves fixed capacity |
| Monitor mode | Yes (test rules without blocking) | No (you use alert rules instead) |

Why the guide likes Next Generation: the clearest difference is **default behavior**. *"The firewall engine is drop by default ... so you use it as an access-control layer. The IPS engine is pass by default ... so you use it to detect and block known threats."* (p. 5). One engine of each kind, cleanly separated.

**How this course handles both:** we build with **Next Generation** first (Modules 4-7, it's the future), then learn **Classic** (Module 8) because you'll meet it in real jobs and interviews, and many Terraform setups still use it.

## 5. Two firewall "capabilities": routed vs NAT/Proxy

When you create a firewall you choose a capability (p. 2). You can't change it later.

| Routed firewall (default, most of this course) | NAT/Proxy firewall (Module 13) |
|---|---|
| You steer traffic with **route tables** | AWS creates a **NAT gateway** per AZ for you |
| Keeps the **original source IP** | Source IP becomes the NAT gateway's IP |
| All protocols: TCP, UDP, ICMP | Also acts as an **explicit HTTP/HTTPS proxy** (clients set `https_proxy`) |
| VPC and transit gateway attachments | Clients using the proxy need no route changes |

## 6. Where it fits: comparison with other AWS controls

| | Security Group | Network ACL | **Network Firewall** | AWS WAF | Route 53 DNS Firewall |
|---|---|---|---|---|---|
| Attaches to | ENI / instance | Subnet | VPC (endpoints in subnets) | CloudFront, ALB, API GW, etc. | VPC's DNS resolver |
| Layer | 3-4 | 3-4 | 3-7 | 7 (HTTP only) | DNS queries |
| Stateful | Yes | No | Yes | n/a | n/a |
| Domain filtering | No | No | **Yes (SNI, HTTP host)** | Host header only | **Yes (DNS names)** |
| IPS signatures | No | No | **Yes (Suricata)** | Managed rules for web attacks | No |
| Egress control to internet | Only by IP | Only by IP | **Yes, by domain and signature** | No (inbound web only) | Yes, by DNS name |
| Central logging of all flows | No (use VPC Flow Logs) | No | **Yes (flow + alert logs)** | Yes (web requests) | Yes (DNS queries) |
| Cost | Free | Free | Hourly per endpoint + per GB | Per rule + per request | Per domain + per query |

Rule of thumb:
- **Protecting a website from web attacks?** → WAF.
- **Controlling which servers can talk to which ports?** → Security Groups.
- **Controlling what your whole VPC can reach on the internet, blocking malware callbacks, central inspection between VPCs?** → **Network Firewall**.
- **Stopping DNS-based data theft / blocking bad domains at lookup time?** → DNS Firewall (often together with Network Firewall).
- **Many accounts?** → manage firewalls centrally with **AWS Firewall Manager** (p. 2).

## 7. Important limits to know (guide pp. 553-557)

| Quota | Value |
|---|---|
| Firewalls per account per Region | 5 (adjustable) |
| Firewall policies per account per Region | 20 (adjustable) |
| Policies per firewall | exactly 1 |
| Bandwidth per AZ | 100 Gbps (traffic above is **dropped**) |
| Firewall rules per Next Generation policy | 30,000 |
| IPS rules per Next Generation policy | 50,000 |
| Rule groups per section (NG) | 20 firewall + 20 IPS |
| Stateful rule groups per Classic policy | 20 |
| TLS inspection configurations per policy | 1 |

## 8. Ways to manage it (p. 5-6)

Console (under **VPC console → Network Firewall**), AWS CLI (`aws network-firewall ...`), API/SDKs, CloudFormation, Terraform, PowerShell. In this course: **Console to see, CLI and Terraform to build**.

## 9. Hands-on (free, read-only): tour the service

**Console tour (10 minutes)**
1. Open the **VPC console** → left menu → scroll to **Network Firewall**.
2. Look at: **Firewalls**, **Firewall policies**, **Network Firewall rule groups**, **TLS inspection configurations**.
3. Open **Network Firewall rule groups** → tab **AWS managed rule groups**. Scroll the list: domain lists, threat signatures, active threat defense. You'll use these in Module 9.
4. Click **Create firewall policy** and look (don't create): **Policy version: Next Generation (recommended)** vs **Classic**. Cancel.

**CLI tour (CloudShell)**
```bash
aws network-firewall list-firewalls
aws network-firewall list-firewall-policies-v2 2>/dev/null || echo "update your CLI for NG policies"
aws network-firewall list-rule-groups --scope MANAGED --query 'RuleGroups[].Name' --output table | head -40
```
The last command lists AWS managed rule groups. Notice the names end in `ActionOrder` or `StrictOrder`; Module 6 explains why.

## 10. Cleanup

Nothing created, nothing to clean.

## 11. Key takeaways

- Network Firewall = **managed, stateful firewall + IPS** for VPC traffic, powered by Suricata.
- Resources: **firewall → policy → rule groups** (+ optional TLS inspection, endpoint associations).
- **Next Generation policy**: firewall engine (drop by default) → IPS engine (pass by default). Recommended for new builds.
- **Classic policy**: stateless engine → stateful engine. Still everywhere in real companies.
- It complements, not replaces, Security Groups, NACLs, WAF and DNS Firewall.

## 12. Quick quiz

1. Your security team wants EC2 instances to reach only `*.amazonaws.com` and `github.com`. Which service?
2. In a Next Generation policy, what happens to traffic that matches no rule in the firewall engine (default settings)? And in the IPS engine?
3. Can one firewall use a Classic policy and a Next Generation policy at the same time?
4. Name two things a routed firewall can do that a NAT/Proxy firewall changes.
5. Which AWS service protects a public website from SQL injection?

<details><summary>Answers</summary>

1. AWS Network Firewall (domain allowlist by SNI/HTTP host). DNS Firewall can help as a second layer.
2. Firewall engine: dropped (drop by default). IPS engine: passed (pass by default).
3. No. One policy per firewall, of one type.
4. Routed keeps the original source IP and relies on route tables. NAT/Proxy replaces the source IP with the NAT gateway IP and accepts explicit proxy requests without route changes.
5. AWS WAF.
</details>

## 13. Interview questions

**Q: When would you choose AWS Network Firewall over Security Groups and NACLs?**
A: When you need domain-based egress filtering, IPS signatures, deep packet inspection, TLS inspection, or centralized inspection and logging across subnets or VPCs. SGs and NACLs only understand IPs, ports and protocols.

**Q: Network Firewall vs AWS WAF?**
A: WAF protects HTTP(S) applications at layer 7 on CloudFront, ALB, API Gateway and similar, mostly inbound. Network Firewall filters any IP traffic (TCP/UDP/ICMP) at the VPC level, inbound, outbound and east-west, with IPS and domain filtering.

**Q: What are the main resources of Network Firewall and how do they relate?**
A: A firewall (endpoints in a VPC) uses exactly one firewall policy; the policy references rule groups (your own and AWS managed) and optionally a TLS inspection configuration. Rule groups and policies are reusable across firewalls and can be shared with AWS RAM.

**Q: What is a Next Generation policy and how is it different from a Classic policy?**
A: A Next Generation policy uses a firewall engine (access control, drop by default, evaluated at connection-state hooks in priority order) followed by an IPS engine (Suricata, pass by default). It supports monitor mode, embedded rules and dynamic capacity, and has no stateless rule groups. A Classic policy uses a stateless engine then a stateful engine with fixed capacities.

## 14. How to explain this to a student

"WAF is the receptionist who reads every letter sent to your company website. Network Firewall is the guard at the gate of your whole campus, who checks every car going in **and out**, knows a list of dangerous addresses, and keeps a logbook of every trip. Security Groups are the locks on each office door. You need all of them."

---
**Next:** [Module 4: How it works and your first firewall](M04-how-it-works-first-firewall.md). You know the parts. Now you'll build one, route traffic through it, and watch it block a website.
