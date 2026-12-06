# check=skip=FromPlatformFlagConstDisallowed
# AgentCore Runtime requires linux/arm64. Build locally; push only after the real-AWS go-ahead (infra/README.md).
FROM --platform=linux/arm64 python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1

WORKDIR /app
COPY pyproject.toml ./
COPY src ./src
RUN pip install .

# No secrets in the image: AWS credentials come from the runtime execution role.
RUN useradd --system --uid 10001 --no-create-home agent
USER agent

EXPOSE 8080
CMD ["python", "-m", "opscopilot.app"]
