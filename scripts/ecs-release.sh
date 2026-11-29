#!/usr/bin/env bash
# Deploy one service to ECS by registering a new task definition revision that
# differs from the latest revision ONLY in the image tag, then updating the service.
#
# Usage: scripts/ecs-release.sh <environment> <service> <image-tag> [--migrate]
#   --migrate   first run the one-off database migration task with the new image
#
# DRY_RUN=true makes no AWS calls: it reads sample data from scripts/fixtures and
# prints what it would do. Used for demonstrations and for CI tests.
set -euo pipefail

ENVIRONMENT="${1:?usage: ecs-release.sh <environment> <service> <image-tag> [--migrate]}"
SERVICE="${2:?missing service}"
TAG="${3:?missing image tag}"
OPTION="${4:-}"

PROJECT="${PROJECT:-eafoods}"
DRY_RUN="${DRY_RUN:-false}"
CLUSTER="${PROJECT}-${ENVIRONMENT}"
NAME="${PROJECT}-${ENVIRONMENT}-${SERVICE}"
FIXTURES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/fixtures"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Logs go to stderr so functions can return values on stdout.
log() { echo "[$(date -u +%H:%M:%S)] $*" >&2; }
fail() { echo "ERROR: $*" >&2; exit 1; }
is_dry() { [[ "$DRY_RUN" == "true" ]]; }

# Releases are immutable sha- tags. Never "latest".
if [[ ! "$TAG" =~ ^sha-[0-9a-f]{12}$ ]]; then
  echo "refusing tag '${TAG}': release tags look like sha-<12 hex characters>" >&2
  exit 2
fi

# The newest ACTIVE revision of a task definition family, as JSON.
latest_revision() {
  local family="$1" fixture="$2"
  if is_dry; then
    cat "${FIXTURES}/${fixture}"
  else
    aws ecs describe-task-definition --task-definition "$family" \
      --query taskDefinition --output json
  fi
}

# Same definition with a new image tag, minus the read-only fields that
# RegisterTaskDefinition rejects. Reads JSON on stdin.
with_new_image() {
  jq --arg c "$SERVICE" --arg t "$TAG" '
    del(.taskDefinitionArn, .revision, .status, .requiresAttributes,
        .compatibilities, .registeredAt, .registeredBy, .deregisteredAt)
    | (.containerDefinitions[] | select(.name == $c) | .image) |= sub(":[^:/]+$"; ":" + $t)
  '
}

# Fail loudly if the image of the service container does not carry the new tag.
assert_image() {
  local file="$1"
  jq -e --arg c "$SERVICE" --arg t "$TAG" \
    '.containerDefinitions[] | select(.name == $c) | .image | endswith(":" + $t)' \
    "$file" >/dev/null || fail "container '${SERVICE}' was not updated to tag '${TAG}'"
}

register() {
  local file="$1"
  if is_dry; then
    log "[dry-run] aws ecs register-task-definition --cli-input-json file://$(basename "$file")"
    echo "arn:aws:ecs:dry-run:000000000000:task-definition/$(jq -r .family "$file"):NEW"
  else
    aws ecs register-task-definition --cli-input-json "file://${file}" \
      --query taskDefinition.taskDefinitionArn --output text
  fi
}

# Register a new revision of a family with the new image. Prints its ARN.
new_revision() {
  local family="$1" fixture="$2" file
  file="${WORK}/${family}.json"
  latest_revision "$family" "$fixture" | with_new_image >"$file"
  assert_image "$file"
  log "${family}: image -> $(jq -r --arg c "$SERVICE" \
    '.containerDefinitions[] | select(.name == $c) | .image' "$file")"
  register "$file"
}

# The image must already be in ECR, otherwise tasks would fail to start.
require_image() {
  if is_dry; then
    log "[dry-run] aws ecr describe-images --repository-name ${PROJECT}/${SERVICE} --image-ids imageTag=${TAG}"
    return
  fi
  aws ecr describe-images --repository-name "${PROJECT}/${SERVICE}" \
    --image-ids "imageTag=${TAG}" >/dev/null 2>&1 \
    || fail "image ${PROJECT}/${SERVICE}:${TAG} was not found in ECR"
  log "image ${PROJECT}/${SERVICE}:${TAG} exists in ECR"
}

# Run migrations as a one-off task BEFORE the service is updated, so replicas
# never race each other. If the migration fails, the service is left untouched.
run_migration() {
  local arn netcfg task_arn exit_code
  arn="$(new_revision "${NAME}-migrate" "task-definition-${SERVICE}-migrate.json")"
  if is_dry; then
    log "[dry-run] aws ecs run-task --cluster ${CLUSTER} --launch-type FARGATE --task-definition ${arn}"
    log "[dry-run] network settings are copied from service ${NAME}; waits for the task to stop; requires exit code 0"
    return
  fi
  netcfg="$(aws ecs describe-services --cluster "$CLUSTER" --services "$NAME" \
    --query 'services[0].networkConfiguration' --output json)"
  task_arn="$(aws ecs run-task --cluster "$CLUSTER" --launch-type FARGATE \
    --task-definition "$arn" --network-configuration "$netcfg" \
    --query 'tasks[0].taskArn' --output text)"
  [[ -n "$task_arn" && "$task_arn" != "None" ]] || fail "the migration task could not be started"
  log "migration task started: ${task_arn}"
  aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$task_arn"
  exit_code="$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$task_arn" \
    --query 'tasks[0].containers[0].exitCode' --output text)"
  [[ "$exit_code" == "0" ]] \
    || fail "migration failed (exit code ${exit_code}). Logs: /ecs/${CLUSTER}/${SERVICE}, stream prefix 'migrate'. The service was NOT updated."
  log "migration succeeded"
}

deploy() {
  local arn running
  arn="$(new_revision "$NAME" "task-definition-${SERVICE}.json")"
  if is_dry; then
    log "[dry-run] aws ecs update-service --cluster ${CLUSTER} --service ${NAME} --task-definition ${arn}"
    log "[dry-run] aws ecs wait services-stable, then verify the service runs ${arn}"
    return
  fi
  aws ecs update-service --cluster "$CLUSTER" --service "$NAME" \
    --task-definition "$arn" --query 'service.serviceName' --output text >/dev/null
  log "waiting for ${NAME} to become stable"
  aws ecs wait services-stable --cluster "$CLUSTER" --services "$NAME"
  running="$(aws ecs describe-services --cluster "$CLUSTER" --services "$NAME" \
    --query 'services[0].taskDefinition' --output text)"
  # "stable" is also reached when ECS rolled the deployment back by itself
  # (circuit breaker or alarm). Check that the NEW revision is the one running.
  [[ "$running" == "$arn" ]] \
    || fail "service runs ${running}, not ${arn}: the deployment was rolled back automatically"
  log "${NAME} is stable on ${arn}"
}

log "environment=${ENVIRONMENT} service=${SERVICE} tag=${TAG} dry_run=${DRY_RUN}"
case "$OPTION" in
  "" | --migrate) ;;
  *) echo "unknown option: ${OPTION}" >&2; exit 2 ;;
esac

require_image
if [[ "$OPTION" == "--migrate" ]]; then
  run_migration
fi
deploy
log "done"
