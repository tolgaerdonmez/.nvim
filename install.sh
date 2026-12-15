#!/usr/bin/env bash
# Installs nvim-portable next to any existing Neovim setup. Safe to run again.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
APP=nvim-portable
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/$APP"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/$APP"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/$APP"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/$APP"
TOOLS="$DATA/tools"
LAUNCHER="$HOME/.local/bin/nvp"
LAUNCHER_MARK="# nvim-portable launcher"
# shellcheck source=scripts/versions.sh
. "$ROOT/scripts/versions.sh"

ASSUME_YES=0
WITHOUT_GO=0
WITHOUT_RUST=0

usage() {
  cat <<EOF
Usage: ./install.sh [command] [options]

  install          Download and set up everything (default)
  check            Report pass/fail for every part
  uninstall        Remove everything this script installed
  icons on|off     Use Nerd Font icons, or plain text (default)

  -y, --yes        Do not ask for confirmation
  --without-go     Skip the Go language server and debugger
  --without-rust   Skip the Rust language server and debugger
EOF
}

# Go marks what it downloads read-only, which stops a plain rm.
remove() {
  chmod -R u+w "$@" 2>/dev/null || true
  rm -rf "$@"
}

say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

confirm() {
  [ "$ASSUME_YES" = 1 ] && return 0
  [ -t 0 ] || die "this needs a yes/no answer; run it in a terminal or add --yes"
  local answer
  read -r -p "$1 [y/N] " answer
  [[ "$answer" =~ ^[Yy] ]]
}

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) P=0 NVIM_OS=macos-arm64 RG_OS=aarch64-apple-darwin NODE_OS=darwin-arm64 TS_OS=macos-arm64 ;;
  Darwin-x86_64) P=1 NVIM_OS=macos-x86_64 RG_OS=x86_64-apple-darwin NODE_OS=darwin-x64 TS_OS=macos-x64 ;;
  Linux-aarch64 | Linux-arm64) P=2 NVIM_OS=linux-arm64 RG_OS=aarch64-unknown-linux-musl NODE_OS=linux-arm64 TS_OS=linux-arm64 ;;
  Linux-x86_64) P=3 NVIM_OS=linux-x86_64 RG_OS=x86_64-unknown-linux-musl NODE_OS=linux-x64 TS_OS=linux-x64 ;;
  *) die "unsupported platform: $(uname -s) $(uname -m)" ;;
esac
OS=$(uname -s)

# --- prerequisites -----------------------------------------------------------

# Homebrew, Go and Rust may be installed without the shell profile knowing about them yet.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:/usr/local/go/bin:${CARGO_HOME:-$HOME/.cargo}/bin"

# Go 1.21 and later can fetch the newer toolchain used to compile gopls by itself.
have_go() {
  local version
  command -v go >/dev/null || return 1
  version=$(go env GOVERSION 2>/dev/null) || return 1
  [[ "$version" =~ ^go1\.([0-9]+) ]] && [ "${BASH_REMATCH[1]}" -ge 21 ]
}

have_build_tools() {
  # On macOS /usr/bin/git and friends exist as stubs even when nothing is installed.
  if [ "$OS" = Darwin ]; then xcode-select -p >/dev/null 2>&1 || return 1; fi
  command -v git >/dev/null && command -v make >/dev/null && command -v cc >/dev/null
}

linux_hint() {
  if command -v apt-get >/dev/null; then
    say "  sudo apt-get install -y git curl tar unzip build-essential golang-go"
  elif command -v dnf >/dev/null; then
    say "  sudo dnf install -y git curl tar unzip gcc make golang"
  elif command -v pacman >/dev/null; then
    say "  sudo pacman -S --needed git curl tar unzip base-devel go"
  else
    say "  git, curl, tar, unzip, make, a C compiler and Go, from your package manager"
  fi
}

