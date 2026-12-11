# AWS Network Firewall: Architecture Summary

## Distributed (one VPC, internet gateway): the course lab
```mermaid
flowchart LR
  App[Protected subnet<br/>10.0.2.0/24] -->|0.0.0.0/0| FW[Firewall endpoint<br/>firewall subnet 10.0.0.0/28]
  FW -->|0.0.0.0/0| IGW[Internet gateway]
  IGW -->|edge RT: 10.0.2.0/24| FW
  FW --> App
```
Details: [Module 2](modules/M02-vpc-networking-for-firewalls.md), [Module 4](modules/M04-how-it-works-first-firewall.md).

## Multi-AZ
One endpoint and one protected route table **per AZ**; IGW edge RT has one route per protected CIDR to its own AZ's endpoint. [Module 12](modules/M12-production-architectures.md).

## With NAT gateway
Private subnet → firewall endpoint → NAT gateway (public subnet) → IGW. Public/NAT subnet routes private CIDRs back to the firewall endpoint. The firewall sees real private IPs.

## Centralized (many VPCs)
Spoke VPCs → Transit Gateway → inspection VPC (firewall endpoints per AZ, **appliance mode on**) → NAT/IGW or back to another spoke. Override `HOME_NET` with spoke CIDRs. [Module 12](modules/M12-production-architectures.md).

## Choosing
| Need | Pick |
|---|---|
| Few VPCs, simple | Distributed |
| Many VPCs, east-west inspection, one policy | Centralized with TGW |
| Org-wide guaranteed internet coverage | Automated Internet Firewall (preview, [Module 13](modules/M13-newer-features.md)) |
| Filtering + NAT + explicit proxy in one | NAT/Proxy firewall ([Module 13](modules/M13-newer-features.md)) |
