# Module 15: Troubleshooting and Operations

> **Course:** AWS Network Firewall from zero · **Module 15 of 16**
> **Before this:** [Module 14: Security, IAM and Infrastructure as Code](M14-security-iam-iac.md) · **After this:** [Module 16: Capstone and interview prep](M16-capstone-interview-prep.md)
> **Time:** 3.5 hours (1.5 h reading, 2 h lab) · **Cost:** about **$1.50** (Lab 11)
> **Guide pages:** Troubleshooting (pp. 516-545), Quotas (pp. 553-557)

---

## 1. Why this module matters

In real jobs you spend more time **fixing** firewalls than building them. And in interviews, "traffic is blocked, how do you troubleshoot?" is the most common Network Firewall question.

The good news: almost every problem falls into **five boxes**. Learn the boxes and a fixed order to check them, and you'll stay calm when production is down.

## 2. Real-world example

Monday 9:05. A ticket: *"Our payment service can't reach the bank API since this morning."*

A junior engineer starts editing rules at random. A senior engineer does this instead:

1. **Is traffic even reaching the firewall?** Checks the route table of the payment subnet. Yes, it points to the firewall endpoint in the same AZ.
2. **Is the return path the same?** Checks the NAT/IGW side. Yes.
3. **What does the firewall say?** Searches the alert log for the bank's domain. Finds: `"action":"blocked"`, `"signature_id":2201000`, `"engine":"fw"`.
4. **What does that mean?** sid 2201000 = the Next Generation **firewall default action** dropped it. So no rule allowed it.
5. **Why?** Over the weekend the bank moved its API to a new domain, `api2.bank.example`. Only `api.bank.example` was on the allowlist.
6. **Fix:** a pull request adding the new domain. Applied in 10 minutes. Ticket closed with the log line as proof.

The senior engineer didn't guess. They walked the path and let the **logs** answer.

## 3. The five boxes (where firewall problems live)

```mermaid
flowchart LR
  A[1. Routing<br/>does traffic reach<br/>the firewall?] --> B[2. Symmetry<br/>does the reply come<br/>back the same way?]
  B --> C[3. Policy and rules<br/>what decided?]
  C --> D[4. Logging and visibility<br/>can I see it?]
  D --> E[5. Limits<br/>quotas, timeouts, scale]
```

Always check **in this order**. A perfect rule is useless if routing skips the firewall.

| Box | Typical symptom | First thing to check |
|---|---|---|
| 1. Routing | Blocked sites work; logs are empty | Subnet route table: `0.0.0.0/0` → firewall endpoint (`vpce-...`) in the **same AZ** |
| 2. Symmetry | Connections hang or time out, randomly | IGW edge route table / NAT route back to the firewall; TGW appliance mode; `StreamExceptionPolicyPackets` metric |
| 3. Policy and rules | Wrong things allowed or blocked | Alert log `signature_id`, `action`, `engine`; policy default action; rule order; `HOME_NET` |
| 4. Logging | "No logs" | Logging configuration exists; correct log group; 3-12 minute delay; rules that log |
| 5. Limits | Drops under load, long-lived connections die | Quotas, 350-second idle timeout, scaling, NAT port errors |

## 4. Box 1 and 2: routing and symmetry (pp. 517-525)

### Is my routing symmetric? The AWS test (p. 518)

The guide gives a neat trick. Add this rule (Classic, Suricata):

```
alert tcp any any -> any any (msg:"Routing is symmetric. You can safely remove this test rule."; flow:established; sid:123456;)
```

`flow:established` only matches when the firewall saw **both** sides of the TCP handshake. So:

- You see this alert for your test connection → the firewall saw both directions → **symmetric**. 
- No alert → the reply took another path → **asymmetric**.

Bonus check: take the `flow_id` from the alert and search the **flow** log. You should see two records (request and response). Only the request? The return path skips the firewall (or a security group / NACL blocks the reply).

You can also use **VPC Reachability Analyzer** to check the path.

### Common asymmetry causes

| Cause | Fix |
|---|---|
| IGW edge route table missing the route back to the firewall endpoint | Add `protected CIDR → vpce-...` in the edge route table (per AZ) |
| AZ-a subnet uses the AZ-b endpoint (or the other way) | Each AZ's route table points to **its own** AZ's endpoint |
| Transit Gateway without **appliance mode** on the inspection VPC attachment | Turn appliance mode on (p. 522) |
| Classic stateless rule that **passes** one direction only | Forward **both** directions to the stateful engine (write rule pairs) |

