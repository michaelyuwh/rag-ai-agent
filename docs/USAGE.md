# User Guide — RAG Agent

## Getting Started

After running `python3 setup.py` (or `make setup`), everything is pre-configured and ready:

1. Open **http://localhost:8080** in your browser (or the port configured in your `.env`)
2. Log in with **`admin@localhost`** / **`admin`**
3. Start chatting — the model, vision, and RAG are all pre-configured

> **Zero-config.** The admin account, default model (`llama3.2-vision:11b`), vision capabilities, RAG settings (hybrid search, embeddings, chunking), and offline mode are all set up automatically. No manual admin panel configuration needed.

### What's Pre-Configured

| Setting | Value |
|---------|-------|
| Default Model | `llama3.2-vision:11b` (vision enabled) |
| Embedding Model | `nomic-embed-text` (via Ollama) |
| Hybrid Search | ON (vector + keyword) |
| PDF Image Extraction | ON |
| Chunk Size / Overlap | 1000 / 100 |
| Max File Size | 500 MB |
| Offline Mode | ON |

---

## Three Ways to Use the RAG Agent

The system supports three primary usage modes — all from the same chat interface:

| Mode | When to Use | How |
|------|-------------|-----|
| **General Query** | Quick questions, brainstorming, general conversations | Just type your question |
| **Think Deeper Query** | Complex analysis, multi-step reasoning, detailed breakdowns | Type your question, then click the **lightbulb 💡** icon or add "think step by step" |
| **Update Data (Knowledge Base)** | Add, update, or query your documents | Use `#` to select a Knowledge Base, or upload files with 📎 |

---

## Mode 1: General Query

For straightforward questions, conversations, and image analysis — no Knowledge Base needed.

### Text Chat

Simply type your question and press Enter. The model responds based on its training knowledge.

**Examples:**
- "What is retrieval-augmented generation?"
- "Write a Python function to parse CSV files"
- "Summarize the key differences between REST and GraphQL"

### Image Analysis

1. Click the **paperclip 📎** icon in the chat input
2. Select an image (PNG, JPG, GIF, WebP)
3. Ask your question about the image

**Examples:**
- Attach a chart → "What trends does this chart show?"
- Attach a screenshot → "Extract all the text from this screenshot"
- Attach a diagram → "Explain this architecture diagram"
- Attach multiple images → "Compare these two designs"

The `llama3.2-vision` model processes image pixels directly — it can read text in images, understand charts, describe visual content, and analyze diagrams.

### Ad-hoc Document Analysis

1. Click 📎 and attach a PDF, DOCX, or text file
2. Ask a question about it

This is useful for quick one-off analysis of documents you don't need to store permanently.

**Supported formats:** PDF, PNG, JPG, JPEG, GIF, WebP, TXT, MD, DOCX

---

## Mode 2: Think Deeper Query

For complex questions that benefit from step-by-step reasoning, use the **Think Deeper** feature. The model will break down the problem, reason through each part, and provide a more thorough answer.

### How to Activate

**Option A — Lightbulb icon:**
1. Type your question in the chat input
2. Click the **💡 (lightbulb)** icon next to the send button
3. The model will show its reasoning process before giving the final answer

**Option B — Prompt-based:**
Add explicit reasoning instructions to your question:
- "Think step by step: What are the security implications of using JWT tokens without refresh?"
- "Analyze in detail: Compare vector databases for a RAG pipeline handling 100K documents"
- "Break this down: How would you design a caching layer for this API?"

### When to Use Think Deeper

| Scenario | Example |
|----------|---------|
| Complex analysis | "Analyze the pros and cons of microservices vs. monolith for our use case" |
| Multi-step problems | "Walk me through how to debug a memory leak in a Python application" |
| Comparative evaluation | "Compare these three approaches to database sharding" |
| Root cause analysis | "Why might this system design fail under high load?" |
| Detailed planning | "Create a migration plan from PostgreSQL to MongoDB" |

### Think Deeper + Knowledge Base

You can combine Think Deeper with RAG retrieval:
1. Type `#` and select a Knowledge Base
2. Ask a complex question
3. Click the 💡 icon

The model will reason step-by-step using your retrieved documents as evidence.

### Think Deeper + Images

Attach an image and use Think Deeper for thorough visual analysis:
- Attach an architecture diagram → 💡 "Identify all potential single points of failure in this design"
- Attach a performance graph → 💡 "Analyze the trends and predict when we'll hit capacity limits"

---

## Mode 3: Update Data (Knowledge Base Management)

