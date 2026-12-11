# Module 5: Firewalls and Firewall Endpoints in Depth

> **Course:** AWS Network Firewall from zero · **Module 5 of 16**
> **Before this:** [Module 4: How it works and your first firewall](M04-how-it-works-first-firewall.md) · **After this:** [Module 6: Firewall policies](M06-firewall-policies.md)
> **Time:** 2 hours (lab ~1 hour) · **Cost:** ~$0.80
> **Guide pages:** Firewalls and firewall endpoints (pp. 60-77), Transit gateway-attached firewalls (pp. 78-82), Flow operations (pp. 83-88), Troubleshooting endpoint failures (pp. 89-99)

---

## 1. Real-world example

A platform team at an e-commerce company runs one firewall for production. Two incidents taught them this module:

1. A junior engineer ran a Terraform change that would have **moved the firewall to a different subnet** during peak sale hours. **Subnet change protection** blocked it.
2. The security team added a rule to block a malicious IP, but an attacker's **already open connection** kept working for an hour. They learned that rule changes apply to **new** flows only, and used a **flow flush** to kill the old connection.

## 2. The firewall resource: every setting (guide pp. 63-65)

| Setting | Meaning | Can change later? |
|---|---|---|
| Name | Unique name | **No** |
| Description | Free text | Yes |
| **Firewall capability** | Routed or NAT/Proxy (Module 13) | **No** |
| VPC | The primary VPC it protects | (set at creation) |
| **Subnets** | One firewall subnet per AZ → one **primary endpoint** per AZ | Yes (add/remove AZs) |
| Firewall policy | The rulebook (exactly one) | Yes |
| Logging | Alert, flow and TLS logs (Module 10) | Yes |
| Encryption | AWS-owned key by default, or your own KMS key (Module 14) | Yes |
| Tags | Key/value labels | Yes |
| **Delete protection** | Blocks deletion. **On by default.** Must be turned off via API before deleting | Yes |
| **Subnet change protection** | Blocks adding/removing subnets | Yes |
| **Firewall policy change protection** | Blocks swapping the policy | Yes |
| Traffic analysis mode | Turns on traffic reports (Module 10) | Yes |

> In Module 4 the lab script created the firewall with `--no-delete-protection` so cleanup is easy. In production, **keep all protections on** and turn one off only for a planned change.

## 3. Primary endpoints vs VPC endpoint associations

- **Primary endpoints**: created by the firewall itself, one per AZ, in the firewall's own VPC.
- **VPC endpoint associations** (secondary endpoints, guide p. 60): extra endpoints of the **same firewall** that you place:
  - in **other VPCs** (same account, or other accounts if the firewall is shared with AWS RAM), or
  - as **extra endpoints in the same AZ** (for example a second protected zone in the same VPC).

```mermaid
flowchart LR
  subgraph Owner["Security account"]
    FW["Firewall 'central-egress'<br/>one policy, one set of rules"]
    P1["Primary endpoint AZ-a<br/>(VPC: shared-services)"]
  end
  subgraph Dev["Dev account"]
    A1["VPC endpoint association AZ-a<br/>(VPC: dev)"]
  end
  subgraph Test["Test account"]
    A2["VPC endpoint association AZ-a<br/>(VPC: test)"]
  end
  FW --- P1
  FW --- A1
  FW --- A2
```

Why companies like this: **one rulebook, managed by security, enforced in many VPCs**, without building a Transit Gateway.

Rules to remember:
- You can add an association only in an **AZ where the firewall already has a primary endpoint** (p. 60).
- Max **50 associations per firewall per AZ** (quota).
- Cost: **$0.158 per hour per association per AZ** (cheaper than a full endpoint).
- **TLS inspection** works on primary endpoints and same-account associations only. A firewall can't have both a TLS inspection configuration and a cross-account association (p. 62).
- With several VPCs, set **`HOME_NET`** in the policy to include all their CIDRs, or rules using `$HOME_NET` won't match traffic from the other VPCs (p. 63).

### Owner vs association owner (p. 65)

| | Firewall owner | VPC endpoint association owner |
|---|---|---|
| Edit policy and rules | Yes | No |
| Create/delete its own associations | Yes | Yes |
| Flow capture/flush | Yes | No |
| CloudWatch metrics | Full | Limited |

If the owner's account becomes inactive, the firewall goes **FAIL_CLOSED**: all traffic through all its endpoints is **dropped** (p. 61). A big reason to run the central firewall in a well-managed security account.

