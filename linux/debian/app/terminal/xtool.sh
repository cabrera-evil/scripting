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
# CONFIG
# ================================
XTOOL_URL="https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage"
INSTALL_PATH="/usr/local/bin/xtool"

if command -v xtool >/dev/null 2>&1; then
	success "xtool is already installed at $(command -v xtool)."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0
fi

TMP_FILE="$(mktemp)"
trap 'rm -f "$TMP_FILE"' EXIT

# ================================
# PREREQUISITES
# ================================
log "Installing usbmuxd and libimobiledevice-utils..."
sudo apt-get install -y usbmuxd libimobiledevice-utils || die "Failed to install prerequisites."

if ! command -v swift >/dev/null 2>&1; then
	log "Installing Swift via swiftly..."
	SWIFTLY_DIR="$(mktemp -d)"
	trap 'rm -f "$TMP_FILE"; rm -rf "$SWIFTLY_DIR"' EXIT
	curl -fsSL "https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz" |
		tar -xz -C "$SWIFTLY_DIR" || die "Failed to download swiftly."
	"$SWIFTLY_DIR/swiftly" init --assume-yes --quiet-shell-followup || die "Failed to initialize swiftly."
	# shellcheck disable=SC1091
	. "${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
	swiftly install latest --use --assume-yes || die "Failed to install Swift."
	warn "Restart your shell (or source ~/.local/share/swiftly/env.sh) to get swift in PATH."
fi

# ================================
# DOWNLOAD
# ================================
log "Downloading xtool..."
curl -fL "$XTOOL_URL" -o "$TMP_FILE" || die "Failed to download xtool."

# ================================
# INSTALL
# ================================
log "Installing xtool to $INSTALL_PATH..."
chmod +x "$TMP_FILE"
sudo install -m 0755 "$TMP_FILE" "$INSTALL_PATH" || die "Failed to install xtool."

# ================================
# DONE
# ================================
success "xtool installation completed successfully."
log "Next: download Xcode.xip from https://developer.apple.com/download/applications/ (needs Apple ID), then run: xtool setup"
