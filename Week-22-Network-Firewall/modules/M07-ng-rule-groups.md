# Module 7: Rule Groups for Next Generation Policies

> **Course:** AWS Network Firewall from zero · **Module 7 of 16**
> **Before this:** [Module 6: Firewall policies](M06-firewall-policies.md) · **After this:** [Module 8: Classic rule groups and Suricata rules](M08-classic-rules-and-suricata.md)
> **Time:** 3 hours (lab ~1 hour) · **Cost:** ~$0.80
> **Guide pages:** Rule groups for Next Generation policies (pp. 168-206), especially firewall rules (pp. 176-201), IPS rules (pp. 202-205), capacity (pp. 205-206)

---

## 1. Real-world example: the egress allowlist auditors love

A SaaS company passes its SOC 2 audit with one simple control: *"Production workloads can only reach an approved list of internet domains."* The list lives in Git:

```
.amazonaws.com        (all AWS APIs)
.github.com           (code and releases)
.githubusercontent.com
api.stripe.com        (payments)
```

Every pull request that adds a domain needs a security review. The list is deployed as a **domain list firewall rule group**. Plus a few **IPS rules** that block known-bad things even inside allowed traffic (old TLS versions, specific risky subdomains).

## 2. Two rule group types in an NG policy

| | **Firewall rule group** | **IPS rule group** |
|---|---|---|
| Engine | Firewall engine (access control) | IPS engine (threat prevention) |
| Default | **Drop** (via policy default action) | **Pass** |
| Rule order | Priority of the entry, then rules **top to bottom**, at each **hook** | **Action order**: pass → drop → reject → alert |
| Formats (console) | **Visual rule builder** (modeled rules), **Text rule builder** (rule strings), **Domain list** | **Text rule builder** only (Suricata strings) |
| Uses hooks + carrier rules | Yes | **No** (normal Suricata, like Classic stateful rules) |
| IP set references (prefix lists etc.) | No | Yes (up to 5, or up to 30 container associations) |
| CLI | `create-rule-group --type FIREWALL --firewall-rule-group file://...` | `create-rule-group --type IPS --ips-rule-group file://...` |

Common settings for both (p. 168): **type, name (permanent), description, capacity (permanent), rules, encryption key, tags**.

## 3. Writing firewall rules: the anatomy

```
accept:flow   tls:<client_hello   $HOME_NET any -> $EXTERNAL_NET any   (tls.sni; content:"example.com"; startswith; endswith; nocase; sid:4;)
\__________/  \_______________/   \_______________________________/   \___________________________________________________________________/
 action:scope   hook (+ "<")              source -> destination                  options (what to match) and a unique sid
```

### 3.1 Actions (p. 178)

| Action | Meaning |
|---|---|
| `accept` | Allow |
| `drop` | Block silently |
| `reject` | Block + TCP reset to the client |
| `reject_dst` / `reject_both` (modeled: REJECT_DST, REJECT_BOTH) | Reset to the server / to both sides |

### 3.2 Scopes: how much the action covers (p. 179)

| Scope | Covers | Typical use |
|---|---|---|
| `packet` | This packet only | Rare |
| `hook` | Just this checkpoint; check again at the next | **Carrier rules** (TCP setup) |
| `tx` | This transaction (one HTTP request) | HTTP: check **every** request on a keep-alive connection (best practice) |
| `flow` | The whole connection | TLS by SNI (one handshake per flow) |

### 3.3 Hooks: where to check what (pp. 178, 198-199)

| Protocol | Common hook | What you can match there |
|---|---|---|
| TCP / UDP | `tcp:all`, `udp:all` | ports, flags, `flow`, `geoip` (no app data) |
| TLS | `tls:client_hello` | `tls.sni`, `ja3.hash`, `aws_domain_category` |
| HTTP/1.1 | `http1:request_headers` | `http.host`, `http.user_agent`, `aws_url_category` |
| HTTP/2 | `http2:stream:request_headers` | `http.host`, `http.uri` |
| DNS (UDP) | `dns:request_complete` | `dns.query` |
| SSH | `ssh:request_banner_done` | `ssh.software`, `ssh.hassh` |
| IP / ICMP | `ip:all`, `icmp:all` | `ttl`, `itype` |

