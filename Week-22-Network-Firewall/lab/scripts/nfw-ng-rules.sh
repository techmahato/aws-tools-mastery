#!/usr/bin/env bash
# Replace the rules inside one of a lab's rule groups.
#
# Usage:
#   ./nfw-ng-rules.sh <name> <fw|ips> <rules-file (.rules or .json)>
#
# Example (Lab 4): ./nfw-ng-rules.sh lab01 fw ../rules/lab04-domain-allowlist.json
#
# Remember: rule group CAPACITY can't change after creation (fw = 200, ips = 100 in these labs).
# If the new rules need more, delete the lab and create it again with nfw-ng-up.sh.
# If your AWS CLI version uses a different flag name, check: aws network-firewall update-rule-group help

source "$(dirname "$0")/_common.sh"

NAME="${1:?name}"; WHICH="${2:?fw or ips}"; FILE="${3:?rules file}"
# shellcheck disable=SC1090
source "$STATE_DIR/$NAME.env"
TMP=$(mktemp -d)
rule_group_json "$FILE" "$TMP/rg.json"

case "$WHICH" in
  fw)  TYPE=FIREWALL; RG="$FW_RG";  FLAG="--firewall-rule-group" ;;
  ips) TYPE=IPS;      RG="${IPS_RG:?this lab has no IPS rule group}"; FLAG="--ips-rule-group" ;;
  *)   echo "second argument must be fw or ips"; exit 1 ;;
esac

TOKEN=$($NFW describe-rule-group --type "$TYPE" --rule-group-name "$RG" --query UpdateToken --output text)
say "Updating $TYPE rule group $RG from $FILE"
$NFW update-rule-group --type "$TYPE" --rule-group-name "$RG" --update-token "$TOKEN" \
  $FLAG "file://$TMP/rg.json" >/dev/null
rm -rf "$TMP"
say "Done. New rules apply to NEW connections only; existing flows keep their verdict (guide p. 145)."
