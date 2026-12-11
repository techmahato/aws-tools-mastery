# Module 6: Firewall Policies (Next Generation and Classic)

> **Course:** AWS Network Firewall from zero · **Module 6 of 16**
> **Before this:** [Module 5: Firewalls and endpoints](M05-firewalls-and-endpoints.md) · **After this:** [Module 7: Rule groups for Next Generation policies](M07-ng-rule-groups.md)
> **Time:** 2.5 hours (lab ~1 hour) · **Cost:** ~$0.80
> **Guide pages:** Next Generation policies (pp. 134-155), Classic policies (pp. 155-166), evaluation order for Suricata rules (pp. 238-245)

---

## 1. Real-world example: the safe rollout

A healthcare company wants to switch from "allow everything out" to "allow only approved domains". If they flip it on directly, they might break a payment API nobody remembered, at 2 AM.

So they use **monitor mode**: the new drop-by-default policy runs for two weeks, **blocking nothing**, but **logging everything it would have blocked**. Each day they read the logs, add missing domains, and when the "would have blocked" list contains only junk, they switch to **enforce**. Zero outages.

This module is about the policy settings that make that possible.

## 2. Next Generation policy settings (guide pp. 136-138)

| Setting | Options | Default | Simple meaning |
|---|---|---|---|
| Name | text | | Permanent |
| **Policy mode** | Enforce, Monitor | Enforce | Monitor = check and log, block nothing |
| **Firewall default action** | Drop, Reject, Alert, Accept | **Drop** | What the **firewall engine** does with traffic no rule accepted |
| **Stream exception** | Drop, Reject | **Reject** | What to do if a connection breaks midstream |
| Route 53 resolved IP validation | on/off | off | Check the destination IP really came from DNS (Module 13) |
| TCP idle timeout | seconds | 350 | When an idle TCP connection is forgotten |
| Policy variables | `HOME_NET` override | VPC CIDR | "Which networks are mine?" |
| **Firewall section** | rule groups + embedded rules, each with a **priority** | | Rules for the firewall engine |
| **IPS section** | rule groups + embedded rules (no priority) | | Rules for the IPS engine |
| Active Threat Defense | on/off | on (in console) | AWS threat-intel rule group added to IPS section (Module 9) |
| Managed rule groups | list | | AWS managed IPS rules (Module 9) |
| TLS inspection configuration | optional | | Decrypt HTTPS (Module 11) |
| Customer managed key | optional | AWS owned key | Encryption (Module 14) |

### 2.1 Policy mode: Enforce vs Monitor (pp. 138-140)

- **Enforce**: engines really drop/reject.
- **Monitor**: engines evaluate everything and **write alert logs**, but **no traffic is dropped**. Every rule that would block logs an alert, even if you didn't turn alerting on.

Recommended workflow from the guide:
1. Deploy in **Monitor**, with logging on.
2. Read the alert logs and the CloudWatch metric **`FirewallDefaultActionApplied`**.
3. Fix your allow rules until only unwanted traffic hits the default action.
4. Switch to **Enforce**.

Things that **still block even in monitor mode** (p. 139-140), good interview detail:
- TLS inspection: missing/invalid SNI, or server certificate not matching the SNI.
- Certificate revocation checks set to Drop/Reject.
- Route 53 resolved IP validation (it applies its own action).
- Some PostgreSQL traffic (limited support).

> Monitor mode approximates enforce mode but isn't identical. Example: a blocking firewall rule becomes "accept the whole flow" in monitor mode, so later IPS alerts for that flow may not appear.

### 2.2 Firewall default action (pp. 140-141)

Only for the **firewall engine** (the IPS engine is always pass by default).

| Default action | Traffic not accepted by a rule... | Use it when |
|---|---|---|
| **Drop** (recommended) | is silently dropped | Production allowlist |
| **Reject** | is blocked + TCP reset sent (non-TCP is just dropped) | You want apps to fail fast instead of hanging |
| **Alert** | is **allowed** and **logged** | While building your allowlist: shows what's missing |
| **Accept** | is allowed, no log | "IPS-only" firewall: no access control, just threat blocking |

### 2.3 Stream exception (p. 140)

If a connection **breaks midstream** (for example the firewall restarts inspection, or a flow is flushed), what then?
- **Reject** (default, recommended): fail closed, send TCP reset so the client reconnects immediately.
- **Drop**: fail closed silently.
- (Classic only: **Continue** = keep going without context, which can make app-layer rules miss.)

In monitor mode, NG uses Continue automatically so nothing breaks.

### 2.4 Rule order in an NG policy (p. 143)

- **Firewall section**: each entry has a unique **priority 1-65535**; lowest number first. Inside the engine, rules are evaluated per hook in priority order.
- **IPS section**: no priority. Rules use **action order**: pass → drop → reject → alert.

### 2.5 Embedded rules and SIDs (pp. 143-144)

