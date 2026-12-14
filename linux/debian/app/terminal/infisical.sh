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
# INSTALL INFISICAL CLI
# ================================
if command -v infisical >/dev/null 2>&1; then
	success "infisical is already installed at $(command -v infisical)."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0
fi

SETUP_SCRIPT="$(mktemp)"
trap 'rm -f "$SETUP_SCRIPT"' EXIT

log "Adding Infisical apt repository..."
curl -1sLf 'https://artifacts-cli.infisical.com/setup.deb.sh' -o "$SETUP_SCRIPT" || die "Failed to download Infisical repository setup script."
sudo -E bash "$SETUP_SCRIPT" || die "Failed to add Infisical repository."

log "Installing infisical..."
sudo apt-get update || die "Failed to update apt package lists."
sudo apt-get install -y infisical || die "Failed to install infisical."

# ================================
# DONE
# ================================
success "Infisical CLI installation completed successfully: $(infisical --version)"
