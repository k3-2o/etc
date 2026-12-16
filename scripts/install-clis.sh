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
  command -v eget >/dev/null 2>&1 || echo "MANUAL eget: https://github.com/zyedidia/eget"
}

ensure_webi() {
  command -v webi >/dev/null 2>&1 && return
  echo "bootstrap> webi"
  if ! curl -fsSL https://webi.sh/webi | sh; then
    echo "MANUAL webi: https://webinstall.dev"
  fi
}

manifest="${1:-clis.txt}"
[ -f "$manifest" ] || { echo "usage: $0 [clis.txt]" >&2; exit 1; }

ensure_eget
ensure_webi
[ -n "$manager" ] && sys_update

installed=0
skipped=0
manual=0

while IFS= read -r line; do
  case "$line" in ''|\#*) continue ;; esac
  read -r spec rest <<< "$line"
  tag="${spec%%:*}"
  spec="${spec#*:}"
  read -r bin _ <<< "$rest"
  [ -n "$bin" ] || bin="${spec##*/}"

  if command -v "$bin" >/dev/null 2>&1; then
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
    *)
      echo "webi>  $bin"
      webi "$spec" && ok=1
      ;;
  esac

  if [ "$ok" -ne 1 ] && [ "$tag" != webi ]; then
    echo "webi>  $bin"
    webi "${spec##*/}" && ok=1
  fi

  if [ "$ok" -eq 1 ]; then
    installed=$((installed + 1))
  else
    echo "MANUAL $bin ($line)"
    manual=$((manual + 1))
  fi
done < "$manifest"

echo
echo "installed: $installed  skipped: $skipped  manual: $manual"