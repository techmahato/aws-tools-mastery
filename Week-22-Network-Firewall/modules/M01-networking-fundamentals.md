# Module 1: Networking and Firewall Fundamentals (from scratch)

> **Course:** AWS Network Firewall from zero · **Module 1 of 16**
> **Before this:** [Module 0: Setup and cost safety](M00-setup-and-cost-safety.md) · **After this:** [Module 2: AWS VPC networking for firewalls](M02-vpc-networking-for-firewalls.md)
> **Time:** 2-3 hours · **Cost:** $0 (CloudShell only)
> **Guide pages:** Concepts and the firewall state table (pp. 4-5), Suricata (p. 1). The guide assumes you already know this module.

---

## 1. Real-world example: reading one firewall log line

At the end of this course you will read lines like this every day:

```
src 10.0.2.25:51514 -> dst 93.184.215.14:443  proto TCP  sni=example.org  action=drop  engine=td
```

Right now this may look like noise. By the end of this module, every part will make sense:
`10.0.2.25` (private IP), `51514` (random client port), `443` (HTTPS port), `TCP` (protocol), `sni` (website name inside HTTPS), `drop` (firewall decision).

## 2. What is a network packet?

When your computer sends data, it cuts it into small pieces called **packets**. Each packet is like a **courier parcel**:

| Parcel | Packet |
|---|---|
| Label on the box (from, to, type of delivery) | **Header**: source IP, destination IP, ports, protocol |
| Things inside the box | **Payload**: the actual data (a web page, a password, a file) |

- A **basic firewall** only reads the label (header).
- A **next-generation firewall / IPS** can also open the box and look inside (payload). This is called **deep packet inspection**. AWS Network Firewall can do both.

### The layers (simple version)

Networking is built in layers. You only need four for this course:

| Layer | Name | What it does | Examples | Who checks it in AWS |
|---|---|---|---|---|
| 7 | Application | The actual conversation | HTTP, TLS, DNS, SSH | **Network Firewall** (SNI, HTTP host, URL), WAF |
| 4 | Transport | Which app/port, reliable or not | TCP, UDP | Security Groups, NACLs, Network Firewall |
| 3 | Network | Which computer (IP address) | IPv4, IPv6, ICMP | Route tables, NACLs, Network Firewall |
| 2 | Data link | Local delivery | Ethernet | AWS handles it for you |

Memory trick: **IP finds the house, the port finds the room, the application is the conversation in the room.**

## 3. IP addresses and CIDR

An IPv4 address is 4 numbers from 0 to 255: `10.0.2.25`.

**CIDR** describes a range of addresses: `10.0.0.0/16`.
- The `/16` means "the first 16 bits are fixed". The smaller the number after `/`, the bigger the range.

| CIDR | Number of addresses | Used for |
|---|---|---|
| `10.0.0.0/16` | 65,536 | A whole VPC |
| `10.0.2.0/24` | 256 | A normal subnet |
| `10.0.0.0/28` | 16 | A tiny subnet (our firewall subnet) |
| `10.0.2.25/32` | 1 | Exactly one machine |
| `0.0.0.0/0` | Everything | "The internet" / "any destination" |

**Private ranges** (never on the internet, used inside VPCs and homes):
`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`.

> In AWS, each subnet loses 5 addresses to AWS (network, router, DNS, reserved, broadcast). So a `/28` gives 11 usable addresses. Enough for a firewall endpoint.

## 4. Ports and protocols, and the 5-tuple

A **port** is a number (0-65535) that tells the computer which program should get the packet.

| Port | Protocol | Used by |
|---|---|---|
| 22 | TCP | SSH |
| 53 | UDP (and TCP) | DNS |
| 80 | TCP | HTTP (plain web) |
| 443 | TCP | HTTPS (encrypted web, TLS) |
| 3306 / 5432 | TCP | MySQL / PostgreSQL |
| 1024-65535 | TCP/UDP | "Ephemeral" random ports picked by the client |

**Protocols at layer 4:**
- **TCP**: reliable, like a phone call. Both sides first agree to talk, then talk, then hang up.
- **UDP**: fire-and-forget, like sending a postcard. No setup. DNS mostly uses UDP.
- **ICMP**: control messages, like `ping`. No ports.

### The 5-tuple (very important for firewalls)

Every connection is identified by five values:

```
( source IP , source port , destination IP , destination port , protocol )
( 10.0.2.25 , 51514       , 93.184.215.14  , 443              , TCP      )
```

Network Firewall calls this a **flow**. Many firewall rules (and AWS Security Groups) are written using these five values.

## 5. TCP handshake and connection state

TCP starts every connection with a **three-way handshake**:

```mermaid
sequenceDiagram
    participant C as Client 10.0.2.25
    participant S as Server 93.184.215.14:443
    C->>S: SYN (can we talk?)
    S->>C: SYN-ACK (yes, can you hear me?)
    C->>S: ACK (yes!)  -- connection ESTABLISHED
    C->>S: data (e.g. TLS ClientHello)
    S->>C: data
    C->>S: FIN (bye)
    S->>C: FIN-ACK
```

