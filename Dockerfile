# ============================================================================
# Stage 1: "builder" -- installs dependencies into a throwaway layer
# ============================================================================

FROM python:3.12-slim AS builder

 #Use the slim Debian-based Python image as a practical balance between image size
# and package compatibility:
#   - Smaller than the full python:3.12 image by excluding unnecessary build tools,
#     documentation, and other Debian packages.
#   - Prefer slim over python:3.12-alpine because Alpine uses musl libc, which can
#     cause some Python dependencies to fall back to source compilation when
#     glibc-compatible prebuilt wheels are unavailable.
#   - Debian slim uses glibc and therefore provides better compatibility with
#     common Python packages while keeping the base image relatively small.
WORKDIR /app

# Create virtual environment
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Isolate the dependency manifest so Docker can reuse the dependency-install
# layer when application code changes. This avoids reinstalling unchanged
# dependencies and significantly reduces CI build time.
COPY app/requirements.txt .

# Avoid storing pip's download cache in the image because those package
# archives are only needed during installation and provide no runtime value.
RUN pip install --no-cache-dir --user -r requirements.txt

# ============================================================================
# Stage 2: "runtime" -- Minimal runtime image containing only what the application needs.
# ============================================================================

FROM python:3.12-slim AS runtime
#   This image comes from Docker Hub (docker.io)

# Create a dedicated non-root user with minimal privileges (USER 10001)
RUN groupadd -g 10001 LeastPrivGroup && \
    useradd -u 10001 -g LeastPrivGroup -s /bin/false LeastPrivUser


# Copy virtual environment from builder stage with non- root ownership
COPY --from=builder --chown=LeastPrivUser:LeastPrivGroup /opt/venv /opt/venv

# Copy application source code with non-root ownership
COPY --chown=appuser:appgroup app/ ./app/

# Ensure the runtime uses the isolated virtual environment and emits logs
# immediately for reliable container/Kubernetes log collection.
ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONUNBUFFERED=1

## Run the application as a non-root user after completing the privileged image
# setup, satisfying the security requirement and following least privilege.
USER 10001

# The assignment requires port 8080 specifically.
EXPOSE 8080

# Provide a container-level health signal so the image can detect application
# failures even when running outside Kubernetes.
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/health')" || exit 1


CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080"]