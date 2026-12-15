#!/usr/bin/env bash
# Installs the committed state of this repository into a throwaway home directory and tests it there.
# Nothing outside that directory is read or written. Needs the network, Go, Rust with rust-src,
# uv, git and a C compiler.
# On macOS a password may be asked once, when Delve or LLDB starts the first program.
set -uo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
# In /tmp, because js-debug puts sockets in the temporary directory and their paths must stay below 104 characters.
root=$(cd "$(mktemp -d /tmp/nvp-test.XXXXXX)" && pwd -P)
home="$root/home"
data="$home/.local/share/nvim-portable"
# Where the README puts it. Search tools treat hidden directories differently.
clone="$home/.nvim"
failed=0
trap 'if [ "$failed" = 0 ]; then rm -rf "$root"; else echo "kept for inspection: $root"; fi' EXIT

mkdir -p "$home" "$root/path" "$root/tmp"
# Only Go, uv and the Rust toolchain are taken from this machine, next to what the system itself ships.
ln -s "$(command -v go)" "$root/path/go"
uv=$(command -v uv) || { echo "uv is needed for the Python debugging tests" >&2; exit 1; }
ln -s "$uv" "$root/path/uv"
# Not the rustup command, which looks for its toolchains in the home directory.
rust=$(rustc --print sysroot) || { echo "Rust is needed for its tests" >&2; exit 1; }

isolated() {
  env -i HOME="$home" USER=tester TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 TMPDIR="$root/tmp" \
    UV_PYTHON_INSTALL_DIR="$root/uv/python" UV_CACHE_DIR="$root/uv/cache" \
    CARGO_BUILD_JOBS=4 \
    PATH="$root/path:$rust/bin:/usr/bin:/bin:/usr/sbin:/sbin:$data/tools/node/bin" "$@"
}

offline() {
  if [ "$(uname -s)" = Darwin ]; then
    isolated /usr/bin/sandbox-exec -f "$repo/tests/offline.sb" "$@"
  else
    isolated unshare --map-root-user --net sh -c 'ip link set lo up; exec "$@"' sh "$@"
  fi
}

# step NAME COMMAND...: prints ok or FAIL, and the output only when it failed.
step() {
  local name=$1 began=$SECONDS
  shift
  if "$@" >"$root/step.log" 2>&1; then
    printf 'ok    %s (%ss)\n' "$name" "$((SECONDS - began))"
  else
    printf 'FAIL  %s\n' "$name"
    tail -60 "$root/step.log"
    failed=1
  fi
}

# Same as step, but the output is the interesting part.
show() {
  local name=$1
  shift
  printf '\n--- %s\n' "$name"
  "$@" || failed=1
}

pins_honoured() {
  local name commit actual count=0
  while read -r name commit; do
    actual=$(git -C "$data/lazy/$name" rev-parse HEAD) || return 1
    if [ "$actual" != "$commit" ]; then
      echo "$name is at $actual instead of $commit"
      return 1
    fi
    count=$((count + 1))
  done < <(sed -n 's/^  "\([^"]*\)".*"commit": "\([0-9a-f]*\)".*/\1 \2/p' "$clone/lazy-lock.json")
  [ "$count" -gt 15 ] && [ "$count" = "$(find "$data/lazy" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" ]
}

clone_clean() {
  local changes
  changes=$(git -C "$clone" status --porcelain) && [ -z "$changes" ] || {
    echo "$changes"
    return 1
  }
}

network_blocked() { ! offline curl -sS --max-time 10 -o /dev/null https://github.com; }

damage() {
  rm -rf "$data/lazy/plenary.nvim" "$data/site/parser/go.so"
  git -C "$data/lazy/which-key.nvim" fetch -q --depth 1 origin main &&
    git -C "$data/lazy/which-key.nvim" checkout -q FETCH_HEAD &&
    ! pins_honoured
}

existing_files() { (cd "$home" && find .config .local -type f -o -type l | LC_ALL=C sort | xargs shasum); }

no_leftovers() {
  existing_files >"$root/after" && diff "$root/before" "$root/after"
}

nothing_running() {
  sleep 1
  ! pgrep -fl "$root/home"
}

# The projects to debug, as a person would have them: installed, with the server's language tools.
prepare_debug_projects() {
  projects="$root/tmp/projects"
  cp -R "$clone/tests/fixtures-debug" "$projects" &&
    (cd "$projects/rust" && isolated cargo build --quiet) &&
    (cd "$projects/python" && isolated "$uv" sync --quiet) &&
    (cd "$projects/typescript" && isolated npm ci --no-audit --no-fund && isolated node node_modules/typescript/bin/tsc) &&
    (cd "$projects/javascript" && isolated npm ci --no-audit --no-fund)
}

debugging() {
  isolated env NVIM_LOG_FILE="$root/nvim.log" "$data/tools/nvim/bin/nvim" -l "$clone/tests/debug_spec.lua" \
    "$home/.local/bin/nvp" "$root/tmp/projects" "$@"
}

# The first time in a hidden directory, like the clone itself.
behaviour() {
  local copy="$root/tmp/.hidden/fixtures"
  if [ $# -gt 0 ]; then copy="$root/tmp/fixtures-$1"; fi
  mkdir -p "$(dirname "$copy")"
  cp -R "$clone/tests/fixtures" "$copy"
  isolated env NVIM_LOG_FILE="$root/nvim.log" "$data/tools/nvim/bin/nvim" -l "$clone/tests/spec.lua" "$home/.local/bin/nvp" "$copy" "$@"
}

# An existing setup that must neither be loaded nor changed.
mkdir -p "$home/.config/nvim" "$home/.local/share/nvim" "$home/.local/bin"
echo 'error("the existing Neovim configuration was loaded")' >"$home/.config/nvim/init.lua"
echo "existing data" >"$home/.local/share/nvim/keep"
existing_files >"$root/before"

install="$clone/install.sh"
echo "# $(git -C "$repo" log -1 --format='%h %s')"
step "fresh clone" git clone -q "file://$repo" "$clone"
step "install" isolated "$install" --yes
step "plugins are at exactly the locked commits" pins_honoured
step "the clone has no local changes" clone_clean
step "networking can be blocked" network_blocked
step "second install changes nothing and works offline" offline "$install" --yes
step "damaging the install is noticed" damage
step "installing again repairs it" isolated "$install" --yes
step "plugins are at the locked commits again" pins_honoured
step "the clone still has no local changes" clone_clean
# First, because uv also downloads a Python here that check uses.
step "debug projects are installed" prepare_debug_projects
show "check" isolated "$install" check
show "behaviour" behaviour
show "behaviour without network" behaviour offline
echo
show "debugging" debugging
show "debugging without network" debugging offline
echo
step "check without network" offline "$install" check
step "the clone still has no local changes" clone_clean
step "no process is left running" nothing_running
step "uninstall" isolated "$install" uninstall --yes
step "only the existing setup is left" no_leftovers

echo
if [ "$failed" = 0 ]; then echo "All good."; else echo "Something failed."; fi
exit "$failed"
