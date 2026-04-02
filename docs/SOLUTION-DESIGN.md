# Solution Design

## 1. Overview

The Offline Multimodal RAG Agent is a fully containerized, zero-config system that enables users to upload documents (PDFs, images, text) and query them using natural language — including vision-based analysis of images and charts. It runs 100% offline after initial setup, ensuring full data privacy.

### Design Goals

| Goal | How It's Achieved |
|------|-------------------|
| Zero-config | Admin account, default model, RAG settings, and vision are all pre-configured via environment variables |
| Fully offline | `OFFLINE_MODE=True`, `HF_HUB_OFFLINE=1` — no internet required after setup |
| Data privacy | All processing stays on local hardware; Ollama is not exposed to host network |
| Multimodal | `llama3.2-vision:11b` handles both text and image understanding |
| Production-hardened | Memory limits, health checks, logging, security options, restart policies |

---

## 2. Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        Host Machine                             │
│                                                                 │
│  ┌───────────┐    ┌──────────────────────────────────────────┐  │
│  │  Browser   │    │          Docker Engine                   │  │
│  │            │    │                                          │  │
│  │ localhost  │    │  ┌────────────────────────────────────┐  │  │
│  │ :3000/8080 ├────┼─▶│  open-webui (Open WebUI)           │  │  │
│  │            │    │  │  - Web UI + REST API               │  │  │
│  │            │    │  │  - RAG orchestration               │  │  │
│  │            │    │  │  - Knowledge Base management       │  │  │
│  │            │    │  │  - Document chunking + embedding   │  │  │
│  │            │    │  │  - ChromaDB (vector store)         │  │  │
│  └───────────┘    │  │  - Chat history                     │  │  │
│                    │  └──────────┬─────────────────────────┘  │  │
│                    │             │ http://ollama:11434         │  │
│                    │             ▼ (internal Docker network)   │  │
│                    │  ┌────────────────────────────────────┐  │  │
│                    │  │  ollama (Ollama)                    │  │  │
│                    │  │  - LLM inference (llama3.2-vision)  │  │  │
│                    │  │  - Embedding generation             │  │  │
│                    │  │    (nomic-embed-text)               │  │  │
│                    │  │  - Metal / CUDA / CPU acceleration  │  │  │
│                    │  └──────────────────────────────────┘  │  │
│                    │                                          │  │
│                    │  Volumes:                                │  │
│                    │  ┌─────────────────┐ ┌───────────────┐  │  │
│                    │  │ open_webui_data │ │ ollama_data   │  │  │
│                    │  │ - ChromaDB      │ │ - Model files │  │  │
│                    │  │ - Uploaded docs  │ │   (8+ GB)     │  │  │
│                    │  │ - Chat history   │ └───────────────┘  │  │
│                    │  │ - User accounts  │                    │  │
│                    │  └─────────────────┘                    │  │
│                    └──────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

### Network Topology

- **rag-net** (Docker bridge network): Internal communication between containers
- Ollama is **not exposed** to the host — only reachable by Open WebUI within Docker
- Only the WebUI port (`WEBUI_PORT`, default 8080) is exposed to the host

---

## 3. Component Details

### 3.1 Ollama — LLM Runtime

| Property | Value |
|----------|-------|
| Image | `ollama/ollama:latest` |
| Role | Text generation, vision inference, embedding generation |
| Port | 11434 (internal only) |
| Health check | `bash -c 'echo > /dev/tcp/localhost/11434'` |
| Volume | `ollama_data` → `/root/.ollama` (model storage) |

**Models:**

| Model | Size | Purpose |
|-------|------|---------|
| `llama3.2-vision:11b` | 7.8 GB | Text + image understanding, main chat model |
| `nomic-embed-text` | 274 MB | Document embedding for RAG vector search |

**Key environment variables:**

| Variable | Default | Purpose |
|----------|---------|---------|
| `OLLAMA_NUM_PARALLEL` | 1–3 (by RAM tier) | Concurrent inference requests |
| `OLLAMA_MAX_LOADED_MODELS` | 2–3 (by RAM tier) | Models kept in memory simultaneously |
| `OLLAMA_KEEP_ALIVE` | 5m | Idle time before unloading model from memory |

