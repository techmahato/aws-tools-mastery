# Module 11: TLS Inspection

> **Course:** AWS Network Firewall from zero · **Module 11 of 16**
> **Before this:** [Module 10: Logging and monitoring](M10-logging-and-monitoring.md) · **After this:** [Module 12: Production architectures](M12-production-architectures.md)
> **Time:** 2.5 hours (lab ~1 hour, keep it short) · **Cost:** ~$1-2 (endpoint + advanced inspection hourly charge)
> **Guide pages:** TLS inspection configurations (pp. 336-367): considerations (pp. 336-340), logging (pp. 340-343), connection resets (pp. 343-345), certificates (pp. 345-352), settings (pp. 352-353), session holding (pp. 353-355), NG policy specifics (pp. 355-362), managing (pp. 362-367)

---

## 1. Real-world example (and the trade-off)

A hospital's data-loss team noticed that over 90% of outbound traffic is HTTPS. Malware and insiders hide data **inside** encrypted connections to "allowed" domains like file-sharing sites. SNI tells the firewall **which site**, but not **what's being sent** (the URL path, the uploaded file, the command).

So they turned on **TLS inspection** for outbound traffic: the firewall decrypts, inspects with IPS rules, re-encrypts. Now a rule can block `https://allowed-site.com/upload` while allowing the rest of the site.

The trade-offs they had to accept:
- **Trust:** every client must trust the firewall's CA certificate.
- **Privacy/legal:** decrypting banking or health sites of employees may be illegal or against policy. They **excluded** those categories from the scope.
- **Cost and latency:** extra hourly charge and a bit more latency on new connections.
- **Breakage:** apps with **certificate pinning** break when their traffic is decrypted.

## 2. How it works: the firewall becomes a "man in the middle" you control

```mermaid
sequenceDiagram
    participant C as EC2 client (trusts your CA)
    participant F as Network Firewall (TLS proxy)
    participant S as example.com
    C->>F: TLS ClientHello (SNI example.com)
    F->>S: New TLS session to the real server (checks real certificate)
    S->>F: Real certificate (signed by a public CA)
    F->>C: Certificate for example.com, signed by YOUR CA
    C->>F: Encrypted HTTP request
    Note over F: Decrypt -> inspect with rules (http.uri, http.host...) -> re-encrypt
    F->>S: Re-encrypted request
```

Two directions (p. 336):
- **Outbound inspection** (your servers → internet): you import a **CA certificate** into ACM. The firewall uses it to create certificates for each site on the fly. Clients must **trust that CA**.
- **Inbound inspection** (internet → your servers): you import/issue the **server certificates** of your own domains into ACM (max 10 per config). **Self-signed certificates aren't supported for inbound** (p. 346).

## 3. What you need (pp. 345-353)

1. **Certificates in ACM**
   - Outbound: a CA certificate (imported; it can be private/self-signed; you can also issue a subordinate CA from **AWS Private CA**, pp. 350-352. Note Private CA has a monthly fee, so labs use a self-made CA).
   - Network Firewall verifies the **real server's** certificate; servers whose certificate is signed by a **private CA** aren't supported downstream (p. 348).
2. **A TLS inspection configuration** (p. 352):
   - Certificates (server certs for inbound, one CA cert for outbound).
   - **Scope**: protocol (TCP), source/destination IPs and ports to decrypt. AWS adds the **mirror scope** automatically so both directions are decrypted.
   - Optional **certificate revocation check** (OCSP/CRL) with actions for revoked/unknown certificates (Pass/Drop/Reject).
   - Optional customer managed KMS key, tags.
3. **A firewall policy that references it.** You can add a TLS configuration only to a **new** policy (you can later replace it with another configuration). One configuration per policy. Configurations **can't be shared** across accounts (p. 362).

## 4. Important behaviors and gotchas

