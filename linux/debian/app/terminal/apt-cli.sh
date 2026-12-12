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
# PACKAGES TO INSTALL (cli)
# ================================
packages=(
	ca-certificates # SSL certs bundle
	git             # version control
	gnupg           # GPG key management
	libssl-dev      # SSL dev headers
	openssh-client  # SSH utilities
	wget            # network downloader
	cmatrix   # matrix-style animation
	fd-find   # fast find alternative
	git-flow  # branching model support
	htop      # process viewer
	jq        # JSON processor
	ncdu      # disk usage analyzer
	net-tools # ifconfig/netstat
	ripgrep   # fast grep alternative
	scrub     # secure file eraser
	screen    # terminal multiplexer
	shellcheck # shell script linter
	sqlite3   # sqlite cli
	tree      # directory listing
	tty-clock # terminal clock
	unrar     # unrar .rar files
	vim       # text editor
	whois     # whois query tool
	yq        # YAML processor
	zsh       # powerful shell
)

# ================================
# UPDATE AND INSTALL
# ================================
log "Updating package lists..."
sudo apt update -y

log "Installing selected packages..."
sudo apt install -y "${packages[@]}"

success "All packages installed successfully!"
