#!/usr/bin/env bash
# Builds, scans and pushes the app's two images. GitHub Actions runs this; "make image" does it by
# hand. With --no-push it stops after the scan, and doesn't need AWS.
set -euo pipefail
source "$(dirname "$0")/settings.sh"

push=true
[[ "${1:-}" == "--no-push" ]] && push=false
tag="$("$root/scripts/image-tag.sh")"

if $push; then
  aws ecr get-login-password | docker login --username AWS --password-stdin "${registry%%/*}"
fi

for part in frontend backend; do
  image="$registry/$part:$tag"

  # Tags are immutable, so an existing one can't be pushed again, and needn't be.
  if $push; then
    tags="$(aws ecr describe-images --repository-name "$PROJECT/$part" --query 'imageDetails[].imageTags[]' --output text)"
    if grep -qw -- "$tag" <<<"$tags"; then
      echo "Already in ECR: $part:$tag"
      continue
    fi
  fi

  # Without provenance, one push is one image. Otherwise the extra records would count towards
  # the 10 images that the registry keeps.
  docker build --platform linux/amd64 --provenance=false -t "$image" "$app_dir/$part"
  trivy image --severity CRITICAL --exit-code 1 "$image"
  if $push; then docker push "$image"; fi
done
echo "Finished: $tag"
