#!/usr/bin/env bash
# Downloads release binaries of the Zaun bot tools from GitHub, checks each archive against
# the .sha256 file published beside it, and installs the binary.
#
#   install-tools.sh [--dir DIR] [TOOL[@VERSION]]...
#
# TOOL is zbot, zaun-host or zreg (default: zbot zaun-host). VERSION is a release version
# such as 0.8.0 (default: the latest release). DIR defaults to ~/.local/bin.
# zaun-host is published for Linux only (x86_64, aarch64); on macOS use its Docker image.
set -euo pipefail

dir="$HOME/.local/bin"
tools=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) dir="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) tools+=("$1"); shift ;;
  esac
done
[ ${#tools[@]} -eq 0 ] && tools=(zbot zaun-host)

os=$(uname -s); arch=$(uname -m)
case "$arch" in x86_64|amd64) arch=x86_64 ;; aarch64|arm64) arch=aarch64 ;; *) echo "unsupported CPU: $arch" >&2; exit 2 ;; esac
case "$os" in
  Linux)  rust_target="$arch-unknown-linux-musl"; host_target="$arch-linux-musl" ;;
  Darwin) rust_target="$arch-apple-darwin"; host_target="" ;;
  *) echo "unsupported OS: $os (on Windows, download zbot's .zip from the releases page)" >&2; exit 2 ;;
esac

sha256_check() {  # sha256_check FILE.sha256 (run in the file's directory)
  if command -v sha256sum >/dev/null 2>&1; then sha256sum -c "$1"; else shasum -a 256 -c "$1"; fi
}

latest_tag() {  # latest_tag REPO -> the latest non-prerelease tag
  curl -fsSL "https://api.github.com/repos/zaunchat/$1/releases/latest" |
    sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1
}

mkdir -p "$dir"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for spec in "${tools[@]}"; do
  tool=${spec%@*}; version=""; [ "$spec" != "$tool" ] && version=${spec#*@}
  case "$tool" in
    zbot)      repo=zaun-bot;       tag=${version:+v$version};      target=$rust_target ;;
    zaun-host) repo=zaun-community; tag=${version:+v$version};      target=$host_target ;;
    zreg)      repo=zaun-registry;  tag=${version:+zreg-v$version}; target=$rust_target ;;
    *) echo "unknown tool: $tool (zbot, zaun-host or zreg)" >&2; exit 2 ;;
  esac
  if [ -z "$target" ]; then
    echo "$tool: no build for $os; use the Docker image ghcr.io/zaunchat/zaun-host" >&2
    continue
  fi
  [ -z "$tag" ] && tag=$(latest_tag "$repo")
  [ -z "$tag" ] && { echo "$tool: could not find the latest release of zaunchat/$repo" >&2; exit 1; }
  ver=${tag#zreg-}                               # v0.8.0
  asset="$tool-$ver-$target.tar.gz"
  url="https://github.com/zaunchat/$repo/releases/download/$tag/$asset"
  echo "$tool $ver: $url"
  mkdir -p "$work/$tool"
  ( cd "$work/$tool"
    curl -fsSLO "$url"
    curl -fsSLO "$url.sha256"
    sha256_check "$asset.sha256"
    tar -xzf "$asset" )
  bin=$(find "$work/$tool" -type f -name "$tool" -perm -u+x | head -n1)
  [ -z "$bin" ] && { echo "$tool: no binary in $asset" >&2; exit 1; }
  install -m 0755 "$bin" "$dir/$tool"
  echo "installed $dir/$tool ($("$dir/$tool" --version 2>/dev/null || echo "$ver"))"
done

case ":$PATH:" in *":$dir:"*) ;; *) echo "note: $dir is not on PATH" ;; esac
