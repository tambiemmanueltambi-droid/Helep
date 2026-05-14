# HELEP Architecture Design Process Document

Student: TAMBI EMMANUEL TAMBI  
Matricule: ICTU20233726  
Course: Software Architecture  
Deliverable: Part G - L4 Design Process Document

## 1. Project Specification

HELEP is an emergency management platform that lets citizens raise SOS incidents, lets dispatch locate and assign an available responder, sends simulated SMS or push notifications, and exposes analytics for police users. The system is designed as a 24-hour capstone exercise, so the implementation focuses on a minimal but traceable architecture rather than a production-sized feature set. The primary users are citizens, responders, police users, and administrators. The business value is faster incident reporting, safer responder coordination, auditable emergency workflows, and a foundation that can be scaled from a local demonstration into a Kubernetes deployment.

## 2. Requirements Analysis

### 2.1 Functional Requirements

| # | Requirement | Implementation Trace |
|---|-------------|----------------------|
| F1 | Citizens, responders, and police users can register and authenticate. | `services/user-service/app/main.py:96`, `services/user-service/app/main.py:108` |
| F2 | Authenticated citizens can maintain emergency contacts. | `services/user-service/app/main.py:126`, `services/user-service/app/main.py:132` |
| F3 | A citizen can trigger an SOS with location, mode, and simulated media. | `services/sos-service/app/main.py:79` |
| F4 | A citizen can cancel an active SOS. | `services/sos-service/app/main.py:103` |
| F5 | Dispatch assigns one available responder to an incident. | `services/dispatch-service/app/main.py:62`, `services/dispatch-service/app/db.py:71` |
| F6 | Dispatch can release a responder when the saga is compensated. | `services/dispatch-service/app/main.py:96` |
| F7 | Notification service sends simulated SMS or push alerts. | `services/notification-service/app/main.py:52` |
| F8 | Analytics service records events and exposes police statistics. | `services/analytics-service/app/main.py:40`, `services/analytics-service/app/main.py:76` |

### 2.2 Non-Functional Requirements

| Quality Attribute | Measurable Acceptance Criterion |
|-------------------|---------------------------------|
| Availability | With two replicas for each FastAPI service, at least one pod remains available during a single pod failure. Kubernetes HPA is configured in `helm/helep/charts/user-service/templates/hpa.yaml:2` and replicated across subcharts. |
| Usability | Each public service exposes predictable JSON APIs, `/healthz`, `/readyz`, and `/metrics`; a smoke test can complete signup and SOS trigger using simple HTTP calls. |
| Confidentiality | JWT secrets are injected through Kubernetes Secrets, as shown in `helm/helep/charts/user-service/templates/secret.yaml:1`; plaintext secrets are not hard-coded into route handlers. |
| Integrity | Passwords are bcrypt-hashed and responder assignment uses an atomic claim to prevent double dispatch: `services/dispatch-service/app/db.py:71`. |
| Reliability | Kafka consumers disable auto-commit and commit only after handler success: `services/dispatch-service/app/events.py:112`, `services/dispatch-service/app/events.py:127`. |
| Scalability | Kafka topics use three partitions and services run behind Kubernetes Deployments, allowing consumer-group scaling. See `k8s/strimzi/topics.yaml:2`. |
| Compatibility | Services are containerized using Python 3.12 slim images and deployed through Helm, which works across conformant Kubernetes clusters. |

### 2.3 Constraints and Architectural Risks

The first constraint is single response at any moment. The risk is double assignment if two dispatch replicas process duplicate or retried events. HELEP addresses this with an assignment primary key and atomic responder update in `services/dispatch-service/app/db.py:71`.

The second constraint is fast notification after an SOS trigger. The risk is high latency if services synchronously call each other. HELEP avoids synchronous fan-out by publishing small Kafka events keyed by `incident_id`.

The third constraint is the 24-hour build budget. The risk is over-engineering. SQLite per service, simulated SMS, and Helm templates keep the scope realistic while still demonstrating the required architectural concepts.

## 3. Architectural Drivers and ASRs

