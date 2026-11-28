# EA Foods DevOps take-home

Two small services (Django `orders-api`, Node.js `notify-svc`) with containers,
Terraform (AWS ECS Fargate), CI/CD and monitoring. More sections are added as the work progresses.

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