check_prerequisites() {
  local tool
  for tool in curl tar gzip; do
    command -v "$tool" >/dev/null || die "$tool is missing; install it first"
  done
  # The Rust debugger is only published as a zip file.
  [ "$WITHOUT_RUST" = 1 ] || command -v unzip >/dev/null ||
    die "unzip is missing; install it first, or skip Rust support with ./install.sh --without-rust"

  if ! have_build_tools; then
    say "Missing: git, make or a C compiler (needed to download plugins and compile the syntax parsers)."
    if [ "$OS" = Darwin ]; then
      say "Apple's Command Line Tools provide all three."
      if confirm "Open the Command Line Tools installer now?"; then
        xcode-select --install || true
      fi
      die "run ./install.sh again when the Command Line Tools are installed (xcode-select --install)"
    fi
    linux_hint
    die "install the packages above, then run ./install.sh again"
  fi

  if [ "$WITHOUT_GO" = 0 ] && ! have_go; then
    say "Missing: Go 1.21 or newer (needed by the Go language server and debugger)."
    if [ "$OS" = Darwin ] && command -v brew >/dev/null; then
      confirm "Install it with 'brew install go'?" || die "to continue without Go support, run ./install.sh --without-go"
      brew install go
      hash -r
      have_go || die "Go is still missing or too old after 'brew install go'"
    else
      if [ "$OS" = Darwin ]; then
        say "  Homebrew is not installed. Get Go from https://go.dev/dl or Homebrew from https://brew.sh"
      else
        linux_hint
      fi
      die "install Go and run ./install.sh again, or skip Go support with ./install.sh --without-go"
    fi
  fi
}

# --- downloads ---------------------------------------------------------------

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

# fetch URL SHA256 FILE
fetch() {
  curl -fL --retry 3 --connect-timeout 20 --progress-bar -o "$3" "$1" || die "download failed: $1"
  local actual
  actual=$(sha256 "$3")
  [ "$actual" = "$2" ] || die "checksum mismatch for $1 (expected $2, got $actual)"
}

# install_archive NAME VERSION URL SHA256: unpack into tools/NAME-VERSION and point tools/NAME at it.
install_archive() {
  local dir="$TOOLS/$1-$2"
  if [ ! -d "$dir" ]; then
    say "$1 $2"
    fetch "$3" "$4" "$WORK/$1.tar.gz"
    mkdir "$WORK/$1"
    tar -xzf "$WORK/$1.tar.gz" -C "$WORK/$1" --strip-components 1
    mv "$WORK/$1" "$dir"
  else
    say "$1 $2 (already installed)"
  fi
  ln -sfn "$1-$2" "$TOOLS/$1"
}

# install_binary NAME VERSION URL SHA256: the same for a single compressed program.
install_binary() {
  local dir="$TOOLS/$1-$2"
  if [ ! -x "$dir/$1" ]; then
    say "$1 $2"
    fetch "$3" "$4" "$WORK/$1.gz"
    mkdir -p "$dir"
    gzip -dc "$WORK/$1.gz" >"$WORK/$1"
    chmod +x "$WORK/$1"
    mv "$WORK/$1" "$dir/$1"
  else
    say "$1 $2 (already installed)"
  fi
  ln -sfn "$1-$2" "$TOOLS/$1"
}

install_tools() {
  step "Tools"
  install_archive nvim "$NVIM_VERSION" \
    "https://github.com/neovim/neovim/releases/download/v$NVIM_VERSION/nvim-$NVIM_OS.tar.gz" "${NVIM_SHA[$P]}"
  install_archive ripgrep "$RG_VERSION" \
    "https://github.com/BurntSushi/ripgrep/releases/download/$RG_VERSION/ripgrep-$RG_VERSION-$RG_OS.tar.gz" "${RG_SHA[$P]}"
  install_archive node "$NODE_VERSION" \
    "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-$NODE_OS.tar.gz" "${NODE_SHA[$P]}"
  mkdir -p "$TOOLS/bin"
  ln -sfn ../ripgrep/rg "$TOOLS/bin/rg"
  install_binary tree-sitter "$TREE_SITTER_VERSION" \
    "https://github.com/tree-sitter/tree-sitter/releases/download/v$TREE_SITTER_VERSION/tree-sitter-$TS_OS.gz" \
    "${TREE_SITTER_SHA[$P]}"
}

