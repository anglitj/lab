#!/usr/bin/env bash
# terraform.sh <bootstrap|app> <terraform arguments...>
# Runs Terraform with the settings from .env, for example: scripts/terraform.sh app plan
set -euo pipefail
source "$(dirname "$0")/settings.sh"

stack="${1:?usage: terraform.sh <bootstrap|app> <arguments...>}"
shift

export TF_VAR_aws_account_id="$AWS_ACCOUNT_ID"
export TF_VAR_region="$AWS_REGION"
export TF_VAR_project="$PROJECT"
export TF_VAR_hostname="$APP_HOSTNAME"

case "$stack" in
  bootstrap) ;;
  app)
    # Removing the app or reading an output doesn't need a real image tag.
    case "${1:-}" in
      destroy | output) TF_VAR_image_tag=none ;;
      *) TF_VAR_image_tag="$("$root/scripts/image-tag.sh")" ;;
    esac
    export TF_VAR_image_tag
    # Only your current public IP may open the app. To allow another range, set ALLOWED_CIDR in .env.
    ALLOWED_CIDR="${ALLOWED_CIDR:-$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)/32}"
    export TF_VAR_allowed_cidr="$ALLOWED_CIDR"
    ;;
  *)
    echo "unknown stack: $stack" >&2
    exit 2
    ;;
esac

terraform -chdir="$root/infra/$stack" init -input=false >/dev/null
exec terraform -chdir="$root/infra/$stack" "$@"
