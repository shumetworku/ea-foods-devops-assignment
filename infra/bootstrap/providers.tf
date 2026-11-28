provider "aws" {
  region = var.region

  # Offline mode lets `terraform plan` run with no AWS account or credentials.
  # It must stay false for a real apply.
  access_key                  = var.offline_mode ? "offline" : null
  secret_key                  = var.offline_mode ? "offline" : null
  skip_credentials_validation = var.offline_mode
  skip_requesting_account_id  = var.offline_mode
  skip_metadata_api_check     = var.offline_mode

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}
