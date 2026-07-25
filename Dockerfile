FROM python:3.13-slim AS builder

COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/

ARG DEBIAN_FRONTEND=noninteractive

ENV UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/app/.venv

WORKDIR /app

RUN apt-get update && \
    apt-get install --no-install-recommends -y build-essential && \
    rm -rf /var/lib/apt/lists/*

# Install dependencies first so this layer is reused until the lockfile changes.
COPY starter_code/pyproject.toml starter_code/uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-install-project --no-dev

COPY starter_code/ ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev

RUN find /app/.venv -type d \( -name "__pycache__" -o -name "tests" -o -name "test" -o -name "examples" -o -name "docs" \) -prune -exec rm -rf {} + && \
    find /app/.venv -type f \( -name "*.pyc" -o -name "*.pyo" \) -delete

RUN site_packages="/app/.venv/lib/python3.13/site-packages" && \
    mkdir -p /venv-layers/site-packages && \
    for package in \
        pandas \
        onnxruntime \
        numpy numpy.libs \
        ml_dtypes \
        zstandard \
        sqlalchemy \
        langchain_community \
        grpc \
        nemoguardrails \
        pillow.libs PIL \
        tokenizers \
        openai \
        pygments \
        hf_xet \
        aiohttp; \
    do \
        for path in "$site_packages"/$package; do \
            if [ -e "$path" ]; then mv "$path" /venv-layers/site-packages/; fi; \
        done; \
    done

FROM python:3.13-slim AS runtime

ENV PATH="/app/.venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

RUN groupadd --system app && \
    useradd --system --gid app --home-dir /app --shell /usr/sbin/nologin app && \
    chown app:app /app

COPY --from=builder --chown=app:app /app/.venv /app/.venv
COPY --from=builder --chown=app:app /venv-layers/site-packages/pandas /app/.venv/lib/python3.13/site-packages/pandas
COPY --from=builder --chown=app:app /venv-layers/site-packages/onnxruntime /app/.venv/lib/python3.13/site-packages/onnxruntime
COPY --from=builder --chown=app:app /venv-layers/site-packages/numpy /app/.venv/lib/python3.13/site-packages/numpy
COPY --from=builder --chown=app:app /venv-layers/site-packages/numpy.libs /app/.venv/lib/python3.13/site-packages/numpy.libs
COPY --from=builder --chown=app:app /venv-layers/site-packages/ml_dtypes /app/.venv/lib/python3.13/site-packages/ml_dtypes
COPY --from=builder --chown=app:app /venv-layers/site-packages/zstandard /app/.venv/lib/python3.13/site-packages/zstandard
COPY --from=builder --chown=app:app /venv-layers/site-packages/sqlalchemy /app/.venv/lib/python3.13/site-packages/sqlalchemy
COPY --from=builder --chown=app:app /venv-layers/site-packages/langchain_community /app/.venv/lib/python3.13/site-packages/langchain_community
COPY --from=builder --chown=app:app /venv-layers/site-packages/grpc /app/.venv/lib/python3.13/site-packages/grpc
COPY --from=builder --chown=app:app /venv-layers/site-packages/nemoguardrails /app/.venv/lib/python3.13/site-packages/nemoguardrails
COPY --from=builder --chown=app:app /venv-layers/site-packages/pillow.libs /app/.venv/lib/python3.13/site-packages/pillow.libs
COPY --from=builder --chown=app:app /venv-layers/site-packages/PIL /app/.venv/lib/python3.13/site-packages/PIL
COPY --from=builder --chown=app:app /venv-layers/site-packages/tokenizers /app/.venv/lib/python3.13/site-packages/tokenizers
COPY --from=builder --chown=app:app /venv-layers/site-packages/openai /app/.venv/lib/python3.13/site-packages/openai
COPY --from=builder --chown=app:app /venv-layers/site-packages/pygments /app/.venv/lib/python3.13/site-packages/pygments
COPY --from=builder --chown=app:app /venv-layers/site-packages/hf_xet /app/.venv/lib/python3.13/site-packages/hf_xet
COPY --from=builder --chown=app:app /venv-layers/site-packages/aiohttp /app/.venv/lib/python3.13/site-packages/aiohttp
COPY --from=builder --chown=app:app /app/config /app/config
COPY --from=builder --chown=app:app /app/datasets /app/datasets
COPY --from=builder --chown=app:app /app/main.py /app/main.py

USER app

EXPOSE 8000

CMD ["gunicorn", "--worker-class", "uvicorn.workers.UvicornWorker", "--bind", "0.0.0.0:8000", "--workers", "2", "--preload", "main:app"]
