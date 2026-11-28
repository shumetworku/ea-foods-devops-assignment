output "state_bucket" {
  description = "S3 bucket that holds Terraform state for every environment."
  value       = aws_s3_bucket.tfstate.bucket
}

output "ecr_repository_urls" {
  description = "ECR repository URL per service."
  value       = { for k, r in aws_ecr_repository.service : k => r.repository_url }
}

output "ci_role_arns" {
  description = "IAM role ARNs for GitHub Actions (store as GitHub Actions variables)."
  value       = { for k, r in aws_iam_role.ci : k => r.arn }
}
