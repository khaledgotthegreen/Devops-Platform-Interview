# Platform / DevOps Engineer — Interview Exercise

A containerized Python/FastAPI application deployed to Azure Kubernetes Service (AKS),
with infrastructure managed by Terraform and application delivery handled through
Azure DevOps.

---

## Table of Contents

1. [Project Overview](#project-overview)
2. [Quick Start](#quick-start)
3. [Repository Structure](#repository-structure)
4. [Section 1: Platform Engineering](#section-1-platform-engineering)
5. [Section 2: Security Hardening](#section-2-security-hardening)
6. [Terraform Infrastructure](#terraform-infrastructure)
7. [CI/CD Pipelines](#cicd-pipelines)
8. [Design Decisions and Assumptions](#design-decisions-and-assumptions)
9. [Known Limitations](#known-limitations)
10. [Missing Improvements](#missing-improvements)
11. [Deployment Status](#deployment-status)
12. [Assessment Requirements Mapping](#assessment-requirements-mapping)

---

## Project Overview

This project implements the Platform / DevOps Engineer interview exercise.

The solution consists of:

- A Python 3.12 FastAPI application
- A Docker container running the application as a non-root user
- Terraform-managed Azure infrastructure
- Azure Container Registry (ACR) for container images
- Azure Kubernetes Service (AKS) for application deployment
- Kubernetes Deployment and Service manifests
- Azure DevOps CI/CD pipelines
- Dependency / Software Composition Analysis (SCA)
- Container image vulnerability scanning using Trivy
- Workload Identity Federation (OIDC) for Azure authentication

The design intentionally separates infrastructure and application responsibilities:

```text
                         Git Repository
                               |
              +----------------+----------------+
              |                                 |
              v                                 v
       Infrastructure                    Application
          Changes                           Changes
              |                                 |
              v                                 v
      Azure DevOps Infra              Azure DevOps App
          Pipeline                         Pipeline
              |                                 |
              v                                 v
          Terraform                     Test + Scan
              |                                 |
              v                                 v
       Azure Infrastructure             Docker Build
                                               |
                                               v
                                         Trivy Image Scan
                                               |
                                               v
                                              ACR
                                               |
                                               v
                                              AKS
```

---

## Quick Start

### Prerequisites

The following tools are required for local development:

- Python 3.12
- Docker
- kubectl
- Terraform
- Azure CLI

For cloud deployment, the required Azure permissions and Azure DevOps
service connection must also be available.

### Run the Application Locally

From the repository root:

```bash
pip install -r app/requirements.txt
```

Start the FastAPI application:

```bash
python -m app.main
```

The application listens on:

```
http://localhost:8080
```

Verify the health endpoint:

```bash
curl http://localhost:8080/health
```

Expected response:

```json
{
  "status": "ok"
}
```

The `/health` endpoint is intentionally lightweight and is suitable for
container and Kubernetes health checks.

### Run Tests

Install test dependencies:

```bash
pip install pytest httpx flake8
```

Run unit tests:

```bash
pytest tests/ -v
```

Run linting:

```bash
flake8 app tests
```

### Build and Run the Container

Build the image:

```bash
docker build -t platform-interview-app:latest ./app
```

Run the container:

```bash
docker run --rm -p 8080:8080 platform-interview-app:latest
```

Verify:

```bash
curl http://localhost:8080/health
```

---

## Repository Structure

```
Devops-Platform-Interview/
│
├── app/
│   ├── __init__.py
│   ├── main.py
│   └── requirements.txt
│
├── tests/
│   └── test_health.py
│
├── infra/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── netowrking.tf
│   ├── providers.tf
│   ├── versions.tf
│   ├── identities.tf
│   ├── role-assignments.tf
│   └── terraform.tfvars.example
│    
│
├── k8s/
│   ├── deployment.yaml
│   └── service.yaml
│
├── .azuredevops/
│   ├── infra-pipeline.yaml
│   └── app-pipeline.yaml
│
├── Dockerfile
├── .dockerignore
├── .gitignore
└── README.md
├── requirements-dev.txt

---

## Section 1: Platform Engineering

### Part 1 — Containerization

The application is implemented using:

- Python 3.12
- FastAPI
- Uvicorn

The application exposes:

```
GET /health
```

The endpoint is intentionally lightweight and does not depend on external
services.

This makes it appropriate for:

- Docker HEALTHCHECK
- Kubernetes liveness probes
- Kubernetes readiness probes
- CI/CD smoke testing

### Dockerfile Design

The container follows several basic hardening and optimization practices.

**Minimal base image**

The application uses a slim Python base image rather than a full operating
system image.

This reduces the number of packages and components included in the final
container.

**Non-root execution**

The container runs using a dedicated non-root user.

The container therefore does not require root privileges during normal
application execution.

**Layer ordering**

Dependency installation is separated from application source code so that
Docker can reuse dependency layers when application code changes but
dependencies remain unchanged.

**.dockerignore**

A `.dockerignore` file is used to prevent unnecessary files from being
included in the Docker build context.

Examples include:

- `.git`
- `.venv`
- `__pycache__`
- `.pytest_cache`
- `.env`

### Kubernetes Deployment

The application is deployed to AKS using Kubernetes manifests.

The Deployment contains:

```
replicas: 2
```

This provides two application Pods under normal operation.

The Deployment also defines:

- CPU requests
- Memory requests
- CPU limits
- Memory limits
- Liveness probe
- Readiness probe
- Non-root execution
- Disabled privilege escalation
- Dropped Linux capabilities

The application health endpoint is:

```
/health
```

and is used by both Kubernetes probes.

### Kubernetes Health Checks

**Liveness**

The liveness probe determines whether the application is still functioning.

```text
Kubernetes
    |
    | GET /health
    v
Application
    |
    +-- Healthy   -> continue running
    |
    +-- Unhealthy -> restart container
```

**Readiness**

The readiness probe determines whether the Pod should receive traffic.

```text
Kubernetes
    |
    | GET /health
    v
Application
    |
    +-- Healthy   -> Pod receives traffic
    |
    +-- Unhealthy -> Pod removed from Service endpoints
```

This separates "the application is alive" from "the application is currently
ready to receive traffic."

### Kubernetes Service

The Kubernetes Service provides stable networking to the application Pods.

The Service selects the Pods using their application label:

```
app: platform-app
```

The application listens on:

```
8080
```

The Service exposes the application internally through Kubernetes networking.

An Ingress controller is not required for the assessment because the
application requirement is to expose `/health`; public HTTP routing is not
specified as a requirement.

---

## Section 2: Security Hardening

### What Was Hardened and Why

The solution applies security controls at multiple layers.

**1. Non-root Container**

The Docker image runs the application as a dedicated non-root user.

This reduces the impact of a potential application compromise because the
application does not run with root privileges.

Kubernetes additionally enforces non-root execution:

```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 10001
```

**2. Minimal Container Image**

A slim Python base image is used to reduce unnecessary packages and the
potential attack surface.

Only the dependencies required to run the application are included in the
runtime image.

**3. Kubernetes Security Context**

The Kubernetes Deployment additionally disables privilege escalation:

```yaml
allowPrivilegeEscalation: false
```

Linux capabilities are also dropped:

```yaml
capabilities:
  drop:
    - ALL
```

This follows the principle of minimizing privileges available to the
application container.

**4. Resource Limits**

The Deployment defines resource requests and limits:

```yaml
resources:
  requests:
    cpu: "100m"
    memory: "128Mi"

  limits:
    cpu: "500m"
    memory: "512Mi"
```

This prevents a single application container from consuming unlimited
cluster resources and gives Kubernetes information for scheduling.

**5. Dependency / SCA Scan**

The application dependencies are scanned during CI using Trivy.

The pipeline performs a filesystem/dependency scan:

```bash
trivy fs \
  --exit-code 1 \
  --severity HIGH,CRITICAL \
  .
```

The scan is intended to identify known vulnerabilities in application
dependencies and other supported files.

**HIGH / CRITICAL policy**

HIGH and CRITICAL findings cause the pipeline to fail.

This prevents an image from progressing through the pipeline when known
high-severity vulnerabilities are detected.

**6. Container Image Scan**

After the Docker image is built, the exact image that will be pushed to ACR
is scanned using Trivy:

```bash
trivy image \
  --exit-code 1 \
  --severity HIGH,CRITICAL \
  "$IMAGE"
```

The image is pushed to ACR only after the scan succeeds.

Therefore:

```text
Docker Build
     |
     v
Trivy Image Scan
     |
     +---- HIGH/CRITICAL ----> FAIL
     |
     +---- No HIGH/CRITICAL --> Push to ACR
```

This provides a second security layer in addition to dependency scanning.

**7. No Static Azure Credentials**

Azure DevOps authenticates to Azure through a Workload Identity Federation
(OIDC) service connection.

The pipeline does not require a long-lived Azure client secret.

Conceptually:

```text
Azure DevOps
     |
     | OIDC token
     v
Microsoft Entra ID
     |
     | Short-lived Azure access
     v
Azure Resources
```

This reduces the risk associated with storing and rotating long-lived
credentials.

**8. AKS → ACR Authentication**

AKS uses its managed identity to pull images from Azure Container Registry.

The AKS identity receives the:

```
AcrPull
```

role on the ACR.

This avoids storing ACR usernames or passwords inside Kubernetes manifests.

**9. Azure DevOps → ACR**

The Azure DevOps identity receives:

```
AcrPush
```

on the ACR.

This allows the application pipeline to push images without using an ACR
admin username/password.

**10. Azure DevOps → AKS**

The Azure DevOps workload identity is granted the required AKS RBAC permissions
to authenticate and deploy the Kubernetes workload.

### Security Tradeoffs Under the Time Limit

The assessment asks for reasonable hardening rather than a complete enterprise
security platform.

The following controls were intentionally not implemented because they would
add significant complexity relative to the scope of the exercise:

| Control | Reason Not Implemented |
|---|---|
| Image signing | Requires additional signing/key-management infrastructure |
| SBOM generation | Useful for production but not required by the exercise |
| Admission controller | Excessive complexity for this small workload |
| OPA/Gatekeeper | Better suited to a larger multi-team cluster |
| Falco/runtime detection | Outside the scope of the exercise |
| Private AKS/ACR endpoints | Requires additional network infrastructure |
| Kubernetes NetworkPolicies | Not required for the single-application baseline |
| Full IaC security platform | Additional tooling beyond the required scans |

The focus was therefore placed on controls that provide meaningful security
benefits while remaining understandable and maintainable.

### What I Would Still Fix With More Time

The following improvements would be considered for a production implementation:

- Generate and retain an SBOM for every container image.
- Sign container images using Cosign or another trusted signing mechanism.
- Verify image signatures before deployment to AKS.
- Add Terraform security scanning using tools such as Checkov.
- Add Kubernetes manifest scanning.
- Enable Kubernetes NetworkPolicies.
- Enable stronger Pod Security controls.
- Consider `readOnlyRootFilesystem: true` if the application does not require filesystem writes.
- Add automated dependency updates using Dependabot or Renovate.
- Introduce separate environments such as development, staging and production.
- Add deployment approvals and stronger environment protection.
- Move toward private AKS/ACR networking where required by the production security model.

---

## Terraform Infrastructure

Terraform is responsible for provisioning the Azure infrastructure.

The application pipeline does not create or modify infrastructure.

This separation prevents application deployments from accidentally changing
the underlying Azure platform.

### Terraform Flow

```text
Terraform Code
      |
      v
terraform init
      |
      v
terraform validate
      |
      v
terraform plan
      |
      v
terraform apply
      |
      v
Azure Infrastructure
```

### Terraform State

Terraform maintains state describing the infrastructure it manages.

When using the configured Azure backend, Terraform stores the state remotely
rather than relying on a local state file.

```text
Desired configuration
        +
Current Terraform state
        +
Provider/Azure information
        |
        v
     Terraform Plan
        |
        v
Changes required
```

The purpose of the state is to allow Terraform to understand which real Azure
resources correspond to resources defined in the Terraform configuration.

### Main Infrastructure Components

The Terraform configuration provisions the required Azure resources for the
platform, including:

- Resource Group
- Azure Container Registry
- AKS cluster
- Managed identities
- Azure RBAC role assignments
- Supporting infrastructure required by the deployment

Exact resource configuration is contained in:

```
infra/
```

---

## CI/CD Pipelines

There are two logical pipelines.

```text
                 Azure DevOps
                      |
          +-----------+-----------+
          |                       |
          v                       v
   Infrastructure CI       Application CI/CD
          |                       |
       Terraform               Docker
          |                       |
          v                       v
       Azure                  ACR → AKS
```

### Infrastructure Pipeline

The infrastructure pipeline is responsible for Terraform.

It is triggered by changes under:

```
infra/**
```

The flow is:

```text
Validate
   |
   v
Plan
   |
   v
Apply
```

**Validate**

Terraform formatting and configuration validity are checked.

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

**Plan**

Terraform connects to the remote backend and creates a plan.

```bash
terraform init
terraform plan
```

The plan shows what Terraform intends to create, change or destroy.

**Apply**

Apply occurs only after changes are merged to the main branch.

The purpose of this separation is to avoid modifying Azure infrastructure
from pull-request validation.

### Application Pipeline

The application pipeline is triggered by changes under:

```
app/**
tests/**
k8s/**
```

The flow is:

```text
Tests
  |
  v
Flake8
  |
  v
Dependency / SCA Scan
  |
  v
Docker Build
  |
  v
Container Image Scan
  |
  v
Push to ACR
  |
  v
Deploy to AKS
```

**Application Tests**

The pipeline runs the application test suite before building the image.

A failed test stops the pipeline.

**Dependency / SCA Scan**

Trivy performs the dependency/filesystem scan.

HIGH and CRITICAL findings fail the pipeline.

**Docker Build**

The application image is built from the Dockerfile.

The image is tagged using the Azure DevOps build ID:

```
<acr-login-server>/platform-interview-app:<build-id>
```

Using a unique build ID provides traceability between:

```text
Git commit
     |
Azure DevOps build
     |
Docker image
     |
AKS deployment
```

**Container Scan**

The exact image built by the pipeline is scanned before it is pushed.

This is important because the scan is performed against the actual artifact
that will be deployed.

**Push to ACR**

The image is pushed only after:

- Tests pass
- SCA scan passes
- Docker build succeeds
- Container image scan passes

**AKS Deployment**

The application pipeline authenticates to AKS and applies the Kubernetes
manifests.

The image placeholder in the Deployment is replaced with the exact image
generated by the current build.

The resulting deployment therefore references an immutable build-specific
image rather than relying on:

```
latest
```

---

## Design Decisions and Assumptions

**Terraform owns infrastructure**

Terraform is responsible for Azure infrastructure.

The application pipeline should not create infrastructure.

This creates a clear separation:

```text
Terraform
   ↓
Infrastructure

Azure DevOps App Pipeline
   ↓
Application
```

**ACR admin credentials are disabled**

ACR admin credentials are not used.

Instead:

- Azure DevOps → AcrPush
- AKS → AcrPull

This follows the principle of avoiding shared registry credentials.

**OIDC instead of static secrets**

The Azure DevOps pipeline uses Workload Identity Federation.

No long-lived Azure client secret is required by the pipeline.

**Two application replicas**

The Kubernetes Deployment uses:

```
replicas: 2
```

This provides basic workload redundancy.

If one Pod becomes unavailable, Kubernetes attempts to maintain the desired
replica count.

**/health is lightweight**

The health endpoint does not depend on external services.

This prevents a temporary dependency failure from causing Kubernetes to
restart an otherwise healthy application.

**Ingress is not required**

The assessment requires the application to expose:

```
/health
```

It does not require public HTTP ingress.

Therefore the baseline deployment uses a Kubernetes Service without introducing
an unnecessary Ingress controller.

If public HTTP access were required, an Ingress layer could be added later.

---

## Known Limitations

Because this is an interview exercise rather than a full production platform,
the following limitations remain:

- The solution is designed around a single application workload.
- Only two Kubernetes replicas are configured.
- No autoscaling is configured.
- No NetworkPolicies are configured.
- No image signing is implemented.
- No SBOM is generated.
- No admission policy engine is deployed.
- No dedicated staging environment is included.
- Public/private networking requirements depend on the target Azure environment.
- Azure DevOps execution requires appropriate tenant permissions and service connection configuration.

---

## Missing Improvements

Refer to [What I Would Still Fix With More Time](#what-i-would-still-fix-with-more-time) in the Security Hardening section.

---

## Deployment Status

Due to corporate tenant restrictions, live Azure/Azure DevOps provisioning may
not be possible from the development account.

The repository therefore contains the complete implementation and configuration
required for deployment, while live execution depends on administrator-provided
Azure and Azure DevOps access.

| Component | Implementation | Local/Static Validation | Live Deployment |
|---|---|---|---|
| FastAPI application | ✅ | ✅ | Environment dependent |
| Dockerfile | ✅ | ✅ | Environment dependent |
| Kubernetes Deployment | ✅ | YAML reviewed | Environment dependent |
| Kubernetes Service | ✅ | YAML reviewed | Environment dependent |
| Terraform | ✅ | terraform validate | Requires Azure permissions |
| Azure DevOps Infra Pipeline | ✅ | YAML reviewed | Requires Azure DevOps |
| Azure DevOps App Pipeline | ✅ | YAML reviewed | Requires Azure DevOps |
| Trivy SCA scan | ✅ | Pipeline step | Requires pipeline execution |
| Trivy image scan | ✅ | Pipeline step | Requires pipeline execution |
| OIDC authentication | ✅ | Configuration implemented | Requires service connection |
| AKS → ACR | ✅ | RBAC configured in Terraform | Requires Azure |

---

## Assessment Requirements Mapping

### Part 1 — Container

| Requirement | Implementation |
|---|---|
| Application containerized | Dockerfile |
| Minimal base image | Python slim base image |
| Non-root user | Dockerfile non-root user |
| Application HTTP endpoint | GET /health |
| Container health | Docker/Kubernetes health checks |
| Kubernetes deployment | k8s/deployment.yaml |
| Kubernetes Service | k8s/service.yaml |

### Part 1 — Pipeline

| Requirement | Implementation |
|---|---|
| Application CI/CD | Azure DevOps application pipeline |
| Infrastructure CI/CD | Azure DevOps Terraform pipeline |
| Build container | Docker |
| Push image | Azure Container Registry |
| Deploy application | AKS |
| Infrastructure as Code | Terraform |

### Part 2 — Security

| Requirement | Implementation |
|---|---|
| Non-root container | Dockerfile + Kubernetes runAsNonRoot |
| Minimal base image | Slim Python image |
| Dependency/SCA scan | Trivy filesystem/dependency scan |
| Container image scan | Trivy image scan |
| HIGH/CRITICAL handling | Pipeline fails with --exit-code 1 |
| Credential handling | Azure DevOps OIDC / Workload Identity Federation |
| ACR authentication | Azure RBAC |
| AKS image pull | Managed Identity + AcrPull |
| Privilege escalation | Disabled |
| Linux capabilities | Dropped |
| Resource limits | Kubernetes Deployment |
| Security documentation | This README |

---

## Conclusion

The implementation focuses on the requirements of the exercise while avoiding
unnecessary platform complexity.

The core security model is:

```text
                    Source Code
                        |
                        v
                 Dependency Scan
                        |
                        v
                   Docker Build
                        |
                        v
                 Image Scan
                 HIGH/CRITICAL
                    ↓ FAIL
                        |
                        v
                       ACR
                        |
                   AcrPull
                        |
                        v
                       AKS
                        |
             +----------+----------+
             |                     |
           Pod 1                 Pod 2
             |                     |
        Non-root                Non-root
        Resources               Resources
        Readiness               Readiness
        Liveness                Liveness
             |                     |
             +----------+----------+
                        |
                        v
                     Service
```
