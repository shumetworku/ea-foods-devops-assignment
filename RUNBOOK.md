# Runbook

Operational procedures for the EA Foods environment: rolling back a bad release and restoring the
database to a point in time. Commands use the AWS CLI v2 and `jq`. Nothing here has been run against a
live AWS account (see README, "Validation"), so rehearse every procedure in **staging** first.

## 0. Setup and names

```bash
export AWS_REGION=eu-west-1
export ENVIRONMENT=staging            # or production
export CLUSTER=eafoods-$ENVIRONMENT
export DB_ID=eafoods-$ENVIRONMENT-mysql
```

| Thing | Name |
| --- | --- |
| ECS cluster | `eafoods-<env>` |
| ECS services | `eafoods-<env>-orders-api`, `eafoods-<env>-notify-svc` |
| Log groups | `/ecs/eafoods-<env>/orders-api`, `/ecs/eafoods-<env>/notify-svc` |
| RDS instance | `eafoods-<env>-mysql` (subnet group `eafoods-<env>-db`, parameter group `eafoods-<env>-mysql84`) |
| Target groups | `eafoods-<env>-orders-api`, `eafoods-<env>-notify-svc` |
| Alarm notifications | SNS topic `eafoods-<env>-alerts` |
| Image tags | `sha-<first 12 characters of the commit>`, immutable, in ECR `eafoods/<service>` |

You need credentials that can use ECS, RDS, CloudWatch Logs and Secrets Manager in the account.

## 1. Alarm triage

| Alarm | First actions |
| --- | --- |
| `<service>-5xx-rate` | Was there a deployment in the last 30 minutes? If yes, roll back (section 2). If not, read the errors: `aws logs tail /ecs/$CLUSTER/<service> --since 30m --filter-pattern '{ $.level = "ERROR" }'` |
| `alb-5xx` | The load balancer itself is failing. Check the targets: `aws elbv2 describe-target-health --target-group-arn $(aws elbv2 describe-target-groups --names $CLUSTER-orders-api --query 'TargetGroups[0].TargetGroupArn' --output text)` |
| `<service>-unhealthy-targets` | Recent deployment? Roll back. Otherwise read the service events: `aws ecs describe-services --cluster $CLUSTER --services $CLUSTER-<service> --query 'services[0].events[:5].message'` |
| `<service>-cpu-high` | Autoscaling targets 60 percent and normally acts first. Check `max_capacity` in `infra/envs/<env>.tfvars` and look for a traffic spike or a regression |
| `rds-cpu-high` | Read the slow query log: `aws logs tail /aws/rds/instance/$DB_ID/slowquery --since 1h` |
| `rds-low-storage` | Storage autoscaling is blocked (ceiling reached). Raise `db_max_allocated_storage` and apply with Terraform |

Test the notification path without breaking anything:
`aws cloudwatch set-alarm-state --alarm-name eafoods-staging-orders-api-5xx-rate --state-value ALARM --state-reason drill`

## 2. Roll back a bad release

A rollback redeploys a previous **immutable image tag**. It never runs database migrations.

### 2.1 Did ECS already roll back?

The deployment circuit breaker (tasks never healthy) and the 5xx alarm (errors during a deployment) both
roll back automatically. Check:

```bash
aws ecs describe-services --cluster $CLUSTER --services $CLUSTER-orders-api \
  --query 'services[0].{running:runningCount,desired:desiredCount,deployments:deployments[].{status:status,rollout:rolloutState,taskDef:taskDefinition}}'
```

A deployment with `rollout: FAILED` means ECS already reverted. If the service is still serving errors,
continue below.

### 2.2 Preferred: the Rollback workflow

1. If a production deployment is waiting for approval, **reject it**: Actions, the Deploy run, Review
   deployments, Reject.
2. Actions, **Rollback**, **Run workflow**. Choose the environment and the service. Leave the image tag empty
   to go back to the previous tag, or enter a tag such as `sha-0123456789ab`.
3. Approve the environment if asked. The workflow resolves the previous tag that still exists in ECR, registers
   a new task definition revision with that image, updates the service, waits until it is stable, verifies the
   new revision is running, and smoke tests.
4. Rolling back twice in a row without a tag can land on the bad release, because the previous tag of a
   rolled-back service is the bad one. In that case, enter the last known good tag explicitly.

Roll back both services if both were part of the release (run the workflow once per service).

