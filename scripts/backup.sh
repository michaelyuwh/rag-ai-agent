#!/usr/bin/env bash
# =============================================================================
# Backup Docker volumes for Ollama and Open WebUI
# Creates timestamped tar.gz archives in a backups/ directory.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_DIR="${1:-$PROJECT_DIR/backups}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Compose project name (used to find volume names)
COMPOSE_PROJECT=$(basename "$PROJECT_DIR" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]//g')

# Volume names (match docker-compose.yml)
OLLAMA_VOLUME="${COMPOSE_PROJECT}_ollama_data"
WEBUI_VOLUME="${COMPOSE_PROJECT}_open_webui_data"

echo "============================================"
echo "  Backup — Offline RAG Agent"
echo "============================================"
echo "  Backup dir:  $BACKUP_DIR"
echo "  Timestamp:   $TIMESTAMP"
echo ""

mkdir -p "$BACKUP_DIR"

# Check volumes exist
for vol in "$OLLAMA_VOLUME" "$WEBUI_VOLUME"; do
    if ! docker volume inspect "$vol" > /dev/null 2>&1; then
        echo "ERROR: Volume '$vol' not found."
        echo "  Available volumes:"
        docker volume ls --format '  {{.Name}}' | grep -i rag || true
        echo ""
        echo "  If your volume names differ, check: docker volume ls"
        exit 1
    fi
done

# Backup Ollama volume (models)
OLLAMA_BACKUP="$BACKUP_DIR/ollama_${TIMESTAMP}.tar.gz"
echo "Backing up Ollama models → $OLLAMA_BACKUP"
docker run --rm \
    -v "$OLLAMA_VOLUME":/data:ro \
    -v "$BACKUP_DIR":/backup \
    alpine tar czf "/backup/ollama_${TIMESTAMP}.tar.gz" -C /data .
echo "  Done ($(du -h "$OLLAMA_BACKUP" | cut -f1))"
echo ""

# Backup Open WebUI volume (knowledge bases, chat history, uploads)
WEBUI_BACKUP="$BACKUP_DIR/open_webui_${TIMESTAMP}.tar.gz"
echo "Backing up Open WebUI data → $WEBUI_BACKUP"
docker run --rm \
    -v "$WEBUI_VOLUME":/data:ro \
    -v "$BACKUP_DIR":/backup \
    alpine tar czf "/backup/open_webui_${TIMESTAMP}.tar.gz" -C /data .
echo "  Done ($(du -h "$WEBUI_BACKUP" | cut -f1))"
echo ""

# Validate backups
echo "Validating backup integrity..."
for f in "$OLLAMA_BACKUP" "$WEBUI_BACKUP"; do
    if tar tzf "$f" > /dev/null 2>&1; then
        echo "  $(basename "$f"): OK"
    else
        echo "  $(basename "$f"): FAILED — archive may be corrupt"
    fi
done

echo ""
echo "============================================"
echo "  Backup complete!"
echo "  Files: $BACKUP_DIR"
echo "============================================"
