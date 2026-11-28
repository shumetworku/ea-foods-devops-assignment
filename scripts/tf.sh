#!/usr/bin/env bash
# Usage: scripts/tf.sh <staging|production> <terraform command> [args...]
#   OFFLINE=true scripts/tf.sh staging plan     # no AWS account needed
#   TF_STATE_BUCKET=... scripts/tf.sh production plan
set -euo pipefail

ENV="${1:?usage: tf.sh <staging|production> <terraform command> [args...]}"
shift
case "$ENV" in
  staging|production) ;;
  *) echo "unknown environment: $ENV" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/../infra"

OVERRIDE="backend_override.tf"

if [[ "${OFFLINE:-false}" == "true" ]]; then
  # Offline: replace the S3 backend with a throwaway local one for this run only.
  cat > "$OVERRIDE" <<EOF
terraform {
  backend "local" {
    path = "/tmp/eafoods-offline-${ENV}.tfstate"
  }
}
EOF
  trap 'rm -f "$OVERRIDE"' EXIT
  terraform init -reconfigure -input=false >/dev/null
  EXTRA=(-var offline_mode=true)
else
  rm -f "$OVERRIDE"
  terraform init -input=false -reconfigure \
    -backend-config="envs/${ENV}.backend.hcl" \
    -backend-config="bucket=${TF_STATE_BUCKET:?set TF_STATE_BUCKET}" >/dev/null
  EXTRA=()
fi

CMD="${1:?missing terraform command}"
shift
case "$CMD" in
  plan|apply|destroy|import|console)
    terraform "$CMD" -var-file="envs/${ENV}.tfvars" "${EXTRA[@]}" "$@" ;;
  *)
    terraform "$CMD" "$@" ;;
esac
