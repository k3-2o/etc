#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

mode="all"
manifest="clis.txt"
exclude=""

while [ $# -gt 0 ]; do
  case "$1" in
    install|--install|-i) mode="install" ;;
    check|--check|-c) mode="check" ;;
    --exclude) shift; exclude="${exclude}${exclude:+,}$1" ;;
    *) [ -f "$1" ] && manifest="$1" || { echo "unknown flag: $1" >&2; exit 1; } ;;
  esac
  shift
done
[ -f "$manifest" ] || { echo "usage: $0 [-i|--install] [-c|--check] [--exclude a,b] [clis.txt]" >&2; exit 1; }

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

entries=()

load_entries() {
  local line spec rest tag bin
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|\#*) continue ;; esac
    read -r spec rest <<< "$line"
    tag="${spec%%:*}"
    spec="${spec#*:}"
    read -r bin _ <<< "$rest"
    [ -n "$bin" ] || bin="${spec##*/}"
    entries+=("$tag|$spec|$bin")
  done < "$manifest"
}

is_excluded() {
  local x
  for x in ${exclude//,/ }; do
    [ "$x" = "$1" ] && return 0
  done
  return 1
}

is_present() {
  if [ "$1" = font ]; then
    compgen -G "$HOME/.local/share/fonts/*$2*" >/dev/null 2>&1 ||
      compgen -G "$HOME/.fonts/*$2*" >/dev/null 2>&1
  else
    command -v "$2" >/dev/null 2>&1
  fi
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
  local tmp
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

install_font() {
  local name="$1" fonts="$HOME/.local/share/fonts"
  mkdir -p "$fonts"
  if ( cd "$fonts" && eget --all -f '*' -a "$name.zip" ryanoasis/nerd-fonts ); then
    if command -v fc-cache >/dev/null 2>&1; then
      fc-cache -f "$fonts" >/dev/null 2>&1
    fi
    compgen -G "$fonts/*$name*" >/dev/null
  fi
}

install_app() {
  local spec="$1" tmp deb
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

install_entry() {
  local tag="$1" spec="$2" bin="$3" ok=0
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
  [ "$ok" -eq 1 ]
}

run_install() {
  ensure_eget
  ensure_webi
  [ -n "$manager" ] && sys_update

  local entry tag spec bin
  local installed=0 skipped=0 failed=0
  local -a failures=()

  for entry in "${entries[@]}"; do
    IFS='|' read -r tag spec bin <<< "$entry"
    if is_excluded "$bin"; then
      echo "skip   $bin (excluded)"
      skipped=$((skipped + 1))
      continue
    fi
    if is_present "$tag" "$bin"; then
      echo "skip   $bin"
      skipped=$((skipped + 1))
      continue
    fi
    if install_entry "$tag" "$spec" "$bin"; then
      installed=$((installed + 1))
    else
      echo "✗ $bin ($tag:$spec)"
      failed=$((failed + 1))
      failures+=("$bin ($tag:$spec)")
    fi
  done

  echo
  echo "installed: $installed  skipped: $skipped  failed: $failed"
  if [ "${#failures[@]}" -gt 0 ]; then
    echo "✗ failed to install (${#failures[@]}):"
    printf '  ✗ %s\n' "${failures[@]}"
    echo "  re-run after fixing clis.txt, or install these by hand"
  fi
  [ "$failed" -eq 0 ]
}

check_entry() {
  if is_present "$1" "$3"; then
    printf 'ok       %s\n' "$3"
  else
    printf 'MISSING  %s (%s:%s)\n' "$3" "$1" "$2"
    return 1
  fi
}

check_links() {
  local pkg file rel target src dst problems=0
  for pkg in */; do
    pkg="${pkg%/}"
    case "$pkg" in scripts|docs) continue ;; esac
    [ -n "$(find "$pkg" -type f -print -quit)" ] || continue

    while IFS= read -r file; do
      rel="${file#"$pkg"/}"
      target="$HOME/$rel"
      src="$(readlink -f "$file")"
      dst="$(readlink -f "$target" 2>/dev/null || true)"

      if [ -z "$dst" ]; then
        echo "BROKEN: $rel (target missing)"
        problems=$((problems + 1))
      elif [ "$dst" != "$src" ] && [ -L "$target" ]; then
        echo "HIJACKED: $rel -> $(readlink "$target")"
        problems=$((problems + 1))
      elif [ "$dst" != "$src" ]; then
        echo "REVIVED: $rel (real file replaced the symlink)"
        problems=$((problems + 1))
      fi
    done < <(find "$pkg" -type f)
  done

  if [ "$problems" -gt 0 ]; then
    echo "$problems problem(s) found"
    return 1
  fi
  echo "all symlinks intact"
}

run_check() {
  local entry tag spec bin missing=0 ok=1
  for entry in "${entries[@]}"; do
    IFS='|' read -r tag spec bin <<< "$entry"
    check_entry "$tag" "$spec" "$bin" || missing=$((missing + 1))
  done
  echo "installed: $((${#entries[@]} - missing))  missing: $missing"
  [ "$missing" -eq 0 ] || ok=0

  check_links || ok=0
  [ "$ok" -eq 1 ]
}

load_entries

case "$mode" in
  install) run_install ;;
  check) run_check ;;
  all)
    local_ok=1
    run_install || local_ok=0
    run_check || local_ok=0
    [ "$local_ok" -eq 1 ]
    ;;
esac