#!/usr/bin/env bash
set -euo pipefail

# ================================
# COLORS
# ================================
if [[ -t 1 ]] && [[ "${TERM:-}" != "dumb" ]]; then
	RED=$'\033[0;31m'
	GREEN=$'\033[0;32m'
	YELLOW=$'\033[0;33m'
	BLUE=$'\033[0;34m'
	MAGENTA=$'\033[0;35m'
	BOLD=$'\033[1m'
	DIM=$'\033[2m'
	NC=$'\033[0m'
else
	RED='' GREEN='' YELLOW='' BLUE='' MAGENTA='' BOLD='' DIM='' NC=''
fi # No Color

# ================================
# GLOBAL CONFIGURATION
# ================================
QUIET=false
DEBUG=false

# ================================
# LOGGING FUNCTIONS
# ================================
log() { [[ "$QUIET" != true ]] && printf "${BLUE}▶${NC} %s\n" "$*" || true; }
warn() { printf "${YELLOW}⚠${NC} %s\n" "$*" >&2; }
error() { printf "${RED}✗${NC} %s\n" "$*" >&2; }
success() { [[ "$QUIET" != true ]] && printf "${GREEN}✓${NC} %s\n" "$*" || true; }
debug() { [[ "$DEBUG" == true ]] && printf "${MAGENTA}⚈${NC} DEBUG: %s\n" "$*" >&2 || true; }
die() {
	error "$*"
	exit 1
}

# ================================
# INSTALL OLLAMA
# ================================
if command -v ollama >/dev/null 2>&1; then
	success "Ollama is already installed at $(command -v ollama)."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0
fi

INSTALLER_SCRIPT="$(mktemp)"
trap 'rm -f "$INSTALLER_SCRIPT"' EXIT

log "Downloading Ollama installer..."
curl -fsSL https://ollama.com/install.sh -o "$INSTALLER_SCRIPT" || die "Failed to download Ollama installer."

log "Installing Ollama..."
sh "$INSTALLER_SCRIPT" || die "Failed to install Ollama."
success "Ollama installation complete!"

sudo systemctl daemon-reload

if ! systemctl cat ollama.service >/dev/null 2>&1; then
	OLLAMA_BIN="$(command -v ollama)"
	warn "ollama.service was not found. Creating a systemd service for the existing Ollama binary."

	if ! id -u ollama >/dev/null 2>&1; then
		sudo useradd -r -s /bin/false -U -m -d /usr/share/ollama ollama
	fi

	sudo tee /etc/systemd/system/ollama.service >/dev/null <<EOF
[Unit]
Description=Ollama Service
After=network-online.target

[Service]
ExecStart=${OLLAMA_BIN} serve
User=ollama
Group=ollama
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

	success "Systemd service written to /etc/systemd/system/ollama.service"
fi

# ================================
# CONFIGURE SYSTEMD OVERRIDE
# ================================
log "Configuring OLLAMA_HOST environment variable..."

sudo mkdir -p /etc/systemd/system/ollama.service.d

sudo tee /etc/systemd/system/ollama.service.d/override.conf >/dev/null <<EOF
[Service]
# Expose Ollama on the company LAN.
Environment="OLLAMA_HOST=0.0.0.0:11434"

# Keep models warm between requests.
Environment="OLLAMA_KEEP_ALIVE=1h"

# Long coding / agent sessions.
Environment="OLLAMA_CONTEXT_LENGTH=65536"

# Reduce memory usage at large context sizes.
Environment="OLLAMA_FLASH_ATTENTION=1"

# Reduce KV-cache memory usage with minimal quality loss.
Environment="OLLAMA_KV_CACHE_TYPE=q8_0"

# Conservative concurrency for 64K contexts.
Environment="OLLAMA_NUM_PARALLEL=2"

# Avoid excessive VRAM/RAM usage from multiple resident models.
Environment="OLLAMA_MAX_LOADED_MODELS=3"

# Queue bursts instead of overcommitting memory.
Environment="OLLAMA_MAX_QUEUE=64"
EOF

success "Systemd override written to /etc/systemd/system/ollama.service.d/override.conf"

# ================================
# RELOAD SYSTEMD AND RESTART OLLAMA
# ================================
log "Reloading systemd and restarting Ollama service..."
sudo systemctl daemon-reload
sudo systemctl enable --now ollama.service
sudo systemctl restart ollama.service
success "Ollama service restarted with new environment variable!"
