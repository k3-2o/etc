#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

BIN_DIR="$HOME/.local/bin"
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

manifest="clis.txt"
[ -f "$manifest" ] || { echo "usage: update-clis.sh [--check | --update TOOL | --update-all | --tag TOOL VERSION] [clis.txt]" >&2; exit 1; }

mode="check"
target=""
pin=""
exclude=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) mode="check" ;;
    --update) mode="update"; shift; target="${1:-}" ;;
    --update-all) mode="update-all" ;;
    --tag) mode="tag"; shift; target="${1:-}"; shift; pin="${1:-}" ;;
    --exclude) shift; exclude="${exclude}${exclude:+,}$1" ;;
    *) [ -f "$1" ] && manifest="$1" || { echo "unknown flag: $1" >&2; exit 1; } ;;
  esac
  shift
done

if [ "$mode" = update ] && [ -z "$target" ]; then
  echo "--update needs a tool name" >&2
  exit 1
fi
if [ "$mode" = tag ] && { [ -z "$target" ] || [ -z "$pin" ]; }; then
  echo "--tag needs a tool name and a version" >&2
  exit 1
fi

semver_at() { printf '%s' "$1" | grep -oE '[0-9]+' | sed -n "$2p"; }

apt_pkg_of() {
  command -v dpkg >/dev/null 2>&1 || return 1
  dpkg -S "$(command -v "$1")" 2>/dev/null | awk -F: '!seen[$1]++{print $1; exit}'
}

apt_check() {
  local pkg="$1" bin="$2"
  case "$manager" in
    apt) if apt list --upgradable 2>/dev/null | awk -F/ -v p="$pkg" '$1==p' | grep -q .; then
           report behind "$bin" "apt has a newer version"
           behind=$((behind + 1))
         else
           report current "$bin" "via apt"
           current=$((current + 1))
         fi ;;
    *) report unknown "$bin" "manager: ${manager:-none}" ;;
  esac
}

newer() {
  local i a b
  for i in 1 2 3; do
    a="$(semver_at "$1" "$i")"; a="${a:-0}"
    b="$(semver_at "$2" "$i")"; b="${b:-0}"
    [ "$a" -gt "$b" ] && return 0
    [ "$a" -lt "$b" ] && return 1
  done
  return 1
}

version_of() {
  "$1" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true
}

latest_tag() {
  local t=""
  if command -v gh >/dev/null 2>&1; then
    t="$(gh api "repos/$1/releases/latest" --jq '.tag_name' 2>/dev/null | sed 's/^v//' | tr -d '[:space:]')" || true
  fi
  case "$t" in
    '' | null | *'{'* | *'Not Found'*) return 0 ;;
  esac
  printf '%s' "$t"
}

sys_upgrade_command() {
  case "$manager" in
    apt) echo apt-get install -y ;;
    dnf) echo dnf upgrade -y ;;
    pacman) echo pacman -S --noconfirm ;;
    zypper) echo zypper -n update ;;
    apk) echo apk add --upgrade ;;
    *) echo "" ;;
  esac
}

checked=0
current=0
behind=0
missing=0
updated=0
failures=()

report() { printf '%-4s %-12s %s\n' "$1" "$2" "$3"; }

check_bin() {
  local bin="$1" have want
  if ! command -v "$bin" >/dev/null 2>&1; then
    report missing "$bin" "run install-clis.sh first"
    missing=$((missing + 1))
    return
  fi
  have="$(version_of "$bin")"
  want="$(latest_tag "$spec")"
  if [ -z "$have" ]; then
    report unknown "$bin" "version format unparsed"
  elif [ -z "$want" ]; then
    report unknown "$bin" "no release tag found"
  elif newer "$want" "$have"; then
    report behind "$bin" "$have -> $want"
    behind=$((behind + 1))
  else
    report current "$bin" "$have"
    current=$((current + 1))
  fi
}

