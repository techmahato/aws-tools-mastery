#!/usr/bin/env bash
# Create a Next Generation (NG) firewall for a lab.
#
# Usage:
#   ./nfw-ng-up.sh <name> <firewall-rules-file> [ips-rules-file|-] [ENFORCE|MONITOR] [DROP|REJECT|ALERT|ACCEPT]
#
# Example (Lab 1):
#   ./nfw-ng-up.sh lab01 ../rules/lab01-firewall.rules ../rules/lab01-ips.rules ENFORCE DROP
#
# Optional environment variable:
#   MANAGED="MalwareDomainsActionOrder,BotNetCommandAndControlDomainsActionOrder"
#     -> also adds these AWS managed rule groups to the IPS section (Lab 6)
#
# What it creates (all named after <name>):
#   - firewall rule group  <name>-fw     (FIREWALL type, capacity 200)
#   - IPS rule group       <name>-ips    (IPS type, capacity 100), if you pass an IPS file
#   - NG firewall policy   <name>-policy
#   - firewall             <name>         in the lab VPC's firewall subnet(s)
#   - CloudWatch log groups /nfw-course/<name>/alert and /flow (1-day retention)
# It does NOT change your routes. It prints the exact terraform command to do that,
# because changing the routes is the step you must understand (Module 4).
#
# COST: the firewall bills $0.395 per hour per AZ from the moment it is created.
# Always finish with ./nfw-ng-down.sh <name>

source "$(dirname "$0")/_common.sh"

NAME="${1:?firewall name, e.g. lab01}"
FW_FILE="${2:?firewall engine rules file (.rules or .json)}"
IPS_FILE="${3:--}"
MODE="${4:-ENFORCE}"
DEFAULT_ACTION="${5:-DROP}"
MANAGED="${MANAGED:-}"

ACCT=$(account_id)
FW_RG="${NAME}-fw"; IPS_RG="${NAME}-ips"; POLICY="${NAME}-policy"
FW_ARN="arn:aws:network-firewall:${REGION}:${ACCT}:firewall-rulegroup/${FW_RG}"
IPS_ARN=""
POLICY_ARN="arn:aws:network-firewall:${REGION}:${ACCT}:firewall-policy-v2/${POLICY}"
TMP=$(mktemp -d)

VPC_ID=$(tf_out vpc_id | jq -r .)
SUBNET_MAPPINGS=$(tf_out firewall_subnet_ids | jq -r 'map("SubnetId=" + .) | join(" ")')
AZ_COUNT=$(tf_out firewall_subnet_ids | jq 'length')

say "1/5 Firewall rule group $FW_RG (firewall engine: drop by default)"
rule_group_json "$FW_FILE" "$TMP/fw.json"
$NFW create-rule-group --type FIREWALL --capacity 200 \
  --rule-group-name "$FW_RG" --firewall-rule-group "file://$TMP/fw.json" \
  --tags Key=Project,Value=nfw-course >/dev/null
wait_rule_group_active FIREWALL "$FW_RG"

if [ "$IPS_FILE" != "-" ]; then
  say "2/5 IPS rule group $IPS_RG (IPS engine: pass by default)"
  rule_group_json "$IPS_FILE" "$TMP/ips.json"
  $NFW create-rule-group --type IPS --capacity 100 \
    --rule-group-name "$IPS_RG" --ips-rule-group "file://$TMP/ips.json" \
    --tags Key=Project,Value=nfw-course >/dev/null
  IPS_ARN="arn:aws:network-firewall:${REGION}:${ACCT}:ips-rulegroup/${IPS_RG}"
  wait_rule_group_active IPS "$IPS_RG"
else
  say "2/5 No IPS rule group file given (skipping)"
fi

