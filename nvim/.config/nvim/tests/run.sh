#!/bin/sh
# Runs this config's tests: tests/run.sh [FILE...], every tests/*_test.lua without a FILE.
#
# Each file runs in a headless Neovim that loads this whole config, with config, data, state,
# vault and home folders of its own in a temporary folder. The installed plugins are used
# through links, and tests/bin holds fakes for the commands that reach the Trash, the network
# or the clipboard. The files run side by side, TEST_JOBS at once: half the cores if unset.
#
# The temporary folders are trashed when every file passes, and named when one fails. With
# TEST_ROOT set they go in that folder and stay there.
set -eu
tests=$(cd "$(dirname "$0")" && pwd -P)
config=$(dirname "$tests")
installed=${NVIM_TEST_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim}
[ -d "$installed/lazy" ] || { echo "run.sh: no plugins in $installed; set NVIM_TEST_DATA" >&2; exit 1; }

run() (
  dir=$(mktemp -d "$TEST_ROOT/XXXXXX")
  dir=$(cd "$dir" && pwd -P)
  mkdir -p "$dir/config" "$dir/data/nvim" "$dir/state" "$dir/cache" "$dir/home" "$dir/work" "$dir/vault/§ Inbox"
  # A copy, because the theme tests write chadrc.lua.
  cp -R "$config" "$dir/config/nvim"
  for name in lazy site mason; do
    [ ! -e "$installed/$name" ] || ln -s "$installed/$name" "$dir/data/nvim/$name"
  done
  cp -R "$installed/base46" "$dir/data/nvim/base46"
  cd "$dir/work"
  env HOME="$dir/home" XDG_CONFIG_HOME="$dir/config" XDG_DATA_HOME="$dir/data" XDG_STATE_HOME="$dir/state" \
    XDG_CACHE_HOME="$dir/cache" VAULT_MAIN="$dir/vault" PROJECTS="$dir/work" TEST_DIR="$dir" \
    PATH="$tests/bin:$PATH" nvim --headless -i NONE -c "luafile $1" 2>&1
)

# One file, its output held back until it ends so that two files never mix.
if [ "${1:-}" = --one ]; then
  file=$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")
  status=0
  said=$(run "$file") || status=1
  printf '== %s\n%s\n' "$(basename "$file")" "$said"
  exit $status
fi

if [ $# -eq 0 ]; then
  # The slowest file goes first. Started late, it would run on alone after the others end.
  slowest=$tests/startup_test.lua
  if [ -e "$slowest" ]; then set -- "$slowest"; fi
  for file in "$tests"/*_test.lua; do
    [ "$file" = "$slowest" ] || set -- "$@" "$file"
  done
fi
kept=${TEST_ROOT:-}
TEST_ROOT=${TEST_ROOT:-$(mktemp -d "${TMPDIR:-/tmp}/nvim-test.XXXXXX")}
export TEST_ROOT
cores=$(getconf _NPROCESSORS_ONLN)
status=0
printf '%s\0' "$@" | xargs -0 -n 1 -P "${TEST_JOBS:-$(((cores + 1) / 2))}" "$tests/run.sh" --one || status=1
if [ $status -ne 0 ]; then
  echo "the folders of this run: $TEST_ROOT" >&2
elif [ -z "$kept" ] && command -v trash >/dev/null; then
  trash "$TEST_ROOT"
fi
exit $status
