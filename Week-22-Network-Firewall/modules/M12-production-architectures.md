# Module 12: Production Architectures

> **Course:** AWS Network Firewall from zero · **Module 12 of 16**
> **Before this:** [Module 11: TLS inspection](M11-tls-inspection.md) · **After this:** [Module 13: Newer features](M13-newer-features.md)
> **Time:** 3 hours (lab ~1.5 hours) · **Cost:** ~$2-3 (two endpoints + two t3.micro)
> **Guide pages:** Architecture examples (pp. 19-29), Asymmetric routing (pp. 18-19), Transit gateway attachments (p. 59), Transit gateway-attached firewalls (pp. 78-82), TGW troubleshooting (p. 522), Tagged resource groups (pp. 331-335), Sharing resources (pp. 388-392)

---

## 1. Real-world example

A company grows from 1 VPC to 60 VPCs across 12 accounts (dev, test, prod per team). The security team asks two questions:
1. **Where** do we put firewalls: in every VPC, or one central place?
2. **How** do we make sure traffic can't bypass them, in every AZ, without asymmetric routing?

There's no single right answer. This module gives you the standard designs, their trade-offs, and the routing for each.

## 2. Three deployment models

| Model | What it looks like | Good | Bad |
|---|---|---|---|
| **Distributed** | A firewall (endpoints) in **each** VPC, at its IGW | Simple routing, no single choke point, blast radius = 1 VPC | Many endpoints = cost; many policies to keep aligned (use Firewall Manager / shared policies) |
| **Centralized** | One **inspection VPC** (or TGW-attached firewall); all VPCs connect via **Transit Gateway**; one egress point | One place for rules/logs, fewer endpoints, inspects **east-west** (VPC-to-VPC) too | TGW costs, more complex routing, must handle appliance mode and `HOME_NET` |
| **Combined** | Centralized for east-west and egress, distributed for internet **ingress** to public apps | Best of both | Most complex |

Middle ground: **VPC endpoint associations** (Module 5): one firewall and policy, endpoints in many VPCs, no TGW.

## 3. Multi-AZ with an internet gateway (guide pp. 25-28)

Rule: **one firewall endpoint per AZ, and each AZ's traffic uses its own AZ's endpoint**.

```mermaid
flowchart TB
  IGW["Internet gateway<br/>edge RT:<br/>10.0.2.0/24 -> vpce-AZ1<br/>10.0.3.0/24 -> vpce-AZ2"]
  subgraph AZ1
    E1["Firewall endpoint vpce-AZ1<br/>10.0.0.0/28"]
    P1["Protected 10.0.2.0/24<br/>0.0.0.0/0 -> vpce-AZ1"]
  end
  subgraph AZ2
    E2["Firewall endpoint vpce-AZ2<br/>10.0.0.16/28"]
    P2["Protected 10.0.3.0/24<br/>0.0.0.0/0 -> vpce-AZ2"]
  end
  P1 --> E1 --> IGW
  P2 --> E2 --> IGW
  IGW --> E1
  IGW --> E2
```

Why same-AZ? (1) **Symmetry**: request and reply hit the same endpoint. (2) **Resilience**: if an AZ fails, the other AZ keeps working. (3) **Cost**: no cross-AZ data charges.

## 4. Internet gateway + NAT gateway (guide pp. 28-29)

Private workloads (no public IPs) go out through a NAT gateway. Where does the firewall go?

```mermaid
flowchart LR
  W["Private subnet<br/>workloads"] -- "0.0.0.0/0 -> vpce" --> FW["Firewall endpoint"]
  FW -- "0.0.0.0/0 -> nat" --> NAT["NAT gateway<br/>(public subnet)"]
  NAT -- "0.0.0.0/0 -> igw" --> IGW["IGW"]
```

The common pattern puts the firewall **between the private subnet and the NAT gateway**, so the firewall still sees **private source IPs** (who did it?). The NAT gateway's public subnet must route return traffic for the private subnet **back through the firewall endpoint** (p. 19). Bonus: with a NAT gateway in the same path, AWS **waives the NAT hourly and processing charges** for traffic the firewall also processed (pricing page).

## 5. Centralized inspection with Transit Gateway

```mermaid
flowchart TB
  subgraph Spokes
    A["App VPC A<br/>10.1.0.0/16"]
    B["App VPC B<br/>10.2.0.0/16"]
  end
  TGW(("Transit Gateway<br/>Spoke RT: 0.0.0.0/0 -> inspection<br/>Inspection RT: 10.x -> spokes"))
  subgraph INS["Inspection VPC 100.64.0.0/16"]
    TA["TGW attachment subnets<br/>(appliance mode ON)"]
    FWE["Firewall endpoints (per AZ)"]
    NAT["NAT gateways"]
  end
  IGW["IGW"]
  A --> TGW
  B --> TGW
  TGW --> TA --> FWE --> NAT --> IGW
  FWE -. "east-west back to TGW" .-> TGW
```