Words you will see in firewall rules and logs:
- **SYN**: the first packet of a new TCP connection.
- **Established**: the handshake finished.
- **RST (reset)**: "this connection is killed now". A firewall that **rejects** sends an RST so the client fails fast.
- **to_server / to_client**: direction inside one connection (client → server, server → client).

## 6. What a firewall is: stateless vs stateful

A **firewall** is a guard that looks at traffic and decides **allow** or **block**.

### Stateless firewall: the forgetful guard

Checks **each packet alone**. It doesn't remember anything.
- If you allow traffic going out on port 443, you must **also** write a rule to allow the replies coming back, because the guard doesn't know they are replies.
- In AWS: **Network ACLs (NACLs)** are stateless.

### Stateful firewall: the guard with a notebook

Writes every allowed connection in a notebook (the **state table**). When the reply comes back, it checks the notebook: "Yes, 10.0.2.25 started this, let it in."
- You write **one** rule for the direction that starts the connection. Replies are allowed automatically.
- In AWS: **Security Groups** are stateful. **Network Firewall** is stateful too.

The guide calls this notebook the **firewall state table** (p. 5): "Table where Network Firewall tracks and maintains information about network traffic flows."

### Actions you will see

| Action | What happens | Client experience |
|---|---|---|
| Allow / Pass / Accept | Traffic continues | Works |
| Drop | Traffic is silently thrown away | Hangs, then times out |
| Reject | Blocked **and** a TCP reset is sent back | Fails immediately ("connection reset") |
| Alert | Traffic is logged (and in most cases allowed) | Works, but you have a record |

### Default deny vs default allow

- **Default deny (allowlist):** "Block everything, except what I list." Very secure, more work. Banks love this.
- **Default allow (denylist):** "Allow everything, except what I list." Easy, less secure.

Remember this pair. In Module 3 you'll see that Network Firewall's **Next Generation policy** gives you one of each: a **firewall engine that is drop by default** and an **IPS engine that is pass by default**.

## 7. Firewall generations (why "next-generation" exists)

| Generation | Looks at | Example question it can answer |
|---|---|---|
| Packet filter (stateless) | Header of each packet | "Is the destination port 443?" |
| Stateful firewall | Header + connection state | "Is this packet a reply to a connection we allowed?" |
| Next-generation firewall (NGFW) | Application layer too | "Is this HTTPS going to `github.com` or to `badsite.xyz`?" |
| IDS / IPS | Payload against attack signatures | "Does this traffic look like a known malware callback?" |

- **IDS** (Intrusion **Detection** System): only alerts.
- **IPS** (Intrusion **Prevention** System): alerts **and** blocks.

AWS Network Firewall is a **stateful NGFW + IDS/IPS**, built on the open-source engine **Suricata**.

## 8. NAT and DNS, and why firewalls care about names

### NAT (Network Address Translation)

Private IPs (`10.x.x.x`) can't go on the internet. A **NAT** device swaps the private source IP for a public IP on the way out, and swaps it back for replies.
- In AWS: **NAT gateway** (for private subnets) or a **public IP / Elastic IP** on an instance with an **internet gateway**.
- Firewall impact: **after** NAT you can't see which private machine sent the traffic. So in AWS we put the firewall where it can still see the private IPs (Module 12).

### DNS

Humans use names (`github.com`), computers use IPs. **DNS** translates names to IPs.

Problem for firewalls: big websites change IPs all the time, and one IP can host thousands of sites. So "allow the IP of github.com" is fragile. Better: **allow by name**. But how does the firewall know the name, if traffic only carries IPs? Next section.

## 9. HTTPS, TLS and SNI (the magic trick)

**HTTPS = HTTP inside TLS encryption.** The firewall can't read encrypted content.

But at the very start, the client sends a **TLS ClientHello** message, and in it there is a field called **SNI (Server Name Indication)**: the website name in **plain text**. Servers need it to choose the right certificate.

```
ClientHello:  SNI = "github.com"     <-- readable by a firewall, no decryption needed
...then everything is encrypted...
```

So a firewall can **allow or block HTTPS by domain name using SNI**, without decrypting. This is how most "egress allowlists" in AWS work.

Limits you must know (we fix them in later modules):
- SNI is set by the client, so malware can lie (**SNI spoofing / domain fronting**). Fixes: TLS inspection (Module 11), resolved IP validation (Module 13).
- To see the **URL path** or the **content** of HTTPS, the firewall must decrypt it: **TLS inspection** (Module 11).

For plain HTTP, the firewall can read the **Host header** and the URL directly.

## 10. Suricata in one paragraph

**Suricata** is a free, open-source IDS/IPS engine. AWS Network Firewall uses it inside (guide p. 1). Suricata rules look like this:

```
drop tls $HOME_NET any -> $EXTERNAL_NET any (msg:"Block example.org"; tls.sni; content:"example.org"; sid:100001;)
```

