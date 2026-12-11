# Module 4: How It Works, and Your First Firewall

> **Course:** AWS Network Firewall from zero · **Module 4 of 16**
> **Before this:** [Module 3: What Network Firewall is](M03-what-is-network-firewall.md) · **After this:** [Module 5: Firewalls and endpoints in depth](M05-firewalls-and-endpoints.md)
> **Time:** 2.5 hours (lab ~1.5 hours) · **Cost:** ~$1 (one endpoint for ~2 hours)
> **Guide pages:** How Network Firewall works (pp. 9-18), Asymmetric routing (pp. 18-19), Single zone IGW example (pp. 20-25), Getting started with a Next Generation policy (pp. 32-41), compare Classic getting started (pp. 42-48)

---

## 1. Real-world example

A small fintech startup has a rule from its auditor: *"Production servers may only talk to AWS services and our payment partner. Nothing else."* Before, any server could reach any website, so one compromised package could quietly send data to an attacker's server.

They put Network Firewall in front of the production subnet with a **drop-by-default** rulebook that allows only the approved domains. In one afternoon, "anything goes" became "only what we approved". Today you build a small version of that.

## 2. The four steps to deploy any routed firewall (guide p. 11)

```mermaid
flowchart LR
  A["1. Firewall subnet<br/>per AZ"] --> B["2. Rule groups +<br/>firewall policy"] --> C["3. Create firewall<br/>(endpoint appears)"] --> D["4. Change route tables<br/>(traffic goes through it)"]
```

1. **Configure firewall subnets** (one per AZ, dedicated). Done in Module 2.
2. **Configure the firewall policy** and its rule groups.
3. **Create the firewall**: AWS creates a **firewall endpoint** in each firewall subnet.
4. **Modify route tables** so traffic passes through the endpoint. **Without this step nothing is filtered.**

## 3. What happens to a packet: Next Generation policy (guide p. 13)

A Next Generation policy has **two engines in a row**:

```mermaid
flowchart LR
  P[Packet arrives at<br/>firewall endpoint] --> FE{"FIREWALL ENGINE<br/>access control<br/>DROP by default"}
  FE -- "not accepted at a hook" --> DA["Firewall default action<br/>(Drop / Reject / Alert / Accept)"]
  FE -- accepted --> IPS{"IPS ENGINE<br/>Suricata threat rules<br/>PASS by default"}
  FE -- "accepted + bypass IPS" --> OUT
  IPS -- "matches drop/reject" --> X[Blocked]
  IPS -- "no match or pass" --> OUT[Continues to destination]
```

### The firewall engine and "hooks" (checkpoints)

A connection doesn't arrive all at once. It goes through **stages**: TCP handshake → TLS ClientHello (with SNI) → server reply → data. The firewall engine checks your rules at each **hook** (in the console: **Connection state**). Think of hooks as **security checkpoints in an airport**:

```
Checkpoint 1: TCP setup        "Are you allowed to start a TCP connection at all?"
Checkpoint 2: App protocol     "Is this really TLS?"
Checkpoint 3: TLS client_hello "Which website (SNI)? Is it on the list?"
```

Because the engine is **drop by default**, a connection must be **accepted at every checkpoint** it reaches, or the default action handles it (normally drop). This is why NG rules have little "carrier" rules that just say "let the TCP part through", followed by the real decision rule.

Rule actions you'll use now:
- `accept:hook` = "you may pass **this checkpoint**, we'll check you again at the next one".
- `accept:flow` = "you're approved for the **whole connection**; skip the remaining checkpoints" (then the IPS engine still checks).
- `drop:flow` / `reject:flow` = block.
- `tls:<client_hello` = the `<` means "also accept the earlier TLS checkpoints automatically" (guide p. 181).

### The IPS engine

Traffic accepted by the firewall engine goes to the IPS engine, which runs Suricata threat rules (yours and AWS managed). **Pass by default**: it only blocks what matches a drop/reject rule.

## 4. What happens to a packet: Classic policy (short version, guide pp. 14-17)