**How does asymmetry show up in metrics?** Packets the stateful engine can't match to a known flow hit the **stream exception policy**. Watch the CloudWatch metric `StreamExceptionPolicyPackets`. A high value = likely asymmetric routing.

| Stream exception setting | What happens to those packets |
|---|---|
| Drop | Dropped (counted in `DroppedPackets` too) |
| Reject | TCP reset sent (counted in `RejectedPackets`) |
| Continue (**Classic only**) | Still evaluated by rules; a high count isn't automatically bad |

### Other "random drops" causes (pp. 523-525)

- **Long idle connections.** Network Firewall sits behind a Gateway Load Balancer with a **350-second TCP idle timeout**. A database connection idle for 10 minutes is silently forgotten; the next packet is dropped. Fix: TCP keep-alive shorter than 350 s on client/server, or raise the idle timeout in the firewall policy settings.
- **NAT gateway out of ports.** Check the NAT metric `ErrorPortAllocation`.
- **Sudden traffic spikes.** Each endpoint scales automatically up to **100 Gbps**, but scaling takes minutes. During a very sudden spike, the firewall **fails closed** (drops rather than letting traffic pass uninspected). Planning a big launch? Tell AWS Support in advance.
- **Endpoint creation fails / "Availability Zone is not supported".** Some constrained AZs don't support Network Firewall. Use another AZ.

## 5. Box 3: policy and rules

### Next Generation policies (pp. 543-545)

| Symptom | Likely cause | What to do |
|---|---|---|
| Traffic dropped but you never wrote a deny rule | The firewall engine is **drop by default**: nothing accepted it | Add an accept rule. Confirm with the `FirewallDefaultActionApplied` metric and alert sid **2201000** |
| Rule at a later hook (for example HTTP) never matches | The connection was dropped at an **earlier** hook | Set **accept prior hooks** (`<`) on the rule, or add accept rules for the earlier hooks |
| TLS-inspected site blocked even with an allow rule | You need **two** rules: TLS `client_hello` (SNI) **and** HTTP (Host) | Add the missing one |
| TLS connection reset right after ClientHello (`Connection reset by peer`) | No rule accepted the SNI at the TLS hook | Add the TLS SNI accept rule |
| Monitor mode on, but traffic isn't blocked | That's what monitor mode **does** | Switch policy mode to **Enforce** |
| Monitor mode on, but some traffic **is** still blocked | Exceptions: TLS-layer resets (bad SNI), revocation checks with Drop/Reject, Route 53 resolved IP validation | Check TLS logs and resolved-IP settings |
| Alerts from two engines, which is which? | Field `engine` in the alert log | `fw` = firewall engine, `td` = IPS engine |

**Pro tip:** when you don't know what's happening, put the policy in **monitor mode** for a few minutes. Every match and every default action gets logged, nothing is blocked, and you can trace the connection hook by hook. Then switch back to enforce.

### Classic policies (pp. 527-531)

| Symptom | Likely cause | Fix |
|---|---|---|
| A `drop` rule exists but traffic passes | **Action order**: `pass` rules are evaluated **before** `drop`. A broad pass rule wins | Remove/narrow the pass rule, or use **strict order** with `drop_established` + `alert_established` defaults |
| Strict order, but a lower `pass tcp` rule acts before a higher `http` rule | The engine sees TCP **before** it knows the app protocol is HTTP | Add `flow:to_server;` to the TCP pass rule so it waits for the app layer |
| Outside hosts can start connections to you | `<>` (both directions) or missing `flow:to_server` | Use `->` + `flow:to_server`, with default `drop_established` |
| Managed rule groups don't fire in a central inspection VPC | `HOME_NET` = the **inspection** VPC's CIDR only | Override `HOME_NET` in the policy with all spoke CIDRs |
| A rule matches only sometimes | Flow hit an inspection limit (for example TCP reassembly depth) | Use `stream-event:reassembly_depth_reached;` to detect it |

## 6. Box 4: logging (pp. 526-527)

