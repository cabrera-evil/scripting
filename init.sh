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
DRY_RUN=false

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
DISTRO_NAME=$(. /etc/os-release && echo "$ID")
DISTRO_PATH="linux/$DISTRO_NAME"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[[ ! -d "$DIR/$DISTRO_PATH" ]] && die "$DISTRO_NAME is not supported."

# section name -> "subdir|description"
declare -A SECTIONS=(
	[terminal]="app/terminal|terminal apps"
	[desktop]="app/desktop|desktop apps"
	[config]="config|configuration scripts"
)
SECTION_ORDER=(terminal desktop config)

# ================================
# ERROR HANDLERS
# ================================
SUDO_KEEPALIVE_PID=""
cleanup() { [[ -n "$SUDO_KEEPALIVE_PID" ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; }
trap cleanup EXIT
trap 'die "Aborted."' INT TERM
trap 'die "Last command \"$BASH_COMMAND\" failed with exit code $?."' ERR

# ================================
# PREREQUISITES
# ================================
# Runtime dependencies: command -> apt package
declare -A REQUIREMENTS=([fzf]="fzf")

ensure_requirements() {
	local cmd missing=()
	for cmd in "${!REQUIREMENTS[@]}"; do
		command -v "$cmd" >/dev/null 2>&1 || missing+=("${REQUIREMENTS[$cmd]}")
	done
	((${#missing[@]} == 0)) && return

	if ! command -v apt-get >/dev/null 2>&1; then
		warn "apt-get not found; install manually: ${missing[*]} (falling back to the basic selector)"
		return
	fi
	log "Installing prerequisites: ${missing[*]}"
	if sudo apt-get update && sudo apt-get install -y "${missing[@]}"; then
		success "Prerequisites installed"
	else
		warn "Could not install ${missing[*]}; falling back to the basic selector"
	fi
}

# Only one mutating instance at a time (apt locks would collide anyway)
acquire_lock() {
	command -v flock >/dev/null 2>&1 || return 0
	exec 9>"${XDG_RUNTIME_DIR:-/tmp}/scripting-init.lock"
	flock -n 9 || die "Another init.sh instance is already running."
}

# Authenticate sudo once and keep it fresh so long runs never stall on a prompt
ensure_sudo() {
	[[ "$DRY_RUN" == true || $EUID -eq 0 || -n "$SUDO_KEEPALIVE_PID" ]] && return 0
	sudo -v || die "sudo authentication failed."
	(while kill -0 "$$" 2>/dev/null; do
		sudo -n true 2>/dev/null || exit
		sleep 50
	done) &
	SUDO_KEEPALIVE_PID=$!
}

# ================================
# UTILS
# ================================
title() {
	clear
	log "$1"
	printf '%s' "$MAGENTA"
	cat <<"EOF"
███████╗ ██████╗██████╗ ██╗██████╗ ████████╗██╗███╗   ██╗ ██████╗
██╔════╝██╔════╝██╔══██╗██║██╔══██╗╚══██╔══╝██║████╗  ██║██╔════╝
███████╗██║     ██████╔╝██║██████╔╝   ██║   ██║██╔██╗ ██║██║  ███╗
╚════██║██║     ██╔══██╗██║██╔═══╝    ██║   ██║██║╚██╗██║██║   ██║
███████║╚██████╗██║  ██║██║██║        ██║   ██║██║ ╚████║╚██████╔╝
╚══════╝ ╚═════╝╚═╝  ╚═╝╚═╝╚═╝        ╚═╝   ╚═╝╚═╝  ╚═══╝ ╚═════╝
EOF
	printf '%48s%s(%sBy %s@cabrera-evil%s)%s\n\n' '' "$YELLOW" "$NC$DIM" "$NC$MAGENTA" "$YELLOW" "$NC"
}

section_path() { echo "$DIR/$DISTRO_PATH/${SECTIONS[$1]%%|*}"; }
section_desc() { echo "${SECTIONS[$1]#*|}"; }

valid_section() { [[ -n "${SECTIONS[$1]:-}" ]]; }

# Print script names (without .sh) of a section, one per line
list_scripts() {
	local path
	path="$(section_path "$1")"
	[[ -d "$path" ]] || die "Path not found: $path"
	find "$path" -maxdepth 1 -name '*.sh' -printf '%f\n' | sed 's/\.sh$//' | sort
}

# Best-effort "already installed" check from the script name (docker-engine -> docker)
is_installed() {
	local n
	for n in "$1" "${1%-cli}" "${1%-engine}"; do
		command -v "$n" >/dev/null 2>&1 && return 0
	done
	return 1
}

# Basic selector (no fzf / no TTY) over "section/name" entries:
# numbers, ranges (1-3), 'all' or 0 to cancel
fallback_pick() {
	local names=("$@") choice token i start end tokens
	for i in "${!names[@]}"; do echo "$((i + 1)). ${names[$i]}" >&2; done
	echo -e "${YELLOW}Select scripts: numbers (1,2,4), range (1-3), 'all' or 0 to cancel${NC}" >&2
	read -rp "==> " choice || return 0

	[[ "$choice" == "0" || -z "$choice" ]] && return 0
	if [[ "${choice,,}" == "all" ]]; then
		printf '%s\n' "${names[@]}"
		return 0
	fi
	IFS=',' read -ra tokens <<<"${choice// /}"
	for token in "${tokens[@]}"; do
		if [[ "$token" =~ ^[0-9]+$ ]]; then
			start=$token end=$token
		elif [[ "$token" =~ ^([0-9]+)-([0-9]+)$ ]]; then
			start=${BASH_REMATCH[1]} end=${BASH_REMATCH[2]}
		else
			warn "Invalid choice: $token" && continue
		fi
		((start <= end)) || { warn "Invalid range: $token"; continue; }
		for ((i = start; i <= end; i++)); do
			if ((i >= 1 && i <= ${#names[@]})); then echo "${names[$((i - 1))]}"; else warn "Script $i does not exist."; fi
		done
	done
}

# One picker over one or more sections; prints the chosen "section/name" entries
pick_scripts() {
	local sec name entries=() lines=() mark
	for sec in "$@"; do
		while IFS= read -r name; do
			entries+=("$sec/$name")
			mark=""
			is_installed "$name" && mark="${GREEN}✓ detected${NC}"
			lines+=("$sec/$name"$'\t'"$(section_path "$sec")/$name.sh"$'\t'"$mark")
		done < <(list_scripts "$sec")
	done

	# stdout is captured by the caller, so test stdin/stderr for a terminal
	if ! command -v fzf >/dev/null 2>&1 || [[ ! -t 0 || ! -t 2 ]]; then
		fallback_pick "${entries[@]}"
		return 0
	fi

	local preview='(grep -q "^# CONFIG" {2} && sed -n "/^# CONFIG/,\$p" {2} || cat {2}) | head -80'
	printf '%s\n' "${lines[@]}" | fzf --multi --ansi --reverse --height=85% --border=rounded \
		--delimiter=$'\t' --with-nth=1,3 --nth=1 \
		--prompt="install ▶ " --pointer="▶" --marker="✓ " --info=inline-right \
		--header=$'TAB select · CTRL-A all · CTRL-D none · CTRL-/ preview · ENTER confirm · ESC cancel' \
		--color="hl:magenta,hl+:magenta,pointer:magenta,marker:green,header:yellow,prompt:blue,border:magenta" \
		--bind 'ctrl-a:select-all,ctrl-d:deselect-all,ctrl-/:toggle-preview' \
		--preview "$preview" --preview-window=right:55%:wrap | cut -f1 || true
}

# Run each script in its own shell so one failure never aborts the rest
run_scripts() {
	local section=$1
	shift
	local path name started ok=() failed=()
	path="$(section_path "$section")"
	ensure_sudo

	for name in "$@"; do
		name="${name%.sh}"
		if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ || ! -f "$path/$name.sh" ]]; then
			warn "Script not found: $section/$name"
			failed+=("$name")
			continue
		fi
		if [[ "$DRY_RUN" == true ]]; then
			log "[dry-run] would run $section/$name"
			continue
		fi
		log "Running $section/$name"
		started=$SECONDS
		if bash "$path/$name.sh"; then
			ok+=("$name ($((SECONDS - started))s)")
		else
			failed+=("$name")
		fi
	done

	((${#ok[@]} > 0)) && success "Done: ${ok[*]}"
	if ((${#failed[@]} > 0)); then
		error "Failed: ${failed[*]}"
		return 1
	fi
}

handle_scripts() {
	local sec e name picked=() names=() desc=()
	for sec in "$@"; do desc+=("$(section_desc "$sec")"); done
	title "Select ${desc[*]}"
	mapfile -t picked < <(pick_scripts "$@")

	if ((${#picked[@]} == 0)); then
		echo -e "${BLUE}Nothing to do...${NC}"
		return
	fi
	for sec in "$@"; do
		names=()
		for e in "${picked[@]}"; do [[ "${e%%/*}" == "$sec" ]] && names+=("${e#*/}"); done
		((${#names[@]} == 0)) || run_scripts "$sec" "${names[@]}" || true
	done
}

update_system() { bash "$DIR/$DISTRO_PATH/config/update.sh"; }

# ================================
# CLI
# ================================
usage() {
	cat <<EOF
Usage: ${0##*/} [options] [command]

Options:
  -n, --dry-run                Show what would run without running it
  -q, --quiet                  Hide info and success messages
  -d, --debug                  Show debug messages

Commands:
  (none)                       Interactive menu
  update                       Update the system
  list [section]               List scripts (sections: ${SECTION_ORDER[*]})
  run <section> <name>...      Run scripts non-interactively ('all' runs the whole section)
  -h, --help                   Show this help
EOF
}

cli() {
	case "$1" in
	update) [[ "$DRY_RUN" == true ]] && log "[dry-run] would update the system" || update_system ;;
	list)
		local s
		for s in ${2:-${SECTION_ORDER[*]}}; do
			valid_section "$s" || die "Unknown section: $s"
			list_scripts "$s" | sed "s|^|$s/|"
		done
		;;
	run)
		(($# >= 3)) || die "Usage: ${0##*/} run <section> <name>..."
		valid_section "$2" || die "Unknown section: $2"
		if [[ "$3" == "all" ]]; then
			local names=()
			mapfile -t names < <(list_scripts "$2")
			run_scripts "$2" "${names[@]}" || exit 1
		else
			run_scripts "$2" "${@:3}" || exit 1
		fi
		;;
	-h | --help | help) usage ;;
	*)
		usage >&2
		exit 1
		;;
	esac
}

# ================================
# MENU
# ================================
menu() {
	local opt
	[[ -t 0 && -t 2 ]] || die "The interactive menu needs a terminal; see --help."
	while true; do
		title "Main Menu - $DISTRO_NAME"
		echo "1. Update system"
		echo "2. Install terminal apps"
		echo "3. Install desktop apps"
		echo "4. Install both terminal and desktop"
		echo "5. Run configuration scripts"
		echo "0. Exit"
		read -rp "Choose an option: " opt
		case "$opt" in
		1) update_system ;;
		2) handle_scripts terminal ;;
		3) handle_scripts desktop ;;
		4) handle_scripts terminal desktop ;;
		5) handle_scripts config ;;
		0) break ;;
		*) warn "Invalid option: $opt" ;;
		esac
		read -n1 -rsp $'\nPress any key to continue...\n'
	done
}

main() {
	while (($# > 0)); do
		case "$1" in
		-n | --dry-run) DRY_RUN=true ;;
		-q | --quiet) QUIET=true ;;
		-d | --debug) DEBUG=true ;;
		*) break ;;
		esac
		shift
	done

	cd "$DIR"
	if (($# > 0)); then
		case "$1" in
		-h | --help | help)
			usage
			return
			;;
		list) ;;
		*)
			acquire_lock
			ensure_requirements
			;;
		esac
		cli "$@"
		return
	fi
	acquire_lock
	ensure_requirements
	menu
}
main "$@"
