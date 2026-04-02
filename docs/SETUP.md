# Detailed Setup Guide

## Prerequisites

### All Platforms

- **Docker Desktop** (v4.0+) or Docker Engine (v20.10+) with Docker Compose v2
  - Download: https://docs.docker.com/get-docker/
- **Python 3.8+** (for `setup.py` — uses stdlib only, no pip install needed)
- **10+ GB free disk space** (for Docker images and AI models)

### macOS

**Apple Silicon (M1/M2/M3/M4):**
- Docker Desktop for Mac (Apple Silicon version)
- Ollama automatically uses **Metal acceleration** for GPU-like performance
- No additional GPU setup needed — `setup.py` detects Apple Silicon automatically
- Recommended: 32+ GB unified memory

**Intel Mac:**
- Docker Desktop for Mac (Intel version)
- CPU-only inference (slower but functional)
- Recommended: 32+ GB RAM

### Linux

**CPU only:**
- Docker Engine + Docker Compose plugin
- No additional setup

**NVIDIA GPU:**
1. Install NVIDIA drivers (version 530+)
2. Install NVIDIA Container Toolkit:
   ```bash
   # Ubuntu/Debian
   curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | \
     sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
   curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
     sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
     sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
   sudo apt-get update
   sudo apt-get install -y nvidia-container-toolkit
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```
3. Verify: `docker run --rm --gpus all nvidia/cuda:12.0-base nvidia-smi`

### Windows (WSL2)

1. Install WSL2: `wsl --install` (PowerShell as Admin)
2. Install Docker Desktop for Windows — enable WSL2 backend
3. Ensure WSL2 Ubuntu has access to Docker: `docker --version` from WSL2 shell

**Important WSL2 notes:**
- Docker volumes are stored in the WSL2 filesystem, not Windows
- For best performance, clone the project inside WSL2 (`/home/user/...`), not `/mnt/c/...`
- `setup.py` detects WSL2 automatically and shows relevant guidance

---

## Setup Steps

### 1. Clone & Enter Project

```bash
git clone <repo-url>
cd rag-ai-agent
```

### 2. Run Auto-Detection Setup

```bash
python3 setup.py
```

This will:
- Detect your OS, GPU, RAM, and Docker version
- Select optimal models and resource limits
- Generate `.env` and `docker-compose.override.yml`
- Optionally start containers and pull models

**Non-interactive mode** (for automation):
```bash
python3 setup.py --auto
```

**Dry run** (see config without writing files):
```bash
python3 setup.py --dry-run
```

### 3. Manual Start (if you skipped auto-start)

```bash
# Start containers
docker compose up -d

# Pull models (first time only, ~7-10 GB download)
make pull-models
# Or on Windows PowerShell:
powershell -File scripts/pull-models.ps1
```

### 4. Verify

```bash
make test
```

### 5. Open Browser

Navigate to http://localhost:8080 (or the port in your `.env`).  
Login: `admin@localhost` / `admin` — the admin account is auto-created.

---

## Manual Configuration

If `setup.py` doesn't suit your needs, copy `.env.example` to `.env` and edit manually:

```bash
cp .env.example .env
# Edit .env with your preferred settings
```

For NVIDIA GPU, use the GPU override directly:
```bash
docker compose -f docker-compose.yml -f docker-compose.gpu-nvidia.yml up -d
```

---

## Updating

```bash
make update         # Pulls latest images and restarts
```

To update models:
```bash
docker exec ollama ollama pull llama3.2-vision:11b
docker exec ollama ollama pull nomic-embed-text
```

---

## Uninstall

```bash
# Stop and remove containers (keeps data)
docker compose down

# Stop, remove containers AND all data (models, knowledge bases, history)
make clean
```
