#!/usr/bin/env bash
# Plans infra/cluster in GitHub Actions and puts the result on the run's summary page.
# On your own machine, use "make up": it shows the plan before asking.
set -euo pipefail
source "$(dirname "$0")/settings.sh"

summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
export TF_INPUT=0
export TF_VAR_admin_cidr="192.0.2.1/32" # a made-up address: nothing is applied

# Planning a running cluster means asking its API, and that only answers your IP address.
clusters="$(aws eks list-clusters --query 'clusters[]' --output text)"
if grep -qw -- "$PROJECT" <<<"$clusters"; then
  echo "**No plan:** the cluster is running, and CI can't reach it. Run \`make up\` to see the plan." >>"$summary"
  exit 0
fi

out="$(mktemp)"
trap 'rm -f "$out"' EXIT
# No lock: this role can only read the state bucket, so it can't create a lock file.
status=0
"$root/scripts/terraform.sh" cluster plan -lock=false -no-color >"$out" 2>&1 || status=$?

# Anyone can read the summary of a public repository, so leave out the account ID.
sed -i "s/$AWS_ACCOUNT_ID/ACCOUNT_ID/g" "$out"
cat "$out"
{
  grep -E '^(Plan:|No changes|Error:)' "$out" || true
  printf '\n<details><summary>Full plan</summary>\n\n```\n'
  cat "$out"
  printf '```\n\n</details>\n'
} >>"$summary"
exit "$status"
