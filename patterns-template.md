# HELEP Patterns-in-Code Document

Student: TAMBI EMMANUEL TAMBI  
Matricule: ICTU20233726  
Deliverable: Part H - L3 Patterns-in-Code Document

## Part A - Pre-Implemented Patterns

### A.1 Choreographed Saga

The saga starts when the citizen triggers an SOS in `services/sos-service/app/main.py:79`. The SOS service persists the incident, then publishes `sos.triggered`. Dispatch consumes the event through `services/dispatch-service/app/main.py:52` and assigns a responder in `services/dispatch-service/app/main.py:62`. Notification reacts to `responder.assigned`, `safety.zone.entered`, or offline `sos.triggered` events in `services/notification-service/app/main.py:52`. Analytics consumes every stream in `services/analytics-service/app/main.py:40`.

The compensation step is cancellation. `services/sos-service/app/main.py:103` publishes `sos.cancelled`; `services/dispatch-service/app/main.py:96` releases the assignment and emits `responder.confirmed` with status `RELEASED`. The rolled-back state is the busy responder flag and the assignment status.

### A.2 Pub/Sub via Apache Kafka

Each service uses the shared Kafka helper pattern. The producer and consumer are built with `aiokafka`, visible in `services/dispatch-service/app/events.py:20`. Consumers use explicit consumer groups and disable auto-commit in `services/dispatch-service/app/events.py:112`. The important reliability rule is that the consumer commits only after the handler succeeds, shown in `services/dispatch-service/app/events.py:127`. If processing fails, the offset is not committed and Kafka can redeliver the message, giving at-least-once delivery.

Partition keying matters because all saga events for one SOS should be ordered. The implementation publishes saga events using `key=iid` in `services/sos-service/app/main.py:93`, and Strimzi topics are pre-created in `k8s/strimzi/topics.yaml:2` with three partitions.

### A.3 Repository

Each service hides SQLite behind an `app/db.py` module. The connection boundary starts in `services/user-service/app/db.py:13`, and schema creation begins at `services/user-service/app/db.py:27`. Route handlers call repository functions such as `find_by_id` in `services/user-service/app/db.py:59` instead of writing SQL directly.

This matters because direct SQLite calls in route handlers would mix HTTP concerns, persistence, migrations, and transaction handling. The repository pattern keeps changes to storage local and makes the architecture easier to explain and test.

### A.4 Strategy

Responder matching is implemented with the Strategy pattern in `services/dispatch-service/app/matching.py`. `NearestMatcher` chooses the closest responder, `CredibilityWeightedMatcher` balances distance and credibility, and the selected strategy is chosen through the `MATCHER` environment variable in `services/dispatch-service/app/matching.py:73`.

I added a third strategy, `RoundRobinMatcher`, in `services/dispatch-service/app/matching.py:58`. It rotates through the currently free responders to distribute work more evenly. It is activated by setting `MATCHER=round_robin`, which is configured in the Helm values at `helm/helep/values.yaml:44`.

### A.5 Outbox-Lite

The SOS trigger handler persists the incident and then publishes the event in the same async route block: `services/sos-service/app/main.py:88` and `services/sos-service/app/main.py:89`. This is called Outbox-lite because the business write and message publish are close together and easy to reason about, but they are not one durable atomic transaction.

A real outbox would add an `outbox_events` table, write the business row and outbox row in one database transaction, and let a relay worker publish to Kafka with retry and dead-letter handling. The trade-off is more code and operational complexity.

### A.6 Circuit Breaker

The completed circuit breaker is implemented in every service's `events.py`. In `services/user-service/app/events.py:59`, the breaker starts with a fail threshold and reset timeout. `allow()` in `services/user-service/app/events.py:67` implements CLOSED, OPEN, and HALF_OPEN behavior. `record_success()` in `services/user-service/app/events.py:79` closes the circuit after a successful trial. `record_failure()` in `services/user-service/app/events.py:84` opens the circuit after repeated failures or a failed half-open trial.

Transitions:

- CLOSED -> OPEN when failures reach the configured threshold.
- OPEN -> HALF_OPEN when `reset_after_s` has elapsed.
- HALF_OPEN -> CLOSED when the next publish succeeds.
- HALF_OPEN -> OPEN when the trial publish fails.

The publish path checks the breaker before sending Kafka messages in `services/user-service/app/events.py:91`.

## Part B - Patterns Added

### B.1 CQRS / Separate Read Model

Pattern location: `services/analytics-service/app/main.py:40` and `services/analytics-service/app/db.py:27`.

HELEP writes operational incident and assignment data in the source services, but analytics builds its own read model from events. The police-facing endpoints read from analytics tables through `services/analytics-service/app/main.py:76`, `services/analytics-service/app/main.py:81`, and `services/analytics-service/app/main.py:86`. This separates command processing from reporting queries.

Problem solved: analytics queries and heatmap statistics do not slow down SOS intake or dispatch assignment.

Trade-off: the analytics view is eventually consistent. A direct query against operational tables would be fresher but would couple service databases.

### B.2 Bulkhead Isolation

Pattern location: Kafka consumer group names in `services/dispatch-service/app/main.py:32`, `services/notification-service/app/main.py:23`, and `services/analytics-service/app/main.py:22`.

Each service has its own consumer group, so failure or backlog in analytics does not block dispatch or notification. This is a bulkhead because each service gets an isolated consumption lane over the same Kafka topics.

Problem solved: one slow service cannot consume all processing capacity or force every workflow to fail.

Trade-off: each group receives its own copy of events, so Kafka storage and network use increase compared with a single shared consumer.

### B.3 API Gateway / Ingress

Pattern location: `helm/helep/charts/user-service/templates/ingress.yaml:3`.

Each service subchart exposes an Ingress resource. This gives clients a stable HTTP entry point while keeping service pods internal. The gateway can later add TLS, authentication policies, rate limits, or path rewrites.

Problem solved: users do not need to know internal Kubernetes service names or pod IPs.

Trade-off: the ingress controller becomes another runtime dependency that must be monitored and secured.

## Part C - Anti-Pattern Avoided

HELEP avoids the shared database anti-pattern. Each service has its own repository and database file: for example `services/user-service/app/db.py:13`, `services/sos-service/app/db.py:13`, `services/dispatch-service/app/db.py:13`, `services/notification-service/app/db.py:13`, and `services/analytics-service/app/db.py:13`. Kubernetes reinforces this through a PVC per service, represented by `helm/helep/charts/user-service/templates/pvc.yaml:1` and copied across the service subcharts.

The benefit is clear ownership. A schema change in analytics does not risk breaking dispatch, and responder assignment remains inside the dispatch bounded context.

## Submission Note

The matching strategy and circuit breaker code have been completed. The required infrastructure artifacts are included under `services/*/Dockerfile`, `helm/helep`, `k8s/strimzi`, `k8s/monitoring`, and `.github/workflows/ci-cd.yml`. This document should be exported as `patterns.pdf`.
