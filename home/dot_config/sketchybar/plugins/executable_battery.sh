#!/usr/bin/env bash
# Battery percentage + charging glyph (pmset).

batt="$(pmset -g batt 2>/dev/null || true)"
pct="$(printf '%s\n' "$batt" | grep -oE '[0-9]+%' | head -1 | tr -d '%')"
if [[ -z "$pct" ]]; then
  sketchybar --set "$NAME" drawing=off
  exit 0
fi

icon=""
if [[ "$batt" == *"AC Power"* ]] || [[ "$batt" == *"; charging;"* ]]; then
  icon=""
elif (( pct >= 80 )); then icon=""
elif (( pct >= 60 )); then icon=""
elif (( pct >= 40 )); then icon=""
elif (( pct >= 20 )); then icon=""
else icon=""
fi

sketchybar --set "$NAME" drawing=on icon="$icon" label="${pct}%"
