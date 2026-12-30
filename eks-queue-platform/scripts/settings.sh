# shellcheck shell=bash
# Sourced by the other scripts. Reads .env on a laptop. GitHub Actions has no .env, and passes the
# same names as environment variables.

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -f "$root/.env" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "$root/.env"
  set +a
fi

for name in AWS_REGION AWS_ACCOUNT_ID PROJECT; do
  if [[ -z "${!name:-}" ]]; then
    echo "$name is not set. Copy .env.example to .env and edit it." >&2
    exit 1
  fi
done

export AWS_PAGER=""
export registry="$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$PROJECT"
export app_dir="$root/../sample-app"
