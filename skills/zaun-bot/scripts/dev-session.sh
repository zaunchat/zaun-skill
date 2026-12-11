#!/usr/bin/env bash
# Runs a bot in `zbot dev` without a terminal: builds it, waits until it is running, types each
# console line in order, quits, and prints the whole transcript. For agents and CI.
#
#   dev-session.sh [--dir DIR] [--pause S] [--timeout S] [--settle S] [--config K=V]... -- LINE...
#
# LINE is what you would type at the zbot dev console:
#   '/ping'                 run a slash command (values in order, or option:value)
#   '/poll "Lunch?"'        quotes keep spaces
#   ':click 1'              press button 1 of the last message shown
#   ':select 1 red'         choose a value in select 1
#   ':submit subject=hi'    answer the open modal
#   ':as tester'            switch member (you, tester); '#moderation' switches channel
#   'hello'                 say it in the current channel
# --pause is the wait after each line (default 2 s); --timeout bounds the build and start
# (default 300 s; a TypeScript bot takes about 20 s to start); --settle is how long to wait,
# once the bot runs, for its slash commands to be registered (default 30 s; a bot without
# commands waits all of it, so pass --settle 0). Needs zbot, and zaun-host on PATH or in
# ZAUN_HOST_BIN. Exit code: zbot's, or 1 when the bot never started.
set -uo pipefail

dir=.; pause=2; timeout=300; settle=30; extra=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) dir="$2"; shift 2 ;;
    --pause) pause="$2"; shift 2 ;;
    --timeout) timeout="$2"; shift 2 ;;
    --settle) settle="$2"; shift 2 ;;
    --config) extra+=(--config "$2"); shift 2 ;;
    --) shift; break ;;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) break ;;
  esac
done

work=$(mktemp -d)
fifo="$work/in"; log="$work/out"
mkfifo "$fifo"
zbot dev --no-watch "${extra[@]}" "$dir" <"$fifo" >"$log" 2>&1 &
pid=$!
exec 3>"$fifo"
cleanup() { exec 3>&- 2>/dev/null; kill "$pid" 2>/dev/null; rm -rf "$work"; }
trap cleanup EXIT

# Wait for "… is running", a failure, or the timeout.
started=0
for _ in $(seq 1 $((timeout * 2))); do
  if grep -q "is running in a throwaway local community" "$log"; then started=1; break; fi
  if ! kill -0 "$pid" 2>/dev/null; then break; fi
  sleep 0.5
done
if [ "$started" -ne 1 ]; then
  cat "$log"
  echo "dev-session: the bot did not start (see above)" >&2
  exit 1
fi

# Commands register just after the bot starts: wait for the "· commands:" line.
for _ in $(seq 1 $((settle * 2))); do
  grep -q "· commands:" "$log" && break
  sleep 0.5
done

for line in "$@"; do
  printf '%s\n' "$line" >&3
  sleep "$pause"
done
printf ':quit\n' >&3
exec 3>&-

for _ in $(seq 1 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
kill "$pid" 2>/dev/null
wait "$pid" 2>/dev/null; status=$?
cat "$log"
[ "$status" -gt 128 ] && status=0   # killed after :quit
exit "$status"