ASR 1: Emergency workflow reliability. SOS events must not be lost silently, and responder assignment must be idempotent. This is architecturally significant because it drives Kafka, manual consumer commits, assignment uniqueness, and the circuit breaker in `services/dispatch-service/app/events.py:59`.

ASR 2: Independent scalability. SOS traffic, notifications, and analytics may grow at different rates. This drives microservices, consumer groups, HPAs, and partitioned topics. For example, analytics consumes every event stream independently from dispatch and notification.

ASR 3: Security and privacy. User identity and emergency data require authenticated access and secret management. This drives JWT usage in `user-service` and `sos-service`, Kubernetes Secret templates, and NetworkPolicy default deny rules in `helm/helep/charts/user-service/templates/networkpolicy.yaml:2`.

## 4. Component Identification

### 4.1 SRS-Listed Components

The SRS implies user management, emergency triggering, incident response, localization, alert management, delivery notification, feedback/review, and analytics/statistics.

### 4.2 Service Decomposition

| SRS Component | HELEP Service | Justification |
|---------------|---------------|---------------|
| User Management | `user-service` | Identity, JWT, credibility, and contacts share the same user data boundary. |
| Emergency Component | `sos-service` | SOS creation and cancellation form the incident write boundary. |
| Incident Report and Response | `sos-service` + `dispatch-service` | Triggering belongs to the citizen workflow; assignment belongs to responder coordination. |
| Localization | `dispatch-service` | Location matching is part of responder selection. |
| Alert Management | `dispatch-service` + `notification-service` | Dispatch decides what alert is needed; notification delivers it. |
| Alert Delivery | `notification-service` | Delivery is simulated but isolated for later SMS/push integration. |
| Feedback and Review | Out of scope | Excluded to keep the 24-hour scope realistic. |
| Analytics and Statistics | `analytics-service` | A separate read model protects operational services from reporting load. |

## 5. Architectural Style Choice and Justification

Microservices plus event-driven messaging are prescribed and are appropriate for HELEP. Emergency workflows have natural boundaries: identity, incident capture, dispatch, notification, and analytics can fail or scale independently. Kafka decouples services so that analytics or notification downtime does not block SOS intake. The style also supports choreography: each service reacts to events it owns instead of a central orchestrator becoming a bottleneck.

Alternative 1: A modular monolith would be simpler to deploy and easier for a small team to debug. However, it would struggle with independent scaling and would couple analytics, dispatch, and notification latency to the same process. It could satisfy the demonstration features, but it would weaken the availability and scalability NFRs.

Alternative 2: A synchronous SOA design with REST calls between services would preserve service boundaries but create request-chain fragility. If notification or analytics is slow, the SOS transaction would wait or fail. That is a poor fit for emergency workflows. Kafka gives at-least-once delivery and retry behavior without blocking the citizen-facing request.

## 6. Architectural Patterns Applied

The build uses a choreographed saga, Pub/Sub, Repository, Strategy, Outbox-lite, Circuit Breaker, CQRS/read model, Bulkhead isolation, API Gateway via Ingress, and default-deny NetworkPolicy. The code-level evidence is expanded in Part H. The new Strategy implementation is `RoundRobinMatcher` in `services/dispatch-service/app/matching.py:58`. The new Circuit Breaker implementation starts at `services/user-service/app/events.py:59` and is replicated across services.

## 7. Architecture Decision Records

### ADR-001: Key Kafka Saga Events by Incident ID

#### Context

HELEP must process all events for one SOS in order, especially trigger, cancel, responder assigned, responder confirmed, and notification sent.

#### Decision

All saga-critical events are published with the `incident_id` as Kafka key where available. Topics are pre-created through Strimzi with three partitions in `k8s/strimzi/topics.yaml:2`.

#### Consequences

Events for one incident remain ordered within one Kafka partition. Multiple incidents can still be processed in parallel. The design depends on handlers being idempotent because Kafka is at-least-once rather than exactly-once.

#### Alternatives Considered

Random partitioning would increase parallelism but risk out-of-order cancellation and assignment. A single partition would preserve order globally but reduce throughput.

### ADR-002: Use SQLite Per Service for the Capstone

#### Context

