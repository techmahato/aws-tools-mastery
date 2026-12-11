# Module 2: AWS VPC Networking for Firewalls

> **Course:** AWS Network Firewall from zero · **Module 2 of 16**
> **Before this:** [Module 1: Networking fundamentals](M01-networking-fundamentals.md) · **After this:** [Module 3: What AWS Network Firewall is](M03-what-is-network-firewall.md)
> **Time:** 2 hours · **Cost:** ~$0 (VPC is free, t3.micro is Free Tier eligible)
> **Guide pages:** Route table configurations (p. 18), Configuring your VPC: subnets, route tables, transit gateway attachments (pp. 56-59)

---

## 1. Real-world example: "I created a firewall, but nothing is blocked!"

This is the **number one beginner problem** with AWS Network Firewall. A team creates a firewall, writes perfect rules, and... nothing changes. Why?

Because **creating a firewall does not put it in the traffic path**. In AWS, packets go wherever the **route tables** tell them. If no route points to the firewall, traffic goes around it.

The guide says it in one line (p. 9): *"To enable the firewall's protection, you modify your Amazon VPC route tables to send your network traffic through the Network Firewall firewall endpoints."*

So in this module we learn routing well. It is 50% of the Network Firewall skill.

## 2. VPC building blocks (quick refresher)

| Piece | Simple meaning | Analogy |
|---|---|---|
| **VPC** | Your private network in AWS, with a CIDR like `10.0.0.0/16` | Your gated housing society |
| **Availability Zone (AZ)** | One data center (or group) in a Region | One building block in the society |
| **Subnet** | A slice of the VPC CIDR, inside **one** AZ | A floor in one building |
| **Route table** | Rules that say "packets for X go to Y" | Signboards at every junction |
| **Internet gateway (IGW)** | The door between your VPC and the internet | The main gate |
| **NAT gateway** | Lets private machines go out, but not be reached from outside | A receptionist who makes calls for you |
| **Security Group** | Stateful firewall on each instance (ENI) | Lock on each flat's door |
| **Network ACL** | Stateless firewall on each subnet | Guard at each floor's stairs |

## 3. How a route table decides

Each route has a **destination** (CIDR) and a **target** (where to send it).

```
Destination      Target
10.0.0.0/16      local          <- anything inside the VPC: deliver directly
0.0.0.0/0        igw-1232       <- everything else: send to the internet gateway
```

Rule: **longest prefix match**. If several routes match, the **most specific** one wins.
- A packet for `10.0.2.25` matches both `10.0.0.0/16` and `0.0.0.0/0`. `/16` is more specific, so it goes `local`.
- A packet for `93.184.215.14` matches only `0.0.0.0/0`, so it goes to the IGW.

Each subnet is associated with **one** route table. That's how one subnet can be "public" and another "private".

## 4. The trick that makes Network Firewall work: routing through an endpoint

When you create a firewall, AWS puts a **firewall endpoint** in a subnet you choose. In a route table it appears as a target like `vpce-0abc...`. You can send traffic **to** that endpoint just like you send traffic to an IGW.

And there is a second trick: **ingress routing** (also called an **edge association**). Normally the IGW just delivers incoming traffic straight to the subnet. With ingress routing you attach a route table **to the internet gateway itself**, and that route table can say "traffic coming in for the protected subnet goes to the firewall endpoint first".

### Before the firewall (guide pp. 22-23)

```mermaid
flowchart LR
  I((Internet)) <--> IGW[Internet gateway]
  IGW <--> C[Customer subnet 10.0.2.0/24<br/>EC2]
```

| Route table | Destination | Target |
|---|---|---|
| Customer subnet | 10.0.0.0/16 | local |
| | 0.0.0.0/0 | igw |

### After the firewall (guide pp. 23-24)

```mermaid
flowchart LR
  I((Internet)) <--> IGW[Internet gateway<br/>+ edge route table]
  IGW <--> F[Firewall subnet 10.0.0.0/28<br/>firewall endpoint vpce-...]
  F <--> C[Customer subnet 10.0.2.0/24<br/>EC2]
```

