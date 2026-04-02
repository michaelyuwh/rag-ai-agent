#!/usr/bin/env python3
"""
Offline Multimodal RAG Agent — Cross-Platform Auto-Detection & Setup Script

Detects OS, GPU, RAM, and Docker version, then generates:
  - .env file with computed configuration
  - docker-compose.override.yml with resource limits and GPU config

Usage:
    python setup.py           # Interactive setup
    python setup.py --auto    # Non-interactive (accept all defaults)
    python setup.py --dry-run # Show what would be generated without writing files
"""

import os
import platform
import shutil
import subprocess
import sys
import json
import argparse
from pathlib import Path

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
PROJECT_DIR = Path(__file__).resolve().parent
ENV_FILE = PROJECT_DIR / ".env"
ENV_EXAMPLE = PROJECT_DIR / ".env.example"
OVERRIDE_FILE = PROJECT_DIR / "docker-compose.override.yml"

MODELS = {
    "llm": "llama3.2-vision:11b",
    "embedding": "nomic-embed-text",
}

# RAM thresholds in GB
RAM_TIERS = {
    "low":    (0,  16),   # < 16 GB  – warn, may be too slow
    "medium": (16, 32),   # 16–32 GB – conservative settings
    "high":   (32, 64),   # 32–64 GB – comfortable
    "ultra":  (64, 9999), # 64+ GB   – unlock parallelism
}

# ---------------------------------------------------------------------------
# Detection helpers
# ---------------------------------------------------------------------------

def detect_os() -> dict:
    """Detect operating system and architecture."""
    system = platform.system()  # Darwin, Linux, Windows
    machine = platform.machine()  # x86_64, arm64, AMD64
    is_apple_silicon = system == "Darwin" and machine == "arm64"
    is_wsl = False
    if system == "Linux":
        try:
            with open("/proc/version", "r") as f:
                content = f.read().lower()
                is_wsl = "microsoft" in content or "wsl" in content
        except FileNotFoundError:
            pass
    return {
        "system": system,
        "machine": machine,
        "is_apple_silicon": is_apple_silicon,
        "is_wsl": is_wsl,
        "display": f"{system} ({machine})" + (" [WSL2]" if is_wsl else "")
                   + (" [Apple Silicon]" if is_apple_silicon else ""),
    }


def detect_ram_gb() -> float:
    """Detect total system RAM in GB."""
    system = platform.system()
    try:
        if system == "Darwin":
            out = subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True).strip()
            return int(out) / (1024 ** 3)
        elif system == "Linux":
            with open("/proc/meminfo", "r") as f:
                for line in f:
                    if line.startswith("MemTotal:"):
                        kb = int(line.split()[1])
                        return kb / (1024 ** 2)
        elif system == "Windows":
            out = subprocess.check_output(
                ["powershell", "-Command",
                 "(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory"],
                text=True
            ).strip()
            return int(out) / (1024 ** 3)
    except Exception as e:
        print(f"  Warning: Could not detect RAM: {e}")
    return 0.0


def get_ram_tier(ram_gb: float) -> str:
    """Classify RAM into a tier."""
    for tier, (low, high) in RAM_TIERS.items():
        if low <= ram_gb < high:
            return tier
    return "low"


def detect_gpu() -> dict:
    """Detect GPU type: nvidia, apple-silicon, or none."""
    os_info = detect_os()

    # Check NVIDIA
    if shutil.which("nvidia-smi"):
        try:
            out = subprocess.check_output(
                ["nvidia-smi", "--query-gpu=name,memory.total", "--format=csv,noheader"],
                text=True, stderr=subprocess.DEVNULL
            ).strip()
            gpus = []
            for line in out.splitlines():
                parts = [p.strip() for p in line.split(",")]
                gpus.append({"name": parts[0], "vram": parts[1] if len(parts) > 1 else "unknown"})
            return {"type": "nvidia", "gpus": gpus, "display": f"NVIDIA ({gpus[0]['name']}, {gpus[0]['vram']})"}
        except Exception:
            pass

    # Check Apple Silicon (Metal acceleration via Ollama)
    if os_info["is_apple_silicon"]:
        return {"type": "apple-silicon", "gpus": [], "display": "Apple Silicon (Metal acceleration)"}

    return {"type": "none", "gpus": [], "display": "None (CPU only)"}


