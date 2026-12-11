#!/usr/bin/env bash
# Change the policy mode and/or firewall default action of a lab's Next Generation policy.
#
# Usage:
#   ./nfw-ng-set.sh <name> <ENFORCE|MONITOR> <DROP|REJECT|ALERT|ACCEPT>
#
# Example (Lab 3): ./nfw-ng-set.sh lab01 MONITOR DROP
#
# Note from the guide (p. 145): changing the default action or the policy mode
# restarts stateful inspection, so open connections can be reset. That is expected.

source "$(dirname "$0")/_common.sh"

NAME="${1:?name}"; MODE="${2:?ENFORCE or MONITOR}"; DEFAULT_ACTION="${3:?DROP, REJECT, ALERT or ACCEPT}"
# shellcheck disable=SC1090
source "$STATE_DIR/$NAME.env"
ACCT=$(account_id)
FW_ARN="arn:aws:network-firewall:${REGION}:${ACCT}:firewall-rulegroup/${FW_RG}"
IPS_ARN=""; [ -n "${IPS_RG:-}" ] && IPS_ARN="arn:aws:network-firewall:${REGION}:${ACCT}:ips-rulegroup/${IPS_RG}"
TMP=$(mktemp -d)

jq -n --arg fw "$FW_ARN" --arg ips "$IPS_ARN" --arg mode "$MODE" --arg da "$DEFAULT_ACTION" \
      --arg managed "${MANAGED:-}" --arg region "$REGION" '
  { FirewallRuleGroupEntries: [ { Priority: 1, ResourceArn: $fw } ],
    IpsRuleGroupEntries: (
        (if $ips == "" then [] else [ { ResourceArn: $ips } ] end)
      + (if $managed == "" then [] else
          ($managed | split(",") | map({ ResourceArn: ("arn:aws:network-firewall:" + $region + ":aws-managed:ips-rulegroup/" + .) }))
         end) ),
    PolicyMode: $mode,
    FirewallDefaultAction: $da }' > "$TMP/policy.json"

TOKEN=$($NFW describe-firewall-policy-v2 --firewall-policy-v2-name "$POLICY" --query UpdateToken --output text)
say "Updating $POLICY -> mode=$MODE, default action=$DEFAULT_ACTION"
$NFW update-firewall-policy-v2 --firewall-policy-v2-name "$POLICY" --update-token "$TOKEN" \
  --firewall-policy-v2 "file://$TMP/policy.json" >/dev/null
rm -rf "$TMP"
say "Done. Changes reach the endpoint within a few minutes (guide p. 144)."
