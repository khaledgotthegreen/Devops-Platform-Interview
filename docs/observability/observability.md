# Section 4 – SRE, Observability & Reliability Engineering

## 1. Scope and Objective

The goal of this design is to make the customer **request path observable end-to-end** across the multi-cloud architecture established in Section 3 (Frontend on AWS EKS, Backend API on Azure AKS, and Azure Managed PostgreSQL). 

It establishes end-to-end tracing, metrics collection, structured logging, alerting, and a practical operational response path when customers experience slow or failed requests, reducing Mean Time to Detect (MTTD) and Mean Time to Resolve (MTTR).

### Technical Scope & Goals
* **Observability Framework:** Implementation of OpenTelemetry across multi-cloud infrastructure to achieve distributed tracing.
* **Golden Signals Monitoring:** Collection and analysis of Traffic (Request Rate), Error Rate, Latency (p50/p95/p99), and Saturation.
* **Operational Dashboards:** Tailored dashboard architecture spanning executive management, application performance, and infrastructure health.
* **Reliability Engineering:** Defined incident management, Alertmanager rules, correlation ID propagation, and automated triage workflows.

---

## 2. Assumptions & Technology Boundary

To maintain technical clarity across the architecture:
* **OpenTelemetry** is the instrumentation and telemetry standard for application traces and context propagation.
* **Prometheus-compatible metrics** are used for time-series monitoring and operational alerting.
* **Grafana** is used for unified visualization and dashboarding across all environments.

---

## 3. Implementation Scope: Production Design vs. Runnable Demo

This distinction is deliberate to demonstrate realistic engineering judgment:
* **Proposed Production Architecture:** Full OpenTelemetry Collector deployment, W3C trace propagation, distributed tracing storage (Jaeger/Tempo), and long-term log aggregation (Azure Log Analytics / Loki).
* **Runnable Demonstration:** The smallest useful **runnable demonstration** focused on metric scraping, live Grafana visualization, and Prometheus alert evaluation.

---

## 4. Architecture Flow

```text
                    +----------------------+
                    |       Grafana        |
                    | Dashboards / Alerts  |
                    +----------+-----------+
                               |
                               v
                    +----------------------+
                    |     Prometheus       |
                    |       Metrics        |
                    +----------+-----------+
                               ^
                               |
              +----------------+----------------+
              |                                 |
       +------+-------+                  +------+-------+
       |    AWS EKS   |                  |  Azure AKS   |
       |   Frontend   |                  | Backend API  |
       |              |                  |              |
       | OTel SDK /   |                  | OTel SDK /   |
       | metrics      |                  | metrics      |
       +--------------+                  +------+-------+
                                               |
                                               v
                                        +--------------+
                                        | PostgreSQL   |
                                        +--------------+

        Logs / Traces → Centralized Log / Trace Backend
```

## 5. Component Responsibilities

| Component | Operational Responsibility |
|-----------|---------------------------|
| OpenTelemetry | Provides standardized instrumentation, trace context propagation, and telemetry export. |
| Prometheus | Scrapes, stores, and evaluates time-series metrics and alerting rules. |
| Grafana | Visualizes Golden Signals, service dependencies, and infrastructure saturation. |
| Kubernetes Exporters | Expose node, pod, container, and cluster-level operational telemetry. |

## 6. Telemetry Implementation & The Four Golden Signals

Telemetry is collected via the OpenTelemetry SDK embedded in application microservices and scraped by Prometheus agents running inside EKS and AKS clusters.

### Golden Signals Definition & Metrics

| Signal | Metric / Expression | Type | Target Threshold / Meaning |
|--------|---------------------|------|---------------------------|
| Traffic | `http_requests_total{job="backend-api"}` | Counter | Measures incoming throughput (RPS) by route and HTTP method. |
| Errors | `100 * (sum(rate(http_requests_total{status_code=~"5.."}[5m])) / sum(rate(http_requests_total[5m])))` | Counter Ratio | Calculates server-side 5xx error percentage over a rolling 5-minute window. |
| Latency | `http_request_duration_seconds_bucket` | Histogram | Evaluated at p50, p95, and p99 percentiles to detect backend tail-latency spikes. Measured from customer perspective where possible. |
| Saturation | `container_cpu_usage_seconds_total`<br>`pg_stat_activity_count` | Gauge | Monitors container resource limits, DB connection pool utilization, slow queries, and IOPS. |

### Health Check Probe Handling (`/health` vs. Business Telemetry)

The backend API exposes a dedicated `/health` endpoint for Kubernetes liveness and readiness probes.

**Operational Separation:** High-frequency K8s health probes (pinged every 2–5s per pod) are strictly filtered out of customer Golden Signals.

**Engineering Rationale:** Including probe traffic in application metrics artificially inflates overall request volume, distorts success ratios, and dilutes customer-facing tail-latency spikes.

**Implementation:** OpenTelemetry HTTP instrumentation middleware drops `/health` and `/metrics` paths from latency histograms and error calculations.

## 7. Operational Dashboards

### Dashboard 1: Executive Service Health (Management KPIs)

**Target Audience:** Engineering Leadership, Product Owners, Incident Commanders.

**Key Panels:** SLO Attainment Score (30-day rolling), Error Budget Remaining, Global Traffic & Error Rate, Customer P95 Latency, Active Incidents.

### Dashboard 2: Application Observability (Service & API Layer)

**Target Audience:** Software Engineers, Backend Developers, SREs.

**Key Panels:** Route-level Latency Breakdown (p50/p95/p99), HTTP Status Code Matrix, Requests by Deployment Revision (for release correlation), DB Query Latency & Pool Wait Time, Deep-link to OTel Trace IDs.