```mermaid
flowchart LR
  P[Packet] --> SL{"STATELESS engine<br/>each packet alone<br/>rules by priority"}
  SL -- pass --> OUT[Destination]
  SL -- drop --> X[Blocked]
  SL -- "forward to stateful<br/>(most common)" --> SF{"STATEFUL engine<br/>Suricata, flow-aware<br/>pass by default"}
  SF --> OUT
  SF --> X
```

- **Stateless engine**: like a NACL. Each packet alone, first match wins. Most setups just forward everything to the stateful engine.
- **Stateful engine**: like Security Groups + IPS. Default order: **pass rules first, then drop, then alert**.

You'll master Classic in Module 8. For now just know both pictures.

## 5. Asymmetric routing (the classic outage)

The guide says (p. 18): *"Network Firewall doesn't support asymmetric routing."* Asymmetric means the **request goes through one endpoint, but the reply comes back another way** (a different endpoint, or no endpoint).

Why it breaks: the firewall is **stateful**. If it sees the reply but never saw the request (or the other way round), the flow looks invalid and gets dropped, or is only half inspected.

How to avoid it (p. 19):
- **Internet gateway setups:** use an **IGW edge route table** for inbound/return traffic **plus** the outbound route in the protected subnet. Both point to the **same AZ's endpoint**.
- **NAT gateway setups:** make sure the NAT gateway's subnet also routes through the firewall endpoint.
- **Transit gateway setups:** turn on **appliance mode** on the inspection VPC attachment (Module 12).
- **Classic stateless rules:** if you "pass" in one direction only, write the matching rule for the return direction too.

## 6. The architecture you'll build: single zone with an internet gateway (guide pp. 20-25)

```mermaid
flowchart TB
  I((Internet))
  subgraph VPC["Lab VPC 10.0.0.0/16"]
    direction TB
    subgraph FS["Firewall subnet 10.0.0.0/28"]
      EP["Firewall endpoint<br/>vpce-..."]
    end
    subgraph PS["Protected subnet 10.0.2.0/24"]
      EC2["Test EC2"]
    end
  end
  IGW["Internet gateway<br/>edge RT: 10.0.2.0/24 -> vpce"]
  EC2 -- "0.0.0.0/0 -> vpce" --> EP
  EP -- "0.0.0.0/0 -> igw" --> IGW
  IGW --> I
  IGW -- "return traffic -> vpce" --> EP
  EP -- local --> EC2
```

## 7. Lab 1: your first firewall (Next Generation policy)

### Goal

| Test from the EC2 | Expected | Which engine decides |
|---|---|---|
| `https://example.com` | **Works** | Firewall engine accepts (SNI on allowlist) |
| `https://www.example.com` | **Blocked** | Firewall engine accepts, **IPS engine drops** |
| `https://www.google.com` | **Blocked** | Firewall engine: not on allowlist → **default action Drop** |
| `http://neverssl.com` | **Blocked** | No rule accepts plain HTTP → default Drop |
| `ping 8.8.8.8` | **Blocked** | No rule accepts ICMP → default Drop |
| SSM session, `dnf` package install | **Works** | `.amazonaws.com` is on the allowlist |

### Cost warning

> **Billing starts when the firewall is created: $0.395 per hour.** Do this lab in one sitting and run the cleanup at the end. Expected cost: about $1.

### The rules, explained line by line

**Firewall engine** (`~/lab/rules/lab01-firewall.rules`):

```
accept:hook tcp:all $HOME_NET any -> $EXTERNAL_NET any (tcp.session:setup; flow:to_server; sid:1;)
accept:hook tcp:all $EXTERNAL_NET any -> $HOME_NET any (tcp.session:setup; flow:to_client; sid:2;)
accept:hook tcp:all $HOME_NET any -> $EXTERNAL_NET any (app-layer-protocol:tls; sid:3;)
accept:flow tls:<client_hello $HOME_NET any -> $EXTERNAL_NET any (msg:"Allow AWS APIs (SSM needs these)"; tls.sni; dotprefix; content:".amazonaws.com"; endswith; nocase; sid:4;)
accept:flow tls:<client_hello $HOME_NET any -> $EXTERNAL_NET any (msg:"Allow example.com and subdomains"; tls.sni; dotprefix; content:".example.com"; endswith; nocase; sid:5;)
```

