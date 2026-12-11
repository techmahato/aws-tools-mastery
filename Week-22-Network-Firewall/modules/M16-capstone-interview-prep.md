# Module 16: Capstone and Interview Prep

> **Course:** AWS Network Firewall from zero · **Module 16 of 16 (final)**
> **Before this:** [Module 15: Troubleshooting and operations](M15-troubleshooting-operations.md) · **After this:** you're done! Back to the [course outline](../00-course-outline.md)
> **Time:** 4-5 hours (3 h capstone, 1-2 h interview practice) · **Cost:** about **$3** if you do the capstone in one sitting
> **Guide pages:** whole guide; mainly Next Generation policies, Managed rule groups, Logging, Architectures

---

## 1. What you'll do

Three things:

1. **Capstone project:** design, build, test and document "Secure egress for a 3-tier app". This uses almost everything from Modules 1-15.
2. **Interview prep:** 35 questions with short model answers, grouped by topic.
3. **Teaching kit:** explain Network Firewall to a student in 5 minutes with one diagram.

## 2. The capstone story

> You join "ShopFast", a small online shop. Their app runs in one VPC across **2 AZs**. A security audit found that the app servers can reach **any** website. The auditor wants:
>
> 1. Outbound internet only to **approved domains**: AWS APIs, the Python package index, and GitHub (for deployments).
> 2. Protection against **known bad destinations** (malware, attack infrastructure).
> 3. **Old TLS versions** blocked, and no code pastes to gist.github.com.
> 4. **Evidence**: logs of what was blocked, and an alarm when blocks spike.
> 5. A **runbook** so the on-call engineer knows what to do at 3 AM.
> 6. Everything must be **repeatable** (code, not clicks), highly available (2 AZs) and the rollout must not break production.

Our lab VPC plays the role of ShopFast's app VPC. The test instances play the app servers.

## 3. Design first (do this on paper before touching AWS)

Answer these, then compare with the model design below.

1. Distributed or centralized firewall? Why?
2. How many firewall endpoints? In which subnets?
3. What do the route tables look like (protected subnets, firewall subnets, IGW edge)?
4. Next Generation or Classic policy? Which default action?
5. Which engine does the domain allowlist go into? The managed threat rules? The TLS-version rule?
6. How do you roll out without breaking production?
7. What do you log, where, and for how long? What alarm?
8. What does it cost per month (2 AZs, 24x7, ~500 GB/month)?

<details><summary>Model design</summary>

