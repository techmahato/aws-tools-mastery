# Module 8: Classic Rule Groups and Suricata Rules

> **Course:** AWS Network Firewall from zero · **Module 8 of 16**
> **Before this:** [Module 7: NG rule groups](M07-ng-rule-groups.md) · **After this:** [Module 9: Managed rule groups and threat intelligence](M09-managed-rule-groups.md)
> **Time:** 3-4 hours (lab ~1.5 hours) · **Cost:** ~$1
> **Guide pages:** Rule groups for Classic (pp. 206-276), Limitations and caveats (pp. 276-279), Best practices (p. 280), evaluation order (pp. 238-245)

---

## 1. Why learn Classic if Next Generation is recommended?

Three practical reasons:
1. **Most existing AWS environments** (and most job interviews) use Classic policies. You'll maintain them.
2. **Terraform and CloudFormation** have mature support for Classic resources today. (At the time of writing, check your provider version for Next Generation policy support before using it in IaC.)
3. **IPS rules in NG = Classic stateful rules.** Same Suricata syntax. Learning Suricata here pays off in both.

## 2. Real-world example

A media company's Classic policy has:
- a **stateless** rule group that drops a few abusive IP ranges instantly and forwards everything else,
- a **stateful domain list** for egress,
- a **Suricata** rule group with custom detections ("alert if anyone uses curl against our internal API", "no outbound SSH"),
- AWS **managed** threat rule groups.

All of it in Terraform. That's exactly the structure you'll build.

## 3. Classic rule group types (p. 206)

```mermaid
flowchart TB
  C["Classic policy"] --> SL["Stateless rule groups<br/>(packet by packet, priority order)"]
  C --> SF["Stateful rule groups (Suricata engine)"]
  SF --> D["Domain list<br/>(easy form)"]
  SF --> S5["Standard stateful rules<br/>(5-tuple easy form)"]
  SF --> SU["Suricata compatible rule strings<br/>(full power)"]
```

All three stateful formats become Suricata rules inside. One rule group uses one format.

## 4. Suricata rules properly (the big skill)

### 4.1 The rule header

```
ACTION  PROTOCOL  SOURCE_IP  SOURCE_PORT  ->  DEST_IP  DEST_PORT  (OPTIONS)
drop    tls       $HOME_NET  any          ->  $EXTERNAL_NET any   (msg:"..."; tls.sni; content:"example.org"; sid:100001; rev:1;)
```

| Part | Values | Notes |
|---|---|---|
| Action | `pass`, `drop`, `reject`, `alert` | Only these four are supported (p. 276) |
| Protocol | `ip`, `tcp`, `udp`, `icmp`, `http`, `tls`, `dns`, `ssh`, `smtp`, `ftp`, `http2`, ... | App protocols (`tls`, `http`) are detected **on any port** |
| Addresses | IP, CIDR, `[list]`, `!negation`, `$VARIABLE`, `@IPSET` | |
| Ports | number, range `1024:65535`, `[80,443]`, `any`, `$VAR` | |
| Direction | `->` one way, `<>` both | |

### 4.2 The options you'll use most

| Option | Meaning | Example |
|---|---|---|
| `msg` | Human text shown in the alert log | `msg:"No outbound SSH";` |
| `sid` | Unique rule ID (required) | `sid:100004;` |
| `rev` | Rule version | `rev:2;` |
| `flow` | Direction and state | `flow:to_server,established;` |
| sticky buffer | **Where** to look | `tls.sni;` `http.host;` `http.uri;` `http.user_agent;` `dns.query;` |
| `content` | **What** to look for | `content:"example.org";` |
| content modifiers | How to compare | `nocase;` `startswith;` `endswith;` `dotprefix;` |
| `pcre` | Regular expression (only with `content`, `tls.sni`, `http.host`, `dns.query`) | |
| `priority` | Order inside one action (action order only) | `priority:1;` |
| `geoip` | Country of source/destination | `geoip:dst,RU;` |
| `ssl_version` | TLS version | `ssl_version:tls1.0,tls1.1;` |