| Route table | Attached to | Destination | Target | Why |
|---|---|---|---|---|
| **Customer subnet RT** | customer subnet | 10.0.0.0/16 | local | VPC-internal stays direct |
| | | 0.0.0.0/0 | **vpce-... (firewall endpoint)** | outbound goes through the firewall |
| **Firewall subnet RT** | firewall subnet | 10.0.0.0/16 | local | |
| | | 0.0.0.0/0 | igw | after inspection, go out |
| **IGW edge RT** | the internet gateway | 10.0.2.0/24 | **vpce-... (firewall endpoint)** | **return/inbound traffic** also goes through the firewall |

The guide's 3-step summary (p. 58-59):
1. Customer subnet route table: internet-bound traffic → firewall endpoint.
2. Internet gateway route table: traffic for the customer subnet → firewall endpoint.
3. Firewall subnet route table: internet-bound → IGW, VPC traffic → local.

### Why we need BOTH directions (asymmetric routing preview)

If only the outbound route goes through the firewall, the reply from the internet comes straight back from the IGW to the EC2, skipping the firewall. The firewall saw the request but never the reply. A stateful firewall then gets confused and drops or mis-handles the flow. This is **asymmetric routing**, and the guide says clearly (p. 18): *"Network Firewall doesn't support asymmetric routing."* Module 4 goes deeper.

## 5. Rules for the firewall subnet

From the guide (pp. 11, 56-57):
- One firewall subnet **per AZ** where you want an endpoint.
- It needs at least **one free IP**. A `/28` is the usual choice.
- Use it **only** for the firewall. *"A firewall endpoint can't filter traffic coming into or going out of the firewall endpoint subnet in which it resides."* So never put EC2 instances in it.
- Bandwidth: up to **100 Gbps per AZ** (shared by all endpoints in that AZ).

## 6. Where Security Groups and NACLs still fit

Network Firewall does **not** replace them. Real companies use all three:

| Control | Where | Stateful? | Typical job |
|---|---|---|---|
| Security Group | Each instance/ENI | Yes | "Only the ALB can talk to my app on port 8080" |
| Network ACL | Each subnet | No | Coarse blocks, emergency deny of an IP range |
| Network Firewall | VPC perimeter (or between VPCs) | Yes (+ IPS) | Domain allowlists, threat signatures, central logging, TLS inspection |

We compare them properly in Module 3.

## 7. Unsupported cases to remember (guide p. 20, p. 56)

- **VPC peering** traffic can't be inspected (use Transit Gateway instead, Module 12).
- Global Accelerator traffic with client IP preservation.
- Traffic to the **Amazon-provided DNS** (the `.2` resolver). DNS lookups from EC2 don't go through the firewall.

## 8. Hands-on: build the course lab VPC (no firewall yet)

This VPC is reused by every lab. Right now traffic goes **directly** to the internet gateway.

### What Terraform will build

```mermaid
flowchart TB
  subgraph VPC["VPC 10.0.0.0/16 (us-east-1)"]
    subgraph AZ1["AZ 1"]
      FS["Firewall subnet 10.0.0.0/28<br/>(empty for now)"]
      PS["Protected subnet 10.0.2.0/24<br/>EC2 t3.micro (SSM, no SSH)"]
    end
  end
  IGW[Internet gateway + edge route table] --- VPC
```

The test instance has **no inbound rules and no SSH key**. We connect with **SSM Session Manager**, which is the secure modern way.

### Steps (in CloudShell)

```bash
cd ~/lab/terraform/base
terraform init
terraform plan          # read it: VPC, 2 subnets, IGW, 3 route tables, role, SG, 1 instance
terraform apply         # type yes
terraform output
```

`routing_mode` should say `DIRECT TO INTERNET GATEWAY (no firewall)`.

### Look at the routes yourself

```bash
VPC=$(terraform output -raw vpc_id)
aws ec2 describe-route-tables --filters Name=vpc-id,Values=$VPC \
  --query 'RouteTables[].{Name:Tags[?Key==`Name`]|[0].Value, Routes:Routes[].[DestinationCidrBlock,GatewayId,VpcEndpointId]}' \
  --output json
```

