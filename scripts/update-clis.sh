#!/usr/bin/env bash
# usage: update-clis.sh [-c|--check] [-u TOOL|--update TOOL] [-a|--update-all]
#                       [-t TOOL PIN|--tag TOOL PIN] [-e a,b|--exclude a,b] [clis.txt]
# default is check. evicts old copies after updates, prompting y/N per stray.
# (-h reads the usage lines above)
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
    --check|-c) mode="check" ;;
    --update|-u) mode="update"; shift; target="${1:-}" ;;
    --update-all|-a) mode="update-all" ;;
    --tag|-t) mode="tag"; shift; target="${1:-}"; shift; pin="${1:-}" ;;
    --exclude|-e) shift; exclude="${exclude}${exclude:+,}$1" ;;
    -h|--help) grep '^#' "$0"; exit 0 ;;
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

confirm() {
  local answer
  if ! read -r -p "$1 [y/N] " answer < /dev/tty; then
    echo "note   could not reach the terminal; skipping: $1" >&2
    return 1
  fi
  [ "$answer" = y ] || [ "$answer" = Y ]
}

pkg_owner_of() {
  local owner
  case "$manager" in
    apt)
      command -v dpkg >/dev/null 2>&1 || return 1
      dpkg -S -- "$1" 2>/dev/null | awk -F: '!seen[$1]++{print $1; exit}' ;;
    dnf|zypper)
      command -v rpm >/dev/null 2>&1 || return 1
      owner="$(rpm -qf -- "$1" 2>/dev/null)" || return 1
      printf '%s' "${owner%-*-*}" ;;
    pacman)
      command -v pacman >/dev/null 2>&1 || return 1
      pacman -Qqo -- "$1" 2>/dev/null ;;
    apk)
      command -v apk >/dev/null 2>&1 || return 1
      apk info -W -- "$1" 2>/dev/null | grep -oE "owned by [^(]+\([^)-]*" | grep -oE "\([^)]*" | tr -d '(' ;;
    *) return 1 ;;
  esac
}

apt_removal_set() {
  apt-get -s remove "$1" 2>/dev/null | awk '/^Remv /{print $2}'
}

