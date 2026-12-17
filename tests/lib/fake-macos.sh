# Sourced by tests that drive a script guarded by require_macos (scripts/common.sh).
# Off macOS it puts a `uname` shim first on PATH that answers "Darwin" to `uname -s`
# and hands every other call to the real uname, plus a no-op `brew` when none is
# installed, so the suite runs on a Linux CI runner. On a Mac it does nothing. The shipped scripts are not changed: they still
# refuse to run on a real non-Mac machine.
# Usage: source "$ROOT/tests/lib/fake-macos.sh" "$TEST_ROOT"
if [ "$(uname -s)" != "Darwin" ]; then
  _tsb_real_uname="$(command -v uname)"
  mkdir -p "$1/fake-macos"
  printf '#!/bin/sh\nif [ "$#" -eq 0 ] || [ "$*" = "-s" ]; then echo Darwin; else exec "%s" "$@"; fi\n' \
    "$_tsb_real_uname" > "$1/fake-macos/uname"
  chmod +x "$1/fake-macos/uname"
  # Homebrew is the Mac's package manager; the guarded scripts stop without it.
  # A no-op stand-in is enough: the tests only run them with --dry-run.
  if ! command -v brew >/dev/null 2>&1; then
    printf '#!/bin/sh\nexit 0\n' > "$1/fake-macos/brew"
    chmod +x "$1/fake-macos/brew"
  fi
  export PATH="$1/fake-macos:$PATH"
fi
