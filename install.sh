#!/usr/bin/env bash
# AniRelay installer
# 1. deploys your OWN US relay to Vercel  2. installs a patched ani-cli that uses it.
# Re-run any time to update. Nothing here touches the system ani-cli.
#
# Usage:
#   ./install.sh                      # deploy a relay, then install
#   ./install.sh --relay <host>       # use an existing relay host, skip deploy
#   INSTALL_BIN_DIR=/path ./install.sh   # install ani-cli somewhere other than ~/.local/bin
set -eu

REPO="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="${INSTALL_BIN_DIR:-$HOME/.local/bin}"
RELAY_HOST=""

# --- args ---
while [ $# -gt 0 ]; do
  case "$1" in
    --relay) RELAY_HOST="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 1 ;;
  esac
done

say() { printf '\033[1;36m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m warning:\033[0m %s\n' "$1" >&2; }
die() { printf '\033[1;31m error:\033[0m %s\n' "$1" >&2; exit 1; }

# --- deps ---
say "Checking dependencies"
for d in curl mpv fzf; do
  command -v "$d" >/dev/null 2>&1 || warn "$d not found — ani-cli needs it. Install it before watching."
done

# --- get a relay host (deploy if not provided) ---
if [ -z "$RELAY_HOST" ]; then
  if command -v vercel >/dev/null 2>&1; then VC="vercel";
  elif command -v npx >/dev/null 2>&1; then VC="npx vercel";
  else die "Need the Vercel CLI. Install with 'npm i -g vercel', or pass --relay <host> if you already deployed."; fi

  $VC whoami >/dev/null 2>&1 || die "Not logged in to Vercel. Run 'vercel login' first, then re-run this script."

  say "Deploying your relay to Vercel (US region)"
  out="$(cd "$REPO/relay" && $VC deploy --prod --yes 2>&1)" || { printf '%s\n' "$out"; die "Vercel deploy failed (see above)."; }
  RELAY_HOST="$(printf '%s' "$out" | grep -oE 'https://[a-z0-9.-]+\.vercel\.app' | tail -1 | sed 's|https://||')"
  [ -n "$RELAY_HOST" ] || { printf '%s\n' "$out"; die "Could not detect the deployed relay URL from Vercel output."; }
  say "Relay deployed at: https://$RELAY_HOST"
fi

# --- sanity-check the relay actually answers ---
say "Verifying relay"
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 25 "https://$RELAY_HOST/a/api" 2>/dev/null || echo 000)"
[ "$code" = "000" ] && warn "Relay didn't respond yet (cold start / network?). Continuing; test with 'ani-cli <show>'." || say "Relay reachable (HTTP $code)"

# --- install patched ani-cli ---
say "Installing patched ani-cli to $BIN_DIR"
mkdir -p "$BIN_DIR"
sed "s|__RELAY_HOST__|$RELAY_HOST|g" "$REPO/ani-cli" > "$BIN_DIR/ani-cli"
chmod +x "$BIN_DIR/ani-cli"

# --- PATH check ---
case ":$PATH:" in
  *":$BIN_DIR:"*) : ;;
  *) warn "$BIN_DIR is not in your PATH. Add it: export PATH=\"$BIN_DIR:\$PATH\"  (put it in ~/.bashrc or ~/.zshrc)";;
esac

# warn if a system ani-cli would shadow ours
sys="$(command -v ani-cli 2>/dev/null || true)"
if [ -n "$sys" ] && [ "$sys" != "$BIN_DIR/ani-cli" ]; then
  warn "Another ani-cli is first in PATH: $sys"
  warn "Make sure $BIN_DIR comes BEFORE it, or that one (the unpatched one) will run."
fi

say "Done. Relay: https://$RELAY_HOST"
say "Try it:  ani-cli frieren     (override relay anytime with ANI_CLI_RELAY=host)"