| Symptom | Why | Fix |
|---|---|---|
| No logs at all | No logging configuration, or wrong log group | `aws network-firewall describe-logging-configuration --firewall-name NAME` |
| "Logs are missing!" (just after testing) | Delay: CloudWatch Logs **3-6 min**, S3 **8-12 min** | Wait |
| No alert logs for traffic dropped by the **default action** (Classic strict order) | `drop_established` alone doesn't log | Also set `alert_established` (or `alert_strict`) |
| No alert for a Classic `pass` rule | Pass rules log only with the `alert` keyword | Add `alert;` to the rule options |
| TLS log group empty | TLS logs only record TLS errors and REVOKED/UNKNOWN revocation results | Probably nothing is wrong |

## 7. Box 5: quotas you should know (pp. 553-557)

| Quota | Default | Can increase? |
|---|---|---|
| Firewalls per account per Region | 5 | Yes |
| Firewall policies per Region | 20 | Yes |
| Stateful / stateless rule groups per Region | 50 each | Yes |
| TLS inspection configurations per Region | 20 | Yes |
| Stateful rule groups per policy (Classic) | 20 | No |
| Stateful rules per Classic policy | 30,000 | Yes |
| Firewall rules per NG policy | 30,000 | No |
| IPS rules per NG policy | 50,000 | No |
| Firewall / IPS rule groups per NG policy | 20 each | No |
| Max length of one Suricata rule | 8,192 characters | No |
| Max Suricata rules string per rule group | 2,000,000 bytes | No |
| Throughput per firewall endpoint (AZ) | up to 100 Gbps | Talk to AWS |

Before a big project, check **Service Quotas** in the console. "We hit 5 firewalls in a Region" is a classic surprise in multi-team accounts.

## 8. Day-2 operations checklist

| How often | Task |
|---|---|
| Every change | Rules change via Git + pull request; `terraform plan` reviewed; test in **monitor mode** first (NG) |
| Daily | Glance at the dashboard: `DroppedPackets`, `FirewallDefaultActionApplied`, `StreamExceptionPolicyPackets` |
| Weekly | Top 10 blocked domains/IPs from Logs Insights: real attacks or a missing allow rule? |
| Monthly | Check for drift (`terraform plan` with no changes expected); review who has IAM access; check the bill |
| Before launches | Capacity talk with AWS Support; quotas |
| Always on | Alarms on drops spike, CloudTrail alerts on policy/logging/delete-protection changes |

## 9. Lab 11: break-and-fix (five broken setups)

You'll build the Classic firewall, then a script breaks it in one of five ways. It shows you only a **user ticket**, like real life. You find the cause with the five boxes, then check the solution.

### Cost warning

> Classic firewall: **$0.395/hour**. All five exercises take about 2-3 hours: **about $1-1.50**. If you stop halfway, run the cleanup and continue another day.

### Step 0: Start the firewall

```bash
cd ~/lab/terraform/base
terraform init -upgrade
terraform apply -var enable_classic_firewall=true -var enable_logging=true      # ~10 minutes
terraform output routing_mode        # THROUGH FIREWALL vpce-...
```

On the **test instance** (Session Manager), create the test helper once:

```bash
t() { printf '%-28s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED/TIMEOUT"; }
check() { t https://example.org; t https://example.com; t http://example.com; t https://www.google.com; }
check
```

**Healthy baseline** (write it down): example.org BLOCKED, example.com 200, http://example.com BLOCKED, google 200.

### Your toolbox (in CloudShell)

```bash
cd ~/lab/terraform/base
VPC=$(terraform output -raw vpc_id)

# Box 1-2: routes
aws ec2 describe-route-tables --filters Name=vpc-id,Values=$VPC \
  --query 'RouteTables[].{Name:Tags[?Key==`Name`]|[0].Value,Routes:Routes[].[DestinationCidrBlock,GatewayId,VpcEndpointId]}' --output json

# Box 3: policy and rules
aws network-firewall describe-firewall-policy --firewall-policy-name nfw-lab-classic-policy --query 'FirewallPolicy' --output json
aws network-firewall describe-rule-group --rule-group-name nfw-lab-classic-suricata --type STATEFUL \
  --query 'RuleGroup.RulesSource.RulesString' --output text

# Box 4: logging
aws network-firewall describe-logging-configuration --firewall-name nfw-lab-classic
aws logs tail /nfw-course/classic/alert --since 10m --format short | tail -5

# Box 2: asymmetry metric (sum over the last 15 minutes)
aws cloudwatch get-metric-statistics --namespace AWS/NetworkFirewall --metric-name StreamExceptionPolicyPackets \
  --dimensions Name=FirewallName,Value=nfw-lab-classic Name=Engine,Value=Stateful \
  --start-time $(date -u -d '-15 min' +%FT%TZ) --end-time $(date -u +%FT%TZ) --period 900 --statistics Sum
```