- **Adding TLS inspection interrupts matching flows** already open (p. 337).
- **Non-TLS traffic in scope is dropped.** If your scope includes port 80 (plain HTTP), it gets dropped (p. 337). Scope only TLS ports (usually 443).
- **Missing SNI** or **SNI not matching the server certificate** → connection reset, **even in monitor mode** (pp. 343-345). The reason appears **only in TLS logs** (`tls_error.error_message`), not in alert logs. Turn on TLS logging.
- **Rules after decryption:** traffic no longer matches TLS keywords **except `tls.sni`**. Use HTTP keywords (`http.host`, `http.uri`, `http.header`) for the inner traffic (p. 338). For HTTP/2 add `http2` rules too (p. 278).
- **Managed rules** still help: their non-TLS rules now see decrypted traffic.
- Blocked inspected connections are **closed** (no HTTP 403 page).
- Works with HTTPS and other TLS-based TCP protocols (SMTPS, POP3S), IPv4 and IPv6. Also works with NAT/Proxy firewalls.
- **Session holding** (pp. 353-355): the firewall holds the client connection while it evaluates SNI rules before connecting to the server. **NG policies always use session holding**; in Classic it's optional and off by default.

### NG policy specifics (pp. 355-361)

- In the **firewall engine** under a Drop default, an inspected domain needs **two** allow rules: a **TLS rule** (SNI at `tls:client_hello`) **and** an **HTTP rule** (host in the decrypted request), because SNI can be spoofed. The guide's full example also covers HTTP/2 housekeeping (`http2:global:request_started/response_started`).
- An `accept:flow tcp:all` rule does **not** exempt an inspected flow; TLS and HTTP stages are still checked.
- Easier option: a **domain list** firewall rule group handles the stages for you (p. 361).
- Or, as in our lab: firewall default action **Accept** (IPS-only design) and do the inspection with **IPS rules**.

## 5. Lab 8: decrypt outbound HTTPS and block a URL path

### Goal

| Test from the EC2 | Before TLS inspection | After TLS inspection |
|---|---|---|
| Certificate issuer seen by curl for example.com | A public CA | **"NFW Course Lab CA"** (proof of decryption) |
| `https://example.com/` | Works | Works |
| `https://example.com/secret` | Works (404 from the site, but reachable) | **Blocked** by IPS rule on `http.uri` |

The firewall can only block `/secret` **after decryption**: the path is encrypted inside TLS.

### Cost and safety warning

