# Module 13: Newer Features (2025-2026)

> **Course:** AWS Network Firewall from zero · **Module 13 of 16**
> **Before this:** [Module 12: Production architectures](M12-production-architectures.md) · **After this:** [Module 14: Security, IAM and Infrastructure as Code](M14-security-iam-iac.md)
> **Time:** 3 hours reading · **Cost:** $0 for reading; optional labs listed with their own cost
> **Guide pages:** NAT/Proxy getting started (pp. 49-55) and chapter (pp. 100-114), Automated Internet Firewall (pp. 115-133), Context-aware rules (pp. 315-330), Resolved IP validation (pp. 368-379), Container associations (pp. 380-387)

---

> These features are **new and change fast**. Some are in **preview**. This module is **reading-first**: understand what problem each one solves and when you'd choose it. Before using any of them for real, re-check the current AWS docs and pricing.

## 1. The big picture

| Feature | Problem it solves | One-line answer |
|---|---|---|
| **NAT/Proxy firewall** | "I want filtering + NAT + an explicit web proxy in one managed thing, without route changes for web traffic" | Firewall creates NAT gateways for you and acts as an HTTP/HTTPS proxy |
| **Automated Internet Firewall** | "Teams can change their routes and bypass the firewall. I want guaranteed coverage for every VPC in the org" | Firewall placed **at the internet gateway**, managed centrally in Network Security Manager |
| **Context-aware rules** | "IP addresses change. I want rules like 'app subnets may reach DB subnets' or 'block this security group'" | Rules that match **VPC, subnet, security group or TGW attachment IDs** |
| **Resolved IP validation** | "Malware fakes the SNI/Host header to sneak past my domain allowlist" | Only allow destinations your **Route 53 Resolver actually resolved** for that domain |
| **Container associations** | "Pod and task IPs change every minute; my rules can't keep up" | A **dynamic IP set** of ECS task / EKS pod IPs for your rules |

## 2. NAT/Proxy firewall (pp. 49-55, 100-114)

### What it is
When you create a firewall you pick the **capability** (Module 3). A NAT/Proxy firewall:
- creates **one NAT gateway + one firewall endpoint per AZ** (needs **two subnets per AZ**: a NAT subnet with a route to the IGW, and a dedicated firewall endpoint subnet),
- gives you a **proxy hostname** like `proxy-id.nfw.region.amazonaws.com` (or your custom name with your certificate),
- listens on **port 3128 (HTTP)** and **8443 (HTTPS)** by default,
- clients use it by setting `http_proxy` / `https_proxy`. **No route changes for proxied traffic**,
- **non-proxy traffic** can still be routed to the endpoint and inspected; by default it's NATed too (`NAT_ALL`) or returned without NAT (`NAT_NONE`), chosen **at creation, can't change**.

```mermaid
flowchart LR
  APP["App with https_proxy=<br/>proxy-id.nfw...:8443"] -- "HTTP CONNECT" --> EP["Firewall endpoint<br/>(same AZ)"]
  EP -- "allowed" --> NAT["NAT gateway (created by NFW)"] --> IGW["IGW"] --> NET((Internet))
```

### Routed vs NAT/Proxy (p. 103)

| | Routed | NAT/Proxy |
|---|---|---|
| Client source IP | Preserved | Replaced by NAT IP |
| NAT gateways | You create them | Network Firewall creates them |
| How traffic arrives | Route tables | Proxy settings (+ route tables for non-proxy) |
| Transit gateway attachment | Yes | **No** (VPC only) |

**Use it when** you want one managed component for filtering + NAT, explicit proxy behavior, or simpler routing for web traffic. **Use routed** when you need the client source IP preserved or a TGW attachment.

Other notes: works with NG and Classic policies (Classic: only the stateful engine sees proxy traffic); TLS inspection supported; can be shared so other VPCs use the proxy via VPC endpoint associations; watch for **domain spoofing** (guide p. 536 troubleshooting).

**Optional lab (cost: endpoint + NAT gateway hours, ~$1 for an hour):** follow the guide's "Getting started with a NAT/Proxy firewall" (pp. 49-55) in a **new sandbox VPC** with a NAT subnet and a firewall subnet per AZ. Set `https_proxy` on a test instance and `curl` an allowed and a blocked domain. Delete everything with the guide's Step 5 (pp. 54-55), then run `./nfw-cost-check.sh` (it lists NAT gateways too).