system_strays() {
  local path seen=""
  while IFS= read -r path; do
    case "$path" in /bin/*|/sbin/*|/usr/*|/opt/*) ;; *) continue ;; esac
    path="$(readlink -f "$path")"
    case "$path" in /bin/*|/sbin/*|/usr/*|/opt/*) ;; *) continue ;; esac
    [[ "$seen" == *"|$path|"* ]] && continue
    seen+="|$path|"
    printf '%s\n' "$path"
  done < <(type -ap "$1" 2>/dev/null)
}

evict_pkg_stray() {
  local stray="$1" pkg="$2" others
  if [ "$manager" = apt ]; then
    others="$(apt_removal_set "$pkg" | awk -v keep="$pkg" '$1 != keep' | paste -sd, -)"
    if [ -n "$others" ]; then
      echo "warn   $stray stays: removing $pkg also removes $others"
      return 0
    fi
  fi
  confirm "evict $stray (package: $pkg)" || return 0
  $SUDO $(sys_remove_command) "$pkg" >/dev/null 2>&1 || echo "✗ could not remove $pkg"
}

evict_file_stray() {
  local stray="$1" target optroot=""
  target="$(readlink -f "$stray")"
  case "$target" in
    /opt/*) optroot="$(dirname "$target")"; optroot="${optroot%/bin}" ;;
  esac
  if [ -n "$optroot" ] && [ "$optroot" != /opt ] && [ "$optroot" != / ]; then
    confirm "evict $stray and its tree $optroot" || return 0
    $SUDO rm -f "$stray"
    $SUDO rm -rf "$optroot" || echo "✗ could not remove $optroot"
  else
    confirm "evict $stray" || return 0
    $SUDO rm -f "$stray" || echo "✗ could not remove $stray"
  fi
}

evict_strays() {
  local bin="${1:?}" keep_pkg="${2:-}" keep_path="${3:-$BIN_DIR/$1}" stray pkg
  while IFS= read -r stray; do
    [ "$stray" = "$keep_path" ] && continue
    if pkg="$(pkg_owner_of "$stray")" && [ -n "$pkg" ]; then
      [ "$pkg" = "$keep_pkg" ] && continue
      evict_pkg_stray "$stray" "$pkg"
    else
      evict_file_stray "$stray"
    fi
  done < <(system_strays "$bin")
}

warn_strays() {
  local bin="$1" stray pkg owner
  while IFS= read -r stray; do
    if pkg="$(pkg_owner_of "$stray")" && [ -n "$pkg" ]; then
      owner="$manager package $pkg"
    else
      owner="no package owner"
    fi
    echo "note   $bin also at $stray ($owner)"
  done < <(system_strays "$bin")
}

webi_path_guard() {
  local bin="$1" resolved
  resolved="$(command -v "$bin" 2>/dev/null)" || return 0
  case "$resolved" in
    "$HOME"/.local/opt/*|"$BIN_DIR"/*) return 0 ;;
  esac
  echo "note   $bin resolves to $resolved — not webi's (~/.local/opt); check PATH order"
}

manual_install() {
  local spec="$1" repo="$2" asset="$3" bin="$4"
  local url tmp dest found
  url="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" \
    | grep -o "https://[^\"]*$asset" | head -1)"
  if [ -z "$url" ]; then
    echo "✗ no asset matching '$asset' in latest release of $repo" >&2
    return 1
  fi
  tmp="$(mktemp -d)"
  if ! curl -fsSL -o "$tmp/pkg" "$url"; then
    rm -rf "$tmp"
    echo "✗ download failed: $url" >&2
    return 1
  fi
  case "$url" in
    *.zip|*.tar.gz|*.tgz) ;;
    *)
      install -m 755 "$tmp/pkg" "$BIN_DIR/$bin"
      rm -rf "$tmp"
      return 0
      ;;
  esac
  dest="$HOME/.local/$spec"
  rm -rf "$dest"
  mkdir -p "$dest"
  case "$url" in
    *.zip) unzip -q "$tmp/pkg" -d "$dest" ;;
    *) tar -xzf "$tmp/pkg" -C "$dest" ;;
  esac
  rm -rf "$tmp"
  found="$(find "$dest" -type f -name "$bin" -perm -u+x | head -1)"
  if [ -z "$found" ]; then
    echo "✗ no executable '$bin' inside $dest" >&2
    return 1
  fi
  ln -sf "$found" "$BIN_DIR/$bin"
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

eget_run() {
  local filter="$1"; shift
  local -a args=()
  local f
  if [ -n "$filter" ]; then
    local IFS=','
    for f in $filter; do args+=(-a "$f"); done
  fi
  EGET_BIN="$BIN_DIR" eget "${args[@]}" "$@"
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

sys_remove_command() {
  case "$manager" in
    apt) echo apt-get remove -y ;;
    dnf) echo dnf remove -y ;;
    pacman) echo pacman -R --noconfirm ;;
    zypper) echo zypper remove -y ;;
    apk) echo apk del ;;
  esac
}

checked=0
current=0
behind=0
missing=0
updated=0
failures=()

report() { printf '%-12s %-12s %s\n' "$1" "$2" "$3"; }

check_bin() {
  local bin="$1" have want
  if ! command -v "$bin" >/dev/null 2>&1; then
    report missing "$bin" "run clis.sh install first"
    missing=$((missing + 1))
    return
  fi
  warn_strays "$bin"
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
    report missing "$bin" "run clis.sh install first"
    missing=$((missing + 1))
    return
  fi
  have="$(version_of "$bin")"
  want="$(latest_tag "$spec")"

  if [ "$mode" = tag ]; then
    if eget_run "$filter" --tag "$pin" "$spec"; then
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

  local have_bin
  have_bin="$(version_of "$BIN_DIR/$bin" 2>/dev/null || true)"
  if [ -n "$have_bin" ] && ! newer "$want" "$have_bin"; then
    report current "$bin" "$have_bin in $BIN_DIR; stray shadows it"
    current=$((current + 1))
    evict_strays "$bin"
    return
  fi

  local eget_out
  if eget_out="$(eget_run "$filter" --upgrade-only "$spec" 2>&1)"; then
    case "$eget_out" in
      *'not more recent'*)
        report current "$bin" "release $want already fetched; stray shadows it"
        current=$((current + 1))
        evict_strays "$bin"
        return
        ;;
    esac
    report updated "$bin" "$have -> $want"
    updated=$((updated + 1))
    evict_strays "$bin"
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

update_app_deb() {
  local bin="$1" tmp keep_pkg
  local -a args=(-a .deb) f
  if [ -n "$filter" ]; then
    local IFS=','
    args=()
    for f in $filter; do args+=(-a "$f"); done
  fi
  tmp="$(mktemp -d)"
  if ! (
    cd "$tmp" \
      && EGET_BIN="$tmp" eget "${args[@]}" --download-only "$spec" \
      && [ -n "$(ls "$tmp"/*.deb 2>/dev/null)" ] \
      && $SUDO apt install -y "$tmp"/*.deb
  ); then
    rm -rf "$tmp"
    report fail "$bin" "release .deb install failed"
    failures+=("$bin ($line): release .deb install failed")
    return
  fi
  keep_pkg="$(dpkg-deb -f "$tmp"/*.deb Package 2>/dev/null || true)"
  rm -rf "$tmp"
  report updated "$bin" "via release .deb"
  updated=$((updated + 1))
  evict_strays "$bin" "$keep_pkg"
}

update_manual() {
  local bin="$1" have want
  have="$(version_of "$bin")"
  want="$(latest_tag "$repo")"
  if [ -n "$want" ] && [ -n "$have" ] && ! newer "$want" "$have"; then
    report current "$bin" "$have"
    current=$((current + 1))
    return
  fi
  if manual_install "$spec" "$repo" "$asset" "$bin"; then
    report updated "$bin" "${have:-absent} -> ${want:-latest}"
    updated=$((updated + 1))
    evict_strays "$bin"
  else
    report fail "$bin" "manual install failed"
    failures+=("$bin ($line): manual install failed")
  fi
}

update_webi() {
  if webi "$spec" 2>/dev/null; then
    report updated "$bin" "via webi"
    updated=$((updated + 1))
    evict_strays "$bin"
    webi_path_guard "$bin"
  else
    report fail "$bin" "webi failed"
    failures+=("$bin ($line): webi failed")
  fi
}

while IFS= read -r line <&3 || [ -n "$line" ]; do
  case "$line" in ''|\#*) continue ;; esac
  first="${line%%[[:space:]]*}"
  rest="${line#"$first"}"
  tag="${first%%:*}"
  spec="${first#*:}"
  bin=""; filter=""; repo=""; asset=""
  for kv in $rest; do
    case "$kv" in
      bin=*)    bin="${kv#bin=}" ;;
      filter=*) filter="${kv#filter=}" ;;
      repo=*)   repo="${kv#repo=}" ;;
      asset=*)  asset="${kv#asset=}" ;;
    esac
  done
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
          report missing "$bin" "run clis.sh install first"
          missing=$((missing + 1))
        elif pkg="$(pkg_owner_of "$(command -v "$bin")")" && [ -n "$pkg" ]; then
          apt_check "$pkg" "$bin"
        else
          report wrong-place "$bin" "no package owner: $(command -v "$bin") — --update installs the release .deb"
        fi
      elif ! command -v "$bin" >/dev/null 2>&1; then
        report missing "$bin" "run clis.sh install first"
        missing=$((missing + 1))
      elif pkg="$(pkg_owner_of "$(command -v "$bin")")" && [ -n "$pkg" ]; then
        update_sys "$pkg"
      else
        update_app_deb "$bin"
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
      ;;
    manual)
      if [ "$mode" = check ]; then
        if command -v "$bin" >/dev/null 2>&1; then
          mhave="$(version_of "$bin")"
          mwant="$(latest_tag "$repo")"
          if [ -n "$mwant" ] && { [ -z "$mhave" ] || newer "$mwant" "$mhave"; }; then
            report behind "$bin" "${mhave:-unknown} -> $mwant"
            behind=$((behind + 1))
          else
            report current "$bin" "${mhave:-unknown}"
            current=$((current + 1))
          fi
          warn_strays "$bin"
        else
          report missing "$bin" "run clis.sh install first"
          missing=$((missing + 1))
        fi
      else
        update_manual "$bin"
      fi
      ;;
    *)
      report unknown "$bin" "source: $tag"
      ;;
  esac
done 3< "$manifest"

echo
echo "checked: $checked  current: $current  behind: $behind  missing: $missing  updated: $updated"
if [ "${#failures[@]}" -gt 0 ]; then
  echo "✗ failed to update (${#failures[@]}):"
  printf '  ✗ %s\n' "${failures[@]}"
fi