# EA Foods DevOps take-home

Two small services (Django `orders-api`, Node.js `notify-svc`) with containers, Terraform for AWS (ECS Fargate,
RDS MySQL, an HTTPS load balancer), a GitHub Actions pipeline with an approval gate and rollback, monitoring,
and a runbook. Nothing is deployed to AWS, as the brief requires no spend. The infrastructure is validated with
`terraform validate`, `tflint` and offline `terraform plan` output.

## Where to find things

| Brief item | Where |
| --- | --- |
| Containers | `apps/orders-api/Dockerfile`, `apps/notify-svc/Dockerfile`, `docker-compose.yml` |
| Infrastructure as code | `infra/` (modules and per-environment config), saved plans in `docs/plan-*.txt` |
| CI/CD and rollback | `.github/workflows/` (`ci.yml`, `deploy.yml`, `rollback.yml`), `scripts/`, section "CI/CD" below |
| Monitoring and reliability | `infra/modules/monitoring`, `infra/modules/rds`, section "Reliability and monitoring" |
| Runbook | [`RUNBOOK.md`](RUNBOOK.md): release rollback and point-in-time database restore |

## Run locally

Prerequisites: Docker with Compose v2.

```bash
cp .env.example .env            # local-only values, no real credentials
docker compose up --build -d
docker compose exec orders-api python manage.py loaddata sample_orders

curl localhost:8000/health
curl localhost:8000/orders
curl localhost:3000/health
```

Stop with `docker compose down` (add `-v` to also delete the database volume).

## Image sizes

| Image      | Size  |
|------------|-------|
| orders-api | 162MB |
| notify-svc | 142MB |

## Image scanning

Images are scanned with Trivy (HIGH and CRITICAL, fixed vulnerabilities only).

- orders-api: OS packages are patched in the runtime stage (`apt-get upgrade`).
- notify-svc: the runtime stage is plain Alpine with only the `node` binary, so npm,
  yarn and corepack (and their CVEs) are not shipped. This also makes the image smaller.

In CI, a fixable HIGH/CRITICAL finding fails the build. Base images are rebuilt on a
schedule so patches are picked up even when the code does not change.

## Architecture

```mermaid
flowchart TB
  user(["Internet users"])
  gh(["GitHub Actions (OIDC, no stored keys)"])

  subgraph aws["AWS region eu-west-1"]
    dns["Route 53 + ACM certificate"]
    ecr[("ECR: orders-api, notify-svc (immutable tags)")]
    sm["Secrets Manager: DB password, Django key"]
    cw["CloudWatch: logs and alarms"]
    sns["SNS alerts"]

    subgraph vpc["VPC (per environment)"]
      subgraph pub["Public subnets, 2 AZs"]
        alb["Application Load Balancer (HTTPS 443)"]
        nat["NAT gateway(s)"]
      end
      subgraph priv["Private subnets, 2 AZs"]
        orders["ECS Fargate: orders-api (8000)"]
        notify["ECS Fargate: notify-svc (3000)"]
      end
      subgraph dbsub["Database subnets, 2 AZs (no internet route)"]
        rds[("RDS MySQL, private, encrypted")]
      end
    end
  end

  user -->|"HTTPS"| dns
  dns --> alb
  alb -->|"/orders"| orders
  alb -->|"/notify"| notify
  orders -->|"3306, TLS"| rds
  orders -.->|"secrets at task start"| sm
  orders -.->|"image pull via NAT"| nat
  notify -.->|"image pull via NAT"| nat
  nat -.-> ecr
  orders -.->|"logs"| cw
  notify -.->|"logs"| cw
  cw -->|"alarms"| sns
  gh -->|"push images, deploy"| ecr
```

Traffic flows internet, ALB (public subnets), tasks (private subnets), database (isolated subnets).
Each hop is allowed only by a security-group-to-security-group rule.

## Environments

Staging and production come from **one codebase**. They differ only in `infra/envs/<env>.tfvars`
and use **separate state files** (`infra/envs/<env>.backend.hcl`).