install_servers() {
  step "Language servers"
  # npm writes the lockfile copy last, so a matching copy means a finished install.
  if cmp -s "$ROOT/servers/package-lock.json" "$TOOLS/servers/package-lock.json"; then
    say "TypeScript, JavaScript and Python (already installed)"
  else
    say "TypeScript, JavaScript and Python"
    mkdir "$WORK/servers"
    cp "$ROOT/servers/package.json" "$WORK/servers/"
    cp "$ROOT/servers/package-lock.json" "$WORK/servers/"
    (
      cd "$WORK/servers"
      PATH="$TOOLS/node/bin:$PATH" npm_config_cache="$WORK/npm" npm_config_update_notifier=false \
        npm ci --ignore-scripts --no-audit --no-fund
    )
    rm -rf "$TOOLS/servers"
    mv "$WORK/servers" "$TOOLS/servers"
  fi

  if [ "$WITHOUT_GO" = 1 ]; then
    say "Go skipped (--without-go)"
    touch "$DATA/without-go"
  else
    rm -f "$DATA/without-go"
    install_go_tool gopls "$GOPLS_VERSION" golang.org/x/tools/gopls
    install_go_tool delve "$DELVE_VERSION" github.com/go-delve/delve/cmd/dlv
    remember go
  fi

  if [ "$WITHOUT_RUST" = 1 ]; then
    say "Rust skipped (--without-rust)"
    touch "$DATA/without-rust"
  else
    rm -f "$DATA/without-rust"
    install_binary rust-analyzer "$RUST_ANALYZER_VERSION" \
      "https://github.com/rust-lang/rust-analyzer/releases/download/$RUST_ANALYZER_VERSION/rust-analyzer-${RG_OS/musl/gnu}.gz" \
      "${RUST_ANALYZER_SHA[$P]}"
    remember cargo rustc
  fi
}

# Language servers and debuggers run these. For terminals whose PATH does not include them.
remember() {
  local tool
  mkdir -p "$TOOLS/fallback"
  for tool in "$@"; do
    if command -v "$tool" >/dev/null; then ln -sfn "$(command -v "$tool")" "$TOOLS/fallback/$tool"; fi
  done
}

# install_go_tool NAME VERSION PACKAGE
install_go_tool() {
  local dir="$TOOLS/$1-$2"
  if [ ! -d "$dir" ]; then
    say "$1 $2 (compiling, this takes a minute or two)"
    mkdir -p "$WORK/$1"
    (
      cd "$WORK"
      # Private caches, so nothing stays behind in the user's Go directories.
      env -u GOOS -u GOARCH GOTOOLCHAIN="go$GO_TOOLCHAIN_VERSION" GOWORK=off GOFLAGS=-modcacherw \
        GOBIN="$WORK/$1" GOPATH="$WORK/go" GOMODCACHE="$WORK/go/pkg/mod" GOCACHE="$WORK/gocache" \
        go install "$3@v$2"
    )
    mv "$WORK/$1" "$dir"
  else
    say "$1 $2 (already installed)"
  fi
  ln -sfn "$1-$2" "$TOOLS/$1"
}

install_debuggers() {
  step "Debuggers"
  install_archive js-debug "$JS_DEBUG_VERSION" \
    "https://github.com/microsoft/vscode-js-debug/releases/download/v$JS_DEBUG_VERSION/js-debug-dap-v$JS_DEBUG_VERSION.tar.gz" \
    "$JS_DEBUG_SHA"
  install_archive debugpy "$DEBUGPY_VERSION" "$DEBUGPY_URL" "$DEBUGPY_SHA"

  [ "$WITHOUT_RUST" = 0 ] || return 0
  local dir="$TOOLS/codelldb-$CODELLDB_VERSION"
  if [ ! -d "$dir" ]; then
    say "codelldb $CODELLDB_VERSION"
    fetch "https://github.com/vadimcn/codelldb/releases/download/v$CODELLDB_VERSION/codelldb-$NODE_OS.vsix" \
      "${CODELLDB_SHA[$P]}" "$WORK/codelldb.zip"
    unzip -q "$WORK/codelldb.zip" -d "$WORK/codelldb"
    mv "$WORK/codelldb/extension" "$dir"
  else
    say "codelldb $CODELLDB_VERSION (already installed)"
  fi
  ln -sfn "codelldb-$CODELLDB_VERSION" "$TOOLS/codelldb"
}

