# The ECR repositories are created by the bootstrap stack (separate state), so
# they are referenced by naming convention instead of a lookup. This keeps
# `plan` working offline. Convention: <project>/<service>.
data "aws_caller_identity" "current" {
  count = var.offline_mode ? 0 : 1
}

locals {
  account_id   = var.offline_mode ? "123456789012" : data.aws_caller_identity.current[0].account_id
  ecr_registry = "${local.account_id}.dkr.ecr.${var.region}.amazonaws.com"

  ecr_repository_urls = {
    for s in keys(local.services) : s => "${local.ecr_registry}/${var.project}/${s}"
  }

  ecr_repository_arns = {
    for s in keys(local.services) : s => "arn:aws:ecr:${var.region}:${local.account_id}:repository/${var.project}/${s}"
  }
}
