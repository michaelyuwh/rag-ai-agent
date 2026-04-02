# =============================================================================
# Pull AI models into Ollama container (Windows PowerShell)
# Reads model names from .env or uses defaults.
# =============================================================================
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
$EnvFile = Join-Path $ProjectDir ".env"

# Defaults
$OllamaModel = "llama3.2-vision:11b"
$EmbeddingModel = "nomic-embed-text"

# Load from .env if exists
if (Test-Path $EnvFile) {
    Get-Content $EnvFile | ForEach-Object {
        if ($_ -match '^(OLLAMA_MODEL|EMBEDDING_MODEL)=(.+)$') {
            $value = $Matches[2] -replace '\s*#.*$', ''
            if ($Matches[1] -eq "OLLAMA_MODEL") { $OllamaModel = $value }
            if ($Matches[1] -eq "EMBEDDING_MODEL") { $EmbeddingModel = $value }
        }
    }
}

Write-Host "============================================"
Write-Host "  Pulling AI Models"
Write-Host "============================================"
Write-Host "  LLM:       $OllamaModel"
Write-Host "  Embedding:  $EmbeddingModel"
Write-Host ""

# Check Ollama container is running
$running = docker inspect --format='{{.State.Running}}' ollama 2>$null
if ($running -ne "true") {
    Write-Host "ERROR: Ollama container is not running." -ForegroundColor Red
    Write-Host "  Start it first: docker compose up -d"
    exit 1
}

# Wait for Ollama to be healthy
Write-Host "Waiting for Ollama to be ready..."
$maxWait = 120
$waited = 0
while ($true) {
    try {
        $result = docker exec ollama bash -c 'echo > /dev/tcp/localhost/11434' 2>$null
        if ($LASTEXITCODE -eq 0) { break }
    } catch {}
    if ($waited -ge $maxWait) {
        Write-Host "ERROR: Ollama did not become ready within ${maxWait}s" -ForegroundColor Red
        exit 1
    }
    Start-Sleep -Seconds 2
    $waited += 2
    Write-Host "." -NoNewline
}
Write-Host " Ready!"
Write-Host ""

# Pull models
Write-Host "Pulling $OllamaModel (this may take a while)..."
docker exec ollama ollama pull $OllamaModel
Write-Host ""

Write-Host "Pulling $EmbeddingModel..."
docker exec ollama ollama pull $EmbeddingModel
Write-Host ""

# Verify
Write-Host "Verifying installed models..."
docker exec ollama ollama list
Write-Host ""

Write-Host "============================================"
Write-Host "  Model pull complete!"
Write-Host "============================================"
