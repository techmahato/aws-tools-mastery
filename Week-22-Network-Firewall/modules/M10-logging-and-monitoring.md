# Module 10: Logging and Monitoring

> **Course:** AWS Network Firewall from zero · **Module 10 of 16**
> **Before this:** [Module 9: Managed rule groups](M09-managed-rule-groups.md) · **After this:** [Module 11: TLS inspection](M11-tls-inspection.md)
> **Time:** 2.5 hours (lab ~1.5 hours) · **Cost:** ~$1 (endpoint + a few cents of logs + a CloudWatch alarm you delete after)
> **Guide pages:** Logging and monitoring (pp. 438-515): EventBridge (pp. 439-447), log contents (pp. 447-457), NG logging (pp. 459-461), destinations (pp. 461-478), CloudTrail (pp. 479-486), metrics (pp. 486-503), monitoring dashboard and reports (pp. 504-515)

---

## 1. Real-world example: 02:13 AM

The security team (SOC) gets a GuardDuty finding: *"EC2 instance i-0abc may be talking to a crypto-mining pool."* The questions come fast:
- Which **private IP** did it? Which **destination** and **port**? **When** did it start?
- Was it **blocked**? By which **rule**?
- Did any **other** instance do the same?

If your firewall logs go to CloudWatch Logs or S3 with good queries ready, you answer in five minutes. If logging was never turned on, you can't answer at all. **Logging is not optional in production.**

## 2. Three log types (pp. 447-449)

| Log | What it records | Think of it as |
|---|---|---|
| **Alert log** | Traffic that matched a rule with drop, reject or alert (plus default-action hits in NG) | "Incidents book" |
| **Flow log** | Every flow the stateful/IPS engine processed (Suricata `netflow`, one event per direction) | "Visitor register" |
| **TLS log** | TLS inspection errors and certificate revocation issues | "Decryption problems book" (Module 11) |

