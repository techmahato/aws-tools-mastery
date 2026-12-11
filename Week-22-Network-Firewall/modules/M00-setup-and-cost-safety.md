# Module 0: Setup and Cost Safety

> **Course:** AWS Network Firewall from zero · **Module 0 of 16**
> **Before this:** nothing · **After this:** [Module 1: Networking and firewall fundamentals](M01-networking-fundamentals.md)
> **Time:** 45 minutes · **Cost:** $0
> **Guide pages:** Setting up (pp. 30-31)

---

## 1. Why this module comes first

A real story that happens every month somewhere:

> An engineer creates a Network Firewall on Friday to "try it out". They close the laptop.
> On Monday next month the bill shows **~$290** for one firewall endpoint that nobody used.

Network Firewall is **not** in the Free Tier. It charges for every hour each firewall endpoint exists, even with zero traffic. So before we build anything, we set up three safety nets:

1. A **budget alert** that emails you when spend crosses $10.
2. A **tag** (`Project=nfw-course`) on everything, so you can find course resources.
3. A **cleanup habit**: every lab ends with a delete script and a "nothing is left" check.

## 2. What it costs (US East, N. Virginia, checked 10 Dec 2026)

| What | Price | In simple words |
|---|---|---|
| Firewall endpoint | $0.395 per hour per AZ | 2-hour lab in 1 AZ ≈ **$0.80**. Forgotten for 30 days ≈ **$288** |
| Data processed | $0.065 per GB | Lab traffic is a few MB, so cents |
| Secondary endpoint (VPC endpoint association) | $0.158 per hour per AZ | Only in Module 5 |
| TLS inspection (advanced inspection) | Extra hourly charge per endpoint | Only in Module 11, keep it under 1 hour |
| NAT gateway | $0.045 per hour + $0.045 per GB | Waived for traffic the firewall also processes (nice interview fact) |
| EC2 t3.micro test instance | Free Tier eligible | Stop or destroy it when the week ends |
| CloudWatch Logs | Small per-GB charge | We keep logs for 1 day only |

Source: [AWS Network Firewall pricing](https://aws.amazon.com/network-firewall/pricing/). Prices change, so check this page before each lab.

**Whole course, if you follow the labs: about $10 to $20.**

## 3. Where you will run the labs: AWS CloudShell

We use **AWS CloudShell** (the terminal icon `>_` at the top of the AWS console).

Why CloudShell and not your laptop?

| CloudShell | Your laptop |
|---|---|
| Free | Free |
| AWS CLI v2, `jq`, Session Manager already installed | You install everything |
| Uses your console login. **No access keys** on your PC | Needs access keys saved on disk |
| Same Linux commands as the course | Windows needs Git Bash or WSL |

Security first: no long-lived access keys is the best practice, and CloudShell gives you that for free.

## 4. Hands-on

### Step 1: Use a safe identity (not root)

- Sign in as an **IAM Identity Center user or IAM user** with admin rights in a **learning/sandbox account**. Never use the root user for labs.
- Choose Region **US East (N. Virginia) us-east-1** for the whole course (top-right Region selector).

### Step 2: Create a $10 budget alert (console, 3 minutes)

1. Console search bar: **Billing and Cost Management** → **Budgets** → **Create budget**.
2. Choose **Use a template** → **Monthly cost budget**.
3. Budget amount: **10** USD. Email: your email.
4. Create.

AWS will email you at 85% and 100% of $10 (actual) and when the forecast goes over.

### Step 3: Open CloudShell and check the tools

Click the `>_` icon in the console top bar. Then:

```bash
aws --version                      # AWS CLI v2
aws sts get-caller-identity        # who am I? (shows your user/role, not root)
jq --version
aws network-firewall create-firewall-policy-v2 help | head -5   # proves your CLI knows Next Generation policies
```

If the last command says "invalid choice", your CLI is too old for Next Generation policies. CloudShell updates itself, so close and reopen it, or run `sudo yum update -y awscli` (if that fails, use the console steps given in each lab).

### Step 4: Install Terraform in CloudShell (one time, stays in your home folder)

Check the latest version number at https://releases.hashicorp.com/terraform/ and put it below:

```bash
TF_VERSION=1.9.8     # change to the latest version shown on the releases page
mkdir -p ~/bin && cd /tmp
curl -sSLo tf.zip https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip
unzip -o tf.zip -d ~/bin && rm tf.zip
terraform version
```

CloudShell keeps `~/bin` (1 GB home folder persists between sessions).

### Step 5: Upload the course lab kit

The lab kit is the `lab` folder inside `Week-22-Network-Firewall` on your PC.

1. On Windows: right-click the `lab` folder → **Compress to ZIP file** → you get `lab.zip`.
2. In CloudShell: **Actions** → **Upload file** → choose `lab.zip`.
3. Then:

```bash
cd ~ && unzip -o lab.zip && cd ~/lab
chmod +x scripts/*.sh
ls -R | head -30
```

You should see `terraform/base`, `scripts`, and `rules`. Every lab in this course starts from `~/lab`.

### Step 6: Prove the cost-check script works

```bash
cd ~/lab/scripts
./nfw-cost-check.sh
```

All tables should be empty. This is the same command you will run at the end of every lab.

## 5. Cleanup

Nothing to clean. The budget is free (the first 2 budgets are free).

## 6. Key takeaways

- Network Firewall bills **per endpoint per hour**, even with no traffic.
- Budget alert + tags + cleanup script = no surprise bills.
- CloudShell = no access keys on your laptop.

## 7. Quick quiz

1. You create a firewall in 2 AZs and forget it for 10 days. Roughly how much? 
2. Why is CloudShell safer than running the labs from your laptop?
3. What command do you run at the end of every lab?

<details><summary>Answers</summary>

1. 2 × $0.395 × 24 × 10 ≈ **$190** (plus tiny data charges).
2. It uses your console sign-in, so no long-lived access keys are stored on your PC.
3. The lab's down script (for example `./nfw-ng-down.sh lab01`), then `./nfw-cost-check.sh`.
</details>

## 8. Interview questions

**Q: How is AWS Network Firewall priced?**
A: Per firewall endpoint per hour (per AZ), plus per GB of traffic processed. Secondary endpoints (VPC endpoint associations) and TLS inspection have their own hourly rates. If a NAT gateway is in the same path, AWS waives the NAT gateway hourly and data processing charges for traffic the firewall also processes.

**Q: How do you stop lab or dev environments from causing surprise bills?**
A: Budgets with alerts, mandatory tags for cost allocation, IaC so `destroy` removes everything, scheduled cleanup, and a check script that lists billable resources.

## 9. How to explain this to a student

"A firewall endpoint is like a taxi with the meter running. It costs money every hour it exists, even if nobody rides in it. So we always get out and stop the meter (delete it) when the lab is done."

---
**Next:** [Module 1: Networking and firewall fundamentals](M01-networking-fundamentals.md). Before we touch AWS, you need to understand what a firewall actually looks at inside network traffic.
