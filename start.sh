#!/bin/bash
# Start Claude Code with the VisionClaude channel, and confirm the server is really up.
# Usage: ./start.sh [extra claude arguments]
set -u

SELF="$0"
while [ -L "$SELF" ]; do
  LINK="$(readlink "$SELF")"
  case "$LINK" in /*) SELF="$LINK" ;; *) SELF="$(dirname "$SELF")/$LINK" ;; esac
done
cd "$(dirname "$SELF")" || exit 1

PORT="${VISIONCLAUDE_PORT:-18790}"
WAIT="${VISIONCLAUDE_WAIT:-90}"
BUN="$HOME/.bun/bin/bun"   # must match .mcp.json
CHANNEL_DIR="ClaudeVision/channel"
HEALTH="http://127.0.0.1:$PORT/health"

fail() { printf 'Error: %s\n' "$1" >&2; exit 1; }
healthy() { curl -s --max-time 2 "$HEALTH" 2>/dev/null | grep -q '"mode":"channel"'; }
notify() { osascript -e "display notification \"$1\" with title \"VisionClaude\"" >/dev/null 2>&1; }

command -v claude >/dev/null || fail "Claude Code is not installed. See https://claude.com/claude-code"
if [ ! -x "$BUN" ]; then
  OTHER="$(command -v bun)" \
    && fail "bun is at $OTHER but .mcp.json expects $BUN. Run: mkdir -p ~/.bun/bin && ln -s \"$OTHER\" \"$BUN\""
  fail "bun is not installed. Run: curl -fsSL https://bun.sh/install | bash"
fi

IFACE="$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')"
IP="$(ipconfig getifaddr "${IFACE:-en0}" 2>/dev/null || ipconfig getifaddr en0 2>/dev/null)"

if healthy; then
  echo "VisionClaude is already running in another window."
  echo "  Host: ${IP:-unknown}   Port: $PORT   Token: http://localhost:$PORT"
  exit 0
fi
if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  fail "port $PORT is used by another program. See which: lsof -nP -iTCP:$PORT -sTCP:LISTEN"
fi

if [ ! -d "$CHANNEL_DIR/node_modules" ]; then
  echo "Installing channel dependencies..."
  (cd "$CHANNEL_DIR" && "$BUN" install) || fail "could not install channel dependencies"
fi

echo "Starting VisionClaude"
echo "  Host:  ${IP:-unknown (connect this Mac to Wi-Fi)}"
echo "  Port:  $PORT"
echo "  Token: copy it from http://localhost:$PORT"
echo "A notification will tell you whether the server started."

# Claude takes over this terminal, so the result is reported as a notification.
(
  for _ in $(seq 1 "$WAIT"); do
    kill -0 $$ 2>/dev/null || exit 0
    if healthy; then
      notify "Ready. Phone settings: ${IP:-unknown}, port $PORT"
      exit 0
    fi
    sleep 1
  done
  notify "The server did not start. Type /mcp in Claude to see why."
) >/dev/null 2>&1 &

# Only replying, saving or searching notes and reading received images skip the approval prompt.
exec claude "$@" \
  --dangerously-load-development-channels "server:visionclaude" \
  --allowedTools "mcp__visionclaude__reply" "mcp__visionclaude__edit_message" \
  "mcp__visionclaude__save_note" "mcp__visionclaude__search_notes" \
  "Read(~/.claude/channels/visionclaude/inbox/**)"
