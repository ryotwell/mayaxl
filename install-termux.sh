#!/data/data/com.termux/files/usr/bin/bash
set -e

REPO="ryotwell/mayaxl"
BINARY="mayaxl-linux-arm64"
INSTALL_DIR="$HOME/.local/bin"
INSTALL_PATH="$INSTALL_DIR/mayaxl"
BIN_PATH="$INSTALL_DIR/mayaxl.bin"
VERSION_FILE="$INSTALL_DIR/.mayaxl-version"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${CYAN}[*]${RESET} $1"; }
success() { echo -e "${GREEN}[✓]${RESET} $1"; }
warn()    { echo -e "${YELLOW}[!]${RESET} $1"; }
error()   { echo -e "${RED}[✗]${RESET} $1"; exit 1; }

CMD="${1:-install}"

# ──────────────────────────────────────────────
# Standalone glibc-runner installer
# Can be used independently without installing mayaxl:
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/ryotwell/mayaxl/main/install-termux.sh) glibc-runner
#
# Or as a one-liner for automation scripts:
#
#   pkg install -y glibc-runner && bash -c 'glibc-runner --version'
# ──────────────────────────────────────────────
install_glibc_runner() {
  if command -v glibc-runner &>/dev/null; then
    success "glibc-runner is already installed ($(glibc-runner --version 2>/dev/null || echo 'unknown version'))"
    return 0
  fi

  info "Updating package lists..."
  pkg update -y 2>/dev/null || true

  info "Installing glibc-runner..."
  pkg install -y glibc-runner || error "Failed to install glibc-runner"

  if command -v glibc-runner &>/dev/null; then
    success "glibc-runner installed successfully ($(glibc-runner --version 2>/dev/null || echo 'ready'))"
  else
    error "glibc-runner installation completed but binary not found in PATH"
  fi
}

echo -e "${BOLD}"
echo "  ┌─────────────────────────────┐"
echo "  │   mayaxl installer (Termux) │"
echo "  └─────────────────────────────┘"
echo -e "${RESET}"

ARCH=$(uname -m)
if [ "$ARCH" != "aarch64" ]; then
  error "Only ARM64 (aarch64) is supported. Your architecture: $ARCH"
fi

fetch_latest() {
  curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep '"tag_name"' \
    | sed -E 's/.*"([^"]+)".*/\1/'
}

download_and_install() {
  local version="$1"

  install_glibc_runner

  local url="https://github.com/$REPO/releases/download/$version/$BINARY"
  local drizzle_url="https://github.com/$REPO/releases/download/$version/drizzle.tar.gz"
  local tmp="$(mktemp)"

  info "Downloading $BINARY ($version)..."
  curl -fsSL --progress-bar -o "$tmp" "$url" || error "Failed to download binary"
  chmod +x "$tmp"

  local glibc_ld="/data/data/com.termux/files/usr/glibc/lib/ld-linux-aarch64.so.1"
  if [ -f "$glibc_ld" ] && command -v patchelf &>/dev/null; then
    info "Patching ELF interpreter..."
    patchelf --set-interpreter "$glibc_ld" "$tmp" 2>/dev/null || true
  fi

  mkdir -p "$INSTALL_DIR"
  mv "$tmp" "$BIN_PATH"
  chmod +x "$BIN_PATH"

  cat > "$INSTALL_PATH" <<'WRAPPER_EOF'
#!/data/data/com.termux/files/usr/bin/bash
exec glibc-runner "$HOME/.local/bin/mayaxl.bin" "$@"
WRAPPER_EOF
  chmod +x "$INSTALL_PATH"

  info "Downloading drizzle migrations..."
  local tmp_drizzle="$(mktemp)"
  if curl -fsSL --progress-bar -o "$tmp_drizzle" "$drizzle_url" 2>/dev/null; then
    tar -xzf "$tmp_drizzle" -C "$INSTALL_DIR"
    rm -f "$tmp_drizzle"
    success "Migrations extracted to $INSTALL_DIR/drizzle"
  else
    warn "drizzle.tar.gz not found (install from source or copy manually)"
  fi

  echo "$version" > "$VERSION_FILE"
}

if [ "$CMD" = "glibc-runner" ]; then
  install_glibc_runner

elif [ "$CMD" = "update" ]; then
  if [ ! -f "$BIN_PATH" ]; then
    error "mayaxl is not installed. Run the installer without arguments first."
  fi

  CURRENT=""
  if [ -f "$VERSION_FILE" ]; then
    CURRENT=$(cat "$VERSION_FILE")
  fi

  info "Checking for updates..."
  LATEST=$(fetch_latest)
  if [ -z "$LATEST" ]; then
    error "Failed to fetch latest version. Check your internet connection."
  fi

  if [ "$CURRENT" = "$LATEST" ]; then
    success "Already up to date ($LATEST)"
    exit 0
  fi

  if [ -n "$CURRENT" ]; then
    info "Updating $CURRENT → $LATEST"
  else
    info "Updating to $LATEST"
  fi

  download_and_install "$LATEST"

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl updated to $LATEST!${RESET}"
  echo ""

elif [ "$CMD" = "uninstall" ]; then
  info "Uninstalling mayaxl..."

  rm -f "$INSTALL_PATH" "$BIN_PATH" "$VERSION_FILE"
  rm -rf "$INSTALL_DIR/drizzle"
  success "Removed binaries and migrations"
  warn "Database at /data/data/com.termux/files/home/.local/bin/mayaxl.db kept"

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl uninstalled!${RESET}"
  echo ""

else
  info "Fetching latest release from GitHub..."
  LATEST=$(fetch_latest)
  if [ -z "$LATEST" ]; then
    error "Failed to fetch latest version. Check your internet connection."
  fi
  success "Latest version: $LATEST"

  download_and_install "$LATEST"

  SHELL_RC="$HOME/.bashrc"
  if [[ "$SHELL" == *zsh* ]]; then
    SHELL_RC="$HOME/.zshrc"
  fi

  if ! grep -q "$INSTALL_DIR" "$SHELL_RC" 2>/dev/null; then
    echo '' >> "$SHELL_RC"
    echo "export PATH=\"\$HOME/.local/bin:\$PATH\"" >> "$SHELL_RC"
    warn "PATH updated in $SHELL_RC. Run: source $SHELL_RC"
  fi

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl $LATEST installed successfully!${RESET}"
  echo ""
  echo -e "  Run with:       ${CYAN}mayaxl${RESET}"
  echo -e "  Update with:    ${CYAN}bash <(curl -fsSL https://raw.githubusercontent.com/$REPO/main/install-termux.sh) update${RESET}"
  echo -e "  Uninstall with: ${CYAN}bash <(curl -fsSL https://raw.githubusercontent.com/$REPO/main/install-termux.sh) uninstall${RESET}"
  if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
    echo -e "  Add to PATH:    ${YELLOW}source $SHELL_RC${RESET}"
  fi
  echo ""
fi