### 3.2 Open WebUI — UI + RAG Orchestration

| Property | Value |
|----------|-------|
| Image | `ghcr.io/open-webui/open-webui:main` |
| Role | Web interface, RAG pipeline, Knowledge Base management, user auth |
| Port | 8080 (container) → `WEBUI_PORT` (host) |
| Health check | `curl -sf http://localhost:8080/health` |
| Volume | `open_webui_data` → `/app/backend/data` |

**Embedded components** (bundled inside the Open WebUI container):
- **ChromaDB** — vector database for document embeddings
- **Document processor** — PDF parsing, OCR, image extraction, text chunking
- **Hybrid search engine** — combines vector similarity + BM25 keyword search
- **User/auth system** — accounts, roles, chat history

### 3.3 Docker Volumes

| Volume | Contents | Backup Priority |
|--------|----------|-----------------|
| `ollama_data` | Downloaded model files | Low (can re-pull) |
| `open_webui_data` | Knowledge Bases, chat history, user accounts, ChromaDB | **High** |

---

## 4. Data Flow

### 4.1 General Query (without Knowledge Base)

```
User message
    │
    ▼
Open WebUI ──▶ Ollama (llama3.2-vision:11b) ──▶ Response
```

1. User types a message in the chat
2. Open WebUI sends the message (+ conversation history) to Ollama
3. Ollama generates a response using the LLM
4. Response is streamed back to the browser

### 4.2 RAG Query (with Knowledge Base)

```
User message + "#KnowledgeBase"
    │
    ▼
Open WebUI
    ├──▶ Query Rewriting (LLM generates search queries)
    ├──▶ Hybrid Search (vector + keyword) against ChromaDB
    ├──▶ Top-K chunks retrieved (default: 5)
    ├──▶ Context assembled: system prompt + retrieved chunks + user question
    └──▶ Ollama (llama3.2-vision:11b) ──▶ Response with citations
```

1. User types `#` and selects a Knowledge Base, then asks a question
2. Open WebUI uses the LLM to rewrite the query for optimal retrieval
3. Hybrid search runs against ChromaDB (vector similarity + BM25 keyword)
4. Top-K relevant chunks are retrieved
5. A prompt is assembled: system prompt + retrieved context + user question
6. Ollama generates an answer grounded in the retrieved documents
7. Response includes citations to source documents

### 4.3 Document Upload & Embedding

```
File upload (PDF / image / text)
    │
    ▼
Open WebUI Document Processor
    ├──▶ PDF: text extraction + image extraction (if PDF_EXTRACT_IMAGES=True)
    ├──▶ Images: OCR + caption generation
    ├──▶ Text: chunking (CHUNK_SIZE=1000, CHUNK_OVERLAP=100)
    └──▶ Each chunk ──▶ Ollama (nomic-embed-text) ──▶ ChromaDB
```

1. User uploads a file to a Knowledge Base
2. Document processor extracts text (and images from PDFs)
3. Text is split into overlapping chunks
4. Each chunk is sent to Ollama for embedding via `nomic-embed-text`
5. Embeddings are stored in ChromaDB with metadata (filename, page number, etc.)

### 4.4 Vision Query (Image Analysis)

```
User message + attached image
    │
    ▼
Open WebUI ──▶ Ollama (llama3.2-vision:11b)
                    │
                    ├── Processes image pixels directly
                    ├── Understands text in image (OCR-like)
                    └── Generates response about the image
```

1. User attaches an image (paperclip icon) and asks a question
2. The image is sent directly to `llama3.2-vision:11b`
3. The vision model processes both the image and the text prompt
4. Response describes, analyzes, or extracts information from the image

---

## 5. RAG Pipeline Design

### Chunking Strategy

| Parameter | Value | Rationale |
|-----------|-------|-----------|
| `CHUNK_SIZE` | 1000 characters | Balances context richness vs. retrieval precision |
| `CHUNK_OVERLAP` | 100 characters | Prevents information loss at chunk boundaries |
| `PDF_EXTRACT_IMAGES` | True | Enables image-to-text for visual content in PDFs |

### Retrieval Strategy

