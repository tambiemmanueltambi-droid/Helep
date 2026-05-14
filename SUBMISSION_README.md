# HELEP Submission Package

Student: TAMBI EMMANUEL TAMBI  
Matricule: ICTU20233726  
Folder name requested: `Palma_HELL`

## Contents

- `services/*/Dockerfile` - container image definitions for all five FastAPI services.
- `helm/helep` - umbrella Helm chart with five service subcharts.
- `k8s/strimzi` - Strimzi Kafka and KafkaTopic resources.
- `k8s/monitoring` - Prometheus and Grafana manifests.
- `ci/Jenkinsfile` - Jenkins declarative pipeline for lint, build, scan, push, deploy, smoke test, and prod approval.
- `design-process-template.md` and `design.pdf` - Part G architecture design document.
- `patterns-template.md` and `patterns.pdf` - Part H patterns-in-code document.
- `DEMO_SCRIPT.md` - suggested recording steps for the required demo video.

## Deployment Order

```bash
kubectl create namespace helep
kubectl apply -n helep -f k8s/strimzi/kafka.yaml
kubectl apply -n helep -f k8s/strimzi/topics.yaml
helm dependency build helm/helep
helm upgrade --install helep helm/helep -n helep
kubectl apply -n helep -f k8s/monitoring/prometheus.yaml
kubectl apply -n helep -f k8s/monitoring/grafana.yaml
```

## Local Smoke Test

```bash
docker compose -f docker-compose.dev.yml up --build
```

Then follow the curl commands in the project README to sign up a citizen, trigger an SOS, and view analytics.
