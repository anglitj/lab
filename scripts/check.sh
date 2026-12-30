#!/usr/bin/env bash
# Static checks for every project. CI runs this same script. Nothing here needs cloud access.
#
# Usage: scripts/check.sh [group...]     no group = all of them
#   terraform    format, validate, tflint, trivy
#   kubernetes   helm lint, kubeconform and trivy on charts and manifests
#   scripts      shellcheck and tests on scripts, actionlint and zizmor on workflows
#   secrets      gitleaks on the files and the whole Git history
#   app          sample-app: types, tests, image builds, and a vulnerability scan of the images
#
# Needs: git, docker, terraform, helm, node. The linters run as containers pinned by digest.
set -euo pipefail

SHELLCHECK=docker.io/koalaman/shellcheck@sha256:61862eba1fcf09a484ebcc6feea46f1782532571a34ed51fedf90dd25f925a8d # v0.11.0
TFLINT=ghcr.io/terraform-linters/tflint@sha256:65b9944a9274c4989492c1d79998c2801664bf8a55fddb4bd3a9e6d73a006ddc    # v0.66.0
TRIVY=docker.io/aquasec/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36            # 0.77.0
ACTIONLINT=docker.io/rhysd/actionlint@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667   # 1.7.12
ZIZMOR=ghcr.io/zizmorcore/zizmor@sha256:ecd3ffe6158de1322e05a044ed43749bee12b1dccb7e1a7859bc6ac4b2a1c516         # 1.33.1
GITLEAKS=docker.io/zricethezav/gitleaks@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f  # v8.30.1
KUBECONFORM=ghcr.io/yannh/kubeconform@sha256:85dbef6b4b312b99133decc9c6fc9495e9fc5f92293d4ff3b7e1b30f5611823c    # v0.7.0

KUBERNETES_VERSION=1.36.0
CRD_SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

cd "$(dirname "$0")/.."
root="$PWD"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failed=()

# Runs one check and remembers a failure, so one run reports every problem.
check() { # check <name> <command...>
  local name="$1"
  shift
  if "$@" >"$work/log" 2>&1; then
    echo "  ok    $name"
  else
    echo "  FAIL  $name"
    sed 's/^/        /' "$work/log"
    failed+=("$name")
  fi
}

# A linter in a container, with the repository read-only at /repo.
lint() { # lint <image> <args...>
  docker run --rm -v "$root:/repo:ro,z" -v lab-lint-cache:/root/.cache -w /repo "$@"
}

# Files Git knows about, plus new ones that aren't ignored. Never .terraform or node_modules.
files() { # files <pattern...>
  git ls-files --cached --others --exclude-standard -- "$@" | while read -r f; do
    if [[ -f "$f" ]]; then echo "$f"; fi
  done
}

# Says how much a check covers. A linter that found no files must not look like a pass.
covers() { # covers <count> <what>
  if [[ "$1" -eq 0 ]]; then
    echo "  none  $2"
    return 1
  fi
  echo "  $1 $2"
}

check_terraform() {
  local -a tf stacks
  mapfile -t tf < <(files '*.tf')
  covers "${#tf[@]}" "Terraform files" || return 0
  check "terraform fmt" terraform fmt -check -diff "${tf[@]}"

  # A stack configures a provider. A module doesn't, and is checked through the stack that calls it.
  mapfile -t stacks < <(grep -lE '^provider "' "${tf[@]}" | xargs -r -n1 dirname | sort -u)
  covers "${#stacks[@]}" "stacks" || { failed+=("terraform: files but no stack"); return 0; }

  local s
  for s in "${stacks[@]}"; do
    check "validate $s" validate_stack "$s"
    check "tflint   $s" tflint_stack "$s"
  done
  check "trivy config" lint "$TRIVY" config --quiet --exit-code 1 --severity HIGH,CRITICAL \
    --misconfig-scanners terraform --tf-exclude-downloaded-modules --skip-dirs '**/.terraform' .
}

# Without the backend, so no state is read and no credentials are needed.
validate_stack() {
  terraform -chdir="$1" init -backend=false -input=false -lockfile=readonly &&
    terraform -chdir="$1" validate
}

tflint_stack() {
  docker run --rm -v "$root:/repo:ro,z" -v lab-tflint:/root/.tflint.d -w "/repo/$1" \
    --entrypoint sh "$TFLINT" -c 'tflint --config /repo/.tflint.hcl --init >/dev/null && tflint --config /repo/.tflint.hcl --format compact'
}