- **Embedded (inline) rules**: written directly into the policy. No capacity to reserve. Can't be shared or reused. Can't be domain lists. Limit: 30,000 embedded rules and 5 MB per policy.
- **SID (signature ID) must be unique** within one rule group, and within all of a policy's embedded rules (firewall + IPS together). Duplicates are rejected.

### 2.6 What a policy change interrupts (p. 145)

- Adding/removing/changing **rules** → only new flows affected, no interruption.
- Changing the **default action** or **policy mode**, or switching a firewall between **Classic and NG** → **restarts stateful inspection**: open connections can be **reset**. Plan these changes.

## 3. Classic policy settings (guide pp. 155-159)

| Setting | Meaning |
|---|---|
| Stateless rule groups + priorities | Rules for the stateless engine |
| **Stateless default actions** | For packets matching no stateless rule: **Pass**, **Drop**, or **Forward to stateful rules** (most common: forward) |
| Fragment default actions | Same, for UDP fragments (other protocol fragments are always dropped) |
| **Stateful rule order** | **Action order** (default) or **Strict order** (recommended). **Can't be changed after creation.** |
| Stateful rule groups | Suricata rules |
| **Stateful default actions** (strict order only) | Drop all / Drop established / Application drop established, plus Alert all / Alert established |
| Stream exception | Drop / **Reject** (console default) / Continue. **CLI/API default is Drop!** |
| TCP idle timeout | 60-6000 s, default 350 |
| `HOME_NET` variable | Override for centralized designs |
| TLS inspection config | Optional |

### 3.1 Action order vs strict order (the classic interview question)

**Action order** (default, pp. 238-239):
- The **action** decides order: **all pass rules first**, then drop, then reject, then alert.
- A `pass` rule anywhere beats a `drop` rule anywhere.
- Inside one action you can use the `priority` keyword.
- Default when nothing matches: **pass**.

**Strict order** (recommended by AWS, p. 240):
- Rule groups in **priority** order (lowest first), and rules inside a group **top to bottom**, like a normal firewall list.
- First match wins.
- When nothing matches: the **stateful default actions** you pick:
  - **Drop all**: drops every packet that matches nothing (even handshakes). Very strict, needs many rules.
  - **Drop established**: lets the TCP handshake through, then drops established traffic that no rule passed. The usual choice for **allowlists**, and **required for domain lists in strict order** because the domain is only visible after the connection is established.
  - **Application drop established**: like drop established, but better with segmented TLS ClientHello / HTTP requests.
  - Plus optional **Alert all / Alert established** to log what hits the default.

Managed rule groups come in two versions, `...StrictOrder` and `...ActionOrder`, and must match the policy's order (that's what you saw in Module 3's CLI tour).

```mermaid
flowchart TB
  subgraph AO["ACTION ORDER (default)"]
    a1["1. every PASS rule"] --> a2["2. every DROP rule"] --> a3["3. every REJECT rule"] --> a4["4. every ALERT rule"] --> a5["no match: PASS"]
  end
  subgraph SO["STRICT ORDER (recommended)"]
    s1["Rule group priority 1:<br/>rule 1, rule 2, rule 3..."] --> s2["Rule group priority 2:<br/>rule 1, rule 2..."] --> s3["no match: your chosen<br/>default (e.g. drop established)"]
  end
```

## 4. NG vs Classic policy at a glance

| Question | Next Generation | Classic |
|---|---|---|
| Default for unmatched traffic | Firewall engine: **Drop**; IPS: pass | Stateless: your choice (usually forward); stateful: pass (action order) or your strict default |
| Testing without blocking | **Monitor mode** | Use alert rules / alert default actions |
| Rule order | Firewall: priority + hooks; IPS: action order | Action order or strict order (fixed at creation) |
| Stateless rules | None | Yes |
| Stream exception options | Drop, Reject | Drop, Reject, Continue |
| CLI | `*-firewall-policy-v2` | `*-firewall-policy` |

## 5. Lab 3: monitor mode, default actions and Drop vs Reject

### Cost warning

> One endpoint for about 1.5 hours ≈ **$0.60-0.80**. Cleanup at the end.

### Step 1: Create the firewall in MONITOR mode

```bash
cd ~/lab/terraform/base && terraform apply
cd ~/lab/scripts
./nfw-ng-up.sh lab03 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules MONITOR DROP
# run the terraform command it prints
```

Same rules as Lab 1. Only the mode is different.

### Step 2: Test in monitor mode

From the test instance (Session Manager):
```bash
t() { printf '%-28s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED"; }
t https://example.com; t https://www.example.com; t https://www.google.com; t http://neverssl.com
```
**Everything works**, even google. Nothing is blocked in monitor mode.

### Step 3: Read what WOULD have been blocked

