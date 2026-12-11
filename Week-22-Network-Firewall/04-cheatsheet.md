# AWS Network Firewall: Cheat Sheet

## Building blocks
Firewall (endpoint per AZ) → **policy** → **rule groups** → rules. Plus logging config, optional TLS inspection config.

## Routing (distributed, internet gateway)
| Route table | Route |
|---|---|
| Protected subnet (per AZ) | `0.0.0.0/0 → vpce-<same AZ>` |
| Firewall subnet | `0.0.0.0/0 → igw-...` |
| IGW edge (associated with the IGW) | `<protected CIDR> → vpce-<same AZ>` |
Same AZ, both directions. TGW: **appliance mode** on.

## Policies
| | Next Generation | Classic |
|---|---|---|
| Engines | Firewall engine (drop by default, hooks, priority) + IPS (Suricata, pass by default) | Stateless → stateful (Suricata) |
| Modes | Monitor / Enforce | n/a |
| Default action | Drop (default), Reject, Alert, Accept | Action order: pass; strict: `drop_established` + `alert_established` |
| Stream exception | Reject (default) or Drop | Drop / Continue / Reject |
| Key alert sids | 2201000 / 2201001 (default action) | your sids |

## Suricata rule shape
```
action proto src_ip src_port -> dst_ip dst_port (msg:"..."; <keywords>; flow:to_server; sid:N; rev:1;)
drop tls $HOME_NET any -> $EXTERNAL_NET any (tls.sni; content:"bad.example"; nocase; endswith; flow:to_server; sid:1000001; rev:1;)
pass http $HOME_NET any -> $EXTERNAL_NET any (http.host; content:"ok.example"; endswith; flow:to_server; sid:1000002; rev:1;)
```
Action order: pass → drop → reject → alert. Use `->` + `flow:to_server`, never `<>` for allow rules.

## CLI
```bash
aws network-firewall list-firewalls
aws network-firewall describe-firewall --firewall-name NAME --query 'FirewallStatus.SyncStates'
aws network-firewall describe-firewall-policy --firewall-policy-name NAME
aws network-firewall describe-rule-group --rule-group-name NAME --type STATEFUL
aws network-firewall describe-logging-configuration --firewall-name NAME
aws logs tail /nfw-course/NAME/alert --since 15m --format short
```

## Metrics (namespace AWS/NetworkFirewall)
`DroppedPackets`, `PassedPackets`, `ReceivedPackets`, `FirewallDefaultActionApplied` (NG), `StreamExceptionPolicyPackets` (asymmetry).

## Troubleshooting order
Routing → symmetry → policy/rules → logging (3-12 min delay) → limits (350 s idle timeout, quotas).

## Price (us-east-1, checked 10 Dec 2026)
$0.395/h per endpoint per AZ · $0.065/GB · secondary endpoint (VPC endpoint association) $0.158/h · TLS inspection extra · NAT gateway hourly waived when chained.

## Quotas to remember
5 firewalls/Region · 20 rule groups per policy section · 30,000 firewall + 50,000 IPS rules per NG policy · 8,192 chars per Suricata rule · 1 TLS config per policy · 100 Gbps per endpoint.