def detect_docker() -> dict:
    """Detect Docker and Docker Compose versions."""
    result = {"docker": None, "compose": None, "available": False}
    try:
        out = subprocess.check_output(["docker", "--version"], text=True, stderr=subprocess.DEVNULL).strip()
        result["docker"] = out
    except Exception:
        return result

    try:
        out = subprocess.check_output(["docker", "compose", "version"], text=True, stderr=subprocess.DEVNULL).strip()
        result["compose"] = out
        result["available"] = True
    except Exception:
        # Try legacy docker-compose
        try:
            out = subprocess.check_output(["docker-compose", "version"], text=True, stderr=subprocess.DEVNULL).strip()
            result["compose"] = out + " (legacy)"
            result["available"] = True
        except Exception:
            pass
    return result


# ---------------------------------------------------------------------------
# Configuration computation
# ---------------------------------------------------------------------------

def compute_config(ram_gb: float, ram_tier: str, gpu: dict, os_info: dict) -> dict:
    """Compute optimal configuration based on detected hardware."""
    config = {
        "OLLAMA_MODEL": MODELS["llm"],
        "EMBEDDING_MODEL": MODELS["embedding"],
        "OLLAMA_NUM_PARALLEL": "1",
        "OLLAMA_MAX_LOADED_MODELS": "2",
        "OLLAMA_KEEP_ALIVE": "5m",
        "OLLAMA_MEM_LIMIT": "16g",
        "WEBUI_MEM_LIMIT": "4g",
        "WEBUI_ADMIN_EMAIL": "admin@localhost",
        "WEBUI_ADMIN_PASSWORD": "admin",
        "WEBUI_ADMIN_NAME": "Admin",
        "ENABLE_SIGNUP": "False",
        "RAG_EMBEDDING_ENGINE": "ollama",
        "RAG_EMBEDDING_MODEL": MODELS["embedding"],
        "RAG_TOP_K": "5",
        "ENABLE_RAG_HYBRID_SEARCH": "True",
        "CHUNK_SIZE": "1000",
        "CHUNK_OVERLAP": "100",
        "RAG_FILE_MAX_SIZE": "500",
        "PDF_EXTRACT_IMAGES": "True",
        "WEBUI_PORT": "8080",
        "OLLAMA_PORT": "11434",
        "WEBUI_NAME": "RAG Agent",
        "LOG_MAX_SIZE": "10m",
        "LOG_MAX_FILE": "3",
        "GPU_TYPE": gpu["type"],
    }

    # Tune based on RAM tier
    if ram_tier == "low":
        config["OLLAMA_MEM_LIMIT"] = "10g"
        config["WEBUI_MEM_LIMIT"] = "2g"
        config["OLLAMA_NUM_PARALLEL"] = "1"
        config["OLLAMA_MAX_LOADED_MODELS"] = "1"
    elif ram_tier == "medium":
        config["OLLAMA_MEM_LIMIT"] = "20g"
        config["WEBUI_MEM_LIMIT"] = "4g"
        config["OLLAMA_NUM_PARALLEL"] = "1"
        config["OLLAMA_MAX_LOADED_MODELS"] = "2"
    elif ram_tier == "high":
        config["OLLAMA_MEM_LIMIT"] = "28g"
        config["WEBUI_MEM_LIMIT"] = "4g"
        config["OLLAMA_NUM_PARALLEL"] = "2"
        config["OLLAMA_MAX_LOADED_MODELS"] = "2"
    elif ram_tier == "ultra":
        config["OLLAMA_MEM_LIMIT"] = "48g"
        config["WEBUI_MEM_LIMIT"] = "8g"
        config["OLLAMA_NUM_PARALLEL"] = "3"
        config["OLLAMA_MAX_LOADED_MODELS"] = "3"

    return config


# ---------------------------------------------------------------------------
# File generation
# ---------------------------------------------------------------------------

