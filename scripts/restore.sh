#!/usr/bin/env bash
# =============================================================================
# Restore Docker volumes from backup archives
# Usage: bash scripts/restore.sh [backup_dir]
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_DIR="${1:-$PROJECT_DIR/backups}"

# Compose project name
COMPOSE_PROJECT=$(basename "$PROJECT_DIR" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]//g')

OLLAMA_VOLUME="${COMPOSE_PROJECT}_ollama_data"
WEBUI_VOLUME="${COMPOSE_PROJECT}_open_webui_data"

echo "============================================"
echo "  Restore — Offline RAG Agent"
echo "============================================"
echo "  Backup dir: $BACKUP_DIR"
echo ""

if [[ ! -d "$BACKUP_DIR" ]]; then
    echo "ERROR: Backup directory not found: $BACKUP_DIR"
    exit 1
fi

# List available backups
echo "Available Ollama backups:"
ls -1t "$BACKUP_DIR"/ollama_*.tar.gz 2>/dev/null | head -5 || echo "  (none)"
echo ""
echo "Available Open WebUI backups:"
ls -1t "$BACKUP_DIR"/open_webui_*.tar.gz 2>/dev/null | head -5 || echo "  (none)"
echo ""

# Find latest backups
OLLAMA_BACKUP=$(ls -1t "$BACKUP_DIR"/ollama_*.tar.gz 2>/dev/null | head -1 || true)
WEBUI_BACKUP=$(ls -1t "$BACKUP_DIR"/open_webui_*.tar.gz 2>/dev/null | head -1 || true)

if [[ -z "$OLLAMA_BACKUP" ]] && [[ -z "$WEBUI_BACKUP" ]]; then
    echo "ERROR: No backup files found in $BACKUP_DIR"
    exit 1
fi

echo "Will restore from:"
[[ -n "$OLLAMA_BACKUP" ]] && echo "  Ollama:    $(basename "$OLLAMA_BACKUP")"
[[ -n "$WEBUI_BACKUP" ]] && echo "  Open WebUI: $(basename "$WEBUI_BACKUP")"
echo ""

# Confirm
read -rp "WARNING: This will overwrite existing data. Continue? [y/N] " confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    echo "Aborted."
    exit 0
fi

# Stop containers first
echo "Stopping containers..."
docker compose -f "$PROJECT_DIR/docker-compose.yml" down 2>/dev/null || true
echo ""

# Restore Ollama volume
if [[ -n "$OLLAMA_BACKUP" ]]; then
    echo "Restoring Ollama models from $(basename "$OLLAMA_BACKUP")..."
    # Ensure volume exists
    docker volume create "$OLLAMA_VOLUME" > /dev/null 2>&1 || true
    # Clear and restore
    docker run --rm \
        -v "$OLLAMA_VOLUME":/data \
        -v "$BACKUP_DIR":/backup:ro \
        alpine sh -c "rm -rf /data/* && tar xzf /backup/$(basename "$OLLAMA_BACKUP") -C /data"
    echo "  Done"
fi

# Restore Open WebUI volume
if [[ -n "$WEBUI_BACKUP" ]]; then
    echo "Restoring Open WebUI data from $(basename "$WEBUI_BACKUP")..."
    docker volume create "$WEBUI_VOLUME" > /dev/null 2>&1 || true
    docker run --rm \
        -v "$WEBUI_VOLUME":/data \
        -v "$BACKUP_DIR":/backup:ro \
        alpine sh -c "rm -rf /data/* && tar xzf /backup/$(basename "$WEBUI_BACKUP") -C /data"
    echo "  Done"
fi

echo ""
echo "============================================"
echo "  Restore complete!"
echo "  Run 'docker compose up -d' to start."
echo "============================================"
