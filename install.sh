#!/bin/bash
set -e

REPO="ryotwell/mayaxl"
INSTALL_DIR="$HOME/.local/bin"
INSTALL_PATH="$INSTALL_DIR/mayaxl"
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

OS=$(uname -s)
ARCH=$(uname -m)

case "$OS-$ARCH" in
  Linux-x86_64)   BINARY="mayaxl-linux-x64";    DB_DIR="$HOME/.local/share/mayaxl" ;;
  Linux-aarch64)  BINARY="mayaxl-linux-arm64";  DB_DIR="$HOME/.local/share/mayaxl" ;;
  Darwin-x86_64)  BINARY="mayaxl-darwin-x64";   DB_DIR="$HOME/Library/Application Support/mayaxl" ;;
  Darwin-arm64)   BINARY="mayaxl-darwin-arm64";  DB_DIR="$HOME/Library/Application Support/mayaxl" ;;
  *)              error "Unsupported platform: $OS-$ARCH" ;;
esac

CMD="${1:-install}"

echo -e "${BOLD}"
echo "  ┌──────────────────────────────────┐"
echo "  │   mayaxl installer (Linux/macOS) │"
echo "  └──────────────────────────────────┘"
echo -e "${RESET}"

fetch_latest() {
  curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
    | grep '"tag_name"' \
    | sed -E 's/.*"([^"]+)".*/\1/'
}

download_and_install() {
  local version="$1"
  local url="https://github.com/$REPO/releases/download/$version/$BINARY"
  local drizzle_url="https://github.com/$REPO/releases/download/$version/drizzle.tar.gz"
  local tmp_bin
  tmp_bin="$(mktemp)"

  info "Downloading $BINARY ($version)..."
  curl -fsSL --progress-bar -o "$tmp_bin" "$url" || error "Failed to download binary"
  chmod +x "$tmp_bin"

  mkdir -p "$INSTALL_DIR"
  mv "$tmp_bin" "$INSTALL_PATH"

  info "Downloading drizzle migrations..."
  local tmp_drizzle
  tmp_drizzle="$(mktemp)"
  mkdir -p "$DB_DIR"
  if curl -fsSL --progress-bar -o "$tmp_drizzle" "$drizzle_url" 2>/dev/null; then
    tar -xzf "$tmp_drizzle" -C "$DB_DIR"
    rm -f "$tmp_drizzle"
    success "Migrations extracted to $DB_DIR/drizzle"
  else
    warn "drizzle.tar.gz not found (install from source or copy manually)"
  fi

  echo "$version" > "$VERSION_FILE"
  success "Installed to $INSTALL_PATH"
}

if [ "$CMD" = "update" ]; then
  if [ ! -f "$INSTALL_PATH" ]; then
    error "mayaxl is not installed. Run the installer without arguments first."
  fi

  CURRENT=""
  [ -f "$VERSION_FILE" ] && CURRENT=$(cat "$VERSION_FILE")

  info "Checking for updates..."
  LATEST=$(fetch_latest)
  [ -z "$LATEST" ] && error "Failed to fetch latest version. Check your internet connection."

  if [ "$CURRENT" = "$LATEST" ]; then
    success "Already up to date ($LATEST)"
    exit 0
  fi

  [ -n "$CURRENT" ] && info "Updating $CURRENT → $LATEST" || info "Updating to $LATEST"

  download_and_install "$LATEST"

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl updated to $LATEST!${RESET}"
  echo ""

elif [ "$CMD" = "uninstall" ]; then
  info "Uninstalling mayaxl..."

  rm -f "$INSTALL_PATH" "$VERSION_FILE"
  rm -rf "$DB_DIR/drizzle"
  success "Removed binary and migrations"
  warn "Database at $DB_DIR kept"

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl uninstalled!${RESET}"
  echo ""

else
  info "Fetching latest release from GitHub..."
  LATEST=$(fetch_latest)
  [ -z "$LATEST" ] && error "Failed to fetch latest version. Check your internet connection."
  success "Latest version: $LATEST"

  download_and_install "$LATEST"

  SHELL_RC="$HOME/.bashrc"
  [[ "$SHELL" == *zsh* ]] && SHELL_RC="$HOME/.zshrc"
  [[ "$OS" == "Darwin" && "$SHELL" != *bash* ]] && SHELL_RC="$HOME/.zshrc"

  if ! grep -q "$INSTALL_DIR" "$SHELL_RC" 2>/dev/null; then
    echo '' >> "$SHELL_RC"
    echo "export PATH=\"\$HOME/.local/bin:\$PATH\"" >> "$SHELL_RC"
    warn "PATH updated in $SHELL_RC. Run: source $SHELL_RC"
  fi

  echo ""
  echo -e "${GREEN}${BOLD}✓ mayaxl $LATEST installed on $OS ($ARCH)!${RESET}"
  echo ""
  echo -e "  Binary:         ${CYAN}$INSTALL_PATH${RESET}"
  echo -e "  Drizzle:        ${CYAN}$DB_DIR/drizzle${RESET}"
  echo -e "  Database:       ${CYAN}$DB_DIR/mayaxl.db${RESET}"
  echo ""
  echo -e "  Run with:       ${CYAN}mayaxl${RESET}"
  echo -e "  Update with:    ${CYAN}bash <(curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh) update${RESET}"
  echo -e "  Uninstall with: ${CYAN}bash <(curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh) uninstall${RESET}"
  if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
    echo -e "  Add to PATH:    ${YELLOW}source $SHELL_RC${RESET}"
  fi
  echo ""
fi