Important details:
- Logging covers traffic the **stateful side** sees (Classic: only what stateless forwards to stateful; NG: both engines report). Metrics cover more.
- **NG firewall-engine drop/reject rules** log an alert **only if you add `alert`** (`drop:flow,alert` or the `alert` option). The **default action** logs when it's Drop, Reject or Alert (signature ID `2201000`/`2201001`).
- Each log type can go to the **same or different destinations**.
- Logging is configured **after** the firewall is created, and the API changes **one destination per call** (that's why the lab script makes two calls).

## 3. Reading an alert log entry (pp. 459-461)

```json
{
  "firewall_name": "lab01",
  "availability_zone": "us-east-1a",
  "event_timestamp": "1765380000",
  "event": {
    "timestamp": "2026-12-10T12:26:40.000000+0000",
    "event_type": "alert",
    "src_ip": "10.0.2.25",  "src_port": 51514,
    "dest_ip": "142.250.80.4", "dest_port": 443,
    "proto": "TCP",
    "app_proto": "tls",
    "tls": { "sni": "www.google.com" },
    "alert": {
      "engine": "fw",
      "signature_id": 2201000,
      "signature": "SURICATA FW default packet policy",
      "action": "blocked"
    },
    "firewall": { "hook": "packet:filter", "policy": "drop:flow,alert" },
    "verdict": { "action": "drop" }
  }
}
```

How to read it: **who** (`src_ip`), **where** (`dest_ip:dest_port`, `sni`), **what** (`app_proto`), **which engine** (`fw` = firewall engine, `td` = IPS engine), **which rule** (`signature_id`, `signature`), **result** (`action`/`verdict`). For NG, `firewall.hook` shows the checkpoint where it was decided.

Other fields you'll meet: `aws_category` (URL/domain category rules), `tls_inspected: true` (Module 11), `route53_resolved_ip` (Module 13).

## 4. Where logs can go (pp. 461-478)

| Destination | Delivery delay (avg) | Best for | Notes |
|---|---|---|---|
| **CloudWatch Logs** | 3-6 min | Quick search (Logs Insights), metric filters, alarms | Set retention! Default is "never expire" |
| **Amazon S3** | 8-12 min | Cheap long-term storage, Athena SQL, compliance | Use lifecycle rules |
| **Amazon Data Firehose** | 3-6 min | Streaming to SIEMs (Splunk, OpenSearch, Datadog...) | |

- Delayed entries are saved and logged under the time they happened (p. 457).
- Logs can be encrypted with **your own KMS key** (pp. 476-478).
- Permissions: the person configuring logging needs `logs:CreateLogDelivery` and friends (p. 457), plus destination permissions.
- Pricing: CloudWatch "vended logs" pricing, S3, Firehose (p. 458). Flow logs on busy firewalls can be **large**: many teams send **alerts to CloudWatch** and **flows to S3**.

## 5. Metrics in CloudWatch (pp. 486-503)

Namespace **`AWS/NetworkFirewall`**. Dimensions: **FirewallName**, **AvailabilityZone**, **Engine**, and sometimes CustomAction/EndpointName.

| Metric | NG `Engine` | Watch it for |
|---|---|---|
| `ReceivedPackets` / `ReceivedBytes` | System / Firewall | Traffic volume, capacity planning (100 Gbps per AZ) |
| `PassedPackets` | Firewall, IPS | Normal traffic |
| `DroppedPackets` | Firewall, IPS | Spikes = attack, or a broken allowlist |
| `RejectedPackets` | Firewall, IPS | Same, for reject |
| **`FirewallDefaultActionApplied`** | Firewall | Traffic hitting the default action (key metric for rollouts) |
| `StreamExceptionPolicyPackets` | System | Connections broken midstream |
| `InvalidDroppedPackets`, `OtherDroppedPackets` | System | Malformed/other drops |
| `TLS...` metrics | TLS | TLS inspection health (Module 11) |
| `DnsResolvedFlows`, `DnsUnresolvedFlows` | System | Resolved IP validation (Module 13) |

Classic firewalls use `Engine` = `Stateless` or `Stateful`. Metrics are kept **15 months**.

## 6. Other monitoring tools

- **Amazon EventBridge** (pp. 439-447): events about firewall changes and status (for example a firewall or endpoint going to a failed state). Route them to SNS, Slack, Lambda.
- **AWS CloudTrail** (pp. 479-486): **who changed what** (API calls like `UpdateRuleGroup`, `DeleteFirewall`). Essential for audits and incident timelines.
- **Firewall monitoring dashboard** (console, pp. 504-513): graphs of requests and, with **traffic analysis mode** turned on in firewall settings, top talkers, protocols, domains.
- **Traffic reports** (pp. 513-515): reports on HTTP/HTTPS traffic seen by the firewall.

## 7. Lab 7: logs, queries and an alarm

### Cost warning

> One endpoint ~1.5 hours ≈ **$0.60-0.80**, a few cents of CloudWatch Logs (1-day retention), and one CloudWatch alarm (cents per month, deleted in cleanup).

### Step 1: Create a firewall with logging (same rules as Lab 1)

```bash
cd ~/lab/terraform/base && terraform apply
cd ~/lab/scripts
./nfw-ng-up.sh lab07 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules ENFORCE DROP
# run the terraform routing command it prints
aws network-firewall describe-logging-configuration --firewall-name lab07
```

The last command shows both destinations: `ALERT` → `/nfw-course/lab07/alert`, `FLOW` → `/nfw-course/lab07/flow`.

### Step 2: Generate traffic

From the instance, run this a few times:
```bash
for u in https://example.com https://www.example.com https://www.google.com https://github.com http://neverssl.com; do
  curl -s -m 5 -o /dev/null "$u"; done; ping -c 3 -W 1 8.8.8.8
```
Wait **5 minutes** (CloudWatch delivery delay).

### Step 3: CloudWatch Logs Insights queries

Console → **CloudWatch → Logs Insights** → select `/nfw-course/lab07/alert` → paste and run each:

**a) Latest blocks, human readable**
```
fields @timestamp, event.src_ip, event.dest_ip, event.dest_port, event.app_proto,
       event.tls.sni, event.alert.engine, event.alert.signature, event.alert.action
| filter event.event_type = "alert"
| sort @timestamp desc
| limit 50
```

**b) What was blocked most (by name)**
```
filter event.alert.action = "blocked"
| stats count(*) as hits by event.tls.sni, event.http.hostname, event.alert.engine
| sort hits desc
```

**c) Which engine is doing the blocking**
```
stats count(*) by event.alert.engine, event.alert.signature_id, event.alert.signature
```

Then select `/nfw-course/lab07/flow`:

**d) Top talkers (flow log)**
```
filter event.event_type = "netflow"
| stats sum(event.netflow.bytes) as bytes, count(*) as flows by event.src_ip, event.dest_ip, event.dest_port, event.proto
| sort bytes desc
| limit 10
```

Save the four queries (**Save** button) so you can reuse them in the capstone.

### Step 4: Metrics and an alarm

```bash
aws cloudwatch list-metrics --namespace AWS/NetworkFirewall \
  --dimensions Name=FirewallName,Value=lab07 --query 'Metrics[].[MetricName,Dimensions]' --output json | head -60
```

Note the exact dimensions of `DroppedPackets` for `Engine=Firewall` (FirewallName, AvailabilityZone, Engine). Then create an alarm (replace the AZ with yours):