Find:
- `nfw-lab-rt-protected-...` with `0.0.0.0/0 → igw-...`
- `nfw-lab-rt-firewall` with `0.0.0.0/0 → igw-...`
- `nfw-lab-rt-igw-edge` with only the `local` route (this is the edge route table attached to the IGW; we use it in Lab 1)

### Connect to the test instance and test the internet

Wait 2-3 minutes after apply (the SSM agent needs to register). Then:

```bash
ID=$(terraform output -json test_instance_ids | jq -r '.[0]')
aws ssm start-session --target $ID
```

(Or in the console: EC2 → select `nfw-lab-test-...` → **Connect** → **Session Manager** → Connect.)

Inside the instance:

```bash
curl -sI https://example.com | head -1          # HTTP/2 200 or HTTP/1.1 200
curl -sI https://www.google.com | head -1       # works
curl -sI http://neverssl.com | head -1          # plain HTTP works
exit
```

Everything works because there is no firewall yet. Remember these results: in Lab 1 some of them will be blocked.

## 9. Cleanup

You can keep the VPC for Module 4 (the VPC is free, t3.micro is Free Tier eligible for 750 hours per month on eligible accounts). If you won't continue within a few days, or your Free Tier is over:

```bash
cd ~/lab/terraform/base && terraform destroy     # type yes
cd ~/lab/scripts && ./nfw-cost-check.sh
```

> Public IPv4 addresses are billed hourly in AWS (a small charge per IP), so the instance's public IP costs a little even if the instance is Free Tier. Destroy when you take a break of more than a day or two.

## 10. Key takeaways

- A firewall only inspects traffic that **route tables send to its endpoint**.
- Use **ingress routing** (an IGW edge route table) so inbound and return traffic also go through the firewall.
- Route **both directions** through the **same** endpoint, or you get asymmetric routing.
- The firewall subnet is **dedicated**: small (`/28`), one per AZ, no workloads.

## 11. Quick quiz

1. A packet to `10.0.3.7` hits a route table with `10.0.0.0/16 → local` and `0.0.0.0/0 → vpce-1`. Where does it go?
2. Why can't you put your EC2 instance in the firewall subnet?
3. What is an edge association?
4. You only changed the customer subnet route to the firewall endpoint. What problem do you have?

<details><summary>Answers</summary>

1. `local` (longest prefix match: /16 beats /0).
2. The endpoint can't filter traffic of the subnet it lives in.
3. Attaching a route table to an internet gateway (or virtual private gateway) so you can control where **incoming** traffic goes, for example to a firewall endpoint.
4. Asymmetric routing: replies from the internet come back through the IGW straight to the instance, skipping the firewall.
</details>

## 12. Interview questions

**Q: You deployed AWS Network Firewall but it isn't filtering anything. What do you check first?**
A: Routing. Check that the protected subnets' route tables send `0.0.0.0/0` to the firewall endpoint in the same AZ, that the IGW has an edge route table sending the protected subnet CIDRs to the endpoint, and that the firewall subnet routes to the IGW. Then check the firewall status is READY and the policy is attached.

**Q: What is VPC ingress routing?**
A: A feature that lets you associate a route table with an internet gateway or virtual private gateway, so incoming traffic can be redirected to a middlebox such as a Network Firewall endpoint or a Gateway Load Balancer endpoint before reaching the subnet.

**Q: Can Network Firewall inspect VPC peering traffic?**
A: No. Use AWS Transit Gateway (or Cloud WAN) with a firewall attachment or an inspection VPC.

## 13. How to explain this to a student

"Creating a firewall is like hiring a security guard. If you don't change the signboards (route tables) to send visitors past the guard's desk, they will walk right around him. And you need signboards on the way in **and** on the way out, or the guard only sees half of every visit."

---
**Next:** [Module 3: What AWS Network Firewall is and where it fits](M03-what-is-network-firewall.md). Now you know how to steer traffic. Next you'll meet the firewall itself: its parts, its two policy types and how it compares to other AWS security services.