| sid | Plain English |
|---|---|
| 1 | Let our servers **start** TCP handshakes to the outside (checkpoint: TCP setup, client → server). |
| 2 | Let the handshake **replies** come back (server → client). |
| 3 | Let the connection continue **if it's TLS** (HTTPS). Other app protocols (like plain HTTP) are not accepted. |
| 4 | At the TLS ClientHello, if the SNI ends with `amazonaws.com` (`dotprefix` + `.amazonaws.com` = the domain and all its subdomains), **accept the whole flow**. |
| 5 | Same for `example.com` and its subdomains. |

These are the exact patterns from the guide's getting-started tutorial (pp. 34-35), plus the AWS domain line so that SSM keeps working.

**IPS engine** (`~/lab/rules/lab01-ips.rules`):

```
drop tls $HOME_NET any -> $EXTERNAL_NET any (msg:"IPS: block www.example.com"; tls.sni; content:"www.example.com"; startswith; endswith; nocase; sid:2001; rev:1;)
```

"Drop TLS where the SNI is exactly `www.example.com`." The firewall engine let it in (it's a subdomain of example.com), but the IPS engine blocks it. This shows the two engines working one after the other.

### Step 1: Make sure the lab VPC exists (Module 2)

```bash
cd ~/lab/terraform/base
terraform apply          # no changes expected if it already exists; type yes if asked
terraform output routing_mode     # DIRECT TO INTERNET GATEWAY (no firewall)
```

### Step 2: Create rule groups, policy and firewall

```bash
cd ~/lab/scripts
./nfw-ng-up.sh lab01 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules ENFORCE DROP
```

Read the output as it runs. The script does exactly the guide's steps 1-3 (pp. 34-39) with the CLI:
1. `create-rule-group --type FIREWALL` → `lab01-fw`
2. `create-rule-group --type IPS` → `lab01-ips`
3. `create-firewall-policy-v2` with `FirewallDefaultAction: DROP`, `PolicyMode: ENFORCE`
4. `create-firewall` in the firewall subnet → **waits 5-10 minutes** for status `READY`
5. Turns on alert + flow logs to CloudWatch (1-day retention)

At the end it prints your endpoint ID and the routing command. **Don't run it yet.**

> **Want to see it in the console?** VPC console → Network Firewall → Firewalls → `lab01`. Look at the **Firewall details** tab: VPC, subnet, endpoint ID, status. And **Firewall policies** → `lab01-policy`: two sections, firewall rule groups and IPS rule groups.

### Step 3: Prove that a firewall alone filters nothing

Connect to the instance (Module 2 steps) and run:

```bash
curl -s -m 10 -o /dev/null -w '%{http_code}\n' https://www.google.com
```

It still works (200). The firewall exists, but traffic doesn't go through it yet.

### Step 4: Route traffic through the firewall (the important step)

Back in CloudShell, run the command the script printed. It looks like:

```bash
terraform -chdir=$HOME/lab/terraform/base apply -var az_count=1 -var 'firewall_endpoint_ids=["vpce-0123456789abcdef0"]'
```

Read the plan before you type `yes`. Terraform changes exactly the routes from Module 2's "after" table:
- Protected subnet: `0.0.0.0/0` → **vpce** (was igw)
- IGW edge route table: `10.0.2.0/24` → **vpce** (new)

`terraform output routing_mode` now shows `THROUGH FIREWALL vpce-...`.

### Step 5: Test

Reconnect with Session Manager (your old session may have been reset when the route changed). Then:

```bash
t() { printf '%-28s ' "$1"; curl -s -m 8 -o /dev/null -w '%{http_code}\n' "$1" || echo "BLOCKED"; }
t https://example.com
t https://www.example.com
t https://www.google.com
t http://neverssl.com
ping -c 2 -W 2 8.8.8.8 || echo "ping BLOCKED"
sudo dnf -y -q install nmap-ncat && echo "dnf works (AWS repo allowed)"
```

Compare with the goal table. `BLOCKED` with code `000` means curl timed out or the connection was reset.

### Step 6: Look at what the firewall recorded

In CloudShell:

```bash
aws logs tail /nfw-course/lab01/alert --since 15m --format short | head -20
```

Look for:
- `"engine":"fw"` with `"signature":"SURICATA FW default packet policy"` or similar → the **firewall engine's default action** dropped it (google, neverssl, ping).
- `"engine":"td"` with `"signature":"IPS: block www.example.com"` → the **IPS engine** dropped it.

(The guide explains these fields on pp. 459-461. Module 10 is all about logs.)

### Step 7: Cleanup (do not skip)

```bash
cd ~/lab/scripts
./nfw-ng-down.sh lab01      # puts routes back, deletes firewall, policy, rule groups, logs
./nfw-cost-check.sh         # all Network Firewall tables should be empty
```

The cleanup order is the same as the guide's Step 5 (p. 41): **routes first, then the firewall, then the policy, then the rule groups.** A policy that a firewall uses can't be deleted, and a rule group that a policy uses can't be deleted.

Keep the VPC if you continue to Module 5 soon. Otherwise `terraform destroy`.

## 8. Key takeaways

- 4 steps: subnet → policy and rules → firewall → **routes**.
- NG policy: **firewall engine (drop by default, checks hooks) → IPS engine (pass by default)**.
- In a drop-by-default engine you need **carrier rules** (TCP setup) before the real decision rule.
- Route both directions through the **same endpoint** or you get asymmetric routing.
- Cleanup order: routes → firewall → policy → rule groups.

## 9. Quick quiz

1. Your firewall is READY, but `google.com` still opens from the EC2. Most likely cause?
2. Why did `www.example.com` get blocked even though the firewall engine allowed `.example.com`?
3. What does `accept:hook` do differently from `accept:flow`?
4. Why did `http://neverssl.com` fail even though the TCP handshake rules accept any port?
5. What is the correct cleanup order?

<details><summary>Answers</summary>

1. Routes don't point to the firewall endpoint (step 4 missing).
2. The IPS engine runs after the firewall engine and has a drop rule for that exact SNI.
3. `accept:hook` passes only the current checkpoint; the connection is checked again at the next hook. `accept:flow` accepts the whole connection in the firewall engine (it then goes to the IPS engine).
4. Rule 3 only accepts the connection if the app protocol is TLS. Plain HTTP is never accepted, so the default action drops it.
5. Routes back to normal → delete firewall → delete policy → delete rule groups.
</details>

## 10. Interview questions

**Q: Walk me through deploying AWS Network Firewall for a VPC with an internet gateway.**
A: Create a dedicated firewall subnet per AZ, create rule groups and a firewall policy, create the firewall (one endpoint per AZ), then update routing: protected subnet `0.0.0.0/0` → firewall endpoint in the same AZ; firewall subnet `0.0.0.0/0` → IGW; IGW edge route table protected-subnet CIDR → firewall endpoint. Verify with tests and logs.

**Q: What is asymmetric routing and why does it break Network Firewall?**
A: Request and response take different paths, so the same endpoint doesn't see both directions. Because inspection is stateful, the flow can't be tracked and gets dropped or incompletely inspected. Fix with symmetric routing per AZ, IGW ingress routing, and TGW appliance mode.

**Q: In a Next Generation policy, how does traffic flow through the engines?**
A: First the firewall engine evaluates rules at each connection-state hook in priority order; it's drop by default, so traffic must be accepted at every hook it reaches or the firewall default action applies. Accepted traffic then goes to the IPS engine (Suricata, pass by default) unless the accept rule bypasses IPS.

## 11. How to explain this to a student

"The firewall engine is airport check-in: no ticket, no entry, and you're checked at every gate (hooks). The IPS engine is the security scanner after check-in: most people pass, but anyone carrying something on the danger list is stopped. And none of it matters if the road (route table) doesn't lead to the airport."

---
**Next:** [Module 5: Firewalls and firewall endpoints in depth](M05-firewalls-and-endpoints.md). You created one firewall with default settings. Next you'll learn every firewall setting, protections against accidental changes, sharing one firewall across VPCs, and the state table.
