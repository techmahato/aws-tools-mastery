#!/usr/bin/env bash
# CLEANUP for a lab firewall created with nfw-ng-up.sh. Run this at the end of EVERY lab.
#
# Usage: ./nfw-ng-down.sh <name>
#
# Order matters:
#   1. Put the routes back to "direct to internet gateway" (otherwise traffic is sent to a deleted endpoint)
#   2. Delete the firewall (the part that costs money) and wait until it is gone
#   3. Delete the policy, then the rule groups (a policy in use can't be deleted, guide p. 152)
#   4. Delete the log groups
# The VPC and test instance stay (they are Free Tier). Remove them with:
#   terraform -chdir=<lab>/terraform/base destroy

source "$(dirname "$0")/_common.sh"

NAME="${1:?name of the lab firewall, e.g. lab01}"
if [ -f "$STATE_DIR/$NAME.env" ]; then
  # shellcheck disable=SC1090
  source "$STATE_DIR/$NAME.env"
else
  warn "No saved state for $NAME. Using default names."
  FW_RG="${NAME}-fw"; IPS_RG="${NAME}-ips"; POLICY="${NAME}-policy"; AZ_COUNT=1
fi

say "1/4 Routes back to the internet gateway (no firewall in the path)"
terraform -chdir="$TF_DIR" apply -auto-approve -var "az_count=${AZ_COUNT:-1}" -var 'firewall_endpoint_ids=[]' >/dev/null
terraform -chdir="$TF_DIR" output routing_mode

say "2/4 Deleting firewall $NAME"
if $NFW describe-firewall --firewall-name "$NAME" >/dev/null 2>&1; then
  $NFW update-firewall-delete-protection --firewall-name "$NAME" --no-delete-protection >/dev/null 2>&1 || true
  $NFW delete-firewall --firewall-name "$NAME" >/dev/null
  printf 'waiting'
  while $NFW describe-firewall --firewall-name "$NAME" >/dev/null 2>&1; do printf '.'; sleep 15; done
  echo " deleted"
else
  echo "firewall $NAME not found (already deleted)"
fi

say "3/4 Deleting policy and rule groups"
$NFW delete-firewall-policy-v2 --firewall-policy-v2-name "$POLICY" >/dev/null 2>&1 \
  && echo "policy $POLICY deleted" || echo "policy $POLICY not found"
sleep 10
$NFW delete-rule-group --type FIREWALL --rule-group-name "$FW_RG" >/dev/null 2>&1 \
  && echo "rule group $FW_RG deleted" || echo "rule group $FW_RG not found"
if [ -n "${IPS_RG:-}" ]; then
  $NFW delete-rule-group --type IPS --rule-group-name "$IPS_RG" >/dev/null 2>&1 \
    && echo "rule group $IPS_RG deleted" || echo "rule group $IPS_RG not found"
fi

say "4/4 Deleting log groups"
for t in alert flow; do
  aws logs delete-log-group --log-group-name "/nfw-course/$NAME/$t" 2>/dev/null \
    && echo "deleted /nfw-course/$NAME/$t" || true
done

rm -f "$STATE_DIR/$NAME.env"
say "Cleanup finished. Now run ./nfw-cost-check.sh to confirm nothing is still billing."
