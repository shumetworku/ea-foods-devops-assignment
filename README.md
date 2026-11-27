# EA Foods – DevOps Engineer Take-Home Assignment

A production-oriented infrastructure and CI/CD implementation for two
microservices using Docker, AWS ECS Fargate, Terraform, and GitHub Actions.

## Services

- orders-api: Python/Django application with MySQL integration.
- notify-svc: Node.js application providing a health endpoint and request logging.

## Technology Stack

- Python / Django
- Node.js
- MySQL
- Docker / Docker Compose
- AWS ECS Fargate
- Amazon ECR
- Amazon RDS
- Application Load Balancer
- AWS Secrets Manager
- Terraform
- GitHub Actions

## Repository Structure

- apps/: Application source code and Dockerfiles.
- infra/: Terraform infrastructure definitions.
- .github/workflows/: CI/CD workflows.
- docs/: Additional technical documentation.
- RUNBOOK.md: Operational and recovery procedures.

## Project Status

Implementation in progress.

## Security

No real credentials, passwords, access keys, or Terraform state files
should be committed to this repository.