1. **Distributed** (one VPC, no Transit Gateway). Simple routing, small blast radius.
2. **Two endpoints**, one per AZ, in dedicated small firewall subnets (`/28`).
3. Protected subnet in AZ-a: `0.0.0.0/0 → endpoint-a`; in AZ-b: `0.0.0.0/0 → endpoint-b`. Firewall subnets: `0.0.0.0/0 → IGW`. IGW edge RT: `10.0.2.0/24 → endpoint-a`, `10.0.3.0/24 → endpoint-b`. Same-AZ, symmetric.
4. **Next Generation**, firewall default action **Drop** (allowlist), policy mode **Monitor first**, then Enforce.
5. Domain allowlist → **firewall engine** (domain lists in NG are allowlist-only). Managed threat groups → **IPS engine**. TLS version + gist rules → **IPS engine** (they're threat/abuse checks, Suricata-based).
6. **Monitor mode** for a few days, read alert logs filtered by `engine`, fix the allowlist, then switch to **Enforce**. Keep rollback ready (switch back to monitor).
7. **Alert + flow** logs to CloudWatch Logs (or S3 for long-term, cheaper). Retention per policy (labs: 1 day; prod: 90+ days in S3). Alarm on `DroppedPackets` spike, and CloudTrail/EventBridge alerts on policy changes.
8. Endpoints: 2 × $0.395 × 730 h ≈ **$577/month**. Data: 500 GB × $0.065 ≈ **$33**. Plus logs and NAT if used (NAT hourly charge waived when chained with the firewall, check pricing). Roughly **$610+/month** before logs. (Prices checked on 10 Dec 2026 for us-east-1: check again.)
</details>

### Target architecture

```mermaid
flowchart TB
  Internet((Internet)) --- IGW[Internet gateway<br/>+ edge route table]
  subgraph VPC[ShopFast VPC 10.0.0.0/16]
    subgraph AZA[AZ a]
      FWA[Firewall endpoint a<br/>10.0.0.0/28]
      APPA[App server<br/>10.0.2.0/24]
    end
    subgraph AZB[AZ b]
      FWB[Firewall endpoint b<br/>10.0.0.16/28]
      APPB[App server<br/>10.0.3.0/24]
    end
  end
  APPA -- "0.0.0.0/0" --> FWA
  APPB -- "0.0.0.0/0" --> FWB
  FWA --> IGW
  FWB --> IGW
  IGW -- "10.0.2.0/24" --> FWA
  IGW -- "10.0.3.0/24" --> FWB
  FWA & FWB -. alert + flow logs .-> CW[(CloudWatch Logs<br/>+ alarm)]
```

Policy layout:

| Section | Content | File |
|---|---|---|
| Firewall engine | Domain allowlist: `.amazonaws.com`, `pypi.org`, `files.pythonhosted.org`, `.github.com`, `.githubusercontent.com` | `~/lab/rules/capstone-allowlist.json` |
| Firewall default action | **Drop** | |
| IPS engine | Old TLS blocked, gist.github.com blocked | `~/lab/rules/lab04-ips.rules` |
| IPS engine (managed) | `AttackInfrastructureActionOrder`, `MalwareDomainsActionOrder` | via `MANAGED=` |
| Policy mode | **Monitor** first, then **Enforce** | |

## 4. Capstone lab

### Cost warning

> **Two** firewall endpoints = 2 × $0.395 = **$0.79/hour**. Plan 3 hours in one sitting: **about $2.50-3**. If you must stop, run the cleanup (Step 8) and start again later. Don't leave it running overnight (that's ~$10).

### Step 1: Two AZs

```bash
cd ~/lab/terraform/base
terraform init -upgrade
terraform apply -var az_count=2          # 2 firewall subnets, 2 protected subnets, 2 test instances
terraform output test_instance_ids
```

### Step 2: Create the firewall in MONITOR mode

```bash
cd ~/lab/scripts
MANAGED="AttackInfrastructureActionOrder,MalwareDomainsActionOrder" \
  ./nfw-ng-up.sh capstone ../rules/capstone-allowlist.json ../rules/lab04-ips.rules MONITOR DROP
```

At the end the script prints a `terraform apply` command with `az_count=2` and **two** endpoint IDs in AZ order. **Run it.** Then:

```bash
cd ~/lab/terraform/base && terraform output routing_mode     # THROUGH FIREWALL vpce-...,vpce-...
```

If the policy step fails with a capacity error, remove `MalwareDomainsActionOrder` from `MANAGED`, run `./nfw-ng-down.sh capstone`, and try again (same lesson as Lab 6).

### Step 3: Test in monitor mode (nothing should be blocked)

On **each** test instance (Session Manager):

```bash
t() { printf '%-36s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED/TIMEOUT"; }
t https://pypi.org/simple/
t https://github.com
t https://gist.github.com
t https://www.google.com
t https://example.com
t http://example.com
```

In monitor mode everything returns a code (nothing blocked), but the firewall **logs what it would have done**.

### Step 4: Read "what would have been blocked" (wait 5 minutes for logs)

```bash
aws logs tail /nfw-course/capstone/alert --since 15m --format short \
 | grep -o '"engine":"[a-z]*"\|"sni":"[^"]*"\|"hostname":"[^"]*"\|"signature":"[^"]*"' | paste -sd' ' | tr '"' ' ' | head -40
```

Or in **CloudWatch Logs Insights** (log group `/nfw-course/capstone/alert`):

