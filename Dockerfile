# ---- Stage 1: Compile & test C++20 pybind11 engine on Linux x86_64 ----
FROM python:3.12-slim AS cpp-builder

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        cmake \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "pybind11>=2.12,<3.0"

WORKDIR /src
COPY core_cpp/ /src/core_cpp/

RUN PYBIND11_DIR=$(python -c "import pybind11; print(pybind11.get_cmake_dir())") \
    && cmake -S /src/core_cpp -B /build \
        -DCMAKE_BUILD_TYPE=Release \
        -Dpybind11_DIR="${PYBIND11_DIR}" \
    && cmake --build /build --parallel "$(nproc)" \
    && ctest --test-dir /build --output-on-failure \
    && mkdir -p /out \
    && cp /build/pera_routing*.so /build/pera_trip*.so /out/

# ---- Stage 2: Minimal production FastAPI + C++20 runtime ----
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PERA_DB_PATH=/app/var/pera.sqlite3

WORKDIR /app

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

COPY backend/ /app/backend/
COPY storage/ /app/storage/
COPY database/migrations/ /app/database/migrations/
COPY core_cpp/routing_graph.cpp /app/core_cpp/routing_graph.cpp
COPY data/releases/ /app/data/releases/
COPY data/validation/pilot_caribe_2026-11-27/ /app/data/validation/pilot_caribe_2026-11-27/
COPY --from=cpp-builder /out/ /app/.local/routing_build/Release/

RUN groupadd -g 1000 viaclara \
    && useradd -u 1000 -g 1000 -m -s /bin/bash viaclara \
    && mkdir -p /app/var \
    && chown -R viaclara:viaclara /app/var

USER viaclara

EXPOSE 8765

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8765/api/v1/health', timeout=3)"

# Single worker ensures strict atomic parity between the in-memory C++20 snapshot and SQLite WAL.
CMD ["python", "-m", "uvicorn", "backend.app.main:app", "--host", "0.0.0.0", "--port", "8765", "--workers", "1"]
