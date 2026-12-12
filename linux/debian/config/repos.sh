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
APT_DIR="${APT_DIR:-/etc/apt}"
LEGACY_FILE="${APT_DIR}/sources.list"
DEB822_FILE="${APT_DIR}/sources.list.d/debian.sources"
COMPONENTS="main contrib non-free non-free-firmware"
KEYRING="/usr/share/keyrings/debian-archive-keyring.gpg"
# Force a format with SOURCES_FORMAT=legacy|deb822 (default: auto-detect)
SOURCES_FORMAT="${SOURCES_FORMAT:-auto}"

# ================================
# DETECT CODENAME
# ================================
CODENAME=$(lsb_release -sc 2>/dev/null || true)
[[ -z "$CODENAME" ]] && CODENAME=$(. /etc/os-release && echo "${VERSION_CODENAME:-}")
[[ -z "$CODENAME" || "$CODENAME" == "unknown" ]] && die "Could not detect Debian codename."

log "Detected Debian codename: ${BOLD}${CODENAME}${NC}"

# ================================
# DETECT FORMAT
# ================================
if [[ "$SOURCES_FORMAT" == "auto" ]]; then
	if [[ -f "$DEB822_FILE" ]]; then
		SOURCES_FORMAT="deb822"
	elif [[ -f "$LEGACY_FILE" ]] && grep -qE '^\s*deb\s' "$LEGACY_FILE"; then
		SOURCES_FORMAT="legacy"
	else
		SOURCES_FORMAT="deb822"
	fi
fi
[[ "$SOURCES_FORMAT" == "legacy" || "$SOURCES_FORMAT" == "deb822" ]] || die "Invalid SOURCES_FORMAT: $SOURCES_FORMAT"

log "Using ${BOLD}${SOURCES_FORMAT}${NC} sources format"

# ================================
# BACKUP
# ================================
for file in "$LEGACY_FILE" "$DEB822_FILE"; do
	[[ -f "$file" && ! -f "$file.bak" ]] && sudo cp -a "$file" "$file.bak" && log "Backed up $file to $file.bak"
done

# ================================
# COMMENT OUT CURRENT ENTRIES
# ================================
# Legacy entries are always disabled so a format switch never leaves duplicates
if [[ -f "$LEGACY_FILE" ]]; then
	log "Commenting out existing 'deb' entries in $LEGACY_FILE..."
	sudo sed -i 's/^\s*deb /# deb /g' "$LEGACY_FILE"
fi

# ================================
# ADD NEW SOURCES
# ================================
log "Adding Debian ${CODENAME} repository entries..."

if [[ "$SOURCES_FORMAT" == "legacy" ]]; then
	sudo tee "$LEGACY_FILE" >/dev/null <<EOF
deb http://deb.debian.org/debian/ ${CODENAME} contrib main non-free non-free-firmware
# deb-src http://deb.debian.org/debian/ ${CODENAME} contrib main non-free non-free-firmware

deb http://deb.debian.org/debian/ ${CODENAME}-updates contrib main non-free non-free-firmware
# deb-src http://deb.debian.org/debian/ ${CODENAME}-updates contrib main non-free non-free-firmware

deb http://deb.debian.org/debian/ ${CODENAME}-proposed-updates contrib main non-free non-free-firmware
# deb-src http://deb.debian.org/debian/ ${CODENAME}-proposed-updates contrib main non-free non-free-firmware

deb http://deb.debian.org/debian/ ${CODENAME}-backports contrib main non-free non-free-firmware
# deb-src http://deb.debian.org/debian/ ${CODENAME}-backports contrib main non-free non-free-firmware

deb http://deb.debian.org/debian-security/ ${CODENAME}-security contrib main non-free non-free-firmware
# deb-src http://deb.debian.org/debian-security/ ${CODENAME}-security contrib main non-free non-free-firmware
EOF
else
	sudo mkdir -p "$(dirname "$DEB822_FILE")"
	sudo tee "$DEB822_FILE" >/dev/null <<EOF
Types: deb
URIs: http://deb.debian.org/debian/
Suites: ${CODENAME} ${CODENAME}-updates ${CODENAME}-proposed-updates ${CODENAME}-backports
Components: ${COMPONENTS}
Signed-By: ${KEYRING}

Types: deb
URIs: http://deb.debian.org/debian-security/
Suites: ${CODENAME}-security
Components: ${COMPONENTS}
Signed-By: ${KEYRING}
EOF
fi

success "Debian ${CODENAME} repositories updated successfully (${SOURCES_FORMAT})!"
