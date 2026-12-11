#!/usr/bin/env bash
# "Is anything still costing me money?" Run after every lab.
# Checks the current Region (default us-east-1). Change with: AWS_REGION=ap-south-1 ./nfw-cost-check.sh

source "$(dirname "$0")/_common.sh"

say "Network Firewall firewalls (each one = \$0.395/hour per AZ)"
$NFW list-firewalls --query 'Firewalls[].FirewallName' --output table

say "TLS inspection configurations (Module 11)"
$NFW list-tls-inspection-configurations --query 'TLSInspectionConfigurations[].Name' --output table 2>/dev/null || true

say "NAT gateways that are not deleted (\$0.045/hour each)"
aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available \
  --query 'NatGateways[].[NatGatewayId,VpcId,State]' --output table

say "Elastic IPs (public IPv4 addresses are billed hourly)"
aws ec2 describe-addresses --query 'Addresses[].[PublicIp,AllocationId,AssociationId]' --output table

say "Running EC2 instances tagged Project=nfw-course"
aws ec2 describe-instances --filters Name=tag:Project,Values=nfw-course Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].[InstanceId,InstanceType,Placement.AvailabilityZone]' --output table

say "Transit gateways (Module 12 optional lab)"
aws ec2 describe-transit-gateways --filters Name=state,Values=available,pending \
  --query 'TransitGateways[].[TransitGatewayId,State]' --output table

say "Course log groups"
aws logs describe-log-groups --log-group-name-prefix /nfw-course --query 'logGroups[].logGroupName' --output table

cat <<'EOF'

All tables empty (except your own non-course resources)? Then nothing from this course is billing.
The lab VPC itself is free. The test instance is Free Tier eligible, but if you are done for the week:
  terraform -chdir=../terraform/base destroy
EOF
