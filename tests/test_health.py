"""
Tests for the /health endpoint.

Intentionally minimal -- the assignment asks for "a simple test", not a
full suite. The point is that the pipeline actually runs a real assertion
and can fail the build, not that this one test is exhaustive.

Run with: python -m pytest tests/ -v
(Use `python -m pytest`, not bare `pytest`, from the project root -- `-m`
guarantees the project root is on sys.path, which is what lets
`from app.main import app` resolve correctly below.)
"""

from fastapi.testclient import TestClient
# TestClient wraps the app in an in-memory HTTP client -- no real socket,
# no need to actually start uvicorn to run this. It's built on `httpx`,
# which is why httpx is a dependency (see requirements-dev.txt).

from app.main import app

client = TestClient(app)


def test_health_returns_200():
    """/health must return HTTP 200 -- the exact contract that Kubernetes
    probes and the CI smoke test both depend on."""
    response = client.get("/health")
    assert response.status_code == 200


def test_health_returns_expected_shape():
    """Check the response body has the fields we expect, without being so
    strict that a harmless change (e.g. adding a field later) breaks it."""
    body = client.get("/health").json()
    assert body["status"] == "ok"
    assert "timestamp" in body