# Security

## Found a leaked secret or an unsafe lab?

If you find an AWS access key, account ID, password or other secret in this repo, or a lab that could expose someone's account, **please do not open a public issue**.

Report it privately instead: on the repo's **Security** tab, click **Report a vulnerability** (GitHub private vulnerability reporting). I'll reply as soon as I can and fix it.

## Safe use of the labs

- Run labs in a **separate sandbox AWS account**, never in production.
- Use an IAM user or role with least privilege, never the root user.
- Never paste keys into files or issues. Use `aws configure`, AWS CloudShell or IAM Identity Center.
- Always run each lab's cleanup steps, and set up an AWS Budget alert.
