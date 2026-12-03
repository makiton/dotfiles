#!/bin/bash
input=$(cat)

MODEL=$(echo "$input" | jq -r '.model.display_name // "Claude"')
DIR=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // env.PWD')
COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
# "// empty" produces empty string when the field is absent (rate_limits not on all plans)
FIVE_H=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
SEVEN_D=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

if ! [[ "$PCT" =~ ^[0-9]+$ ]]; then PCT=0; fi

# Session title: the /rename name, else Claude Code's auto-generated title (absent until one exists).
# It is model/user-generated text, so strip control chars (no terminal escape injection),
# collapse whitespace, and truncate to TITLE_MAX display columns (CJK/emoji count as 2).
TITLE_MAX=60
TITLE=$(echo "$input" | jq -r --argjson max "$TITLE_MAX" '
  def wide: (. >= 4352 and . <= 4447) or (. >= 11904 and . <= 42191) or (. >= 44032 and . <= 55203)
         or (. >= 63744 and . <= 64255) or (. >= 65072 and . <= 65131) or (. >= 65280 and . <= 65376)
         or (. >= 65504 and . <= 65510) or (. >= 127744 and . <= 129791) or (. >= 131072 and . <= 262141);
  def cw: if wide then 2 else 1 end;
  (.session_name // "")
  | gsub("[[:cntrl:]]"; " ") | gsub(" +"; " ") | sub("^ "; "") | sub(" $"; "")
  | explode as $cps
  | if ($cps | map(cw) | add // 0) <= $max then .
    else (reduce $cps[] as $c ({w: 0, out: [], done: false};
            ($c | cw) as $w
            | if .done or (.w + $w > $max - 1) then .done = true else .w += $w | .out += [$c] end)
          | .out | implode) + "…"
    end
' 2>/dev/null)

BOLD='\033[1m'
CYAN='\033[36m'
GREEN='\033[32m'
YELLOW='\033[33m'
RED='\033[31m'
MAGENTA='\033[35m'
RESET='\033[0m'

# Pick a color based on percentage
pct_color() {
  local pct="${1:-0}"
  if   [ "$pct" -ge 90 ]; then printf '%s' "$RED"
  elif [ "$pct" -ge 70 ]; then printf '%s' "$YELLOW"
  else                         printf '%s' "$GREEN"
  fi
}

# Build a bar of given width filled to the given percentage
make_bar() {
  local pct="${1:-0}" width="${2:-10}"
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar=""
  [ "$filled" -gt 0 ] && bar=$(printf "%${filled}s" | sed 's/ /█/g')
  [ "$empty"  -gt 0 ] && bar="${bar}$(printf "%${empty}s" | sed 's/ /░/g')"
  printf '%s' "$bar"
}

# Context window bar (10 blocks)
CW_COLOR=$(pct_color "$PCT")
CW_BAR=$(make_bar "$PCT" 10)

# Git branch
BRANCH=""
if git -C "$DIR" rev-parse --git-dir > /dev/null 2>&1; then
  BRANCH=" | 🌿 $(git -C "$DIR" branch --show-current 2>/dev/null)"
fi

DIRNAME=$(basename "$DIR")

# Cost indicator
COST_STR=""
HAS_COST=$(awk -v c="$COST" 'BEGIN { print (c+0 > 0) ? 1 : 0 }')
if [ "$HAS_COST" = "1" ]; then
  COST_FMT=$(printf '$%.4f' "$COST")
  COST_STR=" | 💰 ${YELLOW}${COST_FMT}${RESET}"
fi

# Rate limit bars — 5h rolling window and 7d rolling window
# Only shown when rate_limits data is present (requires Claude Max plan)
RATE_STR=""
if [ -n "$FIVE_H" ]; then
  FH_INT=$(printf '%.0f' "$FIVE_H")
  FH_COLOR=$(pct_color "$FH_INT")
  FH_BAR=$(make_bar "$FH_INT" 5)
  RATE_STR=" | 5h:${FH_COLOR}${FH_BAR}${RESET}${FH_INT}%"
fi
if [ -n "$SEVEN_D" ]; then
  SD_INT=$(printf '%.0f' "$SEVEN_D")
  SD_COLOR=$(pct_color "$SD_INT")
  SD_BAR=$(make_bar "$SD_INT" 5)
  RATE_STR="${RATE_STR} 7d:${SD_COLOR}${SD_BAR}${RESET}${SD_INT}%"
fi

# Line 1: main statusline
LINE1="${CYAN}[$MODEL]${RESET} 📁 ${DIRNAME}${BRANCH} | ${CW_COLOR}${CW_BAR}${RESET} ${PCT}%${COST_STR}${RATE_STR}"

# Line 2: skill/agent usage from PostToolUse hook log
SESSION_ID=$(echo "$input" | jq -r '.session_id // empty')
USAGE_STR=""
if [ -n "$SESSION_ID" ]; then
  LOGFILE="/tmp/claude-usage-${SESSION_ID}.jsonl"
  if [ -f "$LOGFILE" ]; then
    LAST_SKILL=""
    LAST_AGENT=""
    while IFS= read -r line; do
      TYPE=$(echo "$line" | jq -r '.type // empty')
      NAME=$(echo "$line" | jq -r '.name // empty')
      case "$TYPE" in
        skill) LAST_SKILL="$NAME" ;;
        agent) LAST_AGENT="$NAME" ;;
      esac
    done < "$LOGFILE"
    ITEMS=""
    [ -n "$LAST_SKILL" ] && ITEMS="${CYAN}sk:${LAST_SKILL}${RESET}"
    if [ -n "$LAST_AGENT" ]; then
      [ -n "$ITEMS" ] && ITEMS="${ITEMS} | "
      ITEMS="${ITEMS}${MAGENTA}ag:${LAST_AGENT}${RESET}"
    fi
    [ -n "$ITEMS" ] && USAGE_STR="\n${ITEMS}"
  fi
fi

# Line 0: session title on its own line, so tabs are easy to tell apart.
# printf %s (not echo -e) so backslashes inside the title are never interpreted.
if [ -n "$TITLE" ]; then
  printf '%b%s%b\n' "${BOLD}💬 " "$TITLE" "$RESET"
fi

echo -e "${LINE1}${USAGE_STR}"