## 4. Transit gateway-attached firewalls (preview, guide pp. 78-82)

Instead of placing the firewall in a VPC, you can attach it **directly to a Transit Gateway**. AWS then manages the inspection VPC for you. You'll compare this with the classic "inspection VPC" design in Module 12. For now just know it exists, and that **context-aware rules** (Module 13) work only with this type.

## 5. The state table and flow operations (guide pp. 83-88)

Remember the guard's notebook from Module 1? Network Firewall's **state table** keeps every active flow. Entries stay until the flow ends, times out, or you **flush** it.

**Important behavior** (p. 145): *"Changes to firewall engine rules and IPS engine rules are applied only to new traffic flows. Traffic flows that are already established keep the verdict that they were given."*

Two tools:

| Flow operation | What it does | When to use |
|---|---|---|
| **Flow capture** | A time-boxed snapshot of active flows matching filters (source, destination, port, protocol, minimum age) | "What is talking right now through this endpoint?" |
| **Flow flush** | Removes matching flows from the state table, so their next packets are treated as **new** and checked against current rules | "I blocked this IP; kill the connection that's already open." |

Cautions (p. 84):
- A flushed flow is handled by your **stream exception policy** (Module 6). With the recommended **Reject**, the client gets a reset.
- A flush **can't be cancelled** once started.
- Only the **firewall owner** can run flow operations.
- One operation at a time **per firewall per AZ**; up to **20 filters** per operation.

## 6. When an endpoint fails (guide pp. 89-99)

If AWS can't create or delete an endpoint, the console shows a status message (hover over **Firewall endpoint status**), and `describe-firewall` returns it. It can take up to 15 minutes to appear. Common causes:
- The **KMS key** was deleted or access was revoked → firewall fails, traffic is dropped.
- The subnet has **no free IP**.
- The AZ is **not supported** for Network Firewall.
- Account inactive → FAIL_CLOSED.

## 7. Lab 2: protections, "only new flows", flow capture and flush

### Cost warning

> One endpoint, about 1-2 hours ≈ **$0.80**. Run the cleanup at the end.

### Step 1: Create the firewall (same rules as Lab 1)

```bash
cd ~/lab/terraform/base && terraform apply          # VPC exists, routes direct
cd ~/lab/scripts
./nfw-ng-up.sh lab02 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules ENFORCE DROP
# then run the terraform command it prints, to route traffic through lab02
```

### Step 2: Look at every setting from the CLI

```bash
aws network-firewall describe-firewall --firewall-name lab02 \
  --query 'Firewall.{Name:FirewallName,Policy:FirewallPolicyArn,DeleteProt:DeleteProtection,SubnetProt:SubnetChangeProtection,PolicyProt:FirewallPolicyChangeProtection,Subnets:SubnetMappings}'
aws network-firewall describe-firewall --firewall-name lab02 --query 'FirewallStatus'
```

Find the `SyncStates`: for each AZ, the endpoint ID and whether the config is `IN_SYNC`.

### Step 3: Test delete protection

```bash
aws network-firewall update-firewall-delete-protection --firewall-name lab02 --delete-protection
aws network-firewall delete-firewall --firewall-name lab02     # expect an error: protection is on. Good!
aws network-firewall update-firewall-delete-protection --firewall-name lab02 --no-delete-protection
```

Do the same idea with subnet change protection:
```bash
aws network-firewall update-subnet-change-protection --firewall-name lab02 --subnet-change-protection
aws network-firewall describe-firewall --firewall-name lab02 --query 'Firewall.SubnetChangeProtection'
```

### Step 4: Prove that rule changes only affect NEW flows

