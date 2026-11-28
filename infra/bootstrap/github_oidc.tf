# Naming contract (the services built in later parts must follow it):
#   ECS cluster          <project>-<env>
#   ECS services         <project>-<env>-<service>
#   Task definitions     <project>-<env>-<service>[-migrate]
#   Task/exec IAM roles  <project>-<env>-<service>-task | -exec
# The deploy roles below are scoped to those name patterns.

locals {
  ci_role_subjects = merge(
    {
      # Pull request jobs: read-only plan
      "plan" = "repo:${var.github_repo}:pull_request"
      # Merge to main: push images
      "ecr-push" = "repo:${var.github_repo}:ref:refs/heads/main"
    },
    # Deploy jobs that declare `environment: <name>`; GitHub only issues this
    # token after the environment's protection rules (approval) pass.
    { for env in var.environments : "deploy-${env}" => "repo:${var.github_repo}:environment:${env}" }
  )

  ecs_arn_prefix = "arn:aws:ecs:${var.region}:${local.account_id}"
  iam_arn_prefix = "arn:aws:iam::${local.account_id}"
}

# GitHub's OIDC identity provider: lets workflows get short-lived AWS credentials
# without any stored access keys. (An account can only have one per URL.)
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  for_each = local.ci_role_subjects

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Exact match on repo AND context: only this repo, only this trigger.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [each.value]
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each             = local.ci_role_subjects
  name                 = "${var.project}-gha-${each.key}"
  assume_role_policy   = data.aws_iam_policy_document.github_trust[each.key].json
  max_session_duration = 3600
}

# ---------------------------------------------------------------- plan role
resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.ci["plan"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "plan" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/*"]
  }

  # Plans take a lock, but must never be able to overwrite state itself.
  statement {
    sid       = "ManageLockFilesOnly"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/*.tflock"]
  }
}

resource "aws_iam_role_policy" "plan" {
  name   = "terraform-plan"
  role   = aws_iam_role.ci["plan"].id
  policy = data.aws_iam_policy_document.plan.json
}

# ----------------------------------------------------------- ecr-push role
data "aws_iam_policy_document" "ecr_push" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # this action does not support resource-level permissions
  }

  statement {
    sid = "PushToProjectRepositoriesOnly"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
    ]
    resources = [for r in aws_ecr_repository.service : r.arn]
  }
}

resource "aws_iam_role_policy" "ecr_push" {
  name   = "ecr-push"
  role   = aws_iam_role.ci["ecr-push"].id
  policy = data.aws_iam_policy_document.ecr_push.json
}

# ------------------------------------------------------------ deploy roles
data "aws_iam_policy_document" "deploy" {
  for_each = var.environments

  statement {
    sid       = "EcsTaskDefinitions"
    actions   = ["ecs:RegisterTaskDefinition", "ecs:DescribeTaskDefinition", "ecs:ListTaskDefinitions"]
    resources = ["*"] # these actions do not support resource-level permissions
  }

  statement {
    sid       = "EcsServicesOfThisEnvironment"
    actions   = ["ecs:DescribeServices", "ecs:UpdateService"]
    resources = ["${local.ecs_arn_prefix}:service/${var.project}-${each.key}/*"]
  }

  statement {
    sid       = "RunMigrationTask"
    actions   = ["ecs:RunTask"]
    resources = ["${local.ecs_arn_prefix}:task-definition/${var.project}-${each.key}-*:*"]

    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"
      values   = ["${local.ecs_arn_prefix}:cluster/${var.project}-${each.key}"]
    }
  }

  statement {
    sid       = "InspectTasksOfThisEnvironment"
    actions   = ["ecs:DescribeTasks", "ecs:StopTask"]
    resources = ["${local.ecs_arn_prefix}:task/${var.project}-${each.key}/*"]
  }

  # The deployer may hand ONLY this environment's task roles to ECS: it cannot
  # pass any other role, so it cannot escalate privileges.
  statement {
    sid       = "PassOnlyTaskRoles"
    actions   = ["iam:PassRole"]
    resources = ["${local.iam_arn_prefix}:role/${var.project}-${each.key}-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  # Used by the rollback workflow to verify the target image still exists.
  statement {
    sid       = "VerifyImageExists"
    actions   = ["ecr:DescribeImages"]
    resources = [for r in aws_ecr_repository.service : r.arn]
  }
}

resource "aws_iam_role_policy" "deploy" {
  for_each = var.environments
  name     = "deploy-${each.key}"
  role     = aws_iam_role.ci["deploy-${each.key}"].id
  policy   = data.aws_iam_policy_document.deploy[each.key].json
}
