# Module 14: Security, IAM and Infrastructure as Code

> **Course:** AWS Network Firewall from zero · **Module 14 of 16**
> **Before this:** [Module 13: Newer features](M13-newer-features.md) · **After this:** [Module 15: Troubleshooting and operations](M15-troubleshooting-operations.md)
> **Time:** 3 hours (1.5 h reading, 1.5 h lab) · **Cost:** about **$1** (Lab 10)
> **Guide pages:** Security chapter (pp. 393-437), Resource tagging (pp. 546-547), REST API (pp. 548-552)

---

## 1. Why this module matters

Up to now you protected the **network**. Now you protect the **firewall itself**.

A firewall is only as safe as the people and processes that can change it. If any developer can delete the firewall, or quietly add `pass tcp any any`, then your beautiful rules mean nothing. So in this module you answer three questions:

1. **Who** may change the firewall, and how much? (IAM)
2. **How is its data protected?** (encryption, private API access)
3. **How do we change it safely and repeatably?** (Infrastructure as Code)

## 2. Real-world example

A fintech company has one platform team and twelve app teams.

- The **platform team** owns the firewalls, the policies and the routes.
- **App teams** sometimes need a new domain allowed (for example a new payment partner API).
- Last year an engineer "fixed" a blocked connection by switching the policy default action to Accept on a Friday evening. Nobody noticed for three weeks.

After that, the company changed three things:

| Change | What it prevents |
|---|---|
| App teams get a **rule author** role: they can edit only rule groups tagged with their project, and can never delete or re-associate anything | Big mistakes by people who only needed a small change |
| All firewall config lives in **Terraform in Git**; every change is a pull request reviewed by the platform team | "Friday evening console clicks" with no review and no history |
| **CloudTrail** + an EventBridge alert fires on `UpdateFirewallPolicy`, `DeleteFirewall` and `UpdateLoggingConfiguration` | Silent changes that nobody sees |

You will build a small version of the first two in Lab 10.

## 3. Shared responsibility: who secures what

