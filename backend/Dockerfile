# Lean CPU-only multi-stage container for ReelStory Studio (FastAPI + Remotion 4 + FFmpeg + Chromium)
# Build from repository root:
#   docker build -f backend/Dockerfile -t reelstory-backend:latest .

FROM node:22-bookworm-slim AS renderer-deps
WORKDIR /app/renderer
COPY renderer/package.json renderer/package-lock.json* ./
RUN if [ -f package-lock.json ]; then npm ci; else npm install; fi
COPY renderer/ ./

FROM python:3.12-slim-bookworm AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DEBIAN_FRONTEND=noninteractive \
    HOST=0.0.0.0 \
    PORT=8000 \
    ENABLE_DEMUCS=false \
    DATA_DIR=/app/backend/data \
    PARKOUR_DIR=/app/assets/parkour \
    RENDERER_DIR=/app/renderer \
    REMOTION_CHROME_EXECUTABLE=/usr/bin/chromium

# Install FFmpeg, Chromium + shared libs required by Remotion headless rendering, and Node 22 runtime
RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    chromium \
    ca-certificates \
    curl \
    fonts-liberation \
    fonts-noto-color-emoji \
    libnss3 \
    libatk1.0-0 \
    libatk-bridge2.0-0 \
    libcups2 \
    libdrm2 \
    libxkbcommon0 \
    libxcomposite1 \
    libxdamage1 \
    libxfixes3 \
    libxrandr2 \
    libgbm1 \
    libasound2 \
    libpango-1.0-0 \
    libcairo2 \
    && rm -rf /var/lib/apt/lists/*

# Copy Node 22 binary + npm from node stage (avoids downloading Node separately)
COPY --from=renderer-deps /usr/local/bin/node /usr/local/bin/node
COPY --from=renderer-deps /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

WORKDIR /app

# Install lean CPU-only Python dependencies (no torch/demucs/qwen-tts)
COPY backend/requirements.txt /app/backend/requirements.txt
RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r /app/backend/requirements.txt

# Copy backend, pre-installed renderer, scripts, and parkour directory
COPY backend/ /app/backend/
COPY --from=renderer-deps /app/renderer /app/renderer
COPY assets/parkour/README.md /app/assets/parkour/README.md
COPY scripts/ /app/scripts/

RUN mkdir -p /app/backend/data/jobs /app/backend/data/outputs /app/assets/parkour

WORKDIR /app/backend
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8000/health || exit 1

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