check_kubernetes() {
  local -a charts manifests
  mapfile -t charts < <(files '*Chart.yaml' | xargs -r -n1 dirname)
  mapfile -t manifests < <(files 'kubernetes/*.yaml' | grep -vE '(^|/)kind[^/]*\.yaml$' || true)
  covers "$((${#charts[@]} + ${#manifests[@]}))" "charts and manifests" || return 0

  # Everything is rendered or copied to one folder, then checked as plain Kubernetes files.
  # Scanning a chart that needs values can pass without reading a single template.
  mkdir "$work/k8s"
  local c values out
  for c in "${charts[@]}"; do
    values="$c/ci/test-values.yaml"
    out="$work/k8s/${c//\//_}.yaml"
    [[ -f "$values" ]] || { echo "  FAIL  $c has no ci/test-values.yaml"; failed+=("$c"); continue; }
    check "helm lint     $c" helm lint --strict "$c" -f "$values"
    check "helm template $c" render "$c" "$values" "$out"
  done
  local m
  for m in "${manifests[@]}"; do cp "$m" "$work/k8s/${m//\//_}"; done

  chmod -R a+rX "$work"
  check "kubeconform" docker run --rm -v "$work/k8s:/k8s:ro,z" "$KUBECONFORM" -strict -summary \
    -kubernetes-version "$KUBERNETES_VERSION" -schema-location default -schema-location "$CRD_SCHEMAS" /k8s
  check "trivy config" docker run --rm -v "$work/k8s:/k8s:ro,z" -v lab-lint-cache:/root/.cache "$TRIVY" \
    config --quiet --exit-code 1 --severity HIGH,CRITICAL --misconfig-scanners kubernetes /k8s
}

render() { helm template test "$1" -f "$2" >"$3" && [[ -s "$3" ]]; }

check_scripts() {
  local -a sh workflows tests
  mapfile -t sh < <(files '*.sh')
  mapfile -t workflows < <(files '*workflows/*.yml' '*workflows/*.yaml')
  if covers "${#sh[@]}" "shell scripts"; then
    check "shellcheck" lint "$SHELLCHECK" -x -P SCRIPTDIR "${sh[@]}"
  fi
  mapfile -t tests < <(files '*.test.mjs')
  if covers "${#tests[@]}" "script tests"; then
    check "node tests" node --test "${tests[@]}"
  fi
  if covers "${#workflows[@]}" "workflows"; then
    check "actionlint" lint "$ACTIONLINT" "${workflows[@]}"
    check "zizmor" lint "$ZIZMOR" --offline --min-severity low "${workflows[@]}"
  fi
}

check_secrets() {
  # A copy of what could be committed. Build folders hold generated keys that never leave here.
  mkdir "$work/tree"
  files | tar -cf - -T - | tar -xf - -C "$work/tree"
  chmod -R a+rX "$work"
  covers "$(find "$work/tree" -type f | wc -l)" "files" || { failed+=("secrets: no files"); return 0; }
  check "gitleaks files" docker run --rm -v "$work/tree:/tree:ro,z" "$GITLEAKS" dir --no-banner --redact --verbose /tree

  # As the current user, because Git refuses to read a repository owned by someone else.
  if git rev-parse -q --verify HEAD >/dev/null; then
    check "gitleaks history" docker run --rm --user "$(id -u)" -v "$root:/repo:ro,z" "$GITLEAKS" \
      git --no-banner --redact --verbose /repo
  fi
}

check_app() {
  local app=sample-app part
  check "start Postgres" docker compose -f "$app/compose.yaml" up -d --wait postgres
  for part in backend frontend; do
    check "install   $part" npm --prefix "$app/$part" ci --no-fund --no-audit
    check "typecheck $part" npm --prefix "$app/$part" run typecheck
  done
  check "test      backend" npm --prefix "$app/backend" test

  for part in backend frontend; do
    check "build     $part" docker compose -f "$app/compose.yaml" build "$part"
    check "scan      $part" scan_image "sample-app-$part:local"
  done
}

# Only problems that have a fix: the others can't be acted on.
scan_image() {
  docker save "$1" -o "$work/image.tar" && chmod a+r "$work/image.tar" &&
    docker run --rm -v "$work/image.tar:/image.tar:ro,z" -v lab-lint-cache:/root/.cache "$TRIVY" \
      image --quiet --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed --input /image.tar
}

groups=("$@")
[[ ${#groups[@]} -gt 0 ]] || groups=(terraform kubernetes scripts secrets app)
for g in "${groups[@]}"; do
  declare -F "check_$g" >/dev/null || { echo "unknown group: $g" >&2; exit 2; }
done
for g in "${groups[@]}"; do
  echo "$g"
  "check_$g"
done

echo
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "${#failed[@]} failed: ${failed[*]}"
  exit 1
fi
echo "all passed: ${groups[*]}"
