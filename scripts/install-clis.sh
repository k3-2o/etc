#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"
export PATH="$BIN_DIR:$PATH"

manager=""
case "$(command -v apt-get || command -v dnf || command -v pacman || command -v zypper || command -v apk)" in
  */apt-get) manager=apt ;;
  */dnf) manager=dnf ;;
  */pacman) manager=pacman ;;
  */zypper) manager=zypper ;;
  */apk) manager=apk ;;
esac

if [ "$(id -u)" -eq 0 ]; then SUDO=""; else SUDO="sudo"; fi

ensure_fontdir() {
  mkdir -p "$HOME/.local/share/fonts"
}

install_font() {
  local name="$1" fonts="$HOME/.local/share/fonts"
  ensure_fontdir
  if ( cd "$fonts" && eget --all -f '*' -a "$name.zip" ryanoasis/nerd-fonts ); then
    if command -v fc-cache >/dev/null 2>&1; then
      fc-cache -f "$fonts" >/dev/null 2>&1
    fi
    compgen -G "$fonts/*$name*" >/dev/null
  fi
}

install_app() {
  local spec="$1" tmp
  tmp="$(mktemp -d)"
  if (
    cd "$tmp" \
      && EGET_BIN="$tmp" eget --download-only -a .deb "$spec" \
      && deb="$(ls "$tmp"/*.deb 2>/dev/null | head -1)" \
      && [ -n "$deb" ] \
      && $SUDO apt install -y "$deb"
  ); then
    rm -rf "$tmp"
    return 0
  fi
  rm -rf "$tmp"
  if EGET_BIN="$BIN_DIR" eget --asset AppImage --to "$BIN_DIR" "$spec"; then
    chmod +x "$BIN_DIR"/*.AppImage 2>/dev/null || true
    return 0
  fi
  return 1
}

sys_command() {
  case "$manager" in
    apt) echo apt-get install -y ;;
    dnf) echo dnf install -y ;;
    pacman) echo pacman -S --noconfirm ;;
    zypper) echo zypper -n install ;;
    apk) echo apk add ;;
    *) echo "" ;;
  esac
}

sys_update() {
  case "$manager" in
    apt) $SUDO apt-get update -qq ;;
    dnf) $SUDO dnf makecache -q ;;
    zypper) $SUDO zypper refresh -q ;;
    apk) $SUDO apk update -q ;;
  esac || true
}

ensure_eget() {
  command -v eget >/dev/null 2>&1 && return
  echo "bootstrap> eget"
  tmp="$(mktemp -d)"
  if (
    cd "$tmp" \
      && curl -fsSL -o eget.sh https://zyedidia.github.io/eget.sh \
      && echo "0e64b8a3c13f531da005096cc364ac77835bda54276fedef6c62f3dbdc1ee919  eget.sh" | sha256sum -c - >/dev/null 2>&1 \
      && bash eget.sh
  ); then
    [ -x "$tmp/eget" ] && mv "$tmp/eget" "$BIN_DIR/eget"
  fi
  rm -rf "$tmp"
  command -v eget >/dev/null 2>&1 || echo "✗ eget: https://github.com/zyedidia/eget"
}

ensure_webi() {
  command -v webi >/dev/null 2>&1 && return
  echo "bootstrap> webi"
  if ! curl -fsSL https://webi.sh/webi | sh; then
    echo "MANUAL webi: https://webinstall.dev"
  fi
}

exclude=""
manifest="clis.txt"
while [ $# -gt 0 ]; do
  case "$1" in
    --exclude) shift; exclude="${exclude}${exclude:+,}$1" ;;
    *) [ -f "$1" ] && manifest="$1" || { echo "unknown flag: $1" >&2; exit 1; } ;;
  esac
  shift
done
[ -f "$manifest" ] || { echo "usage: $0 [--exclude a,b] [clis.txt]" >&2; exit 1; }

ensure_eget
ensure_webi
[ -n "$manager" ] && sys_update

installed=0
skipped=0
failed=0
failures=()

while IFS= read -r line <&3 || [ -n "$line" ]; do
  case "$line" in ''|\#*) continue ;; esac
  read -r spec rest <<< "$line"
  tag="${spec%%:*}"
  spec="${spec#*:}"
  read -r bin _ <<< "$rest"
  [ -n "$bin" ] || bin="${spec##*/}"

  if [ -n "$exclude" ]; then
    for x in ${exclude//,/ }; do
      [ "$x" = "$bin" ] && { echo "skip   $bin (excluded)"; skipped=$((skipped + 1)); continue 2; }
    done
  fi

  if [ "$tag" = font ]; then
    if compgen -G "$HOME/.local/share/fonts/*$bin*" >/dev/null 2>&1 ||
       compgen -G "$HOME/.fonts/*$bin*" >/dev/null 2>&1; then
      echo "skip   $bin (font)"
      skipped=$((skipped + 1))
      continue
    fi
  elif command -v "$bin" >/dev/null 2>&1; then
    echo "skip   $bin"
    skipped=$((skipped + 1))
    continue
  fi

  ok=0
  case "$tag" in
    sys)
      if [ -n "$manager" ]; then
        echo "apt>   $bin"
        $SUDO $(sys_command) "$spec" && ok=1
      fi
      ;;
    gh)
      echo "eget>  $bin"
      EGET_BIN="$BIN_DIR" eget "$spec" && ok=1
      ;;
    font)
      echo "font>  $bin"
      install_font "$spec" && ok=1
      ;;
    app)
      echo "app>   $bin"
      install_app "$spec" && ok=1
      ;;
    *)
      echo "webi>  $bin"
      webi "$spec" && ok=1
      ;;
  esac

  if [ "$ok" -ne 1 ] && [ "$tag" != webi ] && [ "$tag" != font ] && [ "$tag" != app ]; then
    echo "webi>  $bin"
    webi "${spec##*/}" && ok=1
  fi

  if [ "$ok" -eq 1 ]; then
    installed=$((installed + 1))
  else
    echo "✗ $bin ($line)"
    failed=$((failed + 1))
    failures+=("$bin ($line)")
  fi
done 3< "$manifest"

echo
echo "installed: $installed  skipped: $skipped  failed: $failed"
if [ "${#failures[@]}" -gt 0 ]; then
  echo "✗ failed to install (${#failures[@]}):"
  printf '  ✗ %s\n' "${failures[@]}"
  echo "  re-run after fixing clis.txt, or install these by hand"
fi