The exercise must demonstrate service ownership and Kubernetes persistence without requiring a full database cluster.

#### Decision

Each service owns a SQLite database mounted through a PVC. Repository modules such as `services/user-service/app/db.py:13` hide storage details from route handlers.

#### Consequences

The design avoids a shared database anti-pattern and is easy to run locally. The limitation is write concurrency and production durability; a future version should migrate to Postgres per bounded context or a managed database.

#### Alternatives Considered

A shared Postgres instance would simplify deployment but couple schemas. A database per service in Postgres would be more production-ready but heavier for a 24-hour capstone.

### ADR-003: Use an Umbrella Helm Chart with Service Subcharts

#### Context

The submission needs repeatable Kubernetes installation for five similar services, each requiring Deployment, Service, Ingress, ConfigMap, Secret, HPA, PVC, and NetworkPolicy.

#### Decision

Use `helm/helep/Chart.yaml:1` as the umbrella chart and one subchart per service under `helm/helep/charts`.

#### Consequences

The deployment is consistent and one command can install the platform. The cost is repeated YAML templates across subcharts. A future improvement would extract a shared library chart.

#### Alternatives Considered

Separate charts would isolate releases but make the demo harder. Raw manifests would be explicit but less configurable.

## 8. Trade-Offs and Improvement Perspectives

Weak point 1: SQLite with multi-replica pods is acceptable for demonstration but not ideal for production write scaling. The fix is to migrate each service to its own Postgres database or managed SQL service.

Weak point 2: The outbox is "lite" because a database write and Kafka publish are adjacent but not transactionally coupled. A real outbox table and relay worker would guarantee recovery when publish fails after persistence.

Weak point 3: Notification delivery is simulated and has no provider retry policy. A production version should add SMS/push provider adapters, retry queues, dead-letter topics, and delivery status webhooks.

## 9. Diagrams

### 9.1 Service Decomposition

```mermaid
flowchart LR
  Citizen[Citizen] --> User[user-service]
  Citizen --> SOS[sos-service]
  SOS --> Kafka[(Kafka)]
  Kafka --> Dispatch[dispatch-service]
  Dispatch --> Kafka
  Kafka --> Notification[notification-service]
  Kafka --> Analytics[analytics-service]
  Police[Police User] --> Analytics
```

### 9.2 Saga Flow

```mermaid
sequenceDiagram
  participant C as Citizen
  participant S as sos-service
  participant K as Kafka
  participant D as dispatch-service
  participant N as notification-service
  participant A as analytics-service
  C->>S: POST /sos
  S->>K: sos.triggered
  K->>D: consume event
  D->>K: responder.assigned
  K->>N: send simulated alert
  N->>K: notification.sent
  K->>A: update read model
```

### 9.3 Kubernetes Deployment View

```mermaid
flowchart TB
  Ingress[Ingress Controller] --> U[user-service pods]
  Ingress --> S[sos-service pods]
  Ingress --> D[dispatch-service pods]
  Ingress --> N[notification-service pods]
  Ingress --> A[analytics-service pods]
  U --> KU[(PVC user.db)]
  S --> KS[(PVC sos.db)]
  D --> KD[(PVC dispatch.db)]
  N --> KN[(PVC notification.db)]
  A --> KA[(PVC analytics.db)]
  U --> K[(Strimzi Kafka)]
  S --> K
  D --> K
  N --> K
  A --> K
  Prom[Prometheus] --> U
  Prom --> S
  Prom --> D
  Prom --> N
  Prom --> A
  Grafana[Grafana] --> Prom
```

## 10. Submission Checklist

- Completed design document with student name and matricule.
- Completed code tasks: Circuit Breaker and third Strategy.
- Dockerfiles for all five services.
- Helm umbrella chart and service subcharts.
- Kubernetes manifests for service runtime objects.
- Strimzi Kafka and KafkaTopic CRDs.
- Prometheus and Grafana manifests.
- Jenkins declarative CI/CD pipeline in `ci/Jenkinsfile`.
- `design.pdf`, `patterns.pdf`, and demo video still need to be uploaded to the Google Form after recording the cluster demo.
