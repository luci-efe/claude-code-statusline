#!/usr/bin/env bash
# Claude Code status line — orange/red theme with ASCII progress bars

input=$(cat)

# --- Claude context ---
model=$(echo "$input" | jq -r '.model.display_name // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
vim_mode=$(echo "$input" | jq -r '.vim.mode // empty')

# --- Directory (truncated to last 2 parts) ---
if [ -n "$cwd" ]; then
  dir=$(echo "$cwd" | awk -F'/' '{
    n=NF
    if (n <= 2) { print $0 }
    else { print "…/" $(n-1) "/" $n }
  }')
else
  dir=$(pwd | awk -F'/' '{
    n=NF
    if (n <= 2) { print $0 }
    else { print "…/" $(n-1) "/" $n }
  }')
fi

# Fallback cwd
[ -z "$cwd" ] && cwd=$(pwd)

# --- Git info (skip optional locks) ---
git_branch=""
git_status_str=""
if git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
  git_branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)

  untracked=$(git -C "$cwd" status --porcelain 2>/dev/null | grep -c '^??' || true)
  modified=$(git -C "$cwd" status --porcelain 2>/dev/null | grep -c '^.M\|^M.' || true)
  staged=$(git -C "$cwd" status --porcelain 2>/dev/null | grep -c '^[MARC]' || true)

  parts=""
  [ "$modified" -gt 0 ]  && parts="$parts "
  [ "$staged" -gt 0 ]    && parts="$parts "
  [ "$untracked" -gt 0 ] && parts="$parts?"
  [ -z "$parts" ]        && parts=" "
  git_status_str="$parts"
fi

# --- Progress bar builder ---
# Usage: make_bar <used_pct_float> <width>
# Fills proportionally with filled/empty chars; color shifts red when high
make_bar() {
  local pct="$1"
  local width="${2:-8}"
  local filled=$(printf '%.0f' "$(echo "$pct $width" | awk '{printf "%.4f", $1/100*$2}')")
  [ "$filled" -gt "$width" ] && filled=$width
  local empty=$(( width - filled ))
  local bar=""
  local i
  for (( i=0; i<filled; i++ )); do bar="${bar}|"; done
  for (( i=0; i<empty;  i++ )); do bar="${bar}."; done
  printf '%s' "$bar"
}

# --- Colors: orange/red theme ---
ORANGE=$'\033[38;5;208m'
RED=$'\033[38;5;196m'
ORANGE_B=$'\033[1;38;5;208m'
RED_B=$'\033[1;38;5;196m'
YELLOW=$'\033[38;5;214m'
DIM=$'\033[2m'
R=$'\033[0m'

# Pick bar color based on usage level
bar_color() {
  local pct="$1"
  local int_pct
  int_pct=$(printf '%.0f' "$pct" 2>/dev/null || echo 0)
  if [ "$int_pct" -ge 80 ]; then
    printf '%s' "$RED_B"
  elif [ "$int_pct" -ge 50 ]; then
    printf '%s' "$ORANGE"
  else
    printf '%s' "$YELLOW"
  fi
}

# --- Context bar ---
ctx_str=""
if [ -n "$used_pct" ]; then
  used_int=$(printf '%.0f' "$used_pct")
  bar=$(make_bar "$used_pct" 8)
  bc=$(bar_color "$used_pct")
  ctx_str="ctx $(bar_color "$used_pct")${bar}${R} ${DIM}${used_int}%${R}"
fi

# --- Rate limits ---
five_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

five_str=""
if [ -n "$five_pct" ]; then
  five_int=$(printf '%.0f' "$five_pct")
  bar=$(make_bar "$five_pct" 6)
  five_str="5h $(bar_color "$five_pct")${bar}${R} ${DIM}${five_int}%${R}"
fi

week_str=""
if [ -n "$week_pct" ]; then
  week_int=$(printf '%.0f' "$week_pct")
  bar=$(make_bar "$week_pct" 6)
  week_str="7d $(bar_color "$week_pct")${bar}${R} ${DIM}${week_int}%${R}"
fi

# --- Vim mode ---
vim_str=""
if [ -n "$vim_mode" ]; then
  case "$vim_mode" in
    NORMAL) vim_str="${ORANGE_B}NORMAL${R}" ;;
    INSERT) vim_str="${YELLOW}INSERT${R}" ;;
    *)      vim_str="${DIM}${vim_mode}${R}" ;;
  esac
fi

# --- Assemble ---
left=""
[ -n "$dir" ]          && left="${left}${ORANGE_B}${dir}${R}"
[ -n "$git_branch" ]   && left="${left} ${ORANGE}${git_branch}${R} ${DIM}${git_status_str}${R}"
[ -n "$vim_str" ]      && left="${left} ${vim_str}"

right=""
[ -n "$model" ]    && right="${right}${DIM}${model}${R}"
[ -n "$ctx_str" ]  && right="${right}  ${ctx_str}"
[ -n "$five_str" ] && right="${right}  ${five_str}"
[ -n "$week_str" ] && right="${right}  ${week_str}"

if [ -n "$left" ] && [ -n "$right" ]; then
  printf '%s  %s' "$left" "$right"
elif [ -n "$left" ]; then
  printf '%s' "$left"
elif [ -n "$right" ]; then
  printf '%s' "$right"
else
  printf '%s' "${DIM}claude${R}"
fi
