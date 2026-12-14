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
# INSTALL NETBIRD
# ================================
if command -v netbird >/dev/null 2>&1; then
	success "NetBird is already installed at $(command -v netbird)."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0

	# The vendor installer refuses to run over an existing install, so upgrade through apt.
	PACKAGES=(netbird)
	dpkg -s netbird-ui >/dev/null 2>&1 && PACKAGES+=(netbird-ui)
	sudo apt-get update || die "Failed to update apt package lists."
	sudo apt-get install -y --only-upgrade "${PACKAGES[@]}" || die "Failed to update NetBird."
	success "NetBird update complete!"
	exit 0
fi

INSTALLER_SCRIPT="$(mktemp)"
trap 'rm -f "$INSTALLER_SCRIPT"' EXIT

log "Installing NetBird..."
curl -fsSL https://pkgs.netbird.io/install.sh -o "$INSTALLER_SCRIPT" || die "Failed to download NetBird installer."
sh "$INSTALLER_SCRIPT" || die "Failed to install NetBird."

success "NetBird installation complete!"