| Setting | Staging | Production |
| --- | --- | --- |
| VPC CIDR | 10.10.0.0/16 | 10.20.0.0/16 |
| NAT gateways | 1 (cost) | 2, one per AZ (resilience) |
| Tasks per service | 1 (autoscale to 2) | 2 (autoscale to 6) |
| RDS instance | db.t4g.micro, single-AZ | db.t4g.small, Multi-AZ |
| Backup retention | 3 days | 14 days |
| DB deletion protection / final snapshot | off | on |
| ALB deletion protection | off | on |
| Container Insights | off | on |
| Log retention | 14 days | 90 days |

`scripts/tf.sh <env> <command>` always pairs the right backend and variable files, which prevents
planning staging against production state.

## Security

- **No stored cloud credentials.** CI uses GitHub OIDC to assume short-lived roles. Each role trusts exactly
  one repository and one trigger: pull requests can only run a read-only plan, `main` can only push
  images, and the production deploy role can only be assumed after the `production` environment approval.
- **Secrets.** The database password is generated and stored by RDS in Secrets Manager. It is never in code,
  tfvars or Terraform state. ECS injects secrets at task start through the `secrets` block.
- **Network.** Tasks have no public IP. The database sits in subnets with no route to the internet, is not
  publicly accessible, and accepts MySQL only from the orders-api security group. Security group rules
  reference other security groups, never open CIDRs (except the public ALB listeners and outbound HTTPS).
- **Encryption.** TLS 1.2/1.3 at the ALB, HTTP redirected to HTTPS. RDS storage is encrypted and the server
  rejects non-TLS connections (`require_secure_transport`). ECR and the state bucket are encrypted.
- **Least privilege.** Per service: an execution role scoped to its own image, log group and secrets, and an
  empty task role (the apps call no AWS APIs). The deploy roles can only touch their own environment's
  ECS resources and can pass only that environment's task roles.
- **Containers.** Non-root numeric UIDs, multi-stage builds, Linux capabilities dropped, images scanned with
  Trivy and by ECR on push. Tags are immutable.

## Reliability and monitoring

- CloudWatch Logs for both services (`/ecs/<env>/<service>`, JSON lines) with explicit retention.
- Alarms (all notify an SNS topic): per-service 5xx **rate** (3 of 5 minutes above 5%, ignored below
  10 requests/minute), ALB-generated 5xx, per-service high CPU (above 80% for 5 minutes), per-service unhealthy
  targets, RDS CPU and low free storage.
- The 5xx-rate alarm is attached to each ECS service, so a release that spikes errors **rolls back
  automatically**. The deployment circuit breaker also rolls back releases whose tasks never become healthy.
- Deployments keep 100% of capacity healthy while new tasks start, so a release does not reduce capacity.
- **Backups:** automated RDS backups with point-in-time restore. Retention is **14 days in production**: a bad
  migration or silent corruption is usually noticed within days to two weeks, and backup storage up to the
  database size is free. **3 days in staging**, where the data is disposable. Multi-AZ (production) protects
  against an AZ failure but not against bad data, so it complements backups and does not replace them.

## CI/CD

Pipelines are GitHub Actions (the brief accepts it). Each job maps one-to-one onto a Bitbucket Pipelines step.

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | pull request | lint (pre-commit, hadolint, gitleaks, tflint, terraform validate, actionlint), tests, image build with non-root check and Trivy scan, full compose smoke test, `terraform plan` for both environments, release-script tests. One required check, `ci-ok`, gates the merge |
| `deploy.yml` | merge to `main` | build once and push an immutable image tag, run migrations, deploy to staging, smoke test, **manual approval**, deploy the same image to production |
| `rollback.yml` | manual | redeploy the previous image tag (or one you choose) |
| `scheduled-scan.yml` | weekly | rebuild from fresh base images and scan, so new CVEs are found without code changes |

```mermaid
flowchart LR
  pr["Pull request"] --> ci["CI: lint, test, build, scan, compose smoke, terraform plan"]
  ci --> merge["Merge to main (ci-ok required)"]
  merge --> build["Build once, push image tag sha-12"]
  build --> stg["Staging: migrate, deploy, smoke test"]
  stg --> appr{"Manual approval"}
  appr --> prod["Production: same image tag"]
  prod -.-> rb["Rollback workflow: previous tag"]
```