```
fields @timestamp, event.engine, event.src_ip, event.tls.sni, event.http.hostname, event.alert.signature, event.alert.action
| sort @timestamp desc
| limit 50
```

Make a list: which destinations would the **firewall engine** (`fw`) block? Which would the **IPS engine** (`td`) block? Expected: google and example.com hit the firewall default action (sid 2201000), gist.github.com hits IPS sid 101. Anything **you** expected to work in the "would block" list? That's an allowlist gap. In real life you fix it here, **before** enforcing.

### Step 5: Switch to ENFORCE

```bash
cd ~/lab/scripts
./nfw-ng-set.sh capstone ENFORCE DROP
```

Wait ~1 minute, re-run the tests from Step 3. Expected:

| Test | Expected |
|---|---|
| pypi.org, github.com | 200 (or 3xx) |
| gist.github.com | BLOCKED (IPS rule 101) |
| google, example.com (https and http) | BLOCKED (not on the allowlist) |
| Session Manager | still works (`.amazonaws.com` allowed) |

Test from **both** instances. Both AZs must behave the same.

### Step 6: Alarm on a drop spike

Find the exact dimensions first (like Lab 7):

```bash
aws cloudwatch list-metrics --namespace AWS/NetworkFirewall --metric-name DroppedPackets \
  --dimensions Name=FirewallName,Value=capstone --query 'Metrics[].Dimensions' --output json | head -40
```

Create an alarm for **AZ a** (repeat for AZ b if you like):

```bash
AZ=us-east-1a   # use the value you saw
aws cloudwatch put-metric-alarm --alarm-name nfw-capstone-drops \
  --namespace AWS/NetworkFirewall --metric-name DroppedPackets --statistic Sum \
  --dimensions Name=FirewallName,Value=capstone Name=AvailabilityZone,Value=$AZ Name=Engine,Value=Firewall \
  --period 60 --evaluation-periods 1 --threshold 20 --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching
```

Trigger it from the instance in that AZ: `for i in $(seq 1 30); do curl -s -m 2 -o /dev/null https://www.google.com; done`. Wait 2-3 minutes and check the alarm state in the CloudWatch console.

### Step 7: Write the deliverables (in your repo, not in AWS)

Create `Week-22-Network-Firewall/capstone.md` with:

1. **Architecture diagram** (copy and adjust the Mermaid diagram above).
2. **Decisions table**: each design question from section 3 and your answer.
3. **Test evidence**: the table from Step 5 with your real results, and 3-5 alert log lines (remove anything account-specific like account IDs or ARNs).
4. **Monthly cost estimate** for production.
5. **Runbook** (template below).

Runbook template:

```markdown
# Runbook: ShopFast egress firewall

## Symptom: "App can't reach <domain>"
1. Check alert log for the domain (Logs Insights query: filter event.tls.sni like /<domain>/).
2. sid 2201000 + engine fw  -> not on allowlist. Is it a legit business need? -> PR to capstone-allowlist.json.
3. engine td               -> IPS/threat rule. Check the signature. Do NOT allowlist without security review.
4. No log at all           -> check routing (subnet RT -> same-AZ endpoint) and symmetry (IGW edge RT).

## Symptom: "Random timeouts"
1. Routes per AZ. 2. IGW edge RT. 3. StreamExceptionPolicyPackets metric. 4. Idle timeout (350 s).

## Alarm: nfw-capstone-drops
1. Top blocked destinations in the last 15 min (Logs Insights).
2. One source hitting many bad domains -> possible infection -> isolate instance, call security.
3. Many sources hitting one new domain -> likely a new dependency -> allowlist PR.

## Emergency rollback
./nfw-ng-set.sh capstone MONITOR DROP    # stops blocking, keeps logging. Tell security. Fix. Re-enforce.

## Never
- Point routes around the firewall "temporarily".
- Change the policy in the console (drift).
```

### Step 8: Cleanup (important: 2 AZs is double cost)

