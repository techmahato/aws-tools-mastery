# Module 9: Managed Rule Groups and Threat Intelligence

> **Course:** AWS Network Firewall from zero · **Module 9 of 16**
> **Before this:** [Module 8: Classic rules and Suricata](M08-classic-rules-and-suricata.md) · **After this:** [Module 10: Logging and monitoring](M10-logging-and-monitoring.md)
> **Time:** 2 hours (lab ~1 hour) · **Cost:** ~$0.80 (most AWS managed rule groups have no extra charge; Marketplace ones do)
> **Guide pages:** Managed rule groups (pp. 281-314)

---

## 1. Real-world example

A startup's DevOps team (three people) can't follow every new malware family, botnet and crypto-mining pool. But AWS sees attack traffic across the whole cloud, and runs **MadPot**, a huge honeypot network. AWS turns that intelligence into **managed rule groups** and updates them for you, as often as daily.

The startup adds three managed rule groups to its IPS section, in alert mode first. In week one the logs show an EC2 instance trying to reach a known crypto-mining pool: a leaked access key had been used to start a miner. Without writing a single rule, they caught it.

## 2. The three families of AWS managed rule groups (p. 281)

| Family | What it blocks | Examples of rule group names |
|---|---|---|
| **Active threat defense** | Infrastructure AWS sees attacking **right now**: malware staging URLs, botnet command and control, crypto-mining pools | `AttackInfrastructureActionOrder` / `...StrictOrder` |
| **Domain and IP lists** | Domains known or suspected for malware/botnets, and abused legit domains | `MalwareDomains...`, `BotNetCommandAndControlDomains...`, `AbusedLegitMalwareDomains...`, `AbusedLegitBotNetCommandAndControlDomains...` |
| **Threat signatures** | Suricata signatures by category: botnets, exploits, malware, web attacks, phishing, scanners, attack responses (IOC), fair use, emerging threats | `ThreatSignaturesBotnet...`, `ThreatSignaturesIOC...`, `ThreatSignaturesMalware...`, `ThreatSignaturesExploits...` and more |

Most AWS managed rule groups are **free** for Network Firewall customers (p. 281). **AWS Marketplace** rule groups from partners cost extra.

## 3. StrictOrder vs ActionOrder names (and NG)

Every managed group exists twice: `...StrictOrder` and `...ActionOrder`. 

| Your policy | Which variant | How you reference it |
|---|---|---|
| Classic, strict order | `...StrictOrder` | `arn:aws:network-firewall:REGION:aws-managed:stateful-rulegroup/NAME` |
| Classic, action order | `...ActionOrder` | same `stateful-rulegroup` form |
| **Next Generation** | **`...ActionOrder`**, in the **IPS section** | **`arn:aws:network-firewall:REGION:aws-managed:ips-rulegroup/NAME`** |

In NG, managed groups are "IPS-typed copies" with the same rules, evaluated by the IPS engine in action order (pp. 282, 288). In the console, ticking **Enable Active Threat Defense** on an NG policy adds `AttackInfrastructureActionOrder` for you.

## 4. Active threat defense in a bit more detail (pp. 281-287)

- Uses **verified** indicators (IPs, domains, URLs) to keep false positives low; AWS removes indicators when the threat stops.
- Filters **inbound and outbound** for TCP, TLS, HTTP and outbound UDP.
- Max rule capacity per group: **15,000** (its own limit).
- Works well with **Amazon GuardDuty**: threats GuardDuty finds can be blocked by this group.
- **Deep threat inspection** (announced): AWS may analyse service logs of traffic processed by these groups to improve the indicators. **You can opt out** in the console/API.

## 5. Threat signature groups: updates and notifications (pp. 289-303)

- Updated **daily to weekly**.
- One **SNS topic** for all threat signature groups. Find its ARN in the console (rule group details) and subscribe your email or a Slack/Chatbot integration.
- You can **copy** a managed group's rules (`describe-rule-group --rule-group-arn ...`) into your own rule group to edit them, but then **you** must keep it updated.

## 6. False positives and how to handle them

Real companies follow this order:
1. Add managed groups. If you're nervous, start with an **NG policy in Monitor mode**, or (Classic) use the console's **"Run in alert mode"** override for that group.
2. Watch alert logs for a week.
3. For a false positive on trusted traffic:
   - NG: an `accept:flow,pass:flow` firewall rule for that specific trusted traffic **bypasses the IPS** (Module 7). Keep it narrow.
   - Classic: a higher-priority `pass` rule in your own group (strict order).
4. Switch to enforce.

### Common trap: `HOME_NET` in centralized designs (p. 528)

Managed rules are written with `$HOME_NET` and `$EXTERNAL_NET`. In a **central inspection VPC**, `HOME_NET` defaults to the **inspection VPC's** CIDR, not your app VPCs. Result: rules silently don't match. **Fix: set the policy's `HOME_NET` variable to all your VPC CIDRs** (Module 12).

## 7. AWS Marketplace rule groups (pp. 304-309)

Partners (security vendors) sell rule groups through AWS Marketplace.
- Subscribe in Marketplace, then add to your policy.
- Separate pricing (from the vendor).
- They have **sync states** (whether the latest version reached your firewall).
- Domain-type Marketplace groups use a separate capacity: up to **10 million domain specifications** per policy.

## 8. Lab 6: managed threat protection with a safe test

### Design

