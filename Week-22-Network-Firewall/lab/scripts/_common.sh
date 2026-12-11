#!/usr/bin/env bash
# Shared helpers for the course lab scripts. Run the scripts from AWS CloudShell (see Module 0).
# Nothing secret is stored: the account ID is looked up at run time and never written to a file.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$LAB_DIR/terraform/base"
STATE_DIR="$HOME/.nfw-lab"
mkdir -p "$STATE_DIR"

REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
export AWS_REGION="$REGION"
NFW="aws network-firewall --region $REGION"

account_id() { aws sts get-caller-identity --query Account --output text; }

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m!!  %s\033[0m\n' "$*"; }

tf_out() { terraform -chdir="$TF_DIR" output -json "$1"; }

# Turn a rules file into the JSON the API wants.
#   *.rules -> {"RulesSource":{"RulesString":"<file content>"}}
#   *.json  -> used as-is (for domain lists and other structured rule groups)
rule_group_json() {
  local file="$1" out="$2"
  case "$file" in
    *.json)  cp "$file" "$out" ;;
    *.rules) grep -v '^[[:space:]]*#' "$file" | grep -v '^[[:space:]]*$' \
               | jq -Rs '{RulesSource:{RulesString:.}}' > "$out" ;;
    *) echo "Unknown rules file type: $file (use .rules or .json)"; exit 1 ;;
  esac
}

wait_rule_group_active() {
  local type="$1" name="$2" status=""
  for _ in $(seq 1 18); do
    status=$($NFW describe-rule-group --type "$type" --rule-group-name "$name" \
              --query 'RuleGroupResponse.RuleGroupStatus' --output text 2>/dev/null || true)
    [ "$status" = "ACTIVE" ] && return 0
    sleep 5
  done
  warn "Rule group $name status is '$status' (continuing; if the policy call fails, wait a minute and retry)"
}

wait_firewall_ready() {
  local name="$1" status=""
  say "Waiting for firewall $name to become READY (usually 5-10 minutes; billing has started)"
  for _ in $(seq 1 90); do
    status=$($NFW describe-firewall --firewall-name "$name" \
              --query 'FirewallStatus.Status' --output text 2>/dev/null || echo "UNKNOWN")
    printf '.'
    [ "$status" = "READY" ] && { echo " READY"; return 0; }
    sleep 10
  done
  echo; warn "Firewall did not reach READY in 15 minutes (status: $status). Check the console."
  exit 1
}

# Prints a JSON list of endpoint IDs in the same order as the firewall subnets.
endpoint_ids_json() {
  local name="$1"
  local subnets; subnets=$(tf_out firewall_subnet_ids)
  $NFW describe-firewall --firewall-name "$name" --output json \
    | jq -c --argjson subnets "$subnets" '
        [ .FirewallStatus.SyncStates | to_entries[] | .value.Attachment ] as $att
        | [ $subnets[] as $s | ($att[] | select(.SubnetId == $s) | .EndpointId) ]'
}
