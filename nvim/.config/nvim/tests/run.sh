#!/bin/sh
# Runs this config's tests: tests/run.sh [FILE...], every tests/*_test.lua without a FILE.
#
# Each file runs in a headless Neovim that loads this whole config, with config, data, state,
# vault and home folders of its own in a temporary folder. The installed plugins are used
# through links, and tests/bin holds fakes for the commands that reach the Trash, the network
# or the clipboard.
set -eu
tests=$(cd "$(dirname "$0")" && pwd -P)
config=$(dirname "$tests")
installed=${NVIM_TEST_DATA:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim}
[ -d "$installed/lazy" ] || { echo "run.sh: no plugins in $installed; set NVIM_TEST_DATA" >&2; exit 1; }

run() (
  dir=$(mktemp -d "${TMPDIR:-/tmp}/nvim-test.XXXXXX")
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

status=0
if [ $# -eq 0 ]; then set -- "$tests"/*_test.lua; fi
for file; do
  file=$(cd "$(dirname "$file")" && pwd -P)/$(basename "$file")
  echo "== $(basename "$file")"
  run "$file" || status=1
done
exit $status