1. Connect to the test instance with Session Manager. Open a long-lived TLS connection to example.com and leave it open:
   ```bash
   openssl s_client -quiet -connect example.com:443 -servername example.com
   ```
   (Wait, it stays connected. Don't close this session.)

2. In **CloudShell**, remove example.com from the allowlist:
   ```bash
   cd ~/lab/scripts
   ./nfw-ng-rules.sh lab02 fw ../rules/lab02-firewall-no-example.rules
   ```
   Wait 2-3 minutes for the change to reach the endpoint.

3. Open a **second** Session Manager window to the same instance and test a **new** connection:
   ```bash
   curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.com || echo BLOCKED
   ```
   → **BLOCKED** (new flow, new rules).

4. Go back to the first window (the open `openssl` connection) and type, then press Enter twice:
   ```
   GET / HTTP/1.1
   Host: example.com

   ```
   → You still get an HTML response. **The old flow kept its old verdict.**
   (If example.com closed the idle connection already, just repeat steps 1 and 4 faster.)

### Step 5: Flow capture (console)

1. VPC console → Network Firewall → Firewalls → **lab02**.
2. **Firewall operations** → **Configure flow capture**.
3. Scope: choose the **Availability Zone** of your endpoint. Filter: **Source** = `10.0.2.0/24`, **Destination port** = `443`.
4. **Start capture**. When it completes, open it and look: you'll see your open example.com flow and the SSM flows (to `ssmmessages` etc.).

### Step 6: Flow flush (console)

1. Same page → **Configure flow flush**.
2. Filter: **Source** `10.0.2.0/24`, **Destination** = the example.com IP you saw in the capture, **port** 443.
3. Start the flush (remember: it can't be cancelled).
4. Back in the `openssl` window, send another `GET` request → the connection is **reset/closed**. The next packets were treated as a new flow, checked against the **new** rules, and rejected.

### Step 7: Cleanup

```bash
cd ~/lab/scripts
./nfw-ng-down.sh lab02
./nfw-cost-check.sh
```

(If you turned on subnet change protection, the down script still works: it only blocks subnet changes, not deletion.)

### Optional challenge (reading + small cost): VPC endpoint association

Read guide pp. 73-74 (Creating a VPC endpoint association). In a real setup you'd add a second VPC with its own dedicated firewall subnet, create the association with `aws network-firewall create-vpc-endpoint-association`, and route that VPC's traffic to the new endpoint. It costs $0.158/hour while it exists. We'll draw the full multi-VPC picture in Module 12.

## 8. Key takeaways

- Name and capability are permanent. Most other settings can change.
- **Delete, subnet change and policy change protection** stop accidents. Keep them on in production.
- **VPC endpoint associations** = one firewall, one rulebook, many VPCs or accounts, $0.158/h each.
- Rule changes apply to **new flows only**. Use **flow flush** to force old flows to be re-checked.
- If the owner account or the KMS key fails, the firewall **fails closed** (drops traffic).

## 9. Quick quiz

1. You blocked an attacker's IP, but their session is still active. Why, and what do you do?
2. Can you add a VPC endpoint association in an AZ where the firewall has no primary endpoint?
3. What happens to traffic if someone deletes the customer managed KMS key used by the firewall?
4. Which firewall settings can never be changed?
5. Who can run a flow flush: the firewall owner, the association owner, or both?

<details><summary>Answers</summary>

1. Existing flows keep the verdict they got when they started. Run a flow flush for that IP (after checking the stream exception policy).
2. No. Only in AZs where the firewall already has a primary endpoint.
3. The firewall fails and traffic directed to it is dropped until the key is restored.
4. Name and firewall capability.
5. Only the firewall owner.
</details>

## 10. Interview questions

**Q: How would you protect a production firewall from accidental deletion or changes in Terraform?**
A: Enable delete protection, subnet change protection and policy change protection; add `prevent_destroy` lifecycle rules in Terraform; restrict IAM permissions for `DeleteFirewall` and the protection APIs; use separate pipelines/approvals for firewall changes.

**Q: What are VPC endpoint associations and when would you use them?**
A: Secondary endpoints of an existing firewall in other VPCs (including other accounts via RAM) or extra endpoints in the same AZ. Use them to apply one centrally managed firewall policy to many VPCs without a Transit Gateway, at a lower hourly price than separate firewalls.

**Q: You updated a rule to block traffic but existing connections are still allowed. Explain.**
A: Network Firewall applies rule changes to new flows; established flows keep their verdict in the state table. A flow flush removes matching entries so subsequent packets are evaluated as new flows (handled per the stream exception policy).

## 11. How to explain this to a student

"The guard's notebook (state table) says who already got a visitor pass. If you change the rules at the gate, people who already have a pass keep walking around until the pass expires. Flow flush is tearing up those passes so everyone must come back to the gate and be checked again."

---
**Next:** [Module 6: Firewall policies](M06-firewall-policies.md). You've seen that the policy is the rulebook. Now you'll learn every policy setting: default actions, monitor vs enforce mode, stream exceptions, and for Classic policies, rule order.
