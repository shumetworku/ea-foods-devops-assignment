#!/usr/bin/env bash
# Print the image tag to roll back to: the most recent tag that differs from the
# one running now AND still exists in ECR. Prints only the tag on stdout.
#
# Usage: scripts/resolve-previous-tag.sh <environment> <service>
#
# DRY_RUN=true reads scripts/fixtures/revisions-<service>.json instead of calling AWS.
set -euo pipefail

ENVIRONMENT="${1:?usage: resolve-previous-tag.sh <environment> <service>}"
SERVICE="${2:?missing service}"

PROJECT="${PROJECT:-eafoods}"
DRY_RUN="${DRY_RUN:-false}"
CLUSTER="${PROJECT}-${ENVIRONMENT}"
FAMILY="${PROJECT}-${ENVIRONMENT}-${SERVICE}"
FIXTURES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/fixtures"

log() { echo "$*" >&2; }
is_dry() { [[ "$DRY_RUN" == "true" ]]; }

# JSON: {"running": "<image>", "revisions": [{"revision": N, "image": "..."}]}, newest first.
collect() {
  if is_dry; then
    cat "${FIXTURES}/revisions-${SERVICE}.json"
    return
  fi
  local td_arn running revisions arn
  td_arn="$(aws ecs describe-services --cluster "$CLUSTER" --services "$FAMILY" \
    --query 'services[0].taskDefinition' --output text)"
  running="$(aws ecs describe-task-definition --task-definition "$td_arn" \
    --query "taskDefinition.containerDefinitions[?name=='${SERVICE}'].image | [0]" --output text)"

  # --family-prefix also matches the "-migrate" family, so keep exact matches only.
  revisions="[]"
  while read -r arn; do
    revisions="$(aws ecs describe-task-definition --task-definition "$arn" \
      --query taskDefinition --output json \
      | jq -c --arg c "$SERVICE" --argjson acc "$revisions" \
          '$acc + [{revision: .revision, image: (.containerDefinitions[] | select(.name == $c) | .image)}]')"
  done < <(aws ecs list-task-definitions --family-prefix "$FAMILY" --status ACTIVE \
             --sort DESC --max-items 30 --output json \
           | jq -r --arg f "$FAMILY" \
               '.taskDefinitionArns[] | select(test("task-definition/" + $f + ":[0-9]+$"))')

  jq -n --arg running "$running" --argjson revisions "$revisions" \
    '{running: $running, revisions: $revisions}'
}

tag_in_ecr() {
  if is_dry; then
    return 0
  fi
  aws ecr describe-images --repository-name "${PROJECT}/${SERVICE}" \
    --image-ids "imageTag=$1" >/dev/null 2>&1
}

data="$(collect)"
running_tag="$(jq -r '.running | sub("^.*:"; "")' <<<"$data")"
log "currently running: ${running_tag}"

# Distinct tags, newest first, excluding the one running now.
candidates="$(jq -r --arg cur "$running_tag" '
  [.revisions[].image | sub("^.*:"; "")]
  | reduce .[] as $t ([]; if any(.[]; . == $t) then . else . + [$t] end)
  | map(select(. != $cur))
  | .[]' <<<"$data")"

log "previous tags, newest first:"
log "${candidates:-<none>}"

for tag in $candidates; do
  if tag_in_ecr "$tag"; then
    echo "$tag"
    exit 0
  fi
  log "skipping ${tag}: no longer in ECR (expired by the lifecycle policy?)"
done

echo "no earlier image is available to roll back to" >&2
exit 1