(If the metric query returns no datapoints, open **CloudWatch → Metrics → AWS/NetworkFirewall** and look there; the dimension names are shown in the console.)

### The exercises

For each number: break, read the ticket, run `check` on the instance, investigate with the toolbox, write down your answer, **then** open the solution, then fix.

```bash
cd ~/lab/scripts
./nfw-lab11-break.sh 1       # then 2, 3, 4, 5 (one at a time)
# ... investigate ...
./nfw-lab11-break.sh fix     # Terraform puts everything back (2-3 minutes)
```

Notice: **every fix is the same command**. Because the whole setup is in Terraform, "fix" = "make reality match the code again". That's the power of IaC from Module 14.

### Lab 11 solutions (try first!)

<details><summary>Break 1: blocked site works, logs empty</summary>

**Box 1, routing.** The protected subnet's `0.0.0.0/0` route was changed to point at the **internet gateway** (`igw-...`) instead of the firewall endpoint (`vpce-...`). Traffic skips the firewall completely, so nothing is blocked and nothing is logged.

How you'd spot it: in the route table list, `nfw-lab-rt-protected-...` shows `0.0.0.0/0 → igw-...`.

Real life: someone "temporarily" bypassed the firewall during an incident and forgot. Prevent with IaC + drift checks + a CloudTrail alert on `ReplaceRoute`.
</details>

<details><summary>Break 2: HTTPS calls hang or time out</summary>

**Box 2, symmetry.** The IGW edge route table lost the route `10.0.2.0/24 → vpce-...`. Requests go out **through** the firewall; replies come back from the internet gateway **directly** to the instance. The firewall sees only half of each connection, can't track it, and the stream exception policy drops the out-of-state packets.

How you'd spot it: `nfw-lab-rt-igw-edge` has no route to the protected CIDR; `StreamExceptionPolicyPackets` goes up.
</details>

<details><summary>Break 3: drops stopped working, rules file unchanged</summary>

**Box 3, policy.** The policy now overrides `HOME_NET` with `192.168.0.0/16`. All our rules say `$HOME_NET any -> $EXTERNAL_NET ...`. The test instance (10.0.2.x) is no longer "home", so **no rule matches**, and Classic action order passes everything by default.

How you'd spot it: `describe-firewall-policy` shows `PolicyVariables.RuleVariables.HOME_NET = 192.168.0.0/16`. Also: no alerts at all, not even the ICMP alert.

Real life: the opposite mistake is more common: a central inspection VPC where `HOME_NET` is only the inspection VPC CIDR, so rules ignore spoke traffic.
</details>

<details><summary>Break 4: drop rules exist but nothing is dropped</summary>