Read a rule as a sentence: **"[action] [protocol] traffic from [source] to [destination], when [options], and log it as [msg]."**

### 4.3 Variables and IP sets

- `$HOME_NET` defaults to the **firewall VPC CIDR**. Set the policy's `HOME_NET` variable in centralized designs (Module 12), or rules won't match spoke VPC traffic.
- `$EXTERNAL_NET` = **not** `HOME_NET` (from the policy, unless the rule group sets both, p. 277).
- Rule group variables: your own, like `$WEB_SERVERS`, `$HTTPS_PORTS`.
- **IP set references** (`@NAME`): point to a VPC **managed prefix list**, a **resource group** (by tags, Module 12), or a **container association** (Module 13). Max 5 per rule group. Lets a rule follow a changing list of IPs.

### 4.4 Two traps from the guide (p. 278)

1. **IP-only rules:** a `tcp`/`ip` rule **without any `flow` keyword** is treated as IP-only and is evaluated only on the **first packet in each direction**. Add `flow:to_server` (or similar) to get normal behavior.
2. **Protocol layer vs app layer:** a TCP rule can match the **first handshake packet before** the engine knows the app protocol. Use `flow` keywords so rules don't fire too early (p. 239).

### 4.5 Unsupported Suricata features (p. 276)

Datasets, file extraction, `iprep`, Lua, thresholding, `xbits`/`hostbits` with IP tracking, SCTP, IKEv2, IP-in-IP, and actions other than pass/drop/reject/alert. If you copy rules from the internet and they fail to save, check this list first.

## 5. The easy formats

### 5.1 Domain list (stateful)

