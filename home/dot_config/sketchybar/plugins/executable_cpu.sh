#!/usr/bin/env bash
# Total CPU usage percentage (100 - idle).

pct="$(top -l 1 -n 0 2>/dev/null | awk '/CPU usage:/ { gsub(/%/, "", $7); printf "%.0f", 100 - $7; exit }')"
sketchybar --set "$NAME" icon="" label="${pct:-?}%"