| AWS secures ("security **of** the cloud") | You secure ("security **in** the cloud") |
|---|---|
| The firewall hardware and software, scaling, patching the Suricata engine | **Your rules** (are they right? are they too open?) |
| Encrypting your config at rest (always on) | **Who** can change the firewall (IAM) |
| Keeping firewall endpoints available in each AZ | **Routing** traffic through the firewall (if a route skips it, AWS can't help) |
| Updating AWS managed rule groups | Turning **logging** on and actually reading it |

Simple rule: AWS keeps the firewall **running**. You keep it **correct**.

## 4. Data protection and encryption (pp. 393-409)

**What data does Network Firewall store?** Your firewall settings, policies, rule groups and TLS configs. Some of these could contain sensitive info (internal IPs, domain names).

- It is **always encrypted at rest**. By default with an **AWS owned key** (free, nothing to manage).
- You can choose your own **customer managed KMS key** for: firewalls, firewall policies, rule groups and TLS inspection configurations (p. 400).
- Network Firewall uses KMS **grants** to use your key. The encryption context is `aws:network-firewall:resource-id = <resource ARN>`.
- If you **disable or delete** your key, Network Firewall can no longer read that resource. You'd have to recreate the resources. Be careful.

**When would you use your own key?** When an auditor or a regulation says "we must control and be able to revoke the encryption key". Cost: a customer managed key is about $1 per month plus API calls. That's why Lab 10 does **not** create one (keys also have a 7-30 day deletion wait).

**Never put secrets in names or tags.** The guide warns (p. 394): don't put confidential info like customer email addresses into tags or name fields, because those may show up in billing or logs.

**In transit:** all API calls use TLS. Inside your VPC, traffic to the firewall endpoint is just your normal traffic; the firewall inspects it, it doesn't add encryption.

## 5. IAM for Network Firewall (pp. 410-432)

### 5.1 The IAM features it supports (p. 411)

| IAM feature | Supported? | What it means for you |
|---|---|---|
| Identity-based policies | Yes | Normal IAM policies on users/roles |
| Resource-based policies | Yes | Used for **sharing** policies/rule groups with other accounts (via AWS RAM) |
| Resource-level permissions | Yes | You can say "only **this** rule group" by ARN |
| Service-specific condition keys | **No** | No `network-firewall:...` condition keys. Use global keys instead |
| ABAC (tags in policies) | Yes | `aws:ResourceTag/Project = nfw-course` works. **This is the key trick in Lab 10** |
| Temporary credentials | Yes | Assume roles; no long-lived keys needed |
| Service-linked role | Yes | See below |

### 5.2 Action names

All actions start with `network-firewall:`. They follow the API names you already used:

- Read: `DescribeFirewall`, `DescribeFirewallPolicy`, `DescribeRuleGroup`, `ListFirewalls`, ...
- Change: `CreateRuleGroup`, `UpdateRuleGroup`, `UpdateFirewallPolicy`, `AssociateFirewallPolicy`, `AssociateSubnets`, `UpdateLoggingConfiguration`, `UpdateFirewallDeleteProtection`, ...
- Delete: `DeleteFirewall`, `DeleteFirewallPolicy`, `DeleteRuleGroup`, ...

ARN shapes you'll see:

```
arn:aws:network-firewall:REGION:ACCOUNT:firewall/NAME
arn:aws:network-firewall:REGION:ACCOUNT:firewall-policy/NAME
arn:aws:network-firewall:REGION:ACCOUNT:stateful-rulegroup/NAME      (Classic)
arn:aws:network-firewall:REGION:ACCOUNT:stateless-rulegroup/NAME     (Classic)
arn:aws:network-firewall:REGION:ACCOUNT:firewall-policy-v2/NAME      (Next Generation)
arn:aws:network-firewall:REGION:ACCOUNT:firewall-rulegroup/NAME      (Next Generation, firewall engine)
arn:aws:network-firewall:REGION:ACCOUNT:ips-rulegroup/NAME           (Next Generation, IPS engine)
```

### 5.3 AWS managed policies

| Policy | Who gets it |
|---|---|
| `AWSNetworkFirewallReadOnlyAccess` | Auditors, on-call engineers who only look |
| (admin access via your own policy or a broad job-function policy) | The platform team |

AWS managed policies are a quick start. For real teams, write **your own least-privilege policy** (like in Lab 10).

### 5.4 Service-linked roles (p. 433)

Network Firewall creates a role for itself, automatically, the first time you create a firewall:

- `AWSServiceRoleForNetworkFirewall` (policy `AWSNetworkFirewallServiceRolePolicy`): lets the service create and manage the firewall endpoints in your VPC.
- `AWSServiceRoleForNetworkFirewallIGW`: used by the Automated Internet Firewall (Module 13).

You can't edit these roles. You don't need to create them. Just know they exist when an auditor asks "what is this role?".

### 5.5 Two personas: firewall admin vs rule author

| Can... | Firewall admin (platform team) | Rule author (app team) |
|---|---|---|
| See firewalls, policies, rule groups, logs | Yes | Yes |
| Edit rules in **their own tagged** rule groups | Yes | Yes |
| Change the policy (default action, which rule groups are used) | Yes | **No** |
| Create/delete firewalls, change subnets | Yes | **No** |
| Turn off logging or delete protection | Yes (with review) | **No, explicit Deny** |

Why the explicit **Deny**? An explicit Deny always wins in IAM. Even if someone later attaches a broad policy to the same role by mistake, these dangerous actions stay blocked.

### 5.6 Sharing across accounts

To use one rule group or policy in many accounts, you share it with **AWS RAM** (Resource Access Manager). Behind the scenes a **resource-based policy** is attached to the shared resource. Remember from Module 12: a policy with a **TLS inspection configuration can't be shared** via RAM.

## 6. Private API access with VPC endpoints (pp. 434-437)

Normally, when a server calls the Network Firewall **API** (for example an automation script that updates rule groups), the call goes to a public AWS endpoint.

You can instead create an **interface VPC endpoint** (AWS PrivateLink) with the service name:

```
com.amazonaws.<region>.network-firewall
```

Then API calls stay on the AWS private network. Good for locked-down VPCs with no internet access.

> Don't confuse the two "endpoints"!
> - **Firewall endpoint** = where your **traffic** goes to be inspected (a Gateway Load Balancer endpoint, $0.395/h).
> - **Interface VPC endpoint for the API** = how your scripts **talk to the service** privately (about $0.01/h per AZ).

## 7. Resource tagging (pp. 546-547)

A tag is a label: `Key = Value`. In this course, every resource has `Project = nfw-course` (from Terraform `default_tags`).

Tags do three jobs:

1. **Find** things: `nfw-cost-check.sh` uses tags to find leftover instances.
2. **Cost reports**: activate the tag in Billing and see "how much did the course cost?".
3. **Permissions (ABAC)**: "you may edit rule groups where `Project = nfw-course`". Lab 10 uses this.

## 8. Infrastructure as Code (IaC)

**Why IaC for a firewall?**

| Console clicking | Terraform in Git |
|---|---|
| No record of who changed what and why | Every change is a commit with a message and a reviewer |
| Hard to repeat in another Region or account | `terraform apply` in a new account gives the same firewall |
| Mistakes are hard to undo | `git revert` + apply |
| Rules live only in AWS | Rules live in a `.rules` file you can read, diff and test |

**Your course kit already is IaC.** Look at what you've been using:

```
~/lab/terraform/base/         VPC, subnets, routes, test instances, the Classic firewall (classic.tf)
~/lab/terraform/iam-rule-author/   NEW in this module: the rule author role
~/lab/rules/*.rules           Rules as plain text files (the "source of truth")
~/lab/scripts/nfw-ng-*.sh     Next Generation resources via AWS CLI
```

Why are the Next Generation resources in scripts and not Terraform? At the time this course was written, the Next Generation (V2) policy API was very new, and Terraform AWS provider support for it was not confirmed. Check the provider changelog: when `aws_networkfirewall_*` resources for V2 policies exist, move the scripts into Terraform. That's a nice exercise.

**CloudFormation** also supports Network Firewall (`AWS::NetworkFirewall::Firewall`, `AWS::NetworkFirewall::FirewallPolicy`, `AWS::NetworkFirewall::RuleGroup`, `AWS::NetworkFirewall::LoggingConfiguration`). Same idea, AWS-native YAML. In interviews, say you know both and prefer whatever the company already uses.

**The golden rule of IaC:** once a resource is managed by code, **change it only through code**. A console change is called **drift**. The next `terraform apply` may silently undo it, or leave the code and the real world out of sync. Lab 10 shows this.

## 9. Lab 10: a least-privilege rule author, and the danger of drift

### What you will build

```mermaid
flowchart LR
  A[You, admin identity<br/>in CloudShell] -- terraform apply --> B[Classic firewall stack<br/>terraform/base]
  A -- terraform apply --> C[Role nfw-lab-rule-author]
  A -- sts assume-role --> C
  C -- "UpdateRuleGroup (tag Project=nfw-course)" --> D[Rule group<br/>nfw-lab-classic-suricata]
  C -. "DeleteFirewall: DENIED" .-> B
```

### Cost warning

> The Classic firewall costs **$0.395/hour** while it exists. The IAM role is free. Plan about 1.5-2 hours: **about $1**. Do the whole lab in one sitting and run the cleanup at the end.

### Before you start

- Open **CloudShell** in **us-east-1**, signed in as your **admin IAM Identity Center user or IAM user** (not root: the root user can't assume roles).
- Your lab kit is in `~/lab` (Module 0). If CloudShell was reset, upload and unzip it again.

### Step 1: Build the firewall stack (Terraform)

```bash
cd ~/lab/terraform/base
terraform init -upgrade
terraform apply -var enable_classic_firewall=true -var enable_logging=true    # ~10 minutes
terraform output routing_mode                                              # THROUGH FIREWALL vpce-...
```

This is the same Classic firewall as Lab 5. Check the rule group has our tag:

```bash
aws network-firewall describe-rule-group --rule-group-name nfw-lab-classic-suricata --type STATEFUL \
  --query 'RuleGroupResponse.Tags' --output table
```

You should see `Project | nfw-course`.

### Step 2: Create the rule author role (Terraform)

Read `~/lab/terraform/iam-rule-author/main.tf` first. It has four statements:

| Sid | Effect | Meaning |
|---|---|---|
| ReadEverythingAboutNetworkFirewall | Allow | `Describe*` and `List*` on everything |
| EditOnlyCourseRuleGroups | Allow | `UpdateRuleGroup`, only if the rule group has tag `Project = nfw-course` |
| ReadCourseLogs | Allow | read log groups under `/nfw-course/` |
| NeverTheseEvenIfSomethingElseAllowsIt | **Deny** | delete firewall/policy/rule group, remove delete protection, change logging, swap the policy, remove subnets |

Notice: **no account ID** is written in the file. Terraform looks it up at run time (`aws_caller_identity`).

```bash
cd ~/lab/terraform/iam-rule-author
terraform init
terraform apply          # type yes. Creates 1 role + 1 inline policy. Free.
```

### Step 3: "Put on the rule author hat" (temporary credentials)

```bash
ROLE_ARN=$(terraform output -raw role_arn)
CREDS=$(aws sts assume-role --role-arn "$ROLE_ARN" --role-session-name rule-author-test \
        --query Credentials --output json)
export AWS_ACCESS_KEY_ID=$(echo "$CREDS" | jq -r .AccessKeyId)
export AWS_SECRET_ACCESS_KEY=$(echo "$CREDS" | jq -r .SecretAccessKey)
export AWS_SESSION_TOKEN=$(echo "$CREDS" | jq -r .SessionToken)
unset CREDS
aws sts get-caller-identity --query Arn --output text     # ...assumed-role/nfw-lab-rule-author/rule-author-test
```

> These are **temporary** keys that expire in 1 hour. They live only in this shell's memory. **Never** copy them into a file, a note or a chat.

### Step 4: Test what the rule author can and cannot do

```bash
# 1) Read: should WORK
aws network-firewall list-firewalls --query 'Firewalls[].FirewallName'

# 2) Delete the firewall: should FAIL with AccessDeniedException (explicit deny)
aws network-firewall delete-firewall --firewall-name nfw-lab-classic

# 3) Turn off delete protection: should FAIL
aws network-firewall update-firewall-delete-protection --firewall-name nfw-lab-classic --no-delete-protection
```

Now the allowed change. Add one new rule (block `example.net` over HTTPS) to the tagged rule group:

```bash
cp ~/lab/rules/lab05-classic-suricata.rules /tmp/new.rules
echo 'drop tls $HOME_NET any -> $EXTERNAL_NET any (msg:"Lab10 block example.net"; tls.sni; content:"example.net"; nocase; endswith; flow:to_server; sid:100010; rev:1;)' >> /tmp/new.rules

TOKEN=$(aws network-firewall describe-rule-group --rule-group-name nfw-lab-classic-suricata \
        --type STATEFUL --query UpdateToken --output text)
aws network-firewall update-rule-group --rule-group-name nfw-lab-classic-suricata --type STATEFUL \
  --rules file:///tmp/new.rules --update-token "$TOKEN"
```

4) This should **WORK**, because the rule group carries the tag `Project = nfw-course`.

Test it from the test instance (Session Manager, as in earlier labs), after ~1 minute:

```bash
curl -s -m 8 -o /dev/null -w '%{http_code}\n' https://example.net || echo BLOCKED
```

### Step 5: Take the hat off

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
aws sts get-caller-identity --query Arn --output text     # back to your admin identity
```

### Step 6: See the drift problem

The rule author changed the rule group **outside Terraform**. The file `~/lab/rules/lab05-classic-suricata.rules` does **not** contain sid 100010.

```bash
cd ~/lab/terraform/base
terraform plan -var enable_classic_firewall=true -var enable_logging=true
```

Two things can happen, depending on your Terraform AWS provider version:

- The plan shows the rule group will be **updated** (back to the file). If you apply, the example.net block **disappears**. The rule author's work is silently lost.
- The plan shows **no changes**. Terraform doesn't notice. Now the code in Git **lies** about what is really running.

Both are bad. The fix is a **process**, not a command: the rule author opens a **pull request** that adds the rule to the `.rules` file; the platform team reviews and runs `terraform apply`. The rule author's IAM role is then only a break-glass path for urgent changes, which must be copied back into Git the same day.

### Step 7: Cleanup (don't skip)

```bash
cd ~/lab/terraform/iam-rule-author
terraform destroy                     # removes the role (free, but don't leave unused roles around)

cd ~/lab/terraform/base
terraform apply -var enable_classic_firewall=false -var enable_logging=false
terraform output routing_mode         # DIRECT TO INTERNET GATEWAY

cd ~/lab/scripts && ./nfw-cost-check.sh
rm -f /tmp/new.rules
```

Verify: no firewalls listed, no `nfw-lab-rule-author` role:

```bash
aws iam get-role --role-name nfw-lab-rule-author 2>&1 | grep -q NoSuchEntity && echo "role gone"
```

## 10. Key takeaways

- AWS keeps the firewall running; **you** keep it correct: rules, routes, IAM and logging.
- Config is always encrypted at rest; use a **customer managed KMS key** only when you must control the key, and never delete it casually.
- No service-specific IAM condition keys, but **ABAC with `aws:ResourceTag`** works. Combine it with an **explicit Deny** for dangerous actions.
- Split people into **firewall admins** and **rule authors**.
- The API can be reached privately with the **interface VPC endpoint** `com.amazonaws.<region>.network-firewall`. It's not the same as a firewall endpoint.
- Keep the firewall in **IaC**; change it only through code. Console/CLI changes cause **drift**.

## 11. Quick quiz

1. Which resources can use a customer managed KMS key?
2. Network Firewall has no service-specific condition keys. How did Lab 10 still limit `UpdateRuleGroup` to course rule groups?
3. Why add an explicit Deny if the role doesn't allow those actions anyway?
4. What is `AWSServiceRoleForNetworkFirewall` for? Do you need to create it?
5. What's the difference between a firewall endpoint and the `com.amazonaws.us-east-1.network-firewall` endpoint?
6. A colleague fixed a rule in the console. The rules are in Terraform. What problem did they create?

<details><summary>Answers</summary>

1. Firewalls, firewall policies, rule groups and TLS inspection configurations.
2. With ABAC: the global condition key `aws:ResourceTag/Project` must equal `nfw-course`.
3. An explicit Deny always wins. If a broad Allow is attached later by mistake, the dangerous actions stay blocked.
4. It lets the service create and manage firewall endpoints in your VPC. It's created automatically.
5. The firewall endpoint inspects your **traffic**. The interface VPC endpoint lets scripts call the Network Firewall **API** privately.
6. Drift: the next `terraform apply` may undo the fix, or the code no longer matches reality.
</details>

## 12. Interview questions

**Q: How would you give app teams the ability to manage their own firewall rules safely?**
A: Separate rule groups per team, tagged with the team. An IAM role allowing `UpdateRuleGroup` only where `aws:ResourceTag/Team` matches (ABAC), read-only on everything else, and an explicit Deny on delete, policy association, logging and delete-protection changes. Better still: rules in Git, changes via pull request, applied by a pipeline.

**Q: How do you detect unauthorized firewall changes?**
A: CloudTrail logs every Network Firewall API call. An EventBridge rule on `UpdateFirewallPolicy`, `DeleteFirewall`, `UpdateLoggingConfiguration`, `UpdateFirewallDeleteProtection` sends to SNS/Slack. Also run `terraform plan` on a schedule to catch drift, and use AWS Config for config history.

**Q: When would you use a customer managed KMS key with Network Firewall?**
A: When compliance requires customer control of keys (rotation, revocation, audit of key use). Risks: extra cost, and disabling the key makes the resources unusable. Otherwise the default AWS owned key is fine.

**Q: How do you share one set of rules across 50 accounts?**
A: Share rule groups/policies with AWS RAM (resource-based policies), or use AWS Firewall Manager to push policies centrally. Remember policies with TLS inspection configs can't be shared through RAM.

**Q: Terraform vs CloudFormation for Network Firewall?**
A: Both support firewalls, policies, rule groups and logging. Pick what the team already uses. Key practices are the same: rules in files, PR review, plan before apply, no console changes, delete protection on in production.

**Q: Why should delete protection be on in production but off in labs?**
A: In production it prevents an accidental `DeleteFirewall` (which would break routing and stop traffic). In labs we turn it off so cleanup is easy and nothing is left running and billing.

## 13. How to explain this to a student

"Think of the firewall as a bank vault door. AWS builds the door and keeps it working. You decide who gets keys. Most staff only get a key to their own drawer (their tagged rule group). Only the manager can touch the vault door itself, and some actions, like removing the alarm, are forbidden for everyone except through a signed, reviewed request (a pull request in Git)."

---
**Next:** [Module 15: Troubleshooting and operations](M15-troubleshooting-operations.md). Things will break: routes, rules, logs. Next you'll learn a calm, step-by-step way to find and fix firewall problems, and practise on five broken setups.
