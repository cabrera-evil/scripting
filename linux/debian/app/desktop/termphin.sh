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
INSTALL_DIR="/opt/termphin"
ASSET="Termphin-linux-x86_64.tar.gz"

# ================================
# SKIP IF INSTALLED
# ================================
if [[ -x "$INSTALL_DIR/termphin" ]]; then
	success "Termphin is already installed at $INSTALL_DIR."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0
fi

# ================================
# DETECT VERSION AND ARCHITECTURE
# ================================
[[ "$(uname -m)" == "x86_64" ]] || die "Unsupported architecture: $(uname -m) (Termphin only ships x86_64 for Linux)."

log "Fetching latest Termphin release..."
RELEASE_JSON="$(curl -fsSL "https://api.github.com/repos/Termphin/Termphin/releases/latest")" || die "Unable to reach GitHub API."
VERSION="$(printf '%s' "$RELEASE_JSON" | jq -r '.tag_name // empty')"
VERSION="${VERSION#v}"
ASSET_JSON="$(printf '%s' "$RELEASE_JSON" | jq -c --arg n "$ASSET" '.assets[] | select(.name == $n)')"
DOWNLOAD_URL="$(printf '%s' "$ASSET_JSON" | jq -r '.browser_download_url // empty')"
[[ -n "$DOWNLOAD_URL" ]] || die "Unable to find $ASSET in the latest release."
EXPECTED_HASH="$(printf '%s' "$ASSET_JSON" | jq -r '.digest // empty' | sed 's/^sha256://')"
TMP_TAR="$(mktemp --suffix=.tar.gz)"
trap 'rm -f "$TMP_TAR"' EXIT

log "Detected version: ${BOLD}${VERSION}${NC}"
log "Downloading package: $ASSET"
wget -O "$TMP_TAR" "$DOWNLOAD_URL"

# ================================
# VERIFY CHECKSUM
# ================================
if [[ -n "$EXPECTED_HASH" ]]; then
	log "Verifying checksum..."
	echo "${EXPECTED_HASH}  $TMP_TAR" | sha256sum -c -
else
	warn "No checksum published for $ASSET; skipping verification."
fi

# ================================
# INSTALL
# ================================
log "Installing Termphin to $INSTALL_DIR..."
sudo mkdir -p "$INSTALL_DIR"
sudo tar -xzf "$TMP_TAR" -C "$INSTALL_DIR" --strip-components=1
sudo ln -sf "$INSTALL_DIR/termphin" /usr/local/bin/termphin
sudo install -Dm644 "$INSTALL_DIR/share/termphin.png" /usr/share/icons/hicolor/512x512/apps/dev.termphin.termphin.png

sudo tee /usr/share/applications/dev.termphin.termphin.desktop >/dev/null <<ENTRY
[Desktop Entry]
Type=Application
Name=Termphin
Comment=SSH client
Exec=$INSTALL_DIR/termphin %U
TryExec=$INSTALL_DIR/termphin
Icon=dev.termphin.termphin
Terminal=false
Categories=Network;RemoteAccess;
StartupWMClass=dev.termphin.termphin
MimeType=x-scheme-handler/ssh;x-scheme-handler/termphin;
ENTRY

success "Termphin ${VERSION} installed successfully!"
