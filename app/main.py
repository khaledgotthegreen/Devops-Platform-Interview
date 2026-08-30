"""
Minimal FastAPI application for the Platform/DevOps take-home exercise.

Exposes a single /health endpoint used by three different consumers:
  - Docker HEALTHCHECK      (container-level: "is the process alive")
  - Kubernetes probes        (pod-level: readiness + liveness)
  - CI/CD pipeline smoke test (post-deploy validation, after rollout)

Kept deliberately small: this app's entire job in the exercise is to prove
the platform (container, IaC, CI/CD, security, network, observability)
works end to end 
"""
from fastapi import FastAPI
from datetime import datetime, timezone
from zoneinfo import ZoneInfo


# --------------------------------------------------------------------------
# App instance
# --------------------------------------------------------------------------
# Create the FastAPI application instance used to define and serve API endpoints.
# FastAPI provides a lightweight API framework with automatic interactive
# documentation at /docs, plus built-in validation with minimal application code.
app = FastAPI(
    title="Platform-Devops-Exercise",
    version="0.1.0",
)


@app.get("/health")
def health():
    """
    Provide a lightweight health signal for Docker, Kubernetes, and CI/CD.

    The check verifies only that the application can respond.
    It does not check downstream dependencies, preventing temporary dependency
    failures from causing Kubernetes to restart an otherwise healthy process.
    """
    return {
        "status": "ok",
        "timestamp": datetime.now(ZoneInfo("Africa/Cairo")).isoformat(),
    }
