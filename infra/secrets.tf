# Django SECRET_KEY. Terraform creates only the empty secret; the value is set
# once out-of-band (see RUNBOOK), so it never enters code, tfvars or state.
resource "aws_secretsmanager_secret" "django_secret_key" {
  name        = "${local.name}/orders-api/django-secret-key"
  description = "Django SECRET_KEY for orders-api. Value is set out-of-band."

  # Staging can be deleted and recreated immediately. Production keeps a
  # 30-day recovery window against accidental deletion.
  recovery_window_in_days = var.environment == "production" ? 30 : 0
}