Targets: `.example.com` or `www.example.com`; target types: TLS SNI, HTTP host; type: **allowlist** or **denylist**. (Unlike NG's firewall engine, Classic domain lists can also be **denylists**.)

- Allowlist with **strict order** needs the **drop established** default action (Module 6).
- Allowlist with **action order**: Network Firewall generates pass rules plus a drop for other HTTP/TLS. Non-HTTP/TLS traffic isn't affected by the list.

### 5.2 Standard stateful rules (5-tuple form)

A form with: protocol, source, source port, direction, destination, destination port, action (pass/drop/alert/reject). Good for simple IP/port rules without writing Suricata.

## 6. Stateless rule groups (pp. 264-276)

Stateless = **NACL-like**, each packet alone, **first match wins by priority** (lowest number first).

Match fields: protocol, source/destination CIDR, source/destination ports, **TCP flags**.
Actions (p. 272):
- `aws:pass` → skip all other inspection, send on.
- `aws:drop` → drop.
- `aws:forward_to_sfe` → send to the **stateful engine** (most common).
- **Custom action** → publish a CloudWatch metric for matched packets (combine with pass/drop/forward).

Best practice: keep stateless rules minimal (fast drops of known-bad ranges), and **forward everything else to stateful**. Remember the asymmetry warning: if you `pass` one direction in stateless, pass the return direction too (p. 19).

### Capacity of stateless rules (p. 275)

Capacity = multiply the number of values in each match field. Example: 30 protocols × 3 sources × 5 destinations = **450**. Stateful capacity ≈ number of rules.

## 7. Best practices (p. 280 and the evaluation-order section)

- Prefer **strict order** for predictable results.
- Forward traffic in **both directions** to the stateful engine; many rules (`flow:established`) need both sides.
- Use `flow` keywords to avoid IP-only rules and premature matches.
- Use **unique SIDs**, meaningful `msg`, and bump `rev` when you edit a rule.
- Test new rules with `alert` first, then change to `drop`.

## 8. Lab 5: a Classic firewall 100% in Terraform, with Suricata rules

This lab uses only Terraform (no scripts), because Classic resources are well supported: `aws_networkfirewall_rule_group`, `aws_networkfirewall_firewall_policy`, `aws_networkfirewall_firewall`, `aws_networkfirewall_logging_configuration`. Look at `~/lab/terraform/base/classic.tf`.

### The rules (`~/lab/rules/lab05-classic-suricata.rules`), action order

| sid | Rule (simplified) | Expected effect |
|---|---|---|
| 100001 | `drop tls ... tls.sni; content:"example.org"` | HTTPS to example.org **blocked** |
| 100002 | `drop http ... flow:to_server` | **all plain HTTP blocked**... |
| 100003 | `pass http ... http.host; content:"neverssl.com"` | ...**except** neverssl.com (pass beats drop in action order) |
| 100004 | `drop tcp ... -> $EXTERNAL_NET 22 (flow:to_server)` | outbound SSH **blocked** |
| 100005 | `alert icmp ...` | ping **works**, but is logged |
| 100006 | `alert http ... http.user_agent; content:"curl"` | logged for HTTP requests made by curl |

Everything else (like `https://www.google.com`) **passes**, because the Classic stateful engine in action order is **pass by default**. Compare that with NG's drop-by-default firewall engine.

### Cost warning

> The Classic firewall costs $0.395/hour while it exists. ~1.5 hours ≈ **$0.60**. Turn it off at the end.

### Step 1: Build it

```bash
cd ~/lab/terraform/base
terraform plan  -var enable_classic_firewall=true -var enable_logging=true
terraform apply -var enable_classic_firewall=true -var enable_logging=true     # ~10 minutes
terraform output routing_mode      # THROUGH FIREWALL vpce-...
```

Terraform creates the rule group, policy, firewall, log groups, logging config **and** switches the routes automatically (it reads the endpoint ID from the firewall's `sync_states`).

### Step 2: Test from the instance

```bash
t() { printf '%-28s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED"; }
t https://example.org
t https://example.com
t http://example.com
t http://neverssl.com
t https://www.google.com
timeout 5 bash -c '</dev/tcp/github.com/22' && echo "ssh port open" || echo "ssh BLOCKED"
ping -c 2 8.8.8.8
```

Expected: example.org BLOCKED, example.com 200, http://example.com BLOCKED, neverssl 200, google 200, ssh BLOCKED, ping works.

### Step 3: Read the alerts

```bash
aws logs tail /nfw-course/classic/alert --since 15m --format short \
 | grep -o '"signature_id":[0-9]*\|"signature":"[^"]*"\|"action":"[a-z]*"' | paste - - - | sort | uniq -c
```

Questions to answer from the output:
- Do you see `blocked` for 100001, 100002, 100004 and `allowed` for 100005, 100006?
- Is there an alert 100006 (curl user-agent) for **neverssl.com**? There shouldn't be: once a flow matches a **pass** rule, Suricata stops inspecting that flow (p. 238 note). This is a classic surprise in action order.

### Step 4 (optional challenge): try strict order

Strict order must be set when the policy is created. In `classic.tf`, inside `firewall_policy { ... }`, add:

```hcl
    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }
    stateful_default_actions = ["aws:drop_established", "aws:alert_established"]
```

and give the rule group reference a priority, and the rule group a matching order:

```hcl
# in stateful_rule_group_reference
      priority = 1
# in aws_networkfirewall_rule_group "classic", add:
  rule_group {
    stateful_rule_options { rule_order = "STRICT_ORDER" }
    rules_source { rules_string = file("${path.module}/${var.classic_suricata_rules_file}") }
  }
# and remove the top-level `rules = file(...)` line
```

**Before you apply**, add this line at the **top** of the rules file, or your Session Manager connection will stop working (nothing would pass the AWS API traffic SSM needs):

```
pass tls $HOME_NET any -> $EXTERNAL_NET any (msg:"Allow AWS APIs"; tls.sni; dotprefix; content:".amazonaws.com"; endswith; nocase; flow:to_server; sid:100000; rev:1;)
```

Apply and test again. Now the rules run **top to bottom**: the `drop http` (rule 2) comes **before** the neverssl `pass` (rule 3), so **neverssl.com is blocked**. And google? With `drop_established` as default, **google is blocked too**: you've just turned Classic into an allowlist. To fix neverssl, move the pass rule above the drop. That is strict order in one picture.

(Terraform will replace the policy because rule order can't change in place. That's expected.)

### Step 5: Cleanup

```bash
cd ~/lab/terraform/base
terraform apply -var enable_classic_firewall=false -var enable_logging=false
terraform output routing_mode         # DIRECT TO INTERNET GATEWAY
cd ~/lab/scripts && ./nfw-cost-check.sh
```

If you did the optional challenge, undo the `classic.tf` edits (or keep a copy) so later modules start from the original file.

## 9. Key takeaways

- Classic = **stateless engine (priority, NACL-like) → stateful engine (Suricata)**.
- Stateful formats: **domain list**, **5-tuple form**, **Suricata strings**.
- Suricata rule = **action protocol src port -> dst port (options; sid; rev)**.
- Action order: **pass → drop → reject → alert**, and a pass stops inspection of that flow.
- Add `flow` keywords to avoid IP-only rules and early matches.
- Classic is fully supported in Terraform today.

## 10. Quick quiz

1. Write a Suricata rule that alerts on DNS queries for `*.xyz` domains.
2. Why might `drop tcp $HOME_NET any -> $EXTERNAL_NET 22 (sid:1;)` behave unexpectedly?
3. In action order, why didn't the curl user-agent alert fire for neverssl.com?
4. What's the stateless capacity of a rule matching 2 protocols, 4 source CIDRs, 1 destination, ports 80 and 443?
5. What's the most common stateless default action and why?

<details><summary>Answers</summary>

1. `alert dns $HOME_NET any -> any any (msg:"DNS query for .xyz"; dns.query; content:".xyz"; endswith; nocase; sid:200001; rev:1;)`
2. No `flow` keyword, so Suricata treats it as an IP-only rule (first packet of each direction only). Add `flow:to_server;`.
3. The pass rule matched first (pass is evaluated before alert), and after a pass match Suricata stops inspecting the flow.
4. 2 × 4 × 1 × 2 = 16.
5. Forward to stateful (`aws:forward_to_sfe`), so all traffic gets flow-aware inspection and logging, and you avoid asymmetric stateless passes.
</details>

## 11. Interview questions

**Q: Explain the packet flow in a Classic Network Firewall policy.**
A: The stateless engine evaluates each packet against stateless rule groups by priority; the first match applies pass, drop or forward-to-stateful (plus optional custom metric actions); unmatched packets get the stateless default action. Forwarded packets go to the Suricata stateful engine, which evaluates them in flow context in action order or strict order, and drops, rejects, alerts or passes them.

**Q: You copied a Suricata rule from the internet and Network Firewall rejects it. Why?**
A: It may use an unsupported feature (datasets, iprep, Lua, thresholding, file keywords, xbits with IP tracking, non-supported actions), exceed rule length, or lack required variables in the rule group.

**Q: What's the difference between `$HOME_NET` at policy level and rule group level?**
A: The policy can override HOME_NET (default = firewall VPC CIDR); EXTERNAL_NET is its negation. Rule groups inherit both unless they set them explicitly, and if a rule group sets only HOME_NET, its EXTERNAL_NET still comes from the policy.

## 12. How to explain this to a student

"A Suricata rule is one sentence in a strict format: *DROP TLS from home to outside WHEN the website name is example.org*. Action order is like a teacher who first reads all the 'allowed' notes, then all the 'forbidden' notes. Strict order is like reading the list from top to bottom and stopping at the first line that fits."

---
**Next:** [Module 9: Managed rule groups and threat intelligence](M09-managed-rule-groups.md). Writing every rule yourself doesn't scale. Next you'll plug in AWS's own threat lists and signatures, maintained 24/7 by AWS.