### Image tagging

- Tag format: `sha-` plus the first 12 characters of the commit. `latest` is never pushed or deployed (the release script refuses it).
- ECR tags are **immutable**, so a tag always means the same bytes and every running image traces to one commit.
- Built once, promoted unchanged from staging to production. OCI labels carry the full commit SHA.
- Lifecycle policy: keep the last 30 `sha-` images, expire untagged images after 7 days.

### Rollback

1. **Automatic:** the ECS deployment circuit breaker reverts a release whose tasks never become healthy, and the
   5xx-rate alarm attached to each service reverts a release that spikes errors.
2. **Manual:** Actions, **Rollback**, Run workflow. It resolves the previous tag that still exists in ECR,
   registers a new task definition revision with that image, updates the service, verifies the new revision is
   really running, and smoke tests. It never runs migrations.
3. **Break-glass without GitHub:** `scripts/ecs-release.sh` locally, or the raw CLI steps in [`RUNBOOK.md`](RUNBOOK.md).

An image rollback does not undo a database migration, so migrations must be backward compatible (see the runbook).

### Deploying a release

Open a pull request, wait for `ci-ok`, merge. `deploy.yml` starts by itself. Approve the `production` environment
in the Actions UI when staging is green.

**Demonstration mode:** there is no AWS account behind this repository, so by default the workflows make **no AWS
calls**. Images are built but not pushed, and the release scripts run their real logic on sample data in
`scripts/fixtures/` and print the AWS commands they would run. The approval pause and the rollback flow are real
GitHub behaviour. The AWS code path was tested against a fake `aws` command, never a live account.

To deploy for real, apply the Terraform (see "First-time bring-up"), then set these Actions variables:

- repository: `AWS_DEPLOY_ENABLED=true`, `AWS_REGION`, `AWS_ECR_PUSH_ROLE_ARN`, `AWS_PLAN_ROLE_ARN`, `TF_STATE_BUCKET`
- inside each environment (`staging`, `production`): `AWS_DEPLOY_ROLE_ARN` (that environment's role from the bootstrap
  outputs) and `APP_DOMAIN`

## Validation

Nothing is deployed (no AWS spend). The infrastructure is validated with `terraform validate`, `tflint`, and
an offline `terraform plan` that needs no AWS account. Saved output:

- [`docs/plan-bootstrap.txt`](docs/plan-bootstrap.txt)
- [`docs/plan-staging.txt`](docs/plan-staging.txt)
- [`docs/plan-production.txt`](docs/plan-production.txt)

Regenerate with `OFFLINE=true scripts/tf.sh staging plan`. The account ID shown is the AWS documentation
placeholder `123456789012`.

## First-time bring-up (Terraform)

Prerequisites: an AWS account with admin credentials for the first steps, a public Route 53 hosted zone,
and real values for `domain_name` and `route53_zone_id` in `infra/envs/*.tfvars`.

```bash
# 1. Bootstrap: state bucket, ECR repositories, GitHub OIDC roles (local state, run once)
cd infra/bootstrap
terraform init && terraform apply
export TF_STATE_BUCKET=$(terraform output -raw state_bucket)
cd ../..

# 2. Push a first image of each service (ECS needs an image that exists)
REGION=eu-west-1
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY=$ACCOUNT.dkr.ecr.$REGION.amazonaws.com
TAG=sha-$(git rev-parse --short=12 HEAD)
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $REGISTRY
for s in orders-api notify-svc; do
  docker build --build-arg GIT_SHA=$(git rev-parse HEAD) -t $REGISTRY/eafoods/$s:$TAG apps/$s
  docker push $REGISTRY/eafoods/$s:$TAG
done

# 3. Create the Django secret, then set its value (a task cannot start without a value)
scripts/tf.sh staging apply -target=aws_secretsmanager_secret.django_secret_key
aws secretsmanager put-secret-value \
  --secret-id eafoods-staging/orders-api/django-secret-key \
  --secret-string "$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')"

# 4. Create the full environment (certificate validation can take a few minutes)
scripts/tf.sh staging apply -var initial_image_tag=$TAG
```

