# The bucket name is passed on the command line (-backend-config="bucket=...")
# so the AWS account ID is not committed to the repository.
key          = "staging/terraform.tfstate"
region       = "eu-west-1"
use_lockfile = true
encrypt      = true