### Dashboard 3: Infrastructure Observability (EKS, AKS & PostgreSQL)

**Target Audience:** SREs, System Engineers, Platform Engineers.

**Key Panels:** Node/Pod CPU & Memory Saturation, Pod CFS CPU Throttling, Container Crash Loops (OOMKilled), PostgreSQL Connection Pool Saturation & Disk IOPS.

## 8. Logging Architecture & Context Propagation

### Structured Logging Format

Logs are emitted to stdout as JSON strings for automated collection:

```json
{
  "timestamp": "2026-08-29T17:42:01.104Z",
  "level": "ERROR",
  "service": "backend-api",
  "environment": "production",
  "trace_id": "4bf92f3577b34da6a3ce929d0e0e4736",
  "span_id": "00f067aa0ba902b7",
  "request_id": "req-88319-aks",
  "method": "POST",
  "path": "/api/v1/payments",
  "status_code": 500,
  "duration_ms": 1240.52,
  "error": "DatabaseTimeout",
  "message": "Connection to Azure PostgreSQL timed out during transaction commit"
}
```

### Context Propagation & Correlation IDs

**Specification Standard:** The frontend propagates W3C Trace Context headers (`traceparent`) using OpenTelemetry-compatible instrumentation.

**Correlation Identification:** The `trace_id` is the primary distributed correlation identifier across EKS, AKS, and PostgreSQL. A `request_id` (`X-Request-ID`) may also be retained for application-level support reference.

### Proposed Initial Retention

| Telemetry Type | Hot Storage | Archive / Cold | Operational Purpose |
|----------------|-------------|----------------|---------------------|
| Application Logs | 30 Days (Loki / Log Analytics) | 365 Days (Blob Storage) | Debugging, root-cause analysis, and security auditing. |
| Metrics | 90 Days (Prometheus) | 2 Years (Downsampled) | Capacity planning, trend analysis, and monthly SLO reporting. |
| Distributed Traces | 7 Days (Tempo / Jaeger) | N/A (10% Sampled) | Immediate request path debugging and dependency mapping. |

*Note: Actual retention must be validated against organizational security, compliance, and cost requirements.*

## 9. Alerting Strategy & Incident Escalation

Alerts target symptoms directly impacting users rather than temporary infrastructure noise.

| Alert Name | Severity | Prometheus Logic / PromQL | Window | Operational Escalation Path |
|------------|----------|--------------------------|--------|----------------------------|
| ServiceDown | Critical | `up{job="backend-api"} == 0` | 1 min | Pages On-Call SRE via PagerDuty. Immediate check of AKS ingress & pods. |
| HighErrorRate | Critical | `100 * (sum(rate(http_requests_total{status_code=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))) > 5` | 2 mins | Pages On-Call SRE. Triage deployments, logs by trace_id, and DB pool health. |
| HighLatencyP95 | Warning | `histogram_quantile(0.95, sum(rate(http_request_duration_seconds_bucket[5m])) by (le)) > 0.5` | 5 mins | Slack #alerts-dev. Check CPU throttling, slow DB queries, and dependency latency. |
| DBPoolSaturation | Warning | `(pg_stat_activity_count / pg_settings_max_connections) * 100 > 85` | 5 mins | Slack notification. Inspect backend DB connection leaks and slow-running transactions. |

## 10. SLOs and Error Budgets

**Availability SLO:** 99.9% monthly availability (Error Budget: 43.2 minutes allowable downtime/month).

**Short-Window Availability Alert:** Availability < 99% for 5 minutes (prevents alerting directly at the long-term SLO boundary to reduce noise).

**Latency SLO:** > 95% of backend requests complete in < 500 ms.
- **Warning Alert:** P95 > 500 ms for 5 minutes.
- **Critical Alert:** P95 > 1000 ms for 5 minutes.

## 11. Incident Response Playbook & Triage Flow

Always start with customer impact evidence rather than assuming component failure:

```text
[Alert Triggered: HighLatencyP95]
                │
                ▼
1. Executive Dashboard ──► Validate customer impact & Error Budget burn rate.
                │
                ▼
2. App Dashboard       ──► Identify route & correlate error spike with Deployment Version.
                │
                ▼
3. Trace Correlation   ──► Filter logs by `trace_id` for slow requests (>500ms).
                │
                ├─► Is latency inside application code? ──► Check AKS CPU Throttling.
                └─► Is latency inside DB call? ─────────► Check PostgreSQL lock wait times.
                │
                ▼
4. Remediation Action  ──► Scale AKS replicas, adjust CPU limits, or initiate immediate Rollback.
```

## 12. Observability Coverage Matrix

| Layer | Metrics | Logs | Traces | Health Probes |
|-------|---------|------|--------|---------------|
| EKS Frontend | Yes | Yes | Yes | Yes |
| AKS Backend | Yes | Yes | Yes | Yes |
| PostgreSQL | Yes | Yes* | Yes* | Yes |
| K8s Nodes | Yes | Yes | N/A | Yes |
| Network / Ingress | Yes | Yes | Yes* | Yes* |

*Depending on selected exporter instrumentation.

## 13. Demo Validation Structure

The included `observability-demo/` directory provides a runnable local environment to validate this loop:

```text
observability-demo/
├── app/
│   └── main.py              # Exposes Golden Signals & fault injection endpoints (/api/error, /api/slow)
├── prometheus/
│   ├── prometheus.yml       # Scrape configuration
│   └── alerts.yml           # Alerting rule definitions
├── grafana/
│   └── provisioning/        # Provisioned dashboards (Exec, App, Infra)
└── docker-compose.yml
```
