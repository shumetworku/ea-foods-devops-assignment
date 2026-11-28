plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  # 0.38.0 is an example: use the latest release from
  # https://github.com/terraform-linters/tflint-ruleset-aws/releases
  version = "0.38.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
