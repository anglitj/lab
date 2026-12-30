#!/usr/bin/env bash
# Checks the running app from outside: the release, the page, and one job from start to finish.
# It goes straight to the load balancer, so it works before your DNS record does.
set -euo pipefail
source "$(dirname "$0")/settings.sh"

address="$("$root/scripts/terraform.sh" app output -raw load_balancer_address)"
wanted="$("$root/scripts/terraform.sh" app output -json task_definitions)"

# After a failed release, ECS puts the previous version back. That version works, so without this
# check a failed release would pass the test.
for service in frontend backend worker; do
  running="$(aws ecs describe-services --cluster "$PROJECT" --services "$service" \
    --query 'services[0].taskDefinition' --output text)"
  if [[ "$running" != "$(jq -r --arg s "$service" '.[$s]' <<<"$wanted")" ]]; then
    echo "FAIL  $service was rolled back, and runs $running" >&2
    exit 1
  fi
done
echo "ok    all services run the new release"

request() { curl -fsS --max-time 10 --connect-to "$APP_HOSTNAME:443:$address:443" "$@"; }

request -o /dev/null "https://$APP_HOSTNAME/"
echo "ok    the page loads"

id="$(request "https://$APP_HOSTNAME/api/jobs" -H 'content-type: application/json' -d '{"seconds":1}' | jq -r .id)"
for _ in {1..30}; do
  status="$(request "https://$APP_HOSTNAME/api/jobs/$id" | jq -r .status)"
  if [[ "$status" == "done" ]]; then
    echo "ok    a worker finished job $id"
    exit 0
  fi
  sleep 2
done
echo "FAIL  job $id is still \"$status\" after a minute" >&2
exit 1