say "3/5 Next Generation policy $POLICY (mode=$MODE, firewall default action=$DEFAULT_ACTION)"
jq -n --arg fw "$FW_ARN" --arg ips "$IPS_ARN" --arg mode "$MODE" --arg da "$DEFAULT_ACTION" \
      --arg managed "$MANAGED" --arg region "$REGION" '
  { FirewallRuleGroupEntries: [ { Priority: 1, ResourceArn: $fw } ],
    IpsRuleGroupEntries: (
        (if $ips == "" then [] else [ { ResourceArn: $ips } ] end)
      + (if $managed == "" then [] else
          ($managed | split(",") | map({ ResourceArn: ("arn:aws:network-firewall:" + $region + ":aws-managed:ips-rulegroup/" + .) }))
         end) ),
    PolicyMode: $mode,
    FirewallDefaultAction: $da }' > "$TMP/policy.json"
cat "$TMP/policy.json"
$NFW create-firewall-policy-v2 --firewall-policy-v2-name "$POLICY" \
  --firewall-policy-v2 "file://$TMP/policy.json" \
  --tags Key=Project,Value=nfw-course >/dev/null

say "4/5 Firewall $NAME in VPC $VPC_ID  (BILLING STARTS NOW: \$0.395/hour x $AZ_COUNT AZ)"
# shellcheck disable=SC2086
$NFW create-firewall --firewall-name "$NAME" --firewall-policy-arn "$POLICY_ARN" \
  --vpc-id "$VPC_ID" --subnet-mappings $SUBNET_MAPPINGS \
  --no-delete-protection \
  --tags Key=Project,Value=nfw-course >/dev/null

# Remember what we built, so the other scripts can find it.
SAVED_IPS_RG=""; [ -n "$IPS_ARN" ] && SAVED_IPS_RG="$IPS_RG"
cat > "$STATE_DIR/$NAME.env" <<EOF
NAME=$NAME
FW_RG=$FW_RG
IPS_RG=$SAVED_IPS_RG
POLICY=$POLICY
AZ_COUNT=$AZ_COUNT
MANAGED=$MANAGED
CREATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

wait_firewall_ready "$NAME"

say "5/5 Logging: alert + flow logs to CloudWatch Logs (1-day retention)"
for t in alert flow; do
  aws logs create-log-group --log-group-name "/nfw-course/$NAME/$t" 2>/dev/null || true
  aws logs put-retention-policy --log-group-name "/nfw-course/$NAME/$t" --retention-in-days 1
done
# The API accepts one logging change per call, so we add ALERT first, then FLOW.
$NFW update-logging-configuration --firewall-name "$NAME" --logging-configuration \
  "{\"LogDestinationConfigs\":[{\"LogType\":\"ALERT\",\"LogDestinationType\":\"CloudWatchLogs\",\"LogDestination\":{\"logGroup\":\"/nfw-course/$NAME/alert\"}}]}" >/dev/null
$NFW update-logging-configuration --firewall-name "$NAME" --logging-configuration \
  "{\"LogDestinationConfigs\":[{\"LogType\":\"ALERT\",\"LogDestinationType\":\"CloudWatchLogs\",\"LogDestination\":{\"logGroup\":\"/nfw-course/$NAME/alert\"}},{\"LogType\":\"FLOW\",\"LogDestinationType\":\"CloudWatchLogs\",\"LogDestination\":{\"logGroup\":\"/nfw-course/$NAME/flow\"}}]}" >/dev/null

EPS=$(endpoint_ids_json "$NAME")
echo "FIREWALL_ENDPOINTS='$EPS'" >> "$STATE_DIR/$NAME.env"
rm -rf "$TMP"

say "Done. Firewall endpoint(s): $EPS"
cat <<EOF

NEXT STEP (you do this, it is the important part): send traffic through the firewall.

  terraform -chdir=$TF_DIR apply -var az_count=$AZ_COUNT -var 'firewall_endpoint_ids=$EPS'

REMEMBER: this firewall costs \$0.395/hour per AZ. When you finish the lab run:

  $SCRIPT_DIR/nfw-ng-down.sh $NAME
EOF