- Firewall engine: **default action ACCEPT** (an "IPS-only" firewall, a common real setup the guide describes on p. 141), so test traffic reaches the IPS.
- IPS section: AWS managed **AttackInfrastructure**, **ThreatSignaturesIOC** (attack responses) and **MalwareDomains** (ActionOrder variants).
- Test: the well-known harmless IDS test page `http://testmynids.org/uid/index.html`. It just returns text that looks like the output of the Linux `id` command run as root (`uid=0(root)...`), which attack-response signatures are designed to catch.

### Cost warning

> One endpoint ~1.5 hours ≈ **$0.60-0.80**. AWS managed groups add no charge. Don't subscribe to Marketplace groups in this lab.

### Step 1: Create

```bash
cd ~/lab/terraform/base && terraform apply
cd ~/lab/scripts
MANAGED="AttackInfrastructureActionOrder,ThreatSignaturesIOCActionOrder,MalwareDomainsActionOrder" \
  ./nfw-ng-up.sh lab06 ../rules/firewall-accept-placeholder.rules - ENFORCE ACCEPT
# run the terraform routing command it prints
```

If the policy step fails with a **capacity** error, remove one group from `MANAGED` (for example `MalwareDomainsActionOrder`) and run `./nfw-ng-down.sh lab06` then try again. That's a real-world lesson: managed groups consume policy capacity too.

In the console, open **Firewall policies → lab06-policy → IPS rule groups**: you'll see the three AWS managed groups.

### Step 2: Generate a test detection

From the instance:
```bash
curl -s -m 10 http://testmynids.org/uid/index.html; echo "exit=$?"
```

### Step 3: Find it in the logs

```bash
aws logs tail /nfw-course/lab06/alert --since 15m --format short \
 | grep -o '"engine":"[a-z]*"\|"signature_id":[0-9]*\|"signature":"[^"]*"\|"action":"[a-z]*"' | paste - - - - | sort | uniq -c
```

You should see an alert from `"engine":"td"` (the IPS engine) with a signature about an attack response / `id` check. Note the `action`: `blocked` means the managed rule drops; `allowed` means that signature only alerts. **Both are normal**: AWS chooses per signature.

### Step 4: Explore the managed groups (free, read-only)

```bash
aws network-firewall list-rule-groups --scope MANAGED --query 'RuleGroups[].Name' --output text | tr '\t' '\n' | grep ActionOrder | sort
aws network-firewall describe-rule-group --type STATEFUL \
  --rule-group-arn arn:aws:network-firewall:us-east-1:aws-managed:stateful-rulegroup/ThreatSignaturesIOCActionOrder \
  --query 'RuleGroupResponse.{Name:RuleGroupName,Desc:Description,SNS:SnsTopic,Capacity:Capacity}'
```

The `SNS` value is the topic you'd subscribe to for update notifications.

### Step 5: Cleanup

```bash
./nfw-ng-down.sh lab06
./nfw-cost-check.sh
```

## 9. Key takeaways

- AWS managed groups: **active threat defense** (live attacker infrastructure), **domain/IP lists**, **threat signatures**. Mostly free.
- Match the variant: **ActionOrder** for NG (IPS section, `ips-rulegroup` ARN) and Classic action order; **StrictOrder** for Classic strict order.
- Start in **monitor/alert**, handle false positives narrowly, then enforce.
- In centralized designs, **set `HOME_NET`** or managed rules won't match.
- Subscribe to the **SNS topic** for signature updates.

## 10. Quick quiz

1. You have an NG policy. Which variant and ARN type do you use for `MalwareDomains`?
2. A managed rule blocks a trusted partner's API call. Give a safe NG fix.
3. Your centralized firewall has managed rules but never alerts on traffic from spoke VPCs. Most likely cause?
4. How often are threat signature groups updated and how do you hear about it?
5. Which managed family uses AWS MadPot intelligence?

<details><summary>Answers</summary>

1. `MalwareDomainsActionOrder`, ARN `arn:aws:network-firewall:REGION:aws-managed:ips-rulegroup/MalwareDomainsActionOrder`, in the IPS section.
2. A narrow firewall-engine rule for that exact destination with `accept:flow,pass:flow` (bypass IPS), after confirming the traffic is trusted. Or monitor/alert mode while you investigate.
3. `HOME_NET` is still the inspection VPC CIDR. Override it in the policy with the spoke CIDRs.
4. Daily to weekly; subscribe to the managed rule groups' SNS topic.
5. Active threat defense (AttackInfrastructure).
</details>

## 11. Interview questions

**Q: What AWS managed threat protections can you add to Network Firewall?**
A: Active threat defense (AttackInfrastructure, based on Amazon threat intelligence/MadPot), domain and IP reputation lists (malware, botnet C2, abused legitimate domains) and threat signature groups (botnet, exploits, malware, web attacks, phishing, scanners, IOC, etc.), plus paid AWS Marketplace partner groups.

**Q: How do you deal with false positives from managed rules?**
A: Start in alert/monitor mode, analyse alert logs, then add narrowly scoped exceptions (NG: accept with IPS bypass for trusted flows; Classic strict order: a higher-priority pass rule), and keep the managed group enforced for everything else.

**Q: Why do managed rule groups come in StrictOrder and ActionOrder variants?**
A: Rule groups must match the policy's stateful evaluation order. NG policies use the ActionOrder variants as IPS-typed managed groups.

## 12. How to explain this to a student

"Writing all your own security rules is like making your own vaccine for every new virus. Managed rule groups are vaccines made by a big lab (AWS) that sees every outbreak first, and sends updates to your firewall automatically."

---
**Next:** [Module 10: Logging and monitoring](M10-logging-and-monitoring.md). You've been peeking at logs since Lab 1. Next you'll learn every log type and field, metrics, alarms and how a SOC investigates an incident in five minutes.