```bash
aws cloudwatch delete-alarms --alarm-names nfw-capstone-drops
cd ~/lab/scripts
./nfw-ng-down.sh capstone              # removes routes, firewall, policy, rule groups, log groups
cd ~/lab/terraform/base
terraform apply -var az_count=1        # back to 1 AZ (or: terraform destroy if you're finished with the course)
cd ~/lab/scripts && ./nfw-cost-check.sh
```

Verify: no firewalls, no `nfw-capstone-drops` alarm, no `/nfw-course/capstone` log groups.

**Finished the course?** Run `terraform destroy` in `~/lab/terraform/base` too, then `./nfw-cost-check.sh` one last time. All tables should be empty.

### Capstone self-check (grade yourself)

| Check | Points |
|---|---|
| Both AZs route through their **own** endpoint, both directions | 2 |
| Monitor-first rollout done and log review written down | 2 |
| Allowlist works; non-listed sites blocked; SSM still works | 2 |
| IPS rule and managed rules in place; you can show a `td` alert | 1 |
| Alarm created and triggered once | 1 |
| Runbook + cost estimate written | 1 |
| Everything cleaned up and verified | 1 |
| **Total** | **10** |

8+ = you're ready to talk about Network Firewall in interviews with real examples.

## 5. Interview prep: 35 questions

Tip: answer out loud in under 60 seconds each. Use "In my lab I..." stories from this course: they make answers believable.

### Basics

1. **What is AWS Network Firewall?** A managed, stateful network firewall and IPS for VPCs. Traffic is routed through firewall endpoints; a policy of rule groups decides what passes. AWS handles scaling and availability.
2. **Security groups vs NACLs vs Network Firewall?** SG: stateful, per ENI, allow-only. NACL: stateless, per subnet, allow/deny by IP/port. Network Firewall: stateful + layer 7 (domains, TLS SNI, HTTP), IPS signatures, central logging, for whole VPCs.
3. **Network Firewall vs Route 53 Resolver DNS Firewall?** DNS Firewall filters DNS queries. Network Firewall filters actual traffic (IP, SNI, Host). Use both; resolved IP validation connects them.
4. **Network Firewall vs AWS WAF?** WAF protects HTTP apps (inbound) at CloudFront/ALB/API Gateway. Network Firewall protects VPC traffic of any protocol, especially egress and east-west.
5. **What are the main building blocks?** Firewall (endpoints in subnets) → firewall policy → rule groups. Plus logging config and optional TLS inspection config.
6. **Next Generation vs Classic policy?** NG: a firewall engine (drop by default, hooks, priorities) for access control + an IPS engine (Suricata, pass by default) for threats; monitor mode. Classic: stateless engine then stateful Suricata engine with action or strict order.

### Routing and architecture

7. **Why does the firewall need its own subnet?** Its endpoint must be in a subnet whose route table sends traffic onward (to IGW/NAT), different from the protected subnets that point to the endpoint.
8. **Explain the IGW edge route table.** A route table associated with the internet gateway, so return traffic to protected subnets goes to the firewall endpoint first. Without it, routing is asymmetric.
9. **Why same-AZ endpoints?** Symmetry, AZ fault isolation and no cross-AZ data charges.
10. **What is asymmetric routing and why does it break the firewall?** Request and reply take different paths. A stateful firewall that sees one side can't track the flow; packets hit the stream exception policy and get dropped.
11. **Distributed vs centralized deployment?** Distributed: firewall per VPC, simple, isolated. Centralized: inspection VPC with Transit Gateway, fewer endpoints, east-west inspection, needs appliance mode and HOME_NET override.
12. **What is TGW appliance mode?** Makes the Transit Gateway keep both directions of a flow in the same AZ attachment of the inspection VPC. Required for symmetric inspection.
13. **Where do you put NAT relative to the firewall?** Usually workloads → firewall → NAT → IGW, so the firewall sees real private source IPs.
14. **What's a VPC endpoint association?** An extra firewall endpoint of an existing firewall in another VPC (same or shared account), billed per hour, without creating a new firewall.

### Rules and policies