# Rust support is installed either way, because the toolchain can follow at any time.
rust_hint() {
  [ ! -e "$DATA/without-rust" ] || return 0
  local sysroot
  if ! command -v cargo >/dev/null || ! sysroot=$(rustc --print sysroot 2>/dev/null); then
    say "Rust projects need cargo and rustc, which are not in PATH. Get them from https://rustup.rs, then run:"
    say "  rustup component add rust-src"
  elif [ ! -d "${RUST_SRC_PATH:-$sysroot/lib/rustlib/src/rust/library}" ]; then
    say "The Rust toolchain has no rust-src, which navigation needs for the standard library:"
    say "  rustup component add rust-src"
  fi
}

# Delve and LLDB control another process, which macOS only allows developers to do.
debug_hint() {
  [ "$OS" = Darwin ] && { [ ! -e "$DATA/without-go" ] || [ ! -e "$DATA/without-rust" ]; } || return 0
  DevToolsSecurity -status 2>/dev/null | grep -q enabled && return 0
  say "Go and Rust debugging: macOS asks for your password the first time, because Developer Mode is off."
  say "  To avoid that, run this yourself (needs an administrator): sudo DevToolsSecurity -enable"
  if ! dseditgroup -o checkmember -m "$(id -un)" _developer >/dev/null 2>&1; then
    say "  Your account is not in the developer group either: sudo dseditgroup -o edit -a \"$(id -un)\" -t user _developer"
  fi
}

install_plugins() {
  step "Plugins and syntax parsers"
  local lazy="$DATA/lazy/lazy.nvim" commit
  commit=$(sed -n 's/.*"lazy.nvim".*"commit": "\([0-9a-f]*\)".*/\1/p' "$ROOT/lazy-lock.json")
  [ -n "$commit" ] || die "lazy-lock.json has no entry for lazy.nvim"
  if [ ! -d "$lazy" ]; then
    mkdir -p "$DATA/lazy"
    git clone --quiet --filter=blob:none --no-checkout https://github.com/folke/lazy.nvim.git "$WORK/lazy.nvim"
    git -C "$WORK/lazy.nvim" checkout --quiet "$commit"
    mv "$WORK/lazy.nvim" "$lazy"
  fi

  # lazy.nvim rewrites its lockfile while it works. Give it a copy, so that a plugin which
  # fails to download cannot drop its pin from the repository.
  local phase
  for phase in plugins parsers; do
    cp "$ROOT/lazy-lock.json" "$WORK/lazy-lock.json"
    PATH="$TOOLS/tree-sitter:$PATH" NVIM_APPNAME="$APP" NVIM_PORTABLE_INSTALL="$phase" \
      NVIM_PORTABLE_LOCKFILE="$WORK/lazy-lock.json" NVIM_PORTABLE_ICONS=1 GIT_TERMINAL_PROMPT=0 \
      "$TOOLS/nvim/bin/nvim" --headless -c "luafile $ROOT/scripts/bootstrap.lua" </dev/null ||
      die "installing $phase failed; running ./install.sh again continues where it stopped"
  done
}

# --- commands ----------------------------------------------------------------

is_ours() { [ -f "$1" ] && grep -qF "$LAUNCHER_MARK" "$1"; }