### 2.3 Break-glass: GitHub Actions is unavailable

Option A: run the same script locally (needs `jq` and credentials):

```bash
scripts/ecs-release.sh $ENVIRONMENT orders-api sha-<good-tag>
```

Option B: point the service at an older task definition revision directly:

```bash
SERVICE=$CLUSTER-orders-api
aws ecs list-task-definitions --family-prefix $SERVICE --sort DESC --max-items 8 --query taskDefinitionArns
```

Ignore entries ending in `-migrate:<n>`. Find the image of a candidate revision:

```bash
aws ecs describe-task-definition --task-definition <arn> \
  --query 'taskDefinition.containerDefinitions[0].image'
aws ecs update-service --cluster $CLUSTER --service $SERVICE --task-definition <arn>
aws ecs wait services-stable --cluster $CLUSTER --services $SERVICE
```

Old revisions stay active, so they are always available as rollback targets.

### 2.4 Verify

```bash
scripts/smoke-test.sh https://<the environment's domain>
aws ecs describe-services --cluster $CLUSTER --services $CLUSTER-orders-api \
  --query 'services[0].[taskDefinition,runningCount,desiredCount]'
```

The alarms should return to OK within about 10 minutes.

### 2.5 Did the bad release change the database?

An image rollback does not undo a migration. Check whether the release ran one:

```bash
aws logs tail /ecs/$CLUSTER/orders-api --log-stream-name-prefix migrate --since 3h
```

Migrations must be backward compatible (add first, remove later), so the previous version keeps working
against the new schema. If a destructive migration shipped and data was lost, use section 3.

### 2.6 After the incident

Record the bad tag and the tag rolled back to, keep the logs, and fix forward in a new pull request.

## 3. Restore the database to a point in time

RDS keeps automated backups and transaction logs: **14 days in production, 3 days in staging**. A restore
creates a **new** instance and never overwrites the existing one.

Use this for bad data or a destructive migration. Multi-AZ does not help here, because a bad write is
replicated instantly. If only a few rows are needed, restore, export just those rows from the restored
instance, and delete the restore. No cut-over is needed.

### 3.1 Choose the restore time

```bash
aws rds describe-db-instances --db-instance-identifier $DB_ID \
  --query 'DBInstances[0].{status:DBInstanceStatus,latestRestorable:LatestRestorableTime,retentionDays:BackupRetentionPeriod,class:DBInstanceClass}'
export RESTORE_TIME=2026-11-29T10:15:00Z     # UTC, just before the bad change
```

### 3.2 Restore into a new instance

The restore does not copy the network, parameter group or security group settings, so pass them explicitly.

```bash
RDS_SG=$(aws ec2 describe-security-groups --filters Name=group-name,Values=$CLUSTER-rds \
  --query 'SecurityGroups[0].GroupId' --output text)

aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier $DB_ID \
  --target-db-instance-identifier $DB_ID-restore \
  --restore-time "$RESTORE_TIME" \
  --db-subnet-group-name $CLUSTER-db \
  --vpc-security-group-ids "$RDS_SG" \
  --db-parameter-group-name $CLUSTER-mysql84 \
  --no-publicly-accessible \
  --enable-cloudwatch-logs-exports error slowquery

aws rds wait db-instance-available --db-instance-identifier $DB_ID-restore
```

Production only: add `--multi-az` to the restore command (it takes longer). Add `--use-latest-restorable-time`
instead of `--restore-time` to restore to the newest possible moment.

### 3.3 Credentials

The restored instance accepts the master password that existed at the restore time. The application uses the
current RDS-managed secret, which may differ if the password rotated in between. Set the restored instance's
password to the value in the secret the application uses:

```bash
SECRET_ARN=$(aws rds describe-db-instances --db-instance-identifier $DB_ID \
  --query 'DBInstances[0].MasterUserSecret.SecretArn' --output text)
aws rds modify-db-instance --db-instance-identifier $DB_ID-restore --apply-immediately \
  --master-user-password "$(aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" \
      --query SecretString --output text | jq -r .password)"
aws rds wait db-instance-available --db-instance-identifier $DB_ID-restore
```

The password is briefly visible in this machine's process list. Run this only on a trusted admin machine.
Do not delete the old instance yet: its managed secret is deleted with it.

### 3.4 Validate before cutting over