15. **Firewall engine default behaviour?** Drop by default: only explicitly accepted traffic passes (allowlist). Default action configurable (Drop, Reject, Alert, Accept).
16. **What are hooks?** Points in a connection where rules run (for example new flow, TLS client hello, HTTP request). A connection must be accepted at each hook to reach the next; `<` accepts prior hooks automatically.
17. **Monitor vs enforce mode?** Monitor: evaluate and log, never block (with a few TLS/DNS exceptions). Used for safe rollout.
18. **Classic action order vs strict order?** Action order: pass → drop → reject → alert, regardless of position; pass by default. Strict order: top to bottom by priority; set default `drop_established` + `alert_established` for allowlists.
19. **What is HOME_NET?** A rule variable for "my network". Defaults to the firewall VPC CIDR. Override in centralized designs to include spoke CIDRs.
20. **Write a Suricata rule to block HTTPS to bad.example.** `drop tls $HOME_NET any -> $EXTERNAL_NET any (tls.sni; content:"bad.example"; nocase; endswith; flow:to_server; sid:1000001; rev:1;)`
21. **What's in a domain list rule group?** Targets (domains, `.` prefix for subdomains), target types (TLS_SNI, HTTP_HOST), and type allowlist/denylist (NG firewall engine: allowlist only).
22. **What are AWS managed rule groups?** AWS-maintained threat intel (malware domains, botnet C2, attack infrastructure, threat signatures). Choose the ActionOrder or StrictOrder variant to match your policy; they consume capacity.
23. **Why must SIDs be unique?** Suricata identifies rules by SID; duplicates within a policy are rejected or cause wrong matches/logs.

### TLS inspection

24. **Why TLS inspection?** Without it the firewall sees only the SNI and certificate metadata, not the URL path, headers or payload. With it, it can inspect decrypted HTTP.
25. **What do you need for outbound TLS inspection?** A CA certificate in ACM that clients trust, a TLS inspection configuration, and a new policy that references it. Exclude sensitive destinations (banking, health) and pinned-cert apps.
26. **Risks of TLS inspection?** Breaks certificate pinning, privacy/legal concerns, extra cost and latency, the CA private key becomes very sensitive.

### Logging, monitoring, troubleshooting

27. **Which logs exist?** Alert, flow and TLS logs, to CloudWatch Logs, S3 or Firehose.
28. **Which metrics do you alarm on?** `DroppedPackets` spikes, `FirewallDefaultActionApplied` (NG), `StreamExceptionPolicyPackets` (asymmetry), plus CloudTrail/EventBridge alerts on config changes.
29. **Traffic is dropped and you didn't write a deny rule (NG). Why?** Drop by default; nothing accepted it. Check sid 2201000 / `FirewallDefaultActionApplied`.
30. **Blocked site works and logs are empty. Why?** Traffic isn't routed through the firewall.
31. **Long-lived idle connections break. Why?** 350-second idle timeout of the underlying Gateway Load Balancer. Use keep-alives or raise the idle timeout.

### Security, IaC, cost

32. **How do you give app teams safe rule access?** Tag-based (ABAC) `UpdateRuleGroup` on their rule groups, explicit Deny on delete/policy/logging changes, and rules in Git with PR review.
33. **How do you deploy Network Firewall as code?** Terraform or CloudFormation for firewall, policy, rule groups, logging and routes; rules kept in files; plan/apply in a pipeline; drift checks; delete protection on in prod.
34. **How is it priced?** Per endpoint per AZ per hour ($0.395) + per GB processed ($0.065) in us-east-1 (Dec 2026); secondary endpoints and TLS inspection extra; NAT gateway hourly charge waived when used together. Always check the pricing page.
35. **How do you reduce cost?** Centralize where it makes sense, fewer AZs only if availability allows, keep traffic that doesn't need inspection off the firewall path (VPC gateway endpoints for S3/DynamoDB), set log retention and send flow logs to S3, delete unused firewalls.

### Scenario questions (practise with a whiteboard)

