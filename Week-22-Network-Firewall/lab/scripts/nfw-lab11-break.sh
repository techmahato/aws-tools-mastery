#!/usr/bin/env bash
# Lab 11 (Module 15): break the Classic lab firewall on purpose, then find and fix it.
#
# Usage:  ./nfw-lab11-break.sh <1-5>
#         ./nfw-lab11-break.sh fix      (puts everything back with Terraform)
#
# The script does NOT tell you what it broke. It only prints the "user ticket".
# Answers are in Module 15, section "Lab 11 solutions".
#
# Needs the Classic firewall running with logging:
#   terraform -chdir=../terraform/base apply -var enable_classic_firewall=true -var enable_logging=true

source "$(dirname "$0")/_common.sh"

GOOD_VARS=(-var enable_classic_firewall=true -var enable_logging=true)
tf_apply() { terraform -chdir="$TF_DIR" apply -auto-approve -input=false "$@" >/dev/null; }
first()    { tf_out "$1" | jq -r '.[0]'; }
raw()      { terraform -chdir="$TF_DIR" output -raw "$1"; }

case "${1:-}" in
  1)
    say "Breaking... (CLI change)"
    aws ec2 replace-route --route-table-id "$(first protected_route_table_ids)" \
      --destination-cidr-block 0.0.0.0/0 --gateway-id "$(raw igw_id)"
    TICKET="Security team: 'Someone downloaded files from example.org from the test server, but that site is supposed to be blocked. And the firewall logs for the last 15 minutes look empty.'"
    ;;
  2)
    say "Breaking... (CLI change)"
    aws ec2 delete-route --route-table-id "$(raw igw_edge_route_table_id)" \
      --destination-cidr-block 10.0.2.0/24
    TICKET="App team: 'Since a few minutes, almost every HTTPS call from the test server hangs or times out. We did not change our app.'"
    ;;
  3)
    say "Breaking... (Terraform change, ~1-2 minutes)"
    tf_apply "${GOOD_VARS[@]}" -var 'classic_home_net=["192.168.0.0/16"]'
    TICKET="Security team: 'example.org and plain HTTP are blocked by policy, but they work from the test server now. Nobody edited the rules file. Git history of lab05-classic-suricata.rules shows no change.'"
    ;;
  4)
    say "Breaking... (Terraform change, ~1-2 minutes)"
    tf_apply "${GOOD_VARS[@]}" -var classic_suricata_rules_file=../../rules/lab11-broken-pass.rules
    TICKET="Security team: 'Our drop rules are still in the rule group, we can see them in the console. But example.org, plain HTTP and SSH all go through now.'"
    ;;
  5)
    say "Breaking... (Terraform change, ~1 minute)"
    tf_apply -var enable_classic_firewall=true -var enable_logging=false
    TICKET="Auditor: 'Show me the firewall alerts for the blocked example.org requests from the last 10 minutes.' You run your usual Logs query and get nothing new."
    ;;
  fix)
    say "Putting everything back with Terraform (the code is the source of truth)"
    terraform -chdir="$TF_DIR" apply -auto-approve -input=false "${GOOD_VARS[@]}"
    terraform -chdir="$TF_DIR" output routing_mode
    exit 0
    ;;
  *)
    echo "Usage: $0 <1|2|3|4|5|fix>"; exit 1 ;;
esac

say "Done. Here is your ticket:"
echo
echo "  $TICKET"
echo
echo "Investigate (routes, policy, rules, logs, metrics). Wait ~1 minute before testing."
echo "When you think you know the cause, check Module 15 'Lab 11 solutions', then run: $0 fix"