After this, releases are deployed by the CI/CD pipeline. Repeat steps 3 and 4 with `production`.

## Trade-offs

| Decision | Chosen | Alternative | Why |
| --- | --- | --- | --- |
| Compute | ECS Fargate | EKS | No cluster to operate. The EKS control plane alone costs about $73/month. |
| Outbound access | NAT gateway | VPC interface endpoints | Simpler. Endpoints cost about the same at this scale and are tighter. |
| Releases | Pipeline owns task definitions, Terraform owns infrastructure | Terraform deploys images | Separate cadences and a much smaller deploy permission set. Cost: images are not in Terraform state. |
| Environments | Separate state and var files | Workspaces | The environment is visible in file names and code review. |
| Health checks | Shallow `/health` for the ALB, deep `/ready` for diagnostics | One deep check | A database blip must not make the ALB kill every task. |
| ALB to tasks | Plain HTTP inside private subnets | End-to-end TLS | No certificates inside containers. A standard pattern. |
| DB password | RDS-managed secret | Own secret plus rotation lambda | No password in code or state. Cost: rotation needs a task restart (see runbook). |
| NAT in staging | 1 gateway | 1 per AZ | Saves about $39/month. An AZ failure would cut staging outbound traffic. |
| Multi-AZ | Production only | Both | Roughly doubles database cost for a disposable environment. |

## What I would add for production (and with more time)

- **Security:** WAF on the ALB, VPC flow logs, GuardDuty, customer-managed KMS keys, a least-privilege database
  user (the app currently uses the master user), end-to-end TLS, a read-only root filesystem, SBOM generation and
  image signing (cosign), stricter outbound access through VPC endpoints, GitHub Actions pinned by commit SHA.
- **Reliability:** cross-region backup copy, blue/green deployments with CodeDeploy, automatic redeploy on database
  password rotation (EventBridge), keeping production-deployed images longer than the ECR lifecycle policy,
  dashboards and SLOs, ALB access logs, composite alarms, paging instead of email, and a rehearsed restore drill.
- **Delivery:** Infracost on pull requests, scheduled `terraform plan` for drift detection, Renovate, a guard so
  approving an old workflow run cannot deploy an older tag, a rollback that remembers the last known good tag,
  integration tests against a real environment, and a multi-account setup with AWS Organizations.
- **Cost:** Graviton (ARM64) images, Fargate Spot and out-of-hours shutdown for staging, Savings Plans.
- **Verification:** a real end-to-end deployment. Alarm-based automatic rollback and strict TLS verification to RDS
  are designed but untested without a live account.

## Estimated monthly cost

Approximate AWS list prices for **eu-west-1**, on-demand, 730 hours per month, low traffic
(under 1M requests and 20 GB through NAT). Treat as an estimate and verify in the
[AWS Pricing Calculator](https://calculator.aws).

| Item | Staging | Production | Assumption |
| --- | --- | --- | --- |
| NAT gateways (with public IPv4) | $39 | $78 | 1 vs 2 gateways |
| Application Load Balancer | $28 | $30 | Public IPv4 on two AZs, few load units |
| Fargate | $21 | $41 | 0.25 vCPU / 0.5 GB per task: 2 vs 4 tasks at baseline |
| RDS MySQL + 20 GB gp3 | $16 | $58 | t4g.micro single-AZ vs t4g.small Multi-AZ |
| Secrets Manager | $1 | $1 | 2 secrets per environment |
| CloudWatch (alarms, logs, Insights) | $3 | $9 | Production adds Container Insights and 90-day retention |
| **Environment total** | **about $108** | **about $217** | |
| Shared (ECR, Route 53 zone, state bucket) | $2 | | |

Both environments together cost about **$330/month**. The NAT gateways are the largest line (36% of
production). If production autoscales to its 12-task maximum, Fargate rises to about $124 and the production
total to about $300. Biggest levers: stop staging outside working hours, use Graviton (about 20% off Fargate),
replace NAT with VPC endpoints, and buy a Savings Plan for steady production load.