Read it as a sentence: **"DROP TLS traffic from my network, any port, to outside, any port, WHEN the SNI is example.org. Rule ID 100001."**
- `$HOME_NET` = your network (by default, the VPC CIDR).
- `$EXTERNAL_NET` = everything else.

You'll write many of these from Module 4 onward. No need to memorise now.

## 11. Hands-on (free): see it with your own eyes in CloudShell

Open CloudShell (Module 0). Nothing here creates AWS resources.

**a) DNS: turn a name into IPs**
```bash
nslookup example.com || getent hosts example.com
```
You get one or more IP addresses. Run it a few times for a big site like `www.amazon.com` and notice the IPs can change.

**b) TCP connect to a port**
```bash
timeout 5 bash -c '</dev/tcp/example.com/443' && echo "port 443 open"
timeout 5 bash -c '</dev/tcp/example.com/22'  && echo "port 22 open" || echo "port 22 closed or filtered"
```
"Filtered" (hangs then fails) usually means a firewall **dropped** it. "Connection refused" means a **reset**.

**c) The TLS handshake and the SNI**
```bash
curl -v https://example.com -o /dev/null 2>&1 | grep -Ei 'Trying|Connected|TLS|SNI|subject|HTTP/'
```
Look for `Connected to example.com (IP) port 443` (the 5-tuple) and the TLS handshake lines.

```bash
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null | head -5
```
`-servername` **is** the SNI. Try `-servername wrong.example.net` and look at the certificate name you get back.

**d) Optional: watch real packets**
```bash
sudo yum install -y tcpdump 2>/dev/null
sudo timeout 10 tcpdump -nn -i any 'tcp port 443' -c 10 &
sleep 1; curl -s https://example.com -o /dev/null; wait
```
Find the `[S]` (SYN), `[S.]` (SYN-ACK) and `[.]` (ACK) flags: the three-way handshake.

(If tcpdump is not allowed in your CloudShell, install Wireshark on your Windows PC and capture while you open a website. Same idea.)

## 12. Cleanup

Nothing to clean.

## 13. Key takeaways

- Packet = header (label) + payload (content).
- A flow is identified by the **5-tuple**.
- **Stateless** = checks each packet alone (NACL). **Stateful** = remembers connections (Security Group, Network Firewall).
- **Drop** = silent. **Reject** = reset sent back. **Alert** = log it.
- **SNI** lets a firewall block HTTPS by domain name **without decryption**.
- Network Firewall = stateful NGFW + IPS, powered by **Suricata**.

## 14. Quick quiz

1. Write the 5-tuple for: your laptop `192.168.1.10` port `50000` opens HTTPS to `1.2.3.4`.
2. You allow outbound port 443 in a stateless firewall only. Does the web page load? Why?
3. What is the difference between drop and reject, from the user's point of view?
4. How can a firewall block `badsite.com` over HTTPS without decrypting traffic?
5. Is `10.20.30.40` a public or private IP?

<details><summary>Answers</summary>

1. (192.168.1.10, 50000, 1.2.3.4, 443, TCP).
2. No. The replies come back to a random high port and a stateless firewall has no rule allowing them. You need a return rule too (or a stateful firewall).
3. Drop: the app hangs until timeout. Reject: the app fails immediately with "connection reset".
4. It reads the SNI field in the TLS ClientHello, which is not encrypted.
5. Private (inside `10.0.0.0/8`).
</details>

## 15. Interview questions

**Q: Difference between stateless and stateful filtering? Give AWS examples.**
A: Stateless evaluates each packet on its own, so you need rules for both directions (NACLs, Network Firewall stateless rules in a Classic policy). Stateful tracks connections in a state table, so return traffic of an allowed connection is allowed automatically (Security Groups, Network Firewall stateful/IPS and firewall engines).

**Q: What is SNI and why does it matter for egress filtering?**
A: Server Name Indication is the hostname the client sends in clear text in the TLS ClientHello. Firewalls use it to allow or block HTTPS destinations by domain without decrypting. It can be spoofed, so high-security setups add TLS inspection or DNS/resolved-IP validation.

**Q: IDS vs IPS?**
A: IDS detects and alerts. IPS sits in the traffic path and can also block. Network Firewall can do both (alert rules vs drop/reject rules).

**Q: Why is filtering by IP address alone weak for internet destinations?**
A: SaaS and CDN IPs change often and are shared by many sites. Domain-based rules (SNI/HTTP host) or managed threat lists are more accurate.

## 16. How to explain this to a student

"Think of a packet as a courier parcel: the label is the header, the contents are the payload. A stateless guard checks every parcel's label alone. A stateful guard keeps a notebook of who started a conversation, so replies are let in automatically. A next-gen guard can also read the shop name written on the envelope (SNI), and with special permission (TLS inspection) even open the box."

---
**Next:** [Module 2: AWS VPC networking for firewalls](M02-vpc-networking-for-firewalls.md). Now that you know what a firewall looks at, we learn how AWS moves packets inside a VPC, because **a firewall can only check traffic that is routed through it**.