> Endpoint $0.395/hour **plus the advanced inspection (TLS) hourly charge** (check the [pricing page](https://aws.amazon.com/network-firewall/pricing/) for your Region). Finish in **under 1 hour**: about **$1-2**.
> The CA private key you create is a secret. Keep it only in CloudShell for this lab, never copy it into the course folder or Git, and delete it at the end.

This lab is **console-driven** because the TLS configuration must be attached when the policy is created; following the guide's console steps (pp. 363-365, 145-150) is the clearest way to learn it.

### Step 1: Lab VPC

```bash
cd ~/lab/terraform/base && terraform apply
```

### Step 2: Create a lab CA and import it into ACM (CloudShell)

```bash
mkdir -p ~/tls-lab && cd ~/tls-lab
openssl req -x509 -newkey rsa:2048 -sha256 -days 7 -nodes \
  -keyout ca.key -out ca.pem -subj "/CN=NFW Course Lab CA" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
aws acm import-certificate --certificate fileb://ca.pem --private-key fileb://ca.key \
  --tags Key=Project,Value=nfw-course --query CertificateArn --output text
cat ca.pem          # you'll paste this into the EC2 in step 3
```

### Step 3: Make the EC2 trust the lab CA

Connect with Session Manager, then:
```bash
sudo tee /etc/pki/ca-trust/source/anchors/nfw-lab-ca.pem >/dev/null <<'EOF'
(paste the full content of ca.pem here, including BEGIN and END lines)
EOF
sudo update-ca-trust
curl -sv https://example.com -o /dev/null 2>&1 | grep -i 'issuer'
```
The issuer is still a public CA: no inspection yet.

### Step 4: Create the IPS rule group (console)

VPC console → Network Firewall → **Network Firewall rule groups** → **Create**:
- Name `lab08-ips`, version **Next Generation**, type **IPS rule group**, Text rule builder.
- Rules: paste the content of `~/lab/rules/lab08-ips-decrypted.rules`:
  ```
  drop http $HOME_NET any -> $EXTERNAL_NET any (msg:"Block URL path /secret (only visible after TLS decryption)"; http.uri; content:"/secret"; startswith; nocase; sid:8001; rev:1;)
  ```
- Capacity: Allow room to grow. Tag `Project=nfw-course`. Create.

### Step 5: Create the TLS inspection configuration (console, guide pp. 363-365)

**TLS inspection configurations** → **Create TLS inspection configuration**:
1. **CA certificate for outbound SSL/TLS inspection**: choose the imported "NFW Course Lab CA". No server certificates.
2. Name: `lab08-tls`.
3. **Scope**: Protocol TCP, Source IP **Custom** `10.0.2.0/24`, Source port Any, Destination IP Any IPv4, Destination port **Custom 443**. Add scope configuration.
4. Advanced: leave certificate revocation **off** for this lab (so unknown status doesn't block). Tag `Project=nfw-course`. Create.

### Step 6: Create the NG policy with TLS inspection (console)

**Firewall policies** → **Create firewall policy**:
1. Policy version **Next Generation**, name `lab08-policy`, **Firewall default action: Accept** (IPS-only design), **Policy mode: Enforce**, Stream exception Reject. **Untick Enable Active Threat Defense** (keep this lab focused).
2. **Traffic inspection** page: **TLS inspection configuration** = `lab08-tls`. Notice session holding is shown as on and read-only (NG always holds sessions).
3. Firewall rule groups: none. IPS rule groups: add existing `lab08-ips`.
4. Create.

### Step 7: Create the firewall and turn on TLS logging (console)

**Firewalls** → **Create firewall**: name `lab08`, capability **routed**, VPC = `nfw-lab-vpc`, the firewall subnet `nfw-lab-firewall-...`. Advanced settings: turn on **Alert** and **TLS** logs to CloudWatch Logs (create log groups `/nfw-course/lab08/alert` and `/nfw-course/lab08/tls`, set 1-day retention after). Policy: `lab08-policy`. Create and wait for **Ready** (5-10 min, billing starts).

Copy the **firewall endpoint ID** from the Firewall details tab, then in CloudShell:
```bash
terraform -chdir=$HOME/lab/terraform/base apply -var az_count=1 -var 'firewall_endpoint_ids=["vpce-PASTE_YOURS"]'
```

### Step 8: Test

On the EC2 (reconnect if needed):
```bash
curl -sv https://example.com -o /dev/null 2>&1 | grep -i 'issuer'          # NFW Course Lab CA  <- decrypted!
curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.com/          # 200
curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.com/secret || echo BLOCKED
```

Try `curl -sv https://github.com -o /dev/null 2>&1 | grep -i issuer` too: every HTTPS site from this subnet now shows your lab CA as the issuer. It works only because the EC2 trusts that CA. An app that **pins** the real certificate would fail here, which is the real-world breakage you must plan for.

Logs (CloudShell, wait ~5 minutes):
```bash
aws logs tail /nfw-course/lab08/alert --since 15m --format short | grep -o '"signature":"[^"]*"\|"tls_inspected":[a-z]*\|"url":"[^"]*"' | sort | uniq -c
aws logs tail /nfw-course/lab08/tls --since 15m --format short | head
```
Look for `"tls_inspected":true` in alert entries.

### Step 9: Cleanup (in this order)

```bash
terraform -chdir=$HOME/lab/terraform/base apply -var 'firewall_endpoint_ids=[]'     # routes back
```
Console:
1. **Firewalls** → `lab08` → Delete (disable delete protection if asked). Wait until it's gone.
2. **Firewall policies** → `lab08-policy` → Delete.
3. **TLS inspection configurations** → `lab08-tls` → Delete.
4. **Rule groups** → `lab08-ips` → Delete.
5. **CloudWatch Logs** → delete `/nfw-course/lab08/*` log groups.
6. **ACM** → delete the imported "NFW Course Lab CA" certificate.

CloudShell:
```bash
rm -rf ~/tls-lab                     # deletes the CA private key
cd ~/lab/scripts && ./nfw-cost-check.sh
```
On the EC2 (if you keep it): `sudo rm /etc/pki/ca-trust/source/anchors/nfw-lab-ca.pem && sudo update-ca-trust`.

## 6. Key takeaways

- TLS inspection = firewall terminates TLS, inspects, re-encrypts. **Outbound needs a CA cert** your clients trust; **inbound needs your server certs**.
- Scope only TLS ports; non-TLS in scope is dropped.
- Missing/mismatched SNI resets connections **even in monitor mode**; read **TLS logs** for the reason.
- After decryption, use **HTTP keywords**; TLS keywords except `tls.sni` don't match.
- NG: session holding always on; under Drop default, author **TLS + HTTP** rules per domain (or use domain lists).
- Costs extra per hour; has legal/privacy and pinning implications.

## 7. Quick quiz

1. Why can't SNI rules alone block `https://site.com/upload` but allow the rest of the site?
2. You enabled TLS inspection and some connections are reset with nothing in the alert log. Where do you look?
3. Can you add a TLS inspection configuration to an existing policy?
4. What must every client do for outbound inspection to work without errors?
5. Name two kinds of sites companies often exclude from decryption, and why.

<details><summary>Answers</summary>

1. The URL path is inside the encrypted HTTP request; only decryption reveals it.
2. The TLS log (`tls_error.error_message`), e.g. missing SNI or SNI/certificate mismatch.
3. No, only to a new policy (you can replace an existing configuration in a policy).
4. Trust the CA certificate the firewall uses (install it in the OS/app trust stores).
5. Banking and healthcare (privacy, legal/regulatory), and apps with certificate pinning (they break).
</details>

## 8. Interview questions

**Q: How does TLS inspection work in AWS Network Firewall?**
A: You import certificates into ACM (CA cert for outbound, server certs for inbound), create a TLS inspection configuration with a scope (and optional revocation checking), attach it to a new firewall policy and associate the policy with the firewall. The firewall terminates the client TLS session, opens its own session to the server, inspects the decrypted traffic with stateful/IPS rules, and re-encrypts it.

**Q: What are the risks and trade-offs of TLS inspection?**
A: Clients must trust the firewall CA; private key protection; privacy/legal constraints; certificate-pinned apps break; added latency and cost; connections reset for SNI problems; rules must use HTTP keywords after decryption; cross-account endpoint associations can't be combined with TLS inspection.

**Q: In a Next Generation drop-by-default policy, why do you need two rules to allow an inspected domain?**
A: The TLS rule (SNI at client_hello) only lets the connection past the handshake; the decrypted HTTP request is evaluated separately and needs an HTTP host rule. This prevents trusting a spoofable SNI for the whole connection and blocks domain fronting.

## 9. How to explain this to a student

"Normally the guard can only read the address on a sealed envelope (SNI). With TLS inspection, the company gives the guard a special key that every employee's computer trusts. He opens the envelope, checks the letter, seals it in a new envelope and sends it on. Powerful, but you must trust the guard, and some letters (like medical ones) shouldn't be opened."

---
**Next:** [Module 12: Production architectures](M12-production-architectures.md). You've mastered one firewall in one AZ. Real companies run many VPCs, many AZs, NAT gateways and Transit Gateways. Next you'll learn the designs and their routing.
