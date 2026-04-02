#!/usr/bin/env bash
# =============================================================================
# Health check and smoke test for Offline RAG Agent
# Validates: containers, health endpoints, models, and inference.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$PROJECT_DIR/.env"

PASS=0
FAIL=0
WARN=0

# Defaults
OLLAMA_MODEL="llama3.2-vision:11b"
EMBEDDING_MODEL="nomic-embed-text"
WEBUI_PORT="8080"

# Load from .env
if [[ -f "$ENV_FILE" ]]; then
    while IFS='=' read -r key value; do
        case "$key" in
            OLLAMA_MODEL) OLLAMA_MODEL="$value" ;;
            EMBEDDING_MODEL) EMBEDDING_MODEL="$value" ;;
            WEBUI_PORT) WEBUI_PORT="$value" ;;
        esac
    done < <(grep -E '^(OLLAMA_MODEL|EMBEDDING_MODEL|WEBUI_PORT)=' "$ENV_FILE" | sed 's/[[:space:]]*#.*//')
fi

check() {
    local name="$1"
    local result="$2"
    if [[ "$result" == "OK" ]]; then
        echo "  ✓ $name"
        PASS=$((PASS + 1))
    elif [[ "$result" == "WARN" ]]; then
        echo "  ⚠ $name"
        WARN=$((WARN + 1))
    else
        echo "  ✗ $name — $result"
        FAIL=$((FAIL + 1))
    fi
}

echo "============================================"
echo "  Health Check — Offline RAG Agent"
echo "============================================"
echo ""

# 1. Docker running
echo "[Docker]"
if docker info > /dev/null 2>&1; then
    check "Docker daemon" "OK"
else
    check "Docker daemon" "Not running"
    echo ""
    echo "FATAL: Docker is not running. Start Docker Desktop and retry."
    exit 1
fi

# 2. Containers running
echo ""
echo "[Containers]"
for container in ollama open-webui; do
    status=$(docker inspect --format='{{.State.Status}}' "$container" 2>/dev/null || echo "not found")
    if [[ "$status" == "running" ]]; then
        check "$container container" "OK"
    else
        check "$container container" "Status: $status"
    fi
done

# 3. Health endpoints
echo ""
echo "[Health Endpoints]"

# Ollama
if docker exec ollama bash -c 'echo > /dev/tcp/localhost/11434' 2>/dev/null; then
    check "Ollama API (internal)" "OK"
else
    check "Ollama API (internal)" "Not responding"
fi

# Open WebUI
if curl -sf "http://localhost:${WEBUI_PORT}/health" > /dev/null 2>&1; then
    check "Open WebUI (port $WEBUI_PORT)" "OK"
else
    check "Open WebUI (port $WEBUI_PORT)" "Not responding"
fi

# 4. Models
echo ""
echo "[Models]"
MODEL_LIST=$(docker exec ollama ollama list 2>/dev/null || echo "")

if echo "$MODEL_LIST" | grep -q "$OLLAMA_MODEL"; then
    check "LLM model ($OLLAMA_MODEL)" "OK"
else
    check "LLM model ($OLLAMA_MODEL)" "Not installed — run: make pull-models"
fi

if echo "$MODEL_LIST" | grep -q "$EMBEDDING_MODEL"; then
    check "Embedding model ($EMBEDDING_MODEL)" "OK"
else
    check "Embedding model ($EMBEDDING_MODEL)" "Not installed — run: make pull-models"
fi

# 5. Inference smoke test
echo ""
echo "[Inference]"
if echo "$MODEL_LIST" | grep -q "$EMBEDDING_MODEL"; then
    RESPONSE=$(docker exec ollama sh -c "echo 'hello' | ollama run $EMBEDDING_MODEL" 2>&1 | head -c 100)
    if [[ -n "$RESPONSE" ]]; then
        check "Embedding inference" "OK"
    else
        check "Embedding inference" "No response"
    fi
else
    check "Embedding inference" "WARN"
fi

# 6. Network isolation check
echo ""
echo "[Security]"
if curl -sf "http://localhost:11434/" > /dev/null 2>&1; then
    check "Ollama port NOT exposed to host" "Port 11434 is accessible (expected to be internal-only)"
else
    check "Ollama port NOT exposed to host" "OK"
fi

# Summary
echo ""
echo "============================================"
echo "  Results: $PASS passed, $FAIL failed, $WARN warnings"
echo "============================================"

if (( FAIL > 0 )); then
    exit 1
fi