Must-know rules:
- **Appliance mode** on the inspection VPC's TGW attachment (p. 59): keeps both directions of a flow in the **same AZ**, so the same endpoint sees them. Without it you get asymmetric drops (classic interview question, p. 522).
- TGW route tables must send **both** forward and return traffic via the inspection attachment (p. 19).
- Set the policy's **`HOME_NET`** to all spoke CIDRs (e.g., `10.0.0.0/8`), or rules and managed groups won't match spoke traffic (p. 528).

### Transit gateway-attached firewall (the managed version, pp. 78-82)

Instead of building the inspection VPC yourself, you **attach the firewall directly to the TGW**. AWS manages the VPC part.
- Works with NG or Classic policies.
- **Appliance mode is always on.**
- Route with **TGW route tables** only, not VPC route tables.
- Must be in AZs where the TGW is enabled.
- Rule groups using `HOME_NET`/`EXTERNAL_NET` should set their own values (not the defaults).
- Cross-account: share the **TGW** via RAM (you can't RAM-share a TGW-attached firewall itself).
- Required for **context-aware rules** (Module 13).

## 6. Multi-account management

- **AWS RAM sharing** (pp. 388-392): share **firewalls** (others create VPC endpoint associations), **policies**, **rule groups** (NG firewall/IPS groups too) and container associations with accounts, OUs, or the whole organization. You **can't share a policy that has TLS inspection**.
- **AWS Firewall Manager**: deploy and enforce Network Firewall policies across all accounts in AWS Organizations automatically (mentioned on p. 2).
- **Tag-based resource groups** (pp. 331-335): a group of resources by tag (for example `Role=web`). Reference it in rules as an IP set (`@WEB_SERVERS`). Network Firewall keeps the IP list updated as instances come and go. Great for auto-scaling.

## 7. Lab 9: multi-AZ firewall and an asymmetric routing break-and-fix

### Cost warning

> **Two** endpoints ($0.79/hour together) + two t3.micro. About 1.5 hours ≈ **$1.50-2**. Cleanup at the end, and scale the VPC back to 1 AZ.

### Step 1: Grow the lab VPC to 2 AZs

```bash
cd ~/lab/terraform/base
terraform apply -var az_count=2        # adds a 2nd firewall subnet, protected subnet 10.0.3.0/24, 2nd instance
terraform output
```

### Step 2: Create a 2-AZ firewall and route each AZ through its own endpoint

```bash
cd ~/lab/scripts
./nfw-ng-up.sh lab09 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules ENFORCE DROP
# the printed command now has az_count=2 and TWO endpoint IDs, in AZ order. Run it.
terraform -chdir=$HOME/lab/terraform/base output routing_mode
```

Check the edge route table has **two** routes (one per protected subnet → its own AZ's endpoint):
```bash
VPC=$(terraform -chdir=$HOME/lab/terraform/base output -raw vpc_id)
aws ec2 describe-route-tables --filters Name=vpc-id,Values=$VPC Name=tag:Name,Values=nfw-lab-rt-igw-edge \
  --query 'RouteTables[0].Routes[].[DestinationCidrBlock,VpcEndpointId,GatewayId]' --output table
```

### Step 3: Test both AZs

Connect to **each** instance (`test_instance_ids[0]` and `[1]`) and run:
```bash
curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.com
curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://www.google.com || echo BLOCKED
```
Both AZs: example.com 200, google BLOCKED. Two endpoints, one policy.

### Step 4: Break it: create asymmetric routing on purpose

Send AZ2's outbound traffic to **AZ1's** endpoint, while the IGW still returns AZ2 traffic to **AZ2's** endpoint:

```bash
source ~/.nfw-lab/lab09.env
EP1=$(echo "$FIREWALL_ENDPOINTS" | jq -r '.[0]')
AZ2=$(aws ec2 describe-subnets --subnet-ids $(terraform -chdir=$HOME/lab/terraform/base output -json protected_subnet_ids | jq -r '.[1]') --query 'Subnets[0].AvailabilityZone' --output text)
RT2=$(aws ec2 describe-route-tables --filters Name=tag:Name,Values=nfw-lab-rt-protected-$AZ2 --query 'RouteTables[0].RouteTableId' --output text)
aws ec2 replace-route --route-table-id $RT2 --destination-cidr-block 0.0.0.0/0 --vpc-endpoint-id $EP1
echo "AZ2 now goes OUT through $EP1 (AZ1) but comes BACK through AZ2's endpoint"
```

On the **AZ2** instance (your old session may drop; try reconnecting; if Session Manager itself can't connect, that's the asymmetry too):
```bash
for i in 1 2 3; do curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.com || echo FAIL; done
```
Expect **failures or timeouts**, even for allowed example.com. Each endpoint sees only half of the conversation, so the stateful engine can't match replies to requests.

Look at the metrics (CloudWatch → AWS/NetworkFirewall → `lab09`): `InvalidDroppedPackets`, `StreamExceptionPolicyPackets` or `DroppedPackets` rising in the AZ2 endpoint. The guide's troubleshooting page "How do I check whether I have asymmetric routing?" (p. 518) uses the same idea.

### Step 5: Fix it (let Terraform put the correct routes back)

```bash
cd ~/lab/terraform/base
terraform plan  -var az_count=2 -var "firewall_endpoint_ids=$FIREWALL_ENDPOINTS"   # shows the drift it will fix
terraform apply -var az_count=2 -var "firewall_endpoint_ids=$FIREWALL_ENDPOINTS"
```
Retest AZ2: works again. **Lesson:** Infrastructure as Code also detects and repairs "someone changed a route by hand".

### Step 6: Cleanup

```bash
cd ~/lab/scripts
./nfw-ng-down.sh lab09
cd ~/lab/terraform/base && terraform apply -var az_count=1     # back to 1 AZ (removes 2nd instance and subnets)
cd ~/lab/scripts && ./nfw-cost-check.sh
```

### Optional design exercise (no cost): centralized inspection

Draw (on paper or in draw.io) a 3-VPC design: two app VPCs and one inspection VPC with TGW. Write out:
- the TGW route tables (spoke RT and inspection RT),
- the inspection VPC route tables (TGW subnet → firewall endpoint, firewall subnet → NAT/TGW),
- where appliance mode is turned on,
- the policy's `HOME_NET` value.

Compare with the AWS blog/whitepaper "Deployment models for AWS Network Firewall" (linked from guide p. 19). Building it for real costs TGW attachment hours and data processing; only do that in a sandbox, in one sitting.

## 8. Key takeaways

- **Distributed vs centralized vs combined**; endpoint associations as a middle path.
- **One endpoint per AZ; keep traffic in its own AZ**; both directions through the same endpoint.
- With NAT: firewall before the NAT (sees private IPs), and route returns back through the firewall.
- Centralized with TGW: **appliance mode** + symmetric TGW routes + **`HOME_NET`** override.
- TGW-attached firewalls: AWS-managed inspection VPC, appliance mode always on.
- Multi-account: **RAM** sharing, **Firewall Manager**, **tag-based resource groups**.

## 9. Quick quiz

1. Why must each AZ's protected subnet route to the endpoint in the same AZ?
2. In a centralized TGW design, east-west traffic is dropped randomly. What setting is likely missing?
3. Your central firewall's managed rules never fire for spoke VPC traffic. Fix?
4. Can you share a firewall policy that has a TLS inspection configuration via RAM?
5. Why would you put the firewall between the workloads and the NAT gateway rather than after the NAT?

<details><summary>Answers</summary>

1. Symmetry (same endpoint sees both directions), AZ fault isolation, and no cross-AZ data charges.
2. Appliance mode on the inspection VPC's TGW attachment.
3. Override `HOME_NET` in the policy with the spoke CIDRs.
4. No.
5. Before the NAT the firewall sees the real private source IPs (attribution in logs, per-source rules). After NAT everything looks like the NAT IP.
</details>

## 10. Interview questions

**Q: Design centralized egress inspection for 50 VPCs.**
A: Transit Gateway with spoke and inspection route tables; inspection VPC (or TGW-attached firewall) with firewall endpoints per AZ and NAT gateways; appliance mode on; spoke default route to the inspection attachment; inspection RT returning spoke CIDRs; policy `HOME_NET` set to all spoke CIDRs; Firewall Manager/RAM for policy distribution; logs centralised to S3/SIEM. Discuss cost (TGW processing), AZ resilience, and ingress handled per VPC.

**Q: How do you avoid asymmetric routing with Network Firewall?**
A: Same-AZ endpoints for both directions (subnet RT + IGW edge RT per AZ), NAT subnet routing back through the firewall, TGW appliance mode and symmetric TGW route tables, and paired stateless rules in Classic policies.

**Q: Distributed vs centralized deployment: pros and cons?**
A: Distributed: simple routing, isolated blast radius, more endpoints and policies to manage. Centralized: fewer endpoints, one policy/log location, east-west inspection, but TGW cost/complexity, a shared failure domain, and HOME_NET/appliance-mode pitfalls.

## 11. How to explain this to a student

"Distributed is a guard at every building. Centralized is one big checkpoint all roads lead to. Either way, each car must go out and come back through the **same** checkpoint lane, or the guard sees a car coming back that he never saw leave, and he stops it."

---
**Next:** [Module 13: Newer features](M13-newer-features.md). AWS keeps adding powerful features: a NAT/Proxy firewall, an Automated Internet Firewall, rules based on security groups, DNS-validated destinations and container-aware rules. Next you'll learn what each solves.
