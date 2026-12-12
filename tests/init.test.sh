#!/usr/bin/env bash
# Smoke checks for init.sh (non-interactive paths only). Run: bash tests/init.test.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fail=0
check() { # desc, expected rc, cmd...
	local d=$1 want=$2 rc
	shift 2
	"$@" >/dev/null 2>&1
	rc=$?
	if ((rc == want)); then echo "ok   $d"; else echo "FAIL $d (rc=$rc, want $want)"; fail=1; fi
}
check "syntax"                    0 bash -n init.sh
check "help"                      0 ./init.sh --help
check "list all sections"         0 ./init.sh list
check "list unknown section"      1 ./init.sh list nope
check "run missing script"        1 ./init.sh run config nope
check "run rejects path traversal" 1 ./init.sh run config ../../init
check "run needs a name"          1 ./init.sh run config
check "dry-run all never executes" 0 ./init.sh --dry-run run config all
check "unknown command"           1 ./init.sh bogus

# Script standards: identical preamble, executable, syntax-valid
ref=$(sed -n 1,37p linux/debian/app/terminal/nvim.sh | md5sum)
for f in linux/debian/app/*/*.sh linux/debian/config/*.sh; do
	[[ "$(sed -n 1,37p "$f" | md5sum)" == "$ref" ]] || { echo "FAIL preamble differs: $f"; fail=1; }
	[[ -x "$f" ]] || { echo "FAIL not executable: $f"; fail=1; }
	bash -n "$f" || { echo "FAIL syntax: $f"; fail=1; }
done
exit $fail
