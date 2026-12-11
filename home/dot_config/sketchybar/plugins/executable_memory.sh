#!/usr/bin/env bash
# Memory usage percentage (100 - memory_pressure free %).

pct="$(memory_pressure 2>/dev/null | awk '/System-wide memory free percentage:/ { gsub(/%/, "", $5); printf "%.0f", 100 - $5; exit }')"
sketchybar --set "$NAME" icon="" label="${pct:-?}%"