The database has no public access, so check it with a one-off ECS task that targets the restored instance:

```bash
SVC=$CLUSTER-orders-api
NETCFG=$(aws ecs describe-services --cluster $CLUSTER --services $SVC \
  --query 'services[0].networkConfiguration' --output json)
RESTORE_HOST=$(aws rds describe-db-instances --db-instance-identifier $DB_ID-restore \
  --query 'DBInstances[0].Endpoint.Address' --output text)

aws ecs run-task --cluster $CLUSTER --launch-type FARGATE --task-definition $SVC-migrate \
  --network-configuration "$NETCFG" \
  --overrides "{\"containerOverrides\":[{\"name\":\"orders-api\",\"environment\":[{\"name\":\"DB_HOST\",\"value\":\"$RESTORE_HOST\"}],\"command\":[\"python\",\"manage.py\",\"shell\",\"-c\",\"from orders.models import Order; print(Order.objects.count())\"]}]}" \
  --query 'tasks[0].taskArn' --output text

aws logs tail /ecs/$CLUSTER/orders-api --log-stream-name-prefix migrate --since 10m
```

The log shows the row count in the restored database. Compare it with what you expect at `RESTORE_TIME`.

### 3.5 Cut over (rename swap)

The application connects to `eafoods-<env>-mysql.<account hash>.<region>.rds.amazonaws.com`. Swapping names keeps
that address, so nothing in the application changes. Expect a few minutes of downtime.

```bash
aws rds modify-db-instance --db-instance-identifier $DB_ID --new-db-instance-identifier $DB_ID-old --apply-immediately
aws rds wait db-instance-available --db-instance-identifier $DB_ID-old

aws rds modify-db-instance --db-instance-identifier $DB_ID-restore --new-db-instance-identifier $DB_ID --apply-immediately
aws rds wait db-instance-available --db-instance-identifier $DB_ID

aws ecs update-service --cluster $CLUSTER --service $CLUSTER-orders-api --force-new-deployment
```

The forced deployment makes tasks reconnect. Then run the smoke test (section 2.4) and watch the alarms.

### 3.6 Bring Terraform back in line

Terraform still tracks the old instance under this name. Re-adopt the restored one and review the differences:

```bash
export TF_STATE_BUCKET=<state bucket from the bootstrap output>
scripts/tf.sh $ENVIRONMENT state rm module.rds.aws_db_instance.this
scripts/tf.sh $ENVIRONMENT import module.rds.aws_db_instance.this $DB_ID
scripts/tf.sh $ENVIRONMENT plan
```

Expect differences such as backup retention, backup window and the managed password setting. Applying them
makes RDS create a new managed secret and rotate the password, which changes the secret ARN in the task
definition. After the apply, **redeploy the current image tag** (Actions, Deploy, or
`scripts/ecs-release.sh $ENVIRONMENT orders-api <current tag>`) so tasks pick up the new secret reference.

### 3.7 Clean up

Keep `$DB_ID-old` for 24 to 48 hours as a safety net. Then take a final snapshot and delete it:

```bash
aws rds modify-db-instance --db-instance-identifier $DB_ID-old --no-deletion-protection --apply-immediately
aws rds delete-db-instance --db-instance-identifier $DB_ID-old --final-db-snapshot-identifier $DB_ID-old-final
```

## 4. After a database password rotation

RDS rotates the managed password about every 7 days. ECS reads secrets when a task **starts**, so a task that
has run for longer holds the old password and fails on its next new connection.

```bash
aws secretsmanager describe-secret --secret-id "$(aws rds describe-db-instances --db-instance-identifier $DB_ID \
  --query 'DBInstances[0].MasterUserSecret.SecretArn' --output text)" --query LastRotatedDate
aws ecs update-service --cluster $CLUSTER --service $CLUSTER-orders-api --force-new-deployment
aws ecs wait services-stable --cluster $CLUSTER --services $CLUSTER-orders-api
```

Planned improvement: an EventBridge rule on the rotation event that triggers this redeploy automatically.

## 5. Drills (practice in staging)

1. Fire a test alarm (section 1) and confirm the email arrives.
2. Run the Rollback workflow and confirm the service returns to the previous tag.
3. Restore staging to a point in time, validate it (3.4), and delete the restored instance.
4. Deploy a deliberately broken image through the pipeline and watch the circuit breaker revert it.