| Parameter | Value | Rationale |
|-----------|-------|-----------|
| `ENABLE_RAG_HYBRID_SEARCH` | True | Combines vector (semantic) + keyword (exact match) for better recall |
| `RAG_TOP_K` | 5 | Number of chunks passed to LLM — balances context size vs. relevance |
| `RAG_EMBEDDING_ENGINE` | ollama | Local embedding via Ollama (no external API) |
| `RAG_EMBEDDING_MODEL` | nomic-embed-text | 768-dim embeddings, good quality/speed trade-off |

### Query Generation

| Parameter | Value | Rationale |
|-----------|-------|-----------|
| `ENABLE_RETRIEVAL_QUERY_GENERATION` | True | LLM rewrites user query into optimized search queries |
| `RAG_SYSTEM_CONTEXT` | True | Injects retrieved context into system prompt for grounding |

---

## 6. Security Design

| Control | Implementation |
|---------|----------------|
| Network isolation | Ollama only accessible within Docker network (`rag-net`), not exposed to host |
| No new privileges | `security_opt: no-new-privileges:true` on all containers |
| Offline mode | `OFFLINE_MODE=True` + `HF_HUB_OFFLINE=1` — no outbound connections |
| Signup disabled | `ENABLE_SIGNUP=False` — only pre-configured admin account |
| Community sharing off | `ENABLE_COMMUNITY_SHARING=False` — no data leakage |
| Resource limits | Memory caps on both containers prevent host OOM |
| Log rotation | JSON file driver with configurable max size/count |
| Restart policy | `unless-stopped` — auto-recovery from crashes |

---

## 7. Resource Scaling

The `setup.py` script auto-detects hardware and selects a configuration tier:

| Tier | RAM Range | Ollama Memory | WebUI Memory | Parallel Requests | Models in Memory |
|------|-----------|---------------|--------------|-------------------|------------------|
| Low | < 16 GB | 10 GB | 2 GB | 1 | 1 |
| Medium | 16–32 GB | 20 GB | 4 GB | 1 | 2 |
| High | 32–64 GB | 28 GB | 4 GB | 2 | 2 |
| Ultra | 64+ GB | 48 GB | 8 GB | 3 | 3 |

### GPU Acceleration

| GPU Type | How It's Used | Config |
|----------|---------------|--------|
| Apple Silicon | Metal acceleration (automatic via Ollama) | No extra config needed |
| NVIDIA | CUDA via nvidia-container-toolkit | `docker-compose.gpu-nvidia.yml` overlay |
| None | CPU-only inference | Default (slower but functional) |

---

## 8. Design Decisions

| Decision | Rationale |
|----------|-----------|
| Open WebUI over custom UI | Mature RAG pipeline, Knowledge Base management, auth, chat history — avoids reinventing |
| Ollama over vLLM/TGI | Simple container, multi-platform GPU support (Metal + CUDA), built-in model management |
| ChromaDB (embedded) | Bundled in Open WebUI — zero extra containers, good enough for single-user/small-team |
| `llama3.2-vision:11b` | Best offline vision model (at 11B size) that fits in 32GB+ RAM |
| `nomic-embed-text` | Small (274MB), fast, good quality embeddings — runs alongside LLM without competing for memory |
| Hybrid search | Vector-only search misses exact keyword matches; keyword-only misses semantic relations — combining both gives best results |
| Zero-config via env vars | Eliminates manual admin panel setup — Docker start → login → ready |
| `setup.py` auto-detection | Single script handles macOS/Linux/Windows, Apple Silicon/NVIDIA/CPU, all RAM tiers |

---

## 9. Limitations & Future Considerations

| Limitation | Mitigation |
|------------|------------|
| Single-node only | Adequate for individual/small-team use; horizontal scaling would require Kubernetes |
| ChromaDB embedded | For large-scale (100K+ documents), consider dedicated vector DB (Qdrant, Weaviate) |
| No streaming embeddings | Bulk upload of large document sets may take time; progress is shown in UI |
| Model size vs. quality | 11B vision model is a trade-off; larger models (70B+) would need A100-class GPU |
| No authentication federation | Only local accounts; LDAP/SSO would require Open WebUI enterprise config |
