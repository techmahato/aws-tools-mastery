# AWS Network Firewall: Concepts on One Page (revision)

1. **Why:** security groups know IPs and ports. Network Firewall also knows **domains (SNI/Host), protocols and attack signatures**, for a whole VPC, with central logs.
2. **Firewall endpoint:** one per AZ, in its own small subnet. Traffic reaches it only because **route tables** send it there. (M2, M4)
3. **Symmetry:** request and reply through the **same endpoint**. IGW edge route table, same-AZ routes, TGW appliance mode. (M4, M12)
4. **Policy → rule groups → rules.** (M6)
5. **Next Generation policy** (recommended): firewall engine = access control, **drop by default**, hooks, priorities; IPS engine = Suricata threat detection, pass by default; **monitor → enforce** rollout. (M6, M7)
6. **Classic policy:** stateless engine then stateful Suricata engine; **action order** (pass wins) or **strict order** (top to bottom). `HOME_NET` matters. (M8)
7. **Managed rule groups:** AWS threat intel, pick ActionOrder/StrictOrder variant, uses capacity. (M9)
8. **Logs:** alert, flow, TLS → CloudWatch Logs, S3, Firehose. **Metrics:** DroppedPackets, FirewallDefaultActionApplied, StreamExceptionPolicyPackets. (M10)
9. **TLS inspection:** decrypt to see URLs/payload; needs a trusted CA, a TLS config, a new policy; exclude sensitive sites. (M11)
10. **Architectures:** distributed (per VPC) vs centralized (inspection VPC + TGW). (M12)
11. **New:** NAT/Proxy firewall, Automated Internet Firewall, context-aware rules, resolved IP validation, container associations. (M13)
12. **Security:** least-privilege IAM (ABAC on tags + explicit Deny), KMS optional, rules in **Terraform + Git**, no console drift. (M14)
13. **Troubleshoot in order:** routing → symmetry → rules → logging → limits. (M15)
14. **Cost:** $0.395/h per AZ + $0.065/GB. Clean up after every lab.