CloudShell:
```bash
aws logs tail /nfw-course/lab03/alert --since 10m --format short \
 | grep -o '"signature":"[^"]*"\|"engine":"[a-z]*"\|"hostname":"[^"]*"\|"sni":"[^"]*"' | paste - - | sort | uniq -c
```
You should see the firewall engine (`fw`) default action entries for google and neverssl, and the IPS (`td`) entry for www.example.com. This is your "would have blocked" list.

Also look at the metric (console): **CloudWatch → Metrics → All metrics → AWS/NetworkFirewall** → find **FirewallDefaultActionApplied** (Engine = Firewall). It counts traffic that reached the default action.

### Step 4: Try the Alert default action in Enforce mode

```bash
./nfw-ng-set.sh lab03 ENFORCE ALERT
```
Wait 2-3 minutes, test again: google **works** (default Alert allows), www.example.com is **blocked** (the IPS drop rule is now enforced). Logs keep recording default-action hits.

> Note: changing mode or default action restarts inspection, so your Session Manager session may drop. Just reconnect.

### Step 5: Enforce with Drop, then Reject, and feel the difference

```bash
./nfw-ng-set.sh lab03 ENFORCE DROP
```
On the instance:
```bash
time curl -s -m 15 -o /dev/null https://www.google.com; echo "exit=$?"
```
It **hangs ~15 seconds** (until the timeout). Exit code 28 = timeout.

```bash
./nfw-ng-set.sh lab03 ENFORCE REJECT
```
On the instance, after 2-3 minutes:
```bash
time curl -s -m 15 -o /dev/null https://www.google.com; echo "exit=$?"
```
It **fails immediately** (connection reset, exit code 35 or 56). That's the TCP reset the Reject action sends.

**Lesson:** Drop is quieter (attackers learn less). Reject is friendlier for your own apps (they fail fast and can retry or show an error).

### Step 6: Cleanup

```bash
./nfw-ng-down.sh lab03
./nfw-cost-check.sh
```

## 6. Key takeaways

- NG policy: **mode** (Enforce/Monitor) + **firewall default action** (Drop/Reject/Alert/Accept) + **stream exception** (Reject/Drop).
- Roll out with **Monitor → read logs and `FirewallDefaultActionApplied` → Enforce**.
- Changing mode/default action **resets open connections**; rule changes don't.
- Classic: **action order** (pass first) vs **strict order** (top to bottom + default actions). Rule order can't be changed later.
- **Drop established** is the usual strict-order default for allowlists and is required for domain lists.

## 7. Quick quiz

1. You want to see what a new drop-by-default policy would block, without breaking production. What do you set?
2. Your app hangs for 30 seconds before showing "network error". Which default action is probably used? What would make it fail fast?
3. In a Classic action-order policy, a `drop` rule is listed first and a `pass` rule second. Both match. What happens?
4. Can you change a Classic policy from action order to strict order later?
5. Why does a strict-order Classic policy with domain lists need "drop established" rather than "drop all"?

<details><summary>Answers</summary>

1. Policy mode = Monitor, with alert logging on. Then review logs and `FirewallDefaultActionApplied`.
2. Drop. Reject sends a TCP reset so the app fails immediately.
3. The traffic passes. In action order, all pass rules are evaluated before drop rules, regardless of listing order.
4. No. Rule order is fixed at creation; create a new policy.
5. The domain (SNI/Host) is only visible after the TCP handshake. Drop all would drop the handshake packets before the domain rule can match; drop established allows the handshake, then decides.
</details>

## 8. Interview questions

**Q: How would you roll out a default-deny egress policy without causing an outage?**
A: Deploy a Next Generation policy with default action Drop in Monitor mode (or Alert default action), enable alert logging, analyse logs and the `FirewallDefaultActionApplied` metric for legitimate traffic, add allow rules, then switch to Enforce during a change window (mode switch resets open connections).

**Q: Explain strict order vs action order in Network Firewall.**
A: Action order evaluates by action type: pass, then drop, then reject, then alert; unmatched traffic passes. Strict order evaluates rule groups by priority and rules in written order, first match wins, and unmatched traffic gets the configured stateful default actions (drop all/established, alert all/established). AWS recommends strict order; it's fixed at policy creation, and managed rule groups must match it.

**Q: What is the stream exception policy?**
A: How the firewall treats traffic when a connection breaks midstream (e.g., inspection restart). Reject fails closed and sends a TCP reset (recommended), Drop fails closed silently, Continue (Classic only) keeps inspecting without prior context, which can let app-layer rules miss.

## 9. How to explain this to a student

"The policy is the guard's rulebook cover page. It says: what to do with strangers not on any list (default action), whether the guard actually stops people or just writes their names down for now (monitor mode), and what to do if the gate computer reboots in the middle of a visit (stream exception)."

---
**Next:** [Module 7: Rule groups for Next Generation policies](M07-ng-rule-groups.md). The policy is the cover page; rule groups are the chapters. Next you'll write real allowlists: domain lists, IP/port rules and IPS rules.
