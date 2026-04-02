# Troubleshooting

## Quick Diagnostics

```bash
# Run automated health checks
make test

# Check container status
make ps

# View real-time logs
make logs
```

---

## Common Issues

### Containers

| Issue | Diagnosis | Solution |
|-------|-----------|----------|
| Containers won't start | `docker compose ps` | Check Docker Desktop is running |
| Open WebUI shows "unhealthy" | `docker compose logs open-webui` | Ollama may still be starting; wait 60s and retry |
| Ollama keeps restarting | `docker compose logs ollama` | Likely out of memory — reduce `OLLAMA_MEM_LIMIT` in `.env` |
| Port 8080 already in use | `lsof -i :8080` (macOS/Linux) | Change `WEBUI_PORT` in `.env` to another port (e.g., 3000) |

### Models

| Issue | Diagnosis | Solution |
|-------|-----------|----------|
| "Model not found" in chat | `docker exec ollama ollama list` | Run `make pull-models` to download models |
| Model pull fails midway | Network timeout | Retry: `docker exec ollama ollama pull <model>` |
| Vision not working | Model doesn't have Vision tag | Vision is auto-configured; verify model is pulled: `docker exec ollama ollama list` |
| Very slow responses | Insufficient RAM/GPU | Use 4-bit quantized model or reduce `OLLAMA_NUM_PARALLEL` to 1 |
| Model loads then crashes | Out of memory | Reduce `OLLAMA_MAX_LOADED_MODELS` to 1, increase `OLLAMA_MEM_LIMIT` |

### RAG / Documents

| Issue | Diagnosis | Solution |
|-------|-----------|----------|
| Uploaded PDF not searchable | Check embedding model is loaded | Run `docker exec ollama ollama list` — verify `nomic-embed-text` is present |
| Images in PDF not extracted | `PDF_EXTRACT_IMAGES` not set | Ensure env var is `True` in `.env` and restart: `docker compose restart` |
| Poor search results | Retrieval not finding relevant chunks | Hybrid search is enabled by default; try more specific queries with keywords |
| "No relevant documents found" | Knowledge Base not selected | Type `#` in chat and select the correct Knowledge Base |
| Large file upload fails | File exceeds max size | Increase `RAG_FILE_MAX_SIZE` in `.env` (default: 500 MB) |

### Network / Access

| Issue | Diagnosis | Solution |
|-------|-----------|----------|
| Can't access http://localhost:8080 | `curl http://localhost:8080/health` | Check container is running and port is correct in `.env` |
| Want to access from another device | Default is localhost only | Bind to `0.0.0.0` in compose or use a reverse proxy |
| Ollama port exposed unexpectedly | `curl http://localhost:11434/` | Check `docker-compose.override.yml` — Ollama should be internal only |

---

## Log Access

```bash
# All containers
docker compose logs -f

# Specific container
docker compose logs -f ollama
docker compose logs -f open-webui

# Last 100 lines
docker compose logs --tail=100 ollama

# Since a specific time
docker compose logs --since="2024-01-01T00:00:00" open-webui
```

---

## Recovery Procedures

### Reset Open WebUI (keep models)

```bash
docker compose down
docker volume rm rag-ai-agent_open_webui_data
docker compose up -d
# Admin account is auto-created on startup (admin@localhost / admin)
```

### Reset Everything

```bash
make clean
# Then re-run setup
python3 setup.py
```

### Restore from Backup

```bash
make restore
docker compose up -d
```

---

## Performance Tuning

### Slow First Response

The first query after startup loads the model into memory (~30-60 seconds). Subsequent queries are fast.

**Warm the cache** after startup:
```bash
docker exec ollama ollama run llama3.2-vision:11b "Hello"
```

### Reduce Memory Usage

In `.env`:
```
OLLAMA_MAX_LOADED_MODELS=1    # Only keep one model in memory
OLLAMA_NUM_PARALLEL=1          # No parallel inference
OLLAMA_MEM_LIMIT=16g           # Lower memory limit
```

### Improve Throughput (64+ GB RAM)

In `.env`:
```
OLLAMA_NUM_PARALLEL=3          # Handle 3 concurrent requests
OLLAMA_MAX_LOADED_MODELS=3     # Keep more models loaded
OLLAMA_MEM_LIMIT=48g           # More memory for Ollama
```

---

## Getting Help

1. Run `make test` and share the output
2. Check logs: `make logs`
3. Verify Docker: `docker info` and `docker compose version`
4. Check system resources: `docker stats`