update_gh() {
  local bin="$1" have want reason
  if ! command -v "$bin" >/dev/null 2>&1; then
    report missing "$bin" "run install-clis.sh first"
    missing=$((missing + 1))
    return
  fi
  have="$(version_of "$bin")"
  want="$(latest_tag "$spec")"

  if [ "$mode" = tag ]; then
    if EGET_BIN="$BIN_DIR" eget --tag "$pin" "$spec"; then
      report done "$bin" "pinned to $pin"
      updated=$((updated + 1))
    else
      reason="eget --tag $pin failed"
      report fail "$bin" "$reason"
      failures+=("$bin ($line): $reason")
    fi
    return
  fi

  if [ -z "$want" ] || { [ -n "$have" ] && ! newer "$want" "$have"; }; then
    report current "$bin" "${have:-unknown}"
    current=$((current + 1))
    return
  fi

  if EGET_BIN="$BIN_DIR" eget --upgrade-only "$spec"; then
    report updated "$bin" "$have -> $want"
    updated=$((updated + 1))
  else
    reason="eget --upgrade-only failed"
    report fail "$bin" "$reason"
    failures+=("$bin ($line): $reason")
  fi
}

update_sys() {
  local pkg="$1" out
  if [ -z "$manager" ]; then
    report fail "$pkg" "no system manager detected"
    failures+=("$pkg ($line): no system manager")
    return
  fi
  if out="$($SUDO $(sys_upgrade_command) "$pkg" 2>&1)"; then
    report updated "$pkg" "via $manager"
    updated=$((updated + 1))
  else
    report fail "$pkg" "install returned ${out##*$'\n'}"
    failures+=("$pkg ($line): install failed")
  fi
}

update_webi() {
  if webi "$spec" 2>/dev/null; then
    report updated "$bin" "via webi"
    updated=$((updated + 1))
  else
    report fail "$bin" "webi failed"
    failures+=("$bin ($line): webi failed")
  fi
}

while IFS= read -r line; do
  case "$line" in ''|\#*) continue ;; esac
  read -r spec rest <<< "$line"
  tag="${spec%%:*}"
  spec="${spec#*:}"
  read -r bin _ <<< "$rest"
  [ -n "$bin" ] || bin="${spec##*/}"

  if [ -n "$exclude" ]; then
    for x in ${exclude//,/ }; do
      [ "$x" = "$bin" ] && continue 2
    done
  fi

  if { [ "$mode" = update ] || [ "$mode" = tag ]; } && [ "$bin" != "$target" ]; then continue; fi

  checked=$((checked + 1))

  case "$tag" in
    gh)
      if [ "$mode" = check ]; then check_bin "$bin"; else update_gh "$bin"; fi
      ;;
    sys)
      if [ "$mode" = check ]; then
        apt_check "$spec" "$bin"
      else
        update_sys "$spec"
      fi
      ;;
    app)
      if [ "$mode" = check ]; then
        if ! command -v "$bin" >/dev/null 2>&1; then
          report missing "$bin" "run install-clis.sh first"
          missing=$((missing + 1))
        elif pkg="$(apt_pkg_of "$bin")" && [ -n "$pkg" ]; then
          apt_check "$pkg" "$bin"
        else
          report known-skip "$bin" "AppImage, out of band"
        fi
      elif ! command -v "$bin" >/dev/null 2>&1; then
        report missing "$bin" "run install-clis.sh first"
        missing=$((missing + 1))
      elif pkg="$(apt_pkg_of "$bin")" && [ -n "$pkg" ]; then
        update_sys "$pkg"
      else
        report known-skip "$bin" "AppImage, out of band"
      fi
      ;;
    webi)
      if [ "$mode" = check ]; then
        report unknown "$bin" "channel-managed, re-run webi to refresh"
      else
        update_webi
      fi
      ;;
    font)
      report known-skip "$bin" "out of band for version tracking"
      ;;    *)
      report unknown "$bin" "source: $tag"
      ;;
  esac
done < "$manifest"

echo
echo "checked: $checked  current: $current  behind: $behind  missing: $missing  updated: $updated"
if [ "${#failures[@]}" -gt 0 ]; then
  echo "✗ failed to update (${#failures[@]}):"
  printf '  ✗ %s\n' "${failures[@]}"
fi