```bash
AZ=us-east-1a   # put the AvailabilityZone value you saw above
aws cloudwatch put-metric-alarm --alarm-name nfw-lab07-drops \
  --namespace AWS/NetworkFirewall --metric-name DroppedPackets --statistic Sum \
  --dimensions Name=FirewallName,Value=lab07 Name=AvailabilityZone,Value=$AZ Name=Engine,Value=Firewall \
  --period 60 --evaluation-periods 1 --threshold 20 --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching
```

Generate drops (`for i in $(seq 1 30); do curl -s -m 2 -o /dev/null https://www.google.com; done` on the instance), wait 2-3 minutes, and watch the alarm go to **In alarm** in the CloudWatch console. In real life you'd add `--alarm-actions <SNS topic ARN>` to get an email or Slack message.

### Step 5: Who changed the firewall? (CloudTrail)

```bash
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventSource,AttributeValue=network-firewall.amazonaws.com \
  --max-results 10 --query 'Events[].[EventTime,EventName,Username]' --output table
```

You'll see your own `CreateFirewall`, `CreateRuleGroup`, `UpdateLoggingConfiguration` calls.

### Step 6: Dashboard (console)

VPC console → Network Firewall → Firewalls → **lab07** → **Monitoring** tab. Look at the firewall requests graph (split by firewall engine, IPS engine, system).

### Step 7: Cleanup

```bash
aws cloudwatch delete-alarms --alarm-names nfw-lab07-drops
cd ~/lab/scripts
./nfw-ng-down.sh lab07          # also deletes the log groups
./nfw-cost-check.sh
```

## 8. Key takeaways

- **Alert, flow, TLS** logs. Destinations: **CloudWatch Logs, S3, Firehose**. Configure after creation, one destination change per call.
- Read alerts by: src, dest, sni/host, **engine (fw/td)**, signature, action.
- NG firewall-engine drop rules log only with **`alert`**; default actions log when Drop/Reject/Alert.
- Key metrics: **DroppedPackets, FirewallDefaultActionApplied, ReceivedBytes**. Alarm on spikes.
- **CloudTrail** = who changed the firewall. **EventBridge** = react to firewall events.
- Always set **log retention** and think about flow-log volume and cost.

## 9. Quick quiz

1. Your NG firewall-engine `drop:flow` rule works, but you never see it in alert logs. Why?
2. Where would you send flow logs for a firewall processing terabytes per day, and why?
3. Which metric tells you an allowlist rollout is about to break apps?
4. How do you find out who deleted a rule group last night?
5. How long does it take, on average, for logs to reach CloudWatch Logs? And S3?

<details><summary>Answers</summary>

1. NG firewall-engine drop/reject rules log only if you add `alert` (`drop:flow,alert` or the `alert` option).
2. S3 (cheap storage, lifecycle to Glacier, query with Athena), possibly via Firehose. CloudWatch Logs ingestion at that volume is expensive.
3. `FirewallDefaultActionApplied` (Engine = Firewall), especially in monitor mode before enforcing.
4. CloudTrail: `DeleteRuleGroup` events with the user/role identity.
5. About 3-6 minutes for CloudWatch Logs and Firehose; 8-12 minutes for S3.
</details>

## 10. Interview questions

**Q: What logging does AWS Network Firewall provide and how would you design it for production?**
A: Alert, flow and TLS logs to CloudWatch Logs, S3 or Firehose. Typical design: alerts to CloudWatch Logs (fast search, metric filters, alarms) and also to the SIEM; flow logs to S3 with lifecycle policies and Athena; TLS logs when inspection is on; KMS encryption; retention policies; CloudWatch alarms on DroppedPackets/FirewallDefaultActionApplied; CloudTrail and EventBridge for change and status events.

**Q: How do you tell whether a block came from the firewall engine or the IPS engine?**
A: The `engine` field in the alert: `fw` = firewall engine, `td` = IPS engine. Metrics also have an `Engine` dimension (Firewall/IPS/System/TLS).

**Q: An application team says the firewall is dropping their traffic. How do you investigate?**
A: Get src/dst/port/time, query alert logs for that 5-tuple to find signature and engine, check flow logs to see if traffic reached the firewall at all, check the default-action metric, then check routing for asymmetry if there's nothing in the logs.

## 11. How to explain this to a student

"A firewall without logs is a guard who never writes anything down. When the police ask 'who left at 2 AM?', he shrugs. Alert logs are his incident book, flow logs are the visitor register, metrics are the counter clicker at the gate, and CloudTrail is the record of who changed the guard's instructions."

---
**Next:** [Module 11: TLS inspection](M11-tls-inspection.md). So far the firewall could see **names** (SNI) but not what's inside HTTPS. Next you'll decrypt and inspect it, and learn the certificate and privacy trade-offs.
