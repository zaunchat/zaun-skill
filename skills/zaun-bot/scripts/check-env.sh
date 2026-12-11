#!/usr/bin/env bash
# Reports which tools for building Zaun bots are present, and how to get the missing ones.
# Read-only: it installs nothing. Exit code 0 when everything needed for the chosen language
# is there, 1 otherwise.
#
#   check-env.sh            # Rust bots (the default)
#   check-env.sh --ts       # TypeScript bots
set -u

lang=rust
[ "${1:-}" = "--ts" ] && lang=ts
missing=0

ok()   { printf '  ok       %-12s %s\n' "$1" "$2"; }
warn() { printf '  optional %-12s %s\n' "$1" "$2"; }
bad()  { printf '  MISSING  %-12s %s\n' "$1" "$2"; missing=1; }

# version_ge A B: true when version A >= B (numeric, dot-separated).
version_ge() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -n1)" = "$2" ]
}

echo "Zaun bot toolchain ($lang):"

if command -v zbot >/dev/null 2>&1; then
  ok zbot "$(zbot --version 2>/dev/null)"
else
  bad zbot "get it: scripts/install-tools.sh zbot, or cargo install --git https://github.com/zaunchat/zaun-bot zbot"
fi

if [ "$lang" = rust ]; then
  if command -v rustc >/dev/null 2>&1 && command -v cargo >/dev/null 2>&1; then
    v=$(rustc --version | awk '{print $2}')
    if version_ge "${v%%-*}" 1.95.0; then ok rustc "$v"; else bad rustc "$v is too old: zaun-bot 0.8 needs 1.95+ (rustup update stable)"; fi
    sysroot=$(rustc --print sysroot 2>/dev/null)
    if [ -d "$sysroot/lib/rustlib/wasm32-wasip2" ]; then
      ok wasm32-wasip2 "target installed"
    else
      bad wasm32-wasip2 "rustup target add wasm32-wasip2"
    fi
  else
    bad rust "install rustup (https://rustup.rs), then: rustup target add wasm32-wasip2"
  fi
else
  if command -v node >/dev/null 2>&1; then
    v=$(node --version | tr -d v)
    if version_ge "$v" 22.0.0; then ok node "$v"; else bad node "$v is too old: Node.js 22+"; fi
  else
    bad node "install Node.js 22+"
  fi
  command -v npm >/dev/null 2>&1 && ok npm "$(npm --version)" || bad npm "comes with Node.js"
  if command -v npm >/dev/null 2>&1; then
    if npm view @zaun/bot version >/dev/null 2>&1; then
      ok "@zaun/bot" "on npm: $(npm view @zaun/bot version 2>/dev/null)"
    else
      warn "@zaun/bot" "not on npm: build it from a zaun-bot checkout (references/setup.md)"
    fi
  fi
fi

host_bin=${ZAUN_HOST_BIN:-$(command -v zaun-host 2>/dev/null || true)}
if [ -n "$host_bin" ] && [ -x "$host_bin" ]; then
  ok zaun-host "$("$host_bin" --version 2>/dev/null) (for zbot dev and local testing)"
else
  warn zaun-host "needed by zbot dev: scripts/install-tools.sh zaun-host (Linux), or set ZAUN_HOST_BIN"
fi
command -v zreg >/dev/null 2>&1 && ok zreg "$(zreg --version)" || warn zreg "only to run a registry or zreg validate"
command -v gh >/dev/null 2>&1 && ok gh "$(gh --version | head -n1)" || warn gh "helps with repo ids, releases and pull requests"

key="${XDG_CONFIG_HOME:-$HOME/.config}/zbot/publisher.key"
if [ -n "${ZBOT_SIGNING_KEY:-}" ]; then
  ok "signing key" "ZBOT_SIGNING_KEY is set"
elif [ -f "$key" ]; then
  ok "signing key" "$key"
else
  warn "signing key" "none yet: zbot keygen (once; back it up) when you are ready to sign"
fi

exit $missing