**Rule of thumb:** match a keyword at **its own hook** (where that data exists).

### 3.4 Carrier rules and "accept prior hooks" (pp. 180-182)

The firewall engine is drop by default, so a connection must be accepted at **each** checkpoint it reaches. Two helpers:

1. **Carrier rules** for the TCP layer (you always write these yourself for app-layer rules):
   ```
   accept:hook tcp:all $HOME_NET any -> $EXTERNAL_NET any (tcp.session:setup,established; app-layer-protocol:unknown|http|tls|http2|websocket; sid:1;)
   accept:hook tcp:all $EXTERNAL_NET any -> $HOME_NET any (tcp.session:setup,established; app-layer-protocol:unknown|http|tls|http2|websocket; sid:2;)
   ```
2. **The `<` (accept prior hooks)** before the hook name accepts the earlier **application** checkpoints automatically: `tls:<client_hello` also accepts `tls:client_started`. In the visual builder it's the **Accept prior hooks** checkbox.

Important: `<` works only with **accept**. For an app-layer **drop** rule in a drop-by-default policy, you must accept the earlier hooks explicitly, or the default action drops the flow before your rule even runs (p. 186).

### 3.5 Bypass the IPS for trusted traffic (pp. 182-184)

`accept:flow,pass:flow` = accept **and skip the IPS engine**. Use it only for traffic you independently trust (for example to stop a false positive). It skips **all** IPS rules, including AWS managed ones and Active Threat Defense.

### 3.6 Domain list rule groups: the easy way (pp. 184-185)

Instead of writing SNI rules by hand, give a **list of domains**. Network Firewall **generates the rules for you**, including the carrier rules.