def generate_env_file(config: dict) -> str:
    """Generate .env file content from config dict."""
    lines = [
        "# =============================================================================",
        "# Offline Multimodal RAG Agent — Auto-Generated Configuration",
        f"# Generated by setup.py on {platform.node()}",
        "# =============================================================================",
        "",
        "# --- Models ---",
        f"OLLAMA_MODEL={config['OLLAMA_MODEL']}",
        f"EMBEDDING_MODEL={config['EMBEDDING_MODEL']}",
        "",
        "# --- Ollama Performance Tuning ---",
        f"OLLAMA_NUM_PARALLEL={config['OLLAMA_NUM_PARALLEL']}",
        f"OLLAMA_MAX_LOADED_MODELS={config['OLLAMA_MAX_LOADED_MODELS']}",
        f"OLLAMA_KEEP_ALIVE={config['OLLAMA_KEEP_ALIVE']}",
        "",
        "# --- Resource Limits ---",
        f"OLLAMA_MEM_LIMIT={config['OLLAMA_MEM_LIMIT']}",
        f"WEBUI_MEM_LIMIT={config['WEBUI_MEM_LIMIT']}",
        "",
        "# --- Admin Account ---",
        f"WEBUI_ADMIN_EMAIL={config['WEBUI_ADMIN_EMAIL']}",
        f"WEBUI_ADMIN_PASSWORD={config['WEBUI_ADMIN_PASSWORD']}",
        f"WEBUI_ADMIN_NAME={config['WEBUI_ADMIN_NAME']}",
        f"ENABLE_SIGNUP={config['ENABLE_SIGNUP']}",
        "",
        "# --- RAG Configuration ---",
        f"RAG_EMBEDDING_ENGINE={config['RAG_EMBEDDING_ENGINE']}",
        f"RAG_EMBEDDING_MODEL={config['RAG_EMBEDDING_MODEL']}",
        f"RAG_TOP_K={config['RAG_TOP_K']}",
        f"ENABLE_RAG_HYBRID_SEARCH={config['ENABLE_RAG_HYBRID_SEARCH']}",
        f"CHUNK_SIZE={config['CHUNK_SIZE']}",
        f"CHUNK_OVERLAP={config['CHUNK_OVERLAP']}",
        f"RAG_FILE_MAX_SIZE={config['RAG_FILE_MAX_SIZE']}",
        f"PDF_EXTRACT_IMAGES={config['PDF_EXTRACT_IMAGES']}",
        "",
        "# --- Network / Ports ---",
        f"WEBUI_PORT={config['WEBUI_PORT']}",
        f"OLLAMA_PORT={config['OLLAMA_PORT']}",
        "",
        "# --- Branding ---",
        f"WEBUI_NAME={config['WEBUI_NAME']}",
        "",
        "# --- Logging ---",
        f"LOG_MAX_SIZE={config['LOG_MAX_SIZE']}",
        f"LOG_MAX_FILE={config['LOG_MAX_FILE']}",
        "",
        "# --- GPU ---",
        f"GPU_TYPE={config['GPU_TYPE']}",
    ]
    return "\n".join(lines) + "\n"


def generate_override_file(config: dict, gpu: dict) -> str:
    """Generate docker-compose.override.yml for GPU and resource overrides."""
    lines = [
        "# =============================================================================",
        "# Auto-generated by setup.py — DO NOT EDIT MANUALLY",
        "# Re-run `python setup.py` to regenerate.",
        "# =============================================================================",
        "",
        "services:",
        "  ollama:",
        "    environment:",
        f"      - OLLAMA_NUM_PARALLEL={config['OLLAMA_NUM_PARALLEL']}",
        f"      - OLLAMA_MAX_LOADED_MODELS={config['OLLAMA_MAX_LOADED_MODELS']}",
        f"      - OLLAMA_KEEP_ALIVE={config['OLLAMA_KEEP_ALIVE']}",
        "    deploy:",
        "      resources:",
        "        limits:",
        f"          memory: {config['OLLAMA_MEM_LIMIT']}",
    ]

    # Add NVIDIA GPU reservation
    if gpu["type"] == "nvidia":
        lines += [
            "        reservations:",
            "          devices:",
            "            - driver: nvidia",
            "              count: all",
            "              capabilities: [gpu]",
        ]

    lines += [
        "",
        "  open-webui:",
        "    deploy:",
        "      resources:",
        "        limits:",
        f"          memory: {config['WEBUI_MEM_LIMIT']}",
    ]

    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def print_banner():
    print()
    print("=" * 60)
    print("  Offline Multimodal RAG Agent — Setup")
    print("=" * 60)
    print()


def print_detection(os_info, ram_gb, ram_tier, gpu, docker):
    print("Detected System Configuration:")
    print(f"  OS:          {os_info['display']}")
    print(f"  RAM:         {ram_gb:.1f} GB (tier: {ram_tier})")
    print(f"  GPU:         {gpu['display']}")
    print(f"  Docker:      {docker['docker'] or 'NOT FOUND'}")
    print(f"  Compose:     {docker['compose'] or 'NOT FOUND'}")
    print()


def print_config(config):
    print("Generated Configuration:")
    print(f"  LLM Model:        {config['OLLAMA_MODEL']}")
    print(f"  Embedding Model:  {config['EMBEDDING_MODEL']}")
    print(f"  Ollama Memory:    {config['OLLAMA_MEM_LIMIT']}")
    print(f"  WebUI Memory:     {config['WEBUI_MEM_LIMIT']}")
    print(f"  Parallel Reqs:    {config['OLLAMA_NUM_PARALLEL']}")
    print(f"  Loaded Models:    {config['OLLAMA_MAX_LOADED_MODELS']}")
    print(f"  GPU Config:       {config['GPU_TYPE']}")
    print(f"  WebUI Port:       {config['WEBUI_PORT']}")
    print(f"  Admin Email:      {config['WEBUI_ADMIN_EMAIL']}")
    print()


