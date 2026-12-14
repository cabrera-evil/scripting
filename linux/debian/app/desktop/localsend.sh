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
# SKIP IF INSTALLED
# ================================
if dpkg -s localsend >/dev/null 2>&1; then
	success "LocalSend is already installed."
	read -rp "Reinstall to update? (y/N): " REINSTALL || REINSTALL=""
	[[ "$REINSTALL" =~ ^[Yy]$ ]] || exit 0
fi

# ================================
# DETECT VERSION AND ARCHITECTURE
# ================================
log "Fetching latest LocalSend release..."
RELEASE_JSON="$(curl -fsSL "https://api.github.com/repos/localsend/localsend/releases/latest")" || die "Unable to reach GitHub API."
TAG="$(printf '%s' "$RELEASE_JSON" | jq -r '.tag_name // empty')"
[[ -n "$TAG" ]] || die "Unable to determine latest tag."
VERSION="${TAG#v}"

ARCH="$(dpkg --print-architecture)"
case "$ARCH" in
amd64) PKG_ARCH="x86-64" ;;
arm64) PKG_ARCH="arm-64" ;;
*) die "Unsupported architecture: $ARCH" ;;
esac

FILENAME="LocalSend-${VERSION}-linux-${PKG_ARCH}.deb"
ASSET_JSON="$(printf '%s' "$RELEASE_JSON" | jq -c --arg n "$FILENAME" '.assets[] | select(.name == $n)')"
DOWNLOAD_URL="$(printf '%s' "$ASSET_JSON" | jq -r '.browser_download_url // empty')"
[[ -n "$DOWNLOAD_URL" ]] || die "Unable to find $FILENAME in the latest release."
EXPECTED_HASH="$(printf '%s' "$ASSET_JSON" | jq -r '.digest // empty' | sed 's/^sha256://')"
TMP_DEB="$(mktemp --suffix=.deb)"
trap 'rm -f "$TMP_DEB"' EXIT

log "Detected version: ${BOLD}${VERSION}${NC}"
log "Architecture: ${BOLD}${ARCH}${NC}"
log "Downloading package: $FILENAME"
wget -O "$TMP_DEB" "$DOWNLOAD_URL"

# ================================
# VERIFY CHECKSUM
# ================================
if [[ -n "$EXPECTED_HASH" ]]; then
	log "Verifying checksum..."
	echo "${EXPECTED_HASH}  $TMP_DEB" | sha256sum -c -
else
	warn "No checksum published for $FILENAME; skipping verification."
fi

# ================================
# INSTALL
# ================================
log "Installing LocalSend..."
sudo apt install -y "$TMP_DEB"

success "LocalSend ${VERSION} installed successfully!"