## 3. Automated Internet Firewall (pp. 115-133) **(preview)**

### What it is
A firewall with **native NAT** placed **at the internet gateway** of each VPC, created and managed by **Network Security Manager (NSM)**. Because inspection happens **at the IGW**, nobody can edit a route inside the VPC to bypass it.

Building blocks (p. 119):
- **NSM rule**: one setting. Either a *traffic inspection rule* (which rule groups to use) or a *firewall configuration rule* (mode, default action, logging).
- **NSM template**: reusable bundle of NSM rules (optional).
- **NSM policy**: templates + rules + a default **subnet connectivity type**.
- **Scope**: which VPCs (whole organization, OUs, accounts, specific VPCs).
- **Deployment**: policy + scope. New VPCs in scope are protected **automatically**.

**Subnet connectivity types** (pp. 119-122): `bidirectional` (inbound + outbound allowed through the firewall), `outbound-only`, `flexible` (**recommended**: adapts per resource; on day one it doesn't change addressing for resources that already have a public IP or come from a NAT gateway), `exclude` (leave a subnet out), `az-unsupported` (set by AWS).

Other facts: **monitor mode** available; can start with **default AWS managed rule groups**; separate NAT IPs per VPC (pin them with an **IPAM policy** if partners allowlist your IPs); preview limits (no Regional NAT, no NAT64, some instance types unsupported, not in eu-south-1).

Pricing (preview, from the pricing page): about **$0.10 per VPC per AZ per hour** where the VPC has network interfaces and an IGW, plus standard traffic processing.

**When you'd choose it:** a central security team that wants guaranteed, automatic internet-edge coverage for every VPC in the organization, with minimal routing work.

**Optional lab:** follow "Getting started" (pp. 123-129) in a **sandbox account** only, scoped to a single test VPC, in monitor mode; clean up with Step 5 (p. 129). Check preview pricing first.

## 4. Context-aware rules (pp. 315-330)

### What it is
Rules that use **resource IDs instead of IPs**: a **VPC** (`vpc-...`), **security group** (`sg-...`), **subnet** (`subnet-...`) or **TGW attachment** (`tgw-attach-...`). Examples:
- "Only **app subnets** may reach **database subnets**."
- "Alert on **all** traffic from the **quarantine security group**." (Incident response: attach the quarantine SG to a compromised instance and the firewall reacts immediately.)

How it works: the **Transit Gateway** tags each packet with the sender's context (VPC, subnet, attachment, up to 5 SGs). The firewall learns IDs from a **context store** in AWS Network Manager.

Requirements and limits:
- Works only on **transit gateway-attached firewalls** with a **context store** associated to the TGW.
- Works in NG **firewall and IPS** rule groups and Classic stateful rule groups.
- **Source** context works for all protocols; **destination** context needs **TCP** (learned from return traffic).
- Flow logs record context even when no rule matches.
- Max 100 context sets per rule group, 1,000 resource IDs per set.

## 5. Resolved IP validation (pp. 368-379)

### The problem
Domain rules trust what the client **says** (SNI or Host header). Malware can send `SNI: allowed.example.com` while connecting to the attacker's IP.

### The fix
Network Firewall checks: **"Did this VPC's Route 53 Resolver actually return this destination IP for a domain?"** If not, the connection fails validation and gets your configured action.

Two levels:
- **Policy level** (setting "Route 53 resolved IP validation"): any domain; applies an action (for example Reject or Alert) to unresolved destinations.
- **Rule level**: match specific domains with the domain list target type **`AWS_ROUTE_53_RESOLVED_DOMAIN`** or the Suricata keyword **`aws_route_53_resolved_domain`**. Requires the policy-level setting.

Key details:
- The validation **scope** = all VPCs associated with a referenced **Route 53 Resolver DNS Firewall rule group** (they share one pool of resolutions).
- Evaluated **once per connection**, on the first packet.
- Scoped **per AZ**: clients must use the endpoint in their own AZ (except TGW-attached firewalls, which carry the client's AZ).
- Bonus: domain rules now work for **non-HTTP/TLS protocols** too, because the check is on the destination IP.
- It **still acts in monitor mode** (Module 6): set its action to Alert while validating.
- Watch metrics `DnsResolvedFlows`, `DnsUnresolvedFlows`, `DnsResolutionErrorFlows`, `DnsAzUnavailableFlows` and the `route53_resolved_ip` field in flow logs.

**Optional lab (small cost: endpoint + DNS Firewall):** follow "Getting started with resolved IP validation" (pp. 369-372) on top of Lab 1's firewall with flow logging on; set the action to **Alert**, then test with `curl --resolve example.com:443:1.1.1.1 https://example.com` (an SNI that doesn't match what DNS returned) and find the unresolved flow in logs/metrics.

## 6. Container associations (pp. 380-387)

### What it is
A Network Firewall resource that watches **ECS clusters** (task start/stop) or **EKS clusters** (pod start/stop), and keeps a **dynamic IP set** of the running containers' IPs. Your rules reference that IP set, so they always match the current IPs.

Facts:
- Container type (ECS or EKS) is fixed at creation; up to **5 monitoring configurations** (cluster ARN + optional filters: EKS namespace/labels, ECS attributes).
- Creates a **service-linked role**; only collects IPs from lifecycle events; doesn't touch the data path.
- Works with Classic stateful rule groups and **NG IPS rule groups**; **NG firewall rule groups don't support** IP set references (container associations included).
- Up to 30 container association references per rule group (can't mix with prefix list/resource group references in the same group); quota 100 associations per account per Region.
- Has **delete protection**, can be shared via RAM.

**When you'd choose it:** EKS/ECS workloads where "only the payments pods may call the payment partner" must hold even as pods scale up and down.

## 7. Key takeaways

- **NAT/Proxy**: managed NAT + explicit proxy; source IP replaced; VPC only.
- **Automated Internet Firewall**: at the IGW, can't be bypassed by routes, org-wide via NSM (preview).
- **Context-aware rules**: match resource IDs (VPC/subnet/SG/attachment); TGW-attached firewalls only.
- **Resolved IP validation**: trust destinations Route 53 actually resolved; stops SNI/Host spoofing.
- **Container associations**: dynamic IP sets for ECS/EKS.

## 8. Quick quiz

1. A team keeps changing route tables and bypassing the firewall. Which feature removes that possibility?
2. You need the firewall to see the original client IP and attach to a TGW. Routed or NAT/Proxy?
3. Malware sends `SNI: github.com` but connects to an attacker IP. Which feature catches that?
4. You want "block everything from security group sg-quarantine". Which feature, and what's required?
5. In an NG policy, can a firewall rule group reference a container association IP set?

<details><summary>Answers</summary>

1. Automated Internet Firewall (inspection at the internet gateway).
2. Routed.
3. Resolved IP validation (with resolved-domain rules for specific domains).
4. Context-aware rules; needs a transit gateway-attached firewall and a context store on the TGW.
5. No; use an IPS rule group (or a Classic stateful group).
</details>

## 9. Interview questions

**Q: How can you stop SNI spoofing / domain fronting with AWS Network Firewall?**
A: Resolved IP validation (destination must match a Route 53 Resolver answer), TLS inspection with TLS + HTTP host rules in NG (fronted requests are checked separately), and DNS Firewall for the lookups themselves.

**Q: When would you use a NAT/Proxy firewall instead of a routed firewall?**
A: When you want filtering plus managed NAT and explicit-proxy semantics in one component, with no route changes for web traffic. Not when you must preserve client IPs or attach to a TGW.

**Q: How do you write firewall rules for workloads whose IPs constantly change?**
A: Tag-based resource groups (EC2 by tags), container associations (ECS/EKS), managed prefix lists, or context-aware rules (VPC/subnet/SG IDs on TGW-attached firewalls), instead of hard-coded IPs.

## 10. How to explain this to a student

"These new features each fix one weakness: people dodging the checkpoint (Automated Internet Firewall), people lying about where they're going (resolved IP validation), and guests who keep changing their faces (containers and context rules). The NAT/Proxy firewall is a checkpoint that also gives every car a company number plate."

---
**Next:** [Module 14: Security, IAM and Infrastructure as Code](M14-security-iam-iac.md). Now we secure the firewall itself: who may change rules, encryption, private API access, and building it all reproducibly with Terraform.