def confirm(prompt: str, default: bool = True) -> bool:
    suffix = " [Y/n] " if default else " [y/N] "
    try:
        answer = input(prompt + suffix).strip().lower()
    except (EOFError, KeyboardInterrupt):
        print()
        return default
    if not answer:
        return default
    return answer in ("y", "yes")


def main():
    parser = argparse.ArgumentParser(description="Setup offline RAG agent")
    parser.add_argument("--auto", action="store_true", help="Non-interactive mode")
    parser.add_argument("--dry-run", action="store_true", help="Show config without writing files")
    args = parser.parse_args()

    print_banner()

    # --- Detection ---
    print("Detecting system configuration...\n")
    os_info = detect_os()
    ram_gb = detect_ram_gb()
    ram_tier = get_ram_tier(ram_gb)
    gpu = detect_gpu()
    docker = detect_docker()

    print_detection(os_info, ram_gb, ram_tier, gpu, docker)

    # --- Warnings ---
    if not docker["available"]:
        print("ERROR: Docker (with Compose) is required but not found.")
        print("  Install Docker Desktop: https://docs.docker.com/get-docker/")
        sys.exit(1)

    if ram_tier == "low":
        print("WARNING: Your system has less than 16 GB RAM.")
        print("  The vision model may run very slowly or fail to load.")
        print("  Consider using a smaller model or adding more RAM.")
        print()

    if os_info["is_wsl"]:
        print("NOTE: WSL2 detected. Ensure Docker Desktop is configured to use WSL2 backend.")
        print("  See docs/SETUP.md for Windows-specific instructions.")
        print()

    # --- Compute ---
    config = compute_config(ram_gb, ram_tier, gpu, os_info)
    print_config(config)

    if args.dry_run:
        print("--- .env (preview) ---")
        print(generate_env_file(config))
        print("--- docker-compose.override.yml (preview) ---")
        print(generate_override_file(config, gpu))
        print("Dry run complete. No files written.")
        return

    # --- Confirm ---
    if not args.auto:
        if not confirm("Write configuration files?"):
            print("Aborted.")
            return

    # --- Write files ---
    env_content = generate_env_file(config)
    override_content = generate_override_file(config, gpu)

    ENV_FILE.write_text(env_content)
    print(f"  Written: {ENV_FILE}")

    OVERRIDE_FILE.write_text(override_content)
    print(f"  Written: {OVERRIDE_FILE}")
    print()

    # --- Optionally start services ---
    if args.auto or confirm("Start Docker containers now?"):
        print("Starting containers...")
        subprocess.run(["docker", "compose", "up", "-d"], cwd=PROJECT_DIR)
        print()

        if args.auto or confirm("Pull AI models now? (This may take a while)"):
            print("Waiting for Ollama to be ready...")
            # Wait for Ollama health
            import time
            for i in range(60):
                try:
                    result = subprocess.run(
                        ["docker", "exec", "ollama", "ollama", "list"],
                        capture_output=True, text=True, timeout=10
                    )
                    if result.returncode == 0:
                        break
                except Exception:
                    pass
                time.sleep(2)
            else:
                print("WARNING: Ollama did not become ready in 120 seconds.")
                print("  Run model pull manually: make pull-models")
                return

            print(f"Pulling {config['OLLAMA_MODEL']}...")
            subprocess.run(
                ["docker", "exec", "-it", "ollama", "ollama", "pull", config["OLLAMA_MODEL"]],
                cwd=PROJECT_DIR
            )
            print(f"Pulling {config['EMBEDDING_MODEL']}...")
            subprocess.run(
                ["docker", "exec", "-it", "ollama", "ollama", "pull", config["EMBEDDING_MODEL"]],
                cwd=PROJECT_DIR
            )
            print()

    print("=" * 60)
    print("  Setup complete!")
    print(f"  Open WebUI: http://localhost:{config['WEBUI_PORT']}")
    print(f"  Login: {config['WEBUI_ADMIN_EMAIL']} / {config['WEBUI_ADMIN_PASSWORD']}")
    print("  RAG is pre-configured and ready to use.")
    print("=" * 60)
    print()


if __name__ == "__main__":
    main()
