#!/usr/bin/env bash
# terraform.sh <bootstrap|cluster> <terraform arguments...>
# Runs Terraform with the settings from .env, for example: scripts/terraform.sh cluster plan
set -euo pipefail
source "$(dirname "$0")/settings.sh"

stack="${1:?usage: terraform.sh <bootstrap|cluster> <arguments...>}"
shift

export TF_VAR_aws_account_id="$AWS_ACCOUNT_ID"
export TF_VAR_region="$AWS_REGION"
export TF_VAR_project="$PROJECT"
export TF_VAR_hostname="${APP_HOSTNAME:?is not set in .env}"

case "$stack" in
  bootstrap)
    export TF_VAR_budget_email="${BUDGET_EMAIL:?is not set in .env}"
    export TF_VAR_github_subject_prefix="${GITHUB_SUBJECT_PREFIX:?is not set in .env}"
    export TF_VAR_create_github_oidc_provider="${CREATE_GITHUB_OIDC_PROVIDER:-true}"
    init=()
    ;;
  cluster)
    export TF_VAR_admin_principal_arn="${ADMIN_PRINCIPAL_ARN:?is not set in .env}"
    export TF_VAR_git_repo_url="${GIT_REPO_URL:?is not set in .env}"
    export TF_VAR_git_path="${GIT_PATH:?is not set in .env}"
    # Only your current public IP may reach the Kubernetes API and the app.
    if [[ -z "${TF_VAR_admin_cidr:-}" ]]; then
      TF_VAR_admin_cidr="$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)/32"
      export TF_VAR_admin_cidr
    fi
    init=(-backend-config="bucket=$PROJECT-tfstate-$AWS_ACCOUNT_ID" -backend-config="region=$AWS_REGION")
    ;;
  *)
    echo "unknown stack: $stack" >&2
    exit 2
    ;;
esac

terraform -chdir="$root/infra/$stack" init -input=false "${init[@]}" >/dev/null
exec terraform -chdir="$root/infra/$stack" "$@"