do_install() {
  if [ -e "$CONFIG" ] || [ -L "$CONFIG" ]; then
    [ -L "$CONFIG" ] && [ "$(readlink "$CONFIG")" = "$ROOT" ] ||
      die "$CONFIG already exists and does not point at this clone; move it away or run uninstall from the other clone"
  fi
  if [ -e "$LAUNCHER" ] || [ -L "$LAUNCHER" ]; then
    is_ours "$LAUNCHER" || die "$LAUNCHER already exists and belongs to something else"
  fi

  check_prerequisites

  say "This installs nvim-portable:"
  say "  $DATA"
  say "      Neovim $NVIM_VERSION, ripgrep $RG_VERSION, Node $NODE_VERSION, tree-sitter $TREE_SITTER_VERSION,"
  say "      language servers, debuggers, plugins and syntax parsers (private copies, about 700 MB)"
  say "  $CONFIG -> $ROOT"
  say "  $LAUNCHER"
  say "An existing Neovim and its configuration are not touched."
  confirm "Continue?" || die "nothing was installed"

  mkdir -p "$TOOLS" "$(dirname "$CONFIG")" "$(dirname "$LAUNCHER")"
  # Same filesystem as the destination, so every finished part moves into place in one step.
  remove "$DATA"/installing.*
  WORK=$(mktemp -d "$DATA/installing.XXXXXX")
  trap 'remove "$WORK"' EXIT

  install_tools
  install_servers
  install_debuggers
  ln -sfn "$ROOT" "$CONFIG"
  install_plugins

  cat >"$LAUNCHER" <<EOF
#!/bin/sh
$LAUNCHER_MARK
unset VIM VIMRUNTIME
NVIM_APPNAME=$APP exec "\${XDG_DATA_HOME:-\$HOME/.local/share}/$APP/tools/nvim/bin/nvim" "\$@"
EOF
  chmod +x "$LAUNCHER"

  step "Done"
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) say "Start it with: nvp" ;;
    *)
      say "Start it with: $LAUNCHER"
      say "To type just 'nvp', add this to your shell profile:"
      say "  export PATH=\"\$HOME/.local/bin:\$PATH\""
      ;;
  esac
  say "Verify it with: ./install.sh check"
  debug_hint
  rust_hint
  if ! command -v uv >/dev/null; then
    say "Python debugging uses the project's .venv, which uv creates. uv is not installed (brew install uv)."
  fi
}

do_check() {
  local failed=0
  [ -x "$TOOLS/nvim/bin/nvim" ] || die "nvim-portable is not installed; run ./install.sh"
  [ -x "$LAUNCHER" ] || die "$LAUNCHER is missing; run ./install.sh"
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/nvp-check.XXXXXX")
  trap 'rm -rf "$WORK"' EXIT
  cp -R "$ROOT/tests/fixtures" "$WORK/fixtures"
  NVIM_PORTABLE_CHECK="$WORK/fixtures" NVIM_PORTABLE_VERSIONS="$NVIM_VERSION $RG_VERSION $NODE_VERSION $GOPLS_VERSION $DELVE_VERSION" \
    "$LAUNCHER" --headless -c "luafile $ROOT/scripts/check.lua" </dev/null || failed=1
  debug_hint
  return "$failed"
}

do_uninstall() {
  local path targets=()
  if [ -L "$CONFIG" ]; then targets+=("$CONFIG"); fi
  if is_ours "$LAUNCHER"; then targets+=("$LAUNCHER"); fi
  for path in "$DATA" "$STATE" "$CACHE"; do
    if [ -d "$path" ]; then targets+=("$path"); fi
  done
  if [ "${#targets[@]}" = 0 ]; then
    say "Nothing to remove."
    return
  fi
  say "This removes:"
  printf '  %s\n' "${targets[@]}"
  confirm "Continue?" || die "nothing was removed"
  remove "${targets[@]}"
  say "Removed. This clone ($ROOT) and anything installed with Homebrew are still there."
}

do_icons() {
  mkdir -p "$DATA"
  case "${1:-}" in
    on) touch "$DATA/icons-on" ;;
    off) rm -f "$DATA/icons-on" ;;
    *) die "use: ./install.sh icons on|off" ;;
  esac
  say "Icons are $1. Restart nvp to see the change."
}

COMMAND=
ICONS=
while [ $# -gt 0 ]; do
  case "$1" in
    install | check | uninstall) COMMAND=$1 ;;
    icons)
      COMMAND=icons ICONS=${2:-}
      if [ $# -gt 1 ]; then shift; fi
      ;;
    -y | --yes) ASSUME_YES=1 ;;
    --without-go) WITHOUT_GO=1 ;;
    --without-rust) WITHOUT_RUST=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

case "${COMMAND:-install}" in
  install) do_install ;;
  check) do_check ;;
  uninstall) do_uninstall ;;
  icons) do_icons "$ICONS" ;;
esac