**Box 3, rules.** Someone added `pass tcp $HOME_NET any -> $EXTERNAL_NET any (flow:to_server; sid:100099;)` "temporarily". In **action order**, all `pass` rules are evaluated **before** `drop` rules, so this broad pass wins for every TCP flow. ICMP is still alerted (it's not TCP), which is a nice clue.

How you'd spot it: the rules string ends with sid 100099. Alert log shows no `blocked` actions for TCP.

Real life fix: remove the broad pass rule; or move to strict order so rule position matters.
</details>

<details><summary>Break 5: no new alerts for the auditor</summary>

**Box 4, logging.** The firewall's logging configuration was removed. Blocking still works (check shows example.org BLOCKED), but nothing is written to `/nfw-course/classic/alert` any more.

How you'd spot it: `describe-logging-configuration` returns an empty `LogDestinationConfigs` list. Note the old log events are still in the log group, which can fool you: look at the timestamps.

Prevent: explicit IAM Deny on `UpdateLoggingConfiguration` for most people (Module 14) and a CloudTrail alert on it.
</details>

### Step 6: Cleanup

```bash
cd ~/lab/terraform/base
terraform apply -var enable_classic_firewall=false -var enable_logging=false
terraform output routing_mode          # DIRECT TO INTERNET GATEWAY
cd ~/lab/scripts && ./nfw-cost-check.sh
```

Verify: the firewall table is empty. If you're done for the week, also `terraform destroy` in `~/lab/terraform/base`.

## 10. Key takeaways

- Troubleshoot in a fixed order: **routing → symmetry → policy/rules → logging → limits**.
- "Blocked site works + no logs" = traffic isn't going through the firewall.
- "Random hangs" = usually **asymmetric routing**; check edge/NAT/TGW routes and `StreamExceptionPolicyPackets`.
- NG: dropped without a deny rule = **drop by default**; check `FirewallDefaultActionApplied` / sid 2201000. Use **monitor mode** to trace.
- Classic: drop not working = a **pass rule wins in action order**, or `HOME_NET` is wrong.
- Logs are delayed (3-12 minutes). Default-action drops need an alert default to be logged.
- Know the key quotas: 5 firewalls/Region, 20 rule groups per policy, 30,000 firewall + 50,000 IPS rules per NG policy, 100 Gbps per endpoint.

## 11. Quick quiz

1. A blocked website works and the alert log is empty. What do you check first?
2. Which metric hints at asymmetric routing?
3. What does the `flow:established` test rule prove when it fires?
4. NG policy, no deny rules, traffic is dropped. Why, and which metric confirms it?
5. Classic policy in action order: you have `drop tls ... example.org` and `pass tcp any any`. Is example.org blocked?
6. A database connection through the firewall breaks after ~6 minutes idle. Why?
7. You enabled monitor mode but some TLS connections are still reset. Name one possible reason.

<details><summary>Answers</summary>

1. The subnet's route table: does `0.0.0.0/0` point to the firewall endpoint in the same AZ?
2. `StreamExceptionPolicyPackets`.
3. The firewall saw both directions of the TCP handshake, so routing is symmetric.
4. The firewall engine is drop by default; nothing accepted it. `FirewallDefaultActionApplied` (alert sid 2201000).
5. No. Pass rules are evaluated first in action order; the broad pass wins.
6. The Gateway Load Balancer behind the firewall has a 350-second idle timeout. Use keep-alives under 350 s or raise the idle timeout.
7. TLS-layer resets (missing/mismatched SNI), revocation checks with Drop/Reject, or resolved IP validation.
</details>

## 12. Interview questions

**Q: Users report intermittent timeouts after a firewall was added. Walk me through your troubleshooting.**
A: Check routing per AZ (subnet RT → same-AZ endpoint), then the return path (IGW edge RT, NAT subnet RT, TGW appliance mode). Look at `StreamExceptionPolicyPackets` and run the `flow:established` symmetry test. Then check idle timeouts (350 s) and NAT `ErrorPortAllocation`. Only then look at rules.

**Q: A drop rule isn't dropping. Why?**
A: Classic action order: a pass rule matched first. Or `HOME_NET` doesn't include the source. Or traffic isn't routed through the firewall. Or a lower-layer pass rule acted first in strict order (missing `flow:to_server`). Prove it with alert logs.

**Q: How does Network Firewall behave under a sudden traffic spike?**
A: It scales per endpoint automatically (up to 100 Gbps) but scaling takes minutes. During a sudden burst it **fails closed** and may drop packets. For planned events, contact AWS Support ahead of time.

**Q: How do you safely roll out a new rule set?**
A: In Git with review; for NG use monitor mode first and check alert logs (by `engine`) for unexpected matches; then enforce. For Classic, deploy alert-only versions first. Watch drop metrics after enforcement and have a quick rollback (revert + apply).

**Q: Logs show nothing for traffic dropped by the default action. Why?**
A: In Classic strict order, `drop_established` doesn't log by itself; add `alert_established`. Also check the logging configuration exists and allow for 3-12 minutes delivery delay.

**Q: What quotas have bitten you or could bite a team?**
A: 5 firewalls per Region (adjustable), 20 rule groups per policy (fixed), rule capacity, 8,192-character Suricata rule length (large IP lists → use IP set references), 1 TLS inspection config per policy.

## 13. How to explain this to a student

"When a road checkpoint has a problem, ask in order: Are cars even driving through the checkpoint? Do they come back through the same lane? What did the guard's rulebook say? Did the guard write it in the logbook? Is the checkpoint just overloaded? Ninety percent of the time the answer is in the first two questions, not in the rulebook."

---
**Next:** [Module 16: Capstone and interview prep](M16-capstone-interview-prep.md). Time to put it all together: you'll design and build secure egress for a 3-tier app, write a runbook, and prepare for interviews.
