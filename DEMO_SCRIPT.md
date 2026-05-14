# HELEP Demo Video Script

Student: TAMBI EMMANUEL TAMBI  
Matricule: ICTU20233726

Use this outline when recording the required submission video.

1. Show the repository root and explain the five FastAPI services.
2. Show the completed code tasks:
   - `services/*/app/events.py` contains the CLOSED, OPEN, HALF_OPEN circuit breaker.
   - `services/dispatch-service/app/matching.py` contains `RoundRobinMatcher`.
3. Show Dockerfiles under `services/*/Dockerfile`.
4. Show the Helm umbrella chart under `helm/helep` and one service subchart template set.
5. Show Strimzi resources under `k8s/strimzi` and explain Kafka topics keyed by incident ID.
6. Show monitoring manifests under `k8s/monitoring`.
7. Run or show:
   ```bash
   kubectl get pods -n helep
   kubectl get svc -n helep
   kubectl get kafka,kafkatopic -n helep
   ```
8. Demonstrate the saga:
   ```bash
   curl -X POST http://helep.local/user/signup -H "content-type: application/json" \
     -d '{"phone":"+237600000001","password":"hunter22","role":"citizen"}'
   curl -X POST http://helep.local/sos-api/sos -H "authorization: Bearer <TOKEN>" \
     -H "content-type: application/json" \
     -d '{"lat":4.0500,"lon":9.7700,"mode":"online"}'
   curl http://helep.local/analytics/stats/events
   ```
9. Show Prometheus scraping `/metrics` and Grafana using the Prometheus datasource.
10. End by showing `design.pdf` and `patterns.pdf`.
