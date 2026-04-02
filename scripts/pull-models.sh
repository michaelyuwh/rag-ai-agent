#!/usr/bin/env bash
# =============================================================================
# Pull AI models into Ollama container
# Reads model names from .env or uses defaults.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$PROJECT_DIR/.env"

# Defaults
OLLAMA_MODEL="llama3.2-vision:11b"
EMBEDDING_MODEL="nomic-embed-text"

# Load from .env if exists
if [[ -f "$ENV_FILE" ]]; then
    while IFS='=' read -r key value; do
        case "$key" in
            OLLAMA_MODEL) OLLAMA_MODEL="$value" ;;
            EMBEDDING_MODEL) EMBEDDING_MODEL="$value" ;;
        esac
    done < <(grep -E '^(OLLAMA_MODEL|EMBEDDING_MODEL)=' "$ENV_FILE" | sed 's/[[:space:]]*#.*//')
fi

echo "============================================"
echo "  Pulling AI Models"
echo "============================================"
echo "  LLM:       $OLLAMA_MODEL"
echo "  Embedding:  $EMBEDDING_MODEL"
echo ""

# Check Ollama container is running
if ! docker inspect --format='{{.State.Running}}' ollama 2>/dev/null | grep -q true; then
    echo "ERROR: Ollama container is not running."
    echo "  Start it first: docker compose up -d"
    exit 1
fi

# Wait for Ollama to be healthy
echo "Waiting for Ollama to be ready..."
MAX_WAIT=120
WAITED=0
while ! docker exec ollama bash -c 'echo > /dev/tcp/localhost/11434' 2>/dev/null; do
    if (( WAITED >= MAX_WAIT )); then
        echo "ERROR: Ollama did not become ready within ${MAX_WAIT}s"
        exit 1
    fi
    sleep 2
    WAITED=$((WAITED + 2))
    printf "."
done
echo " Ready!"
echo ""

# Pull models
echo "Pulling $OLLAMA_MODEL (this may take a while)..."
docker exec ollama ollama pull "$OLLAMA_MODEL"
echo ""

echo "Pulling $EMBEDDING_MODEL..."
docker exec ollama ollama pull "$EMBEDDING_MODEL"
echo ""

# Verify
echo "Verifying installed models..."
docker exec ollama ollama list
echo ""

# Quick smoke test
echo "Running smoke test on embedding model..."
RESULT=$(docker exec ollama ollama run "$EMBEDDING_MODEL" "test" 2>&1 | head -c 200)
if [[ -n "$RESULT" ]]; then
    echo "  Embedding model: OK"
else
    echo "  WARNING: Embedding model did not respond"
fi

echo ""
echo "============================================"
echo "  Model pull complete!"
echo "============================================"
