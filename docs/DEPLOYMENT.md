# Deployment Guide

## Prerequisites

| Requirement | Minimum | Recommended |
|-------------|---------|-------------|
| Docker | v20.10+ (with Compose v2) | Docker Desktop latest |
| Python | 3.8+ (stdlib only, no pip) | 3.10+ |
| RAM | 16 GB | 32 GB+ |
| Disk | 10 GB free | 20 GB+ |
| OS | macOS, Linux, Windows (WSL2) | macOS Apple Silicon or Linux with NVIDIA GPU |

---

## Quick Deploy (Recommended)

```bash
# 1. Clone the repository
git clone <repo-url>
cd rag-ai-agent

# 2. Run auto-detection setup
python3 setup.py

# 3. Done — open browser
open http://localhost:8080
# Login: admin@localhost / admin
```

`setup.py` handles everything: detects your hardware, generates config, starts containers, and pulls AI models.

---

## Step-by-Step Deploy

### Step 1: Clone

```bash
git clone <repo-url>
cd rag-ai-agent
```

### Step 2: Configure

**Option A — Automatic (recommended):**
```bash
python3 setup.py          # Interactive
python3 setup.py --auto   # Non-interactive (accept defaults)
python3 setup.py --dry-run # Preview config without writing
```

**Option B — Manual:**
```bash
cp .env.example .env
# Edit .env with your preferred settings
```

### Step 3: Start Containers

```bash
docker compose up -d
```

For NVIDIA GPU systems (if not using `setup.py`):
```bash
docker compose -f docker-compose.yml -f docker-compose.gpu-nvidia.yml up -d
```

### Step 4: Pull AI Models

```bash
# Wait for Ollama to be healthy
docker compose ps

# Pull models (~8 GB total download)
docker exec ollama ollama pull llama3.2-vision:11b
docker exec ollama ollama pull nomic-embed-text

# Or use the convenience script
make pull-models
```

### Step 5: Verify

```bash
make test
```

Expected output: 9/9 health checks pass (containers, models, API, auth).

### Step 6: Access

Open http://localhost:8080 (or the port in your `.env`)  
Login: `admin@localhost` / `admin`

---

## Docker Images

| Container | Image | Size | Purpose |
|-----------|-------|------|---------|
| ollama | `ollama/ollama:latest` | ~1.2 GB | LLM runtime — runs text and vision models, generates embeddings |
| open-webui | `ghcr.io/open-webui/open-webui:main` | ~2.5 GB | Web UI, RAG pipeline, Knowledge Base management, ChromaDB, auth |

### AI Models (stored in `ollama_data` volume)

| Model | Size | Download | Purpose |
|-------|------|----------|---------|
| `llama3.2-vision:11b` | 7.8 GB | Pulled on first setup | Main chat model — text + image understanding |
| `nomic-embed-text` | 274 MB | Pulled on first setup | Document embedding for vector search |

**Total disk usage:** ~12 GB (images + models)

---

## Docker Volumes

| Volume | Mount Point | Contents |
|--------|-------------|----------|
| `ollama_data` | `/root/.ollama` | Downloaded model files (7.8 GB+) |
| `open_webui_data` | `/app/backend/data` | Knowledge Bases, chat history, ChromaDB, user accounts |

---

## Network

| Network | Type | Purpose |
|---------|------|---------|
| `rag-net` | Docker bridge | Internal communication between Ollama and Open WebUI |

- **Open WebUI** is exposed to the host on `WEBUI_PORT` (default: 8080)
- **Ollama** is NOT exposed to the host — only reachable by Open WebUI within Docker

---

## Platform-Specific Notes

### macOS — Apple Silicon (M1/M2/M3/M4)

- Ollama automatically uses **Metal acceleration** for GPU-like performance
- No additional GPU drivers needed — `setup.py` detects Apple Silicon automatically
- Recommended: 32+ GB unified memory
- Docker Desktop for Mac (Apple Silicon build required)

### macOS — Intel