Knowledge Bases store your documents permanently for RAG retrieval. Once uploaded, documents are chunked, embedded, and searchable across all future conversations.

### Creating a Knowledge Base

1. Click **Workspace** in the left sidebar
2. Click **Knowledge**
3. Click **+ Create a Knowledge Base**
4. Name it descriptively (e.g., "API Documentation", "Research Papers Q1", "Project Specs")
5. Optionally add a description

### Uploading Documents

**Method A — From Knowledge page:**
1. Open the Knowledge Base from Workspace → Knowledge
2. Drag & drop files into the Knowledge Base, or click **Add File**
3. Files are automatically processed:
   - **PDF**: Text extracted, images extracted (OCR), split into chunks
   - **Images**: Caption generated, stored for retrieval
   - **Text files**: Split into overlapping chunks
   - **DOCX**: Text extracted, split into chunks
4. Each chunk is embedded by `nomic-embed-text` and stored in ChromaDB

**Method B — From chat (quick upload):**
1. In any chat, click 📎 and upload a file
2. The file is analyzed in the current conversation
3. To save it permanently, add it to a Knowledge Base via Method A

### Querying a Knowledge Base

1. Start a new chat (or use an existing one)
2. Type **`#`** in the chat input — a Knowledge Base picker appears
3. Select one or more Knowledge Bases
4. Type your question and press Enter
5. The system will:
   - Rewrite your query for optimal retrieval
   - Search using hybrid vector + keyword matching
   - Retrieve the top 5 most relevant chunks
   - Generate an answer grounded in your documents
   - Include source citations

**Example workflow:**
```
You: #Project-Specs What are the performance requirements for the payment API?
Bot: Based on the project specifications [source: payment-api-spec.pdf, p.12], 
     the performance requirements are:
     1. Response time: < 200ms at p99
     2. Throughput: 1000 TPS sustained
     3. Availability: 99.95% uptime
     [Source: payment-api-spec.pdf, pages 12-14]
```

### Updating an Existing Knowledge Base

1. Go to **Workspace → Knowledge**
2. Open the Knowledge Base you want to update
3. **Add files**: Drag & drop new files — they are immediately chunked, embedded, and searchable
4. **Remove files**: Click the delete icon next to outdated documents — they are removed from the vector store immediately
5. Changes take effect instantly — no restart needed

### Using Multiple Knowledge Bases

- Type `#` in chat and select **multiple** Knowledge Bases
- The retriever searches across all selected bases simultaneously
- Useful for cross-referencing: e.g., select both "Design Docs" and "Meeting Notes"

### Knowledge Base Best Practices

| Practice | Why |
|----------|-----|
| Organize by topic/project | Targeted retrieval is more accurate than searching a huge dump |
| Keep documents under 100 pages | Very large PDFs may produce too many chunks; split if needed |
| Use descriptive KB names | Makes `#` selection faster in chat |
| Remove outdated docs | Stale content can pollute search results |
| Mix document types | PDFs + images + text all work together in the same KB |

---

## Working with Images

The `llama3.2-vision:11b` model provides full image understanding:

| Capability | Example |
|------------|---------|
| **Text extraction** | Read text from screenshots, scanned documents, whiteboards |
| **Chart analysis** | Interpret bar charts, line graphs, pie charts, dashboards |
| **Diagram understanding** | Explain architecture diagrams, flowcharts, ER diagrams |
| **Visual comparison** | Compare two uploaded images side by side |
| **Image + document** | Combine uploaded image with Knowledge Base context |

**Tips:**
- For best results, upload clear, high-resolution images
- You can attach multiple images in one message
- Images in Knowledge Base PDFs are auto-extracted and searchable (when `PDF_EXTRACT_IMAGES=True`)

---

## Tips & Best Practices

1. **First query is slow** — the model loads into memory on first use (~10–30 seconds); subsequent queries are fast
2. **Be specific in RAG queries** — include keywords you expect to appear in your documents
3. **Use `#` for Knowledge Base** — don't just ask about documents; explicitly select the KB
4. **Use Think Deeper for analysis** — the 💡 icon gives much better results for complex questions
5. **Organize Knowledge Bases** — separate KBs by project or topic for better retrieval accuracy
6. **Large PDFs** — split 100+ page PDFs into smaller files for better search accuracy
7. **Change the admin password** — go to Settings → Account after first login
8. **Customize the system prompt** — go to Settings → General to tailor responses for your domain
9. **Conversation context matters** — the model remembers the full conversation, so follow-up questions work naturally
10. **Combine modes** — attach an image + select a KB + use Think Deeper for the most thorough analysis