- Target types: **TLS SNI**, **HTTP host**, and **Route 53 resolved domain** (Module 13).
- In the firewall engine, a domain list is **allowlist only** (to block, just don't list it; the default drop handles it). For a denylist use IPS rules or managed lists.
- `.example.com` (leading dot) = `example.com` **and all subdomains**. `example.com` (no dot) = only that exact name.
- Domain lists can't be embedded; they must be a **referenced** rule group.

CLI shape (what Lab 4 uses):
```json
{ "RulesSource": { "RulesSourceList": {
    "Targets": [".amazonaws.com", ".github.com", ".githubusercontent.com", "example.com"],
    "TargetTypes": ["TLS_SNI", "HTTP_HOST"],
    "GeneratedRulesType": "ALLOWLIST" } } }
```

### 3.7 Other useful matchers (pp. 185-188)

- **GeoIP**: `accept:flow tcp:all $HOME_NET any -> $EXTERNAL_NET any (geoip:dst,DE; sid:1;)` allows only destinations in Germany. Keep default Drop so IPs that move country stop matching.
- **Domain/URL categories**: `aws_domain_category:Cryptocurrency;` (from SNI/host, no decryption needed) and `aws_url_category:Malicious;` (full URL: HTTP, or HTTPS with TLS inspection).

### 3.8 More ready-made examples (pp. 188-190)

**Block one DNS name, allow other DNS:**
```
accept:hook udp:all $HOME_NET any -> $EXTERNAL_NET 53 (sid:1;)
accept:hook udp:all $EXTERNAL_NET 53 -> $HOME_NET any (sid:2;)
accept:hook dns:request_started $HOME_NET any -> $EXTERNAL_NET 53 (sid:3;)
drop:flow dns:request_complete $HOME_NET any -> $EXTERNAL_NET 53 (dns.query; content:"example.com"; nocase; msg:"blocked DNS query"; alert; sid:4;)
accept:flow dns:request_complete $HOME_NET any -> $EXTERNAL_NET 53 (sid:5;)
```
**SSH only to one subnet** (and only if it's really SSH on port 22):
```
accept:hook tcp:all $HOME_NET any -> 10.0.3.0/24 22 (tcp.session:setup,established; app-layer-protocol:unknown|ssh; sid:1;)
accept:hook tcp:all 10.0.3.0/24 22 -> $HOME_NET any (tcp.session:setup,established; app-layer-protocol:unknown|ssh; sid:2;)
accept:flow ssh:<response_banner_done 10.0.3.0/24 22 -> $HOME_NET any (sid:3;)
accept:flow ssh:<request_banner_done $HOME_NET any -> 10.0.3.0/24 22 (sid:4;)
```

### 3.9 Order inside the firewall engine (p. 200)

Entries by **priority** (lowest first), rules **top to bottom**, **regardless of action**. A rule higher up wins even if a later rule has a different action. (The IPS engine is the opposite: action order.)

## 4. IPS rule groups (pp. 202-205)

Normal Suricata rules, **no hooks, no carrier rules**. They only see traffic the firewall engine already accepted. Examples from the guide:

```
drop tls $EXTERNAL_NET any -> $HOME_NET any (msg:"Deprecated TLS version blocked"; flow:established,to_client; ssl_version:tls1.0,tls1.1; sid:100; rev:1;)
drop tls $HOME_NET any -> $EXTERNAL_NET any (msg:"Blocked SNI"; tls.sni; content:"bad.example.com"; endswith; nocase; sid:101; rev:1;)
drop http $HOME_NET any -> $EXTERNAL_NET any (msg:"Blocked HTTP host"; http.host; content:"bad.example.com"; endswith; sid:102; rev:1;)
```

Note the first one looks at the **server → client** direction: the TLS version is decided in the server's reply.

Design pattern from the guide: **general egress posture = firewall engine allowlist; specific known-bad things = IPS denylist.** And most IPS protection comes from **AWS managed rule groups** (Module 9).

## 5. Capacity (pp. 205-206)

- Every **referenced** rule group has a **fixed capacity** (≈ number of rules) set at creation. **You can't change it.** Max 30,000 per group.
- Console option **"Allow room to grow"** = double the minimum, at least 100. Use it.
- NG policy pools: **30,000 firewall rules + 50,000 IPS rules** (separate pools). Embedded rules use what's left, no reservation.
- Domain lists generate several rules per domain; plan capacity for that.

## 6. Lab 4: a real egress allowlist with a domain list

### Goal

| Test | Expected | Why |
|---|---|---|
| `https://github.com` | Works | `.github.com` in the domain list |
| `https://api.github.com` | Works | subdomain of `.github.com` |
| `https://gist.github.com` | **Blocked** | IPS denylist rule (sid 101) |
| `https://example.com` | Works | exact `example.com` |
| `https://www.example.com` | **Blocked** | no leading dot, so subdomains are **not** included |
| `http://example.com` | Works | `HTTP_HOST` target type covers plain HTTP |
| `https://www.google.com` | **Blocked** | not in list → default Drop |
| `sudo dnf ...` / SSM | Works | `.amazonaws.com` |

### Cost warning

> One endpoint ~1.5 hours ≈ **$0.60-0.80**. Cleanup at the end.

### Steps

```bash
cd ~/lab/terraform/base && terraform apply
cd ~/lab/scripts
cat ../rules/lab04-domain-allowlist.json
cat ../rules/lab04-ips.rules
./nfw-ng-up.sh lab04 ../rules/lab04-domain-allowlist.json ../rules/lab04-ips.rules ENFORCE DROP
# run the terraform routing command it prints
```

In the console, open **Network Firewall rule groups → lab04-fw**. Notice the format **Domain list**. Open **lab04-policy** and see the firewall section (priority 1) and the IPS section.

Test from the instance:
```bash
t() { printf '%-30s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED"; }
for u in https://github.com https://api.github.com https://gist.github.com https://example.com \
         https://www.example.com http://example.com https://www.google.com; do t $u; done
```

### Change the list without downtime

Add `.example.com` (with the dot) to the JSON in CloudShell, then:
```bash
nano ../rules/lab04-domain-allowlist.json        # change "example.com" to ".example.com"
./nfw-ng-rules.sh lab04 fw ../rules/lab04-domain-allowlist.json
```
After 2-3 minutes `https://www.example.com` works. Existing connections were not interrupted (rule changes only affect new flows).

### Check capacity used

```bash
aws network-firewall describe-firewall-policy-v2 --firewall-policy-v2-name lab04-policy \
  --query '[ConsumedFirewallRuleCapacity, ConsumedIpsRuleCapacity]' --output text 2>/dev/null \
  || aws network-firewall describe-firewall-policy-v2 --firewall-policy-v2-name lab04-policy | grep -i consumed
```

### Cleanup

```bash
./nfw-ng-down.sh lab04
./nfw-cost-check.sh
```

Put `example.com` back in the JSON if you want Lab 4 to behave the same next time.

## 7. Key takeaways

- NG has **firewall rule groups** (allowlist, hooks, top-to-bottom) and **IPS rule groups** (Suricata, action order).
- Rule anatomy: **action:scope hook(<) source -> destination (options; sid)**.
- App-layer rules need **TCP carrier rules**; `<` accepts earlier app hooks (accept only).
- **Domain lists** generate the rules for you; leading dot = include subdomains.
- **Capacity is permanent**; leave room to grow.

## 8. Quick quiz

1. Your rule `accept:flow tls:client_hello ... tls.sni; content:"example.com"` never matches and everything is dropped. What's missing?
2. Which scope should you prefer for HTTP host allow rules and why?
3. In a domain list, what's the difference between `github.com` and `.github.com`?
4. You want to block `badsite.com` in a Next Generation policy. Firewall rule group or IPS rule group?
5. Can you increase a rule group's capacity from 100 to 500 later?

<details><summary>Answers</summary>

1. The TCP carrier rules (and either the `<` form or an explicit `accept:hook tls:client_started`). Without them the default drop happens before the SNI hook.
2. `accept:tx`: each HTTP request on a keep-alive connection is checked; `flow` would approve the whole connection after the first request.
3. `github.com` matches only that name; `.github.com` matches github.com and every subdomain.
4. IPS rule group (denylist). The firewall engine is for allowlisting; its domain lists are allow only.
5. No. Create a new rule group with larger capacity and swap it into the policy.
</details>

## 9. Interview questions

**Q: How would you implement an egress domain allowlist on AWS?**
A: Network Firewall in the egress path with a Next Generation policy, default action Drop, and a domain list firewall rule group (TLS SNI + HTTP host) containing approved domains; roll out in monitor mode first; add IPS rules and AWS managed threat lists; log alerts and flows. Optionally add Route 53 DNS Firewall and resolved IP validation to prevent SNI spoofing.

**Q: What are hooks in the Network Firewall firewall engine?**
A: Connection-state checkpoints (TCP setup, TLS client_hello, HTTP request headers, DNS request, etc.). Rules run at a specific hook; because the engine is drop by default, a connection must be accepted at every hook it reaches. Carrier rules and the accept-prior-hooks (`<`) form make this manageable.

**Q: Why do the firewall engine and IPS engine evaluate rules in different orders?**
A: The firewall engine is an access-control list: deterministic priority/written order. The IPS engine is standard Suricata action order (pass, drop, reject, alert), the same as Classic default-order stateful rules, so existing Suricata signatures behave as expected.

## 10. How to explain this to a student

"The firewall rule group is the guest list at the door: if your name isn't on it, you don't get in. The IPS rule group is the bouncer inside who throws out guests who behave badly, even if they were on the list. A domain list is just a guest list where you write names and the system prints the badges for you."

---
**Next:** [Module 8: Classic rule groups and Suricata rules](M08-classic-rules-and-suricata.md). Many companies still run Classic policies, and the IPS engine speaks pure Suricata. Next you'll master Suricata rule writing and the Classic stateless/stateful rule groups, built fully with Terraform.