- CPU-only inference (functional but slower)
- Recommended: 32+ GB RAM

### Linux — NVIDIA GPU

1. Install NVIDIA drivers (v530+)
2. Install NVIDIA Container Toolkit:
   ```bash
   curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | \
     sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
   curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
     sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
     sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
   sudo apt-get update && sudo apt-get install -y nvidia-container-toolkit
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```
3. Verify: `docker run --rm --gpus all nvidia/cuda:12.0-base nvidia-smi`
4. `setup.py` will auto-detect NVIDIA and generate the correct GPU overlay

### Linux — CPU Only

- No special setup; Docker Engine + Compose plugin is sufficient
- Inference will be slower without GPU acceleration

### Windows (WSL2)

1. Install WSL2: `wsl --install` (PowerShell as Admin)
2. Install Docker Desktop for Windows — enable WSL2 backend
3. Clone the repo **inside WSL2** (e.g., `/home/user/rag-ai-agent`), not on `/mnt/c/`
4. Run `setup.py` from the WSL2 shell
5. For model pull on Windows: `powershell -File scripts/pull-models.ps1`

---

## Environment Variables

All variables are defined in `.env.example`. Key ones:

### Models
| Variable | Default | Description |
|----------|---------|-------------|
| `OLLAMA_MODEL` | `llama3.2-vision:11b` | Main LLM for chat and vision |
| `EMBEDDING_MODEL` | `nomic-embed-text` | Embedding model for RAG |

### Performance
| Variable | Default | Description |
|----------|---------|-------------|
| `OLLAMA_NUM_PARALLEL` | 1 | Concurrent inference requests |
| `OLLAMA_MAX_LOADED_MODELS` | 2 | Models kept in memory |
| `OLLAMA_KEEP_ALIVE` | 5m | Idle time before model unload |
| `OLLAMA_MEM_LIMIT` | 24g | Memory cap for Ollama container |
| `WEBUI_MEM_LIMIT` | 4g | Memory cap for WebUI container |

### Admin
| Variable | Default | Description |
|----------|---------|-------------|
| `WEBUI_ADMIN_EMAIL` | `admin@localhost` | Auto-created admin email |
| `WEBUI_ADMIN_PASSWORD` | `admin` | Auto-created admin password |
| `ENABLE_SIGNUP` | `False` | Disable public registration |

### RAG
| Variable | Default | Description |
|----------|---------|-------------|
| `ENABLE_RAG_HYBRID_SEARCH` | `True` | Vector + keyword search |
| `RAG_TOP_K` | 5 | Chunks returned per query |
| `CHUNK_SIZE` | 1000 | Characters per chunk |
| `CHUNK_OVERLAP` | 100 | Overlap between chunks |
| `PDF_EXTRACT_IMAGES` | `True` | Extract images from PDFs |

### Network
| Variable | Default | Description |
|----------|---------|-------------|
| `WEBUI_PORT` | `8080` | Host port for web UI |

---

## Operations

### Start / Stop

```bash
make up          # Start containers
make down        # Stop containers (preserves data)
make restart     # Restart containers
```

### Health Check

```bash
make test        # Run full health check suite
make ps          # Show container status
```

### Logs

```bash
make logs        # All container logs (follow mode)
make logs-ollama # Ollama logs only
make logs-webui  # Open WebUI logs only
```

### Backup / Restore

```bash
make backup      # Creates timestamped .tar.gz in backups/
make restore     # Restore from latest backup
```

### Update

```bash
make update      # Pull latest Docker images and restart
```

### Full Reset

```bash
make clean       # DESTRUCTIVE: removes all containers, volumes, and data
```

---

## Security Considerations

- **Change the default admin password** after first login (Settings → Account)
- Ollama is not exposed outside Docker — no direct LLM access from the network
- `no-new-privileges` is set on all containers
- Consider placing a reverse proxy (nginx, Caddy) in front for HTTPS in production
- For multi-user deployments, set `ENABLE_SIGNUP=True` and configure user roles in the admin panel