- "Design egress filtering for 50 VPCs in 3 accounts." (Module 12)
- "A new SaaS vendor must be reachable from 10 apps by tomorrow. Walk me through the change." (allowlist PR, monitor, enforce, logs)
- "Security says a server is talking to a botnet. How would the firewall help you find and stop it?" (managed rules, alert logs by src_ip, drop, isolate)
- "After enabling the firewall, deployments from GitHub fail." (allowlist, both `.github.com` and `.githubusercontent.com`, check alert logs)

## 6. Teaching kit: explain Network Firewall in 5 minutes

**The one diagram** (draw it live):

```mermaid
flowchart LR
  S[Server] -->|1. route sends traffic| G{Guard:<br/>firewall endpoint}
  G -->|2. rulebook says OK| I((Internet))
  I -->|3. reply comes back<br/>the SAME way| G
  G --> S
  G -.->|4. writes everything down| L[(Logbook:<br/>logs)]
```

**The 5-minute script:**

1. **(1 min) The problem.** "Your servers can talk to the whole internet. If one gets hacked, it can send your data anywhere. Security groups can't say 'only github.com'."
2. **(1 min) The guard.** "Network Firewall puts a guard in the road. The road is the **route table**: we change it so every packet must pass the guard. One guard per AZ."
3. **(1 min) The rulebook.** "The guard follows a **policy**, made of **rule groups**. One part is a strict door list: only these domains may pass, everything else is stopped. Another part is a threat expert who looks for known bad things."
4. **(1 min) The same lane back.** "Replies must come back through the same guard, or the guard gets confused and blocks them. That's why we also change the internet gateway's route table."
5. **(1 min) The logbook.** "Every block is written down: who, where, which rule. That's how we prove security to auditors and debug problems."

**Common student questions and short answers:**

| Question | Answer |
|---|---|
| "Isn't a security group enough?" | SGs filter by IP and port. They can't understand domain names or attacks. |
| "Does it slow things down?" | A little latency, but it scales automatically per AZ. |
| "Why is it so expensive?" | You pay per hour per AZ for a managed, highly available service. Labs: always clean up. |
| "Can it read HTTPS?" | It sees the domain name (SNI) by default. To see inside, you need TLS inspection. |

## 7. Key takeaways (whole course)

- The firewall only works if **routing** sends traffic through it, **both ways**, in the **same AZ**.
- **Policy → rule groups → rules.** NG: firewall engine (allowlist, drop by default) + IPS engine (threats).
- Roll out with **monitor mode**, read the logs, then **enforce**.
- **Logs + metrics + CloudTrail** are your eyes. Troubleshoot in order: routing, symmetry, rules, logging, limits.
- **Least-privilege IAM** + **IaC** keep the firewall correct over time.
- It costs money every hour: **always clean up** and run `nfw-cost-check.sh`.

## 8. Quick quiz (final)

1. List the three route tables you must touch for a distributed firewall with an internet gateway.
2. Why roll out in monitor mode first?
3. Which engine holds a domain allowlist in a Next Generation policy?
4. What two things make a capstone answer convincing in an interview?
5. What's the last command you run after any lab?

<details><summary>Answers</summary>

1. Protected (app) subnet RTs, firewall subnet RT, IGW edge RT.
2. To see what **would** be blocked without breaking production, then fix the allowlist before enforcing.
3. The firewall engine.
4. Real lab evidence (log lines, test results) and clear trade-offs (cost, availability, rollout).
5. `./nfw-cost-check.sh` (and make sure every table is empty).
</details>

## 9. After the course

- Update `LEARNER-PROFILE.md`: quiz scores, what felt hard, capstone score.
- Add the capstone to your portfolio/GitHub (no account IDs, ARNs or keys).
- Write a short LinkedIn post or blog: "What I learned building an egress firewall on AWS".
- Next ideas: AWS Firewall Manager for multi-account policy, Route 53 Resolver DNS Firewall, Gateway Load Balancer with third-party appliances.

---
**Congratulations, you've finished AWS Network Firewall from zero!** Go back to the [course outline](../00-course-outline.md) to review any module.
