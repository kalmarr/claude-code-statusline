#!/bin/bash

# Claude Code Statusline - Informative status bar for Claude Code CLI
# https://github.com/kalmarr/claude-code-statusline
#
# Shows: Model, Effort Level, Cost, Context Window, Duration, API Calls, Fast Mode,
#        Prompt Cache, Rate Limits (with reset countdown), Lines Changed,
#        Git Branch, Project Folder, and more.
# Leaves out what Claude Code's own footer shows: permission mode, PR, vim mode.
#
# Config via env vars:
#   DEBUG=1                       Save raw JSON input to ~/.claude/debug_status.json
#   STATUSLINE_PROFILE=minimal    Only effort + base fields
#   STATUSLINE_PROFILE=standard   + output_style, agent, session_name
#   STATUSLINE_PROFILE=full       + rate_limits, worktree, exceeds_200k,
#                                   prompt_cache (default)
#   STATUSLINE_LAYOUT=1           Single line (default)
#   STATUSLINE_LAYOUT=2           Two lines: identity row + metrics row
#   STATUSLINE_GIT_TTL=10         Seconds to reuse the branch/dirty flag per directory (0 = off)
#
# CLI: statusline.sh --version    Print the deployed script version and exit

# Force C locale for consistent number formatting
export LC_ALL=C

STATUSLINE_VERSION="0.7.0"

# --version: print version and exit — must run before reading stdin,
# so it works from a plain shell without piped input.
if [ "${1:-}" = "--version" ] || [ "${1:-}" = "-v" ]; then
    echo "claude-code-statusline v${STATUSLINE_VERSION}"
    exit 0
fi

# Feature profile (minimal | standard | full)
STATUSLINE_PROFILE="${STATUSLINE_PROFILE:-full}"

# Layout: 1 = single line (default), 2 = two lines
STATUSLINE_LAYOUT="${STATUSLINE_LAYOUT:-1}"

data=$(cat)

# Optional debug: set DEBUG=1 to save raw JSON input
# Usage: DEBUG=1 claude
[ "${DEBUG:-0}" = "1" ] && echo "$data" > ~/.claude/debug_status.json

# === EXTRACT ALL DATA IN ONE JQ CALL ===
eval "$(echo "$data" | jq -r '
  @sh "model=\(.model.display_name // "?")",
  @sh "model_id=\(.model.id // "")",
  @sh "cost=\(.cost.total_cost_usd // 0)",
  @sh "duration_ms=\(.cost.total_duration_ms // 0)",
  @sh "lines_added=\(.cost.total_lines_added // 0)",
  @sh "lines_removed=\(.cost.total_lines_removed // 0)",
  @sh "ctx_pct=\(.context_window.used_percentage // 0 | floor)",
  @sh "ctx_tokens=\(.context_window.total_input_tokens // 0 | floor)",
  @sh "ctx_size=\(.context_window.context_window_size // 200000)",
  @sh "cwd=\(.workspace.current_dir // "")",
  @sh "output_style=\(.output_style.name // "default")",
  @sh "agent_name=\(.agent.name // "")",
  @sh "session_name=\(.session_name // "")",
  @sh "worktree_name=\(.worktree.name // .workspace.git_worktree // "")",
  @sh "exceeds_200k=\(.exceeds_200k_tokens // false)",
  @sh "rate_5h=\(.rate_limits.five_hour.used_percentage // "")",
  @sh "rate_7d=\(.rate_limits.seven_day.used_percentage // "")",
  @sh "rate_5h_reset=\(.rate_limits.five_hour.resets_at // "")",
  @sh "rate_7d_reset=\(.rate_limits.seven_day.resets_at // "")",
  @sh "fast_mode=\(.fast_mode // false)",
  @sh "effort=\(.effort.level // "")",
  @sh "cache_warm=\(.prompt_cache.warm // "")",
  @sh "cache_hit=\(if .prompt_cache.hit_ratio == null then "" else (.prompt_cache.hit_ratio * 100 | round) end)",
  @sh "cache_req=\(.prompt_cache.requests // 0)",
  @sh "cache_expires=\(.prompt_cache.expires_at // "")"
')"

# === MODEL TIER COLOR ===
# Fable/Mythos = frontier ($10/$50), Opus = premium ($5/$25),
# Sonnet = balanced ($3/$15), Haiku = fast/cheap ($1/$5).
# Matched case-insensitively on the tier word in model.display_name
# (e.g. "Fable 5", "Opus 5"), with model.id (e.g. "claude-fable-5") as
# fallback — so future versions and renamed display names colorize
# without code changes.
case "${model,,} ${model_id,,}" in
    *fable*|*mythos*) model_colored="\033[1;33m${model}\033[0m" ;;  # bold gold (frontier)
    *opus*)           model_colored="\033[1;35m${model}\033[0m" ;;  # bold magenta (premium)
    *sonnet*)         model_colored="\033[34m${model}\033[0m"   ;;  # blue
    *haiku*)          model_colored="\033[32m${model}\033[0m"   ;;  # green
    *)                model_colored="${model}"                  ;;  # unknown → no color
esac

# === EFFORT LEVEL ===
# effort.level is the live session value (follows /effort). It is absent when
# the model doesn't support the effort parameter, so nothing is shown then.
# On Fable/Mythos thinking is always on and effort is the only tuning knob,
# which makes this the most useful model-level indicator there.
effort_info=""
case "$effort" in
    max)    effort_info="\033[1;31m🧠 max\033[0m"    ;;  # bold red — maximum spend
    xhigh)  effort_info="\033[1;35m🧠 xhigh\033[0m"  ;;  # bold magenta — agentic sweet spot
    high)   effort_info="🧠 high"                    ;;  # plain — default
    medium) effort_info="\033[90m🧠 medium\033[0m"   ;;  # dim
    low)    effort_info="\033[90m🧠 low\033[0m"      ;;  # dim
    "")     effort_info=""                           ;;  # not supported by model → silent
    *)      effort_info="🧠 ${effort}"               ;;  # unknown level → show as-is
esac

# === FAST MODE ===
# Native stdin field. Only Opus 5 / Opus 4.8 support /fast; on every other
# model (Fable, Mythos, Sonnet, Haiku) the badge is simply absent.
speed_info=""
[ "$fast_mode" = "true" ] && speed_info="\033[33m⚡FAST\033[0m"

# === PROJECT FOLDER ===
project_dir=$(basename "$cwd" 2>/dev/null)

# === COST FORMAT ===
cost_formatted=$(printf "\$%.2f" "$cost")

# === CONTEXT WINDOW ===
ctx_pct=${ctx_pct:-0}
ctx_size=${ctx_size:-200000}

# Cap percentage at 100
[ "$ctx_pct" -gt 100 ] && ctx_pct=100

# Colored progress bar (10 chars in minimal profile, 20 chars otherwise)
if [ "$STATUSLINE_PROFILE" = "minimal" ]; then
    bar_len=10
else
    bar_len=20
fi
filled=$((ctx_pct * bar_len / 100))
empty=$((bar_len - filled))

if [ "$ctx_pct" -lt 50 ]; then
    color="\033[32m"  # Green
elif [ "$ctx_pct" -lt 75 ]; then
    color="\033[33m"  # Yellow
else
    color="\033[31m"  # Red
fi

bar="${color}["
for ((i=0; i<filled; i++)); do bar+="█"; done
for ((i=0; i<empty; i++)); do bar+="░"; done
bar+="]\033[0m"

# The percentage is relative to the auto-compact window (Claude Code 2.1.336+), the
# "(Xk/Yk)" detail to the full context window, so neither can be derived from the
# other. No detail in the minimal profile, or while the token count is unknown.
tokens_info=$(printf "%b %d%%" "$bar" "$ctx_pct")
if [ "$STATUSLINE_PROFILE" != "minimal" ] && [ "${ctx_tokens:-0}" -gt 0 ]; then
    tokens_info+=" ($(((ctx_tokens + 500) / 1000))k/$((ctx_size / 1000))k)"
fi

# === SESSION DURATION ===
duration_ms=${duration_ms:-0}
total_secs=$((duration_ms / 1000))
if [ "$total_secs" -ge 3600 ]; then
    hours=$((total_secs / 3600))
    mins=$(( (total_secs % 3600) / 60 ))
    duration_str="⏱ ${hours}h${mins}m"
elif [ "$total_secs" -ge 60 ]; then
    mins=$((total_secs / 60))
    secs=$((total_secs % 60))
    duration_str="⏱ ${mins}m${secs}s"
else
    duration_str="⏱ ${total_secs}s"
fi

# === STATE DIRECTORY ===
# Holds the per-directory git cache. Preferred location is the per-user tmpfs.
printf -v now_ts '%(%s)T' -1 2>/dev/null
[ -z "$now_ts" ] && now_ts=$(date +%s)
uint_or() { case "$1" in ''|*[!0-9]*) REPLY=$2 ;; *) REPLY=$1 ;; esac; }
uint_or "${STATUSLINE_GIT_TTL:-}" 10; git_ttl=$REPLY

# Accept only a real directory we own: the fallback lives in world-writable /tmp.
usable_dir() {
    [ -d "$1" ] || mkdir -m 700 "$1" 2>/dev/null
    [ -d "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] || return 1
    { : > "$1/.probe"; } 2>/dev/null
}
state_dir=""
state_tmp="${STATUSLINE_TMPDIR:-/tmp}/claude-statusline-${UID}"
if [ -n "${XDG_RUNTIME_DIR:-}" ] && usable_dir "$XDG_RUNTIME_DIR/claude-statusline"; then
    state_dir="$XDG_RUNTIME_DIR/claude-statusline"
elif usable_dir "$state_tmp"; then
    state_dir="$state_tmp"
fi

# write_state FILE TEXT: atomic replace; fails quietly
write_state() {
    { printf '%s\n' "$2" > "$1.$$"; } 2>/dev/null && mv -f "$1.$$" "$1" 2>/dev/null && return 0
    rm -f "$1.$$" 2>/dev/null
    return 1
}

# Non-blocking lock on fd 9, released when the process ends. Without flock the
# refresh goes on unlocked: every state file is consistent in itself, so the
# worst case is repeating a little work.
try_lock() {
    command -v flock >/dev/null 2>&1 || return 0
    { exec 9> "$1"; } 2>/dev/null || return 0
    flock "${@:2}" 9 2>/dev/null
}

# At most hourly, own files only: drop git entries idle for 24h, and the
# per-session files (s-*, m-*) that v0.6.0 left behind, whatever their age.
cleanup_state() {
    local last=""
    { read -r last < "$state_dir/.cleanup"; } 2>/dev/null
    uint_or "$last" 0
    [ $((now_ts - REPLY)) -lt 3600 ] && return
    write_state "$state_dir/.cleanup" "$now_ts" || return
    find "$state_dir" -maxdepth 1 -type f \
        \( -name 's-*' -o -name 'm-*' -o -name 'g-*' -mmin +1440 \) -delete >/dev/null 2>&1
}
[ -n "$state_dir" ] && cleanup_state

# === API CALLS ===
# Requests of the main conversation, as counted by Claude Code since the session
# was started or resumed. Absent before the first response.
api_info=""
[ "${cache_req:-0}" -gt 0 ] && api_info="📡 ${cache_req}"

# === LINES ADDED/REMOVED ===
lines_added=${lines_added:-0}
lines_removed=${lines_removed:-0}
if [ "$lines_added" -eq 0 ] && [ "$lines_removed" -eq 0 ]; then
    lines_info="±0"
else
    lines_info="\033[32m+${lines_added}\033[0m/\033[31m-${lines_removed}\033[0m"
fi

# === GIT BRANCH ===
# Cached per working directory, shared by every session open there.
git_query() {
    local branch dirty=""
    git_info=""
    if [ -d "$cwd/.git" ] || git -C "$cwd" rev-parse --git-dir >/dev/null 2>&1; then
        branch=$(git --no-optional-locks -C "$cwd" branch --show-current 2>/dev/null)
        if [ -n "$branch" ]; then
            [ -n "$(git --no-optional-locks -C "$cwd" status --porcelain 2>/dev/null)" ] && dirty="*"
            git_info="${branch}${dirty}"
        fi
    fi
}
# git_cached: load the entry; returns 0 = fresh, 1 = expired, 2 = none
git_cached() {
    local at="" dir="" info=""
    { IFS= read -r at; IFS= read -r dir; IFS= read -r info; } 2>/dev/null < "$git_file" || return 2
    case "$at" in ''|*[!0-9]*) return 2 ;; esac
    [ "$dir" = "$cwd" ] || return 2
    git_info=$info
    printf -v now_ts '%(%s)T' -1 2>/dev/null
    [ $((now_ts - at)) -lt "$git_ttl" ] && [ "$at" -le "$now_ts" ]
}
git_segment() {
    local git_file key rc
    if [ -z "$state_dir" ] || [ "$git_ttl" -eq 0 ]; then git_query; return; fi
    key=$(printf '%s' "$cwd" | cksum 2>/dev/null)
    git_file="$state_dir/g-${key// /-}"
    [ -f "$git_file" ] && { git_cached && return; }
    # One query at a time per directory: others keep the expired value, or wait
    # briefly if there is none yet.
    if [ -n "$git_info" ]; then
        try_lock "$git_file.lock" -n || return
    else
        try_lock "$git_file.lock" -w 2
    fi
    [ -f "$git_file" ] && { git_cached && return; }
    git_query 9>&-
    printf -v now_ts '%(%s)T' -1 2>/dev/null
    write_state "$git_file" "$now_ts
$cwd
$git_info"
}
git_info=""
[ -n "$cwd" ] && git_segment

# === PROFILE-GATED EXTRAS ===
style_info=""
agent_info=""
sess_info=""
wt_info=""
folder_info="📁 ${project_dir}"
warn_info=""
rate_info=""
cache_info=""

# Rate-limit % coloring. The value is the share *used*, so the thresholds run
# upward: ≥95 (under 5% of the quota left) blinking bold red — the one state
# worth interrupting you for — then red ≥80, yellow ≥60, plain below.
# Blink is SGR 5; terminals that ignore it still show the bold red.
rl_pct() {
    if [ "$1" -ge 95 ]; then printf '\033[5;1;31m%d%%\033[0m' "$1"
    elif [ "$1" -ge 80 ]; then printf '\033[31m%d%%\033[0m' "$1"
    elif [ "$1" -ge 60 ]; then printf '\033[33m%d%%\033[0m' "$1"
    else printf '%d%%' "$1"; fi
}

# Countdown to a unix timestamp, rendered dim: " ↻2d23h" / " ↻4h12m" / " ↻28m".
# ↻ is U+21BB, which DejaVu Sans Mono and the usual terminal fonts cover — U+27F3
# (⟳) looks nicer but is missing from most monospace fonts and renders as tofu.
# Prints nothing when the field is absent (older Claude Code), non-numeric, or
# already in the past — a stale timestamp is worse than no timestamp.
until_str() {
    case "$1" in ''|*[!0-9]*) return ;; esac
    local left=$(( $1 - now_ts ))
    [ "$left" -le 0 ] && return
    if   [ "$left" -ge 86400 ]; then printf ' \033[90m↻%dd%dh\033[0m' $((left/86400)) $(((left%86400)/3600))
    elif [ "$left" -ge 3600 ];  then printf ' \033[90m↻%dh%dm\033[0m' $((left/3600))  $(((left%3600)/60))
    elif [ "$left" -ge 60 ];    then printf ' \033[90m↻%dm\033[0m'    $((left/60))
    else                             printf ' \033[90m↻<1m\033[0m'; fi
}

# Prompt-cache hit-ratio coloring (inverse of rl_pct): green ≥80, yellow ≥50, red below
cache_pct() {
    if [ "$1" -ge 80 ]; then printf '\033[32m%d%%\033[0m' "$1"
    elif [ "$1" -ge 50 ]; then printf '\033[33m%d%%\033[0m' "$1"
    else printf '\033[31m%d%%\033[0m' "$1"; fi
}

if [ "$STATUSLINE_PROFILE" = "standard" ] || [ "$STATUSLINE_PROFILE" = "full" ]; then
    [ "$output_style" != "default" ] && [ -n "$output_style" ] && style_info="🎨 ${output_style}"
    [ -n "$agent_name" ]    && agent_info="🤝 ${agent_name}"
    [ -n "$session_name" ]  && sess_info="📛 ${session_name}"
fi

if [ "$STATUSLINE_PROFILE" = "full" ]; then
    # A worktree directory usually carries the worktree's name: show it once.
    if [ -n "$worktree_name" ]; then
        wt_info="🌳 ${worktree_name}"
        [ "$worktree_name" = "$project_dir" ] && { folder_info=$wt_info; wt_info=""; }
    fi
    # On 1M-context models (Fable 5, Opus 5/4.x, Sonnet 5/4.6) crossing 200k is
    # routine, not an alarm — cyan info badge. Haiku 4.5 (200k) hits the real ceiling.
    if [ "$exceeds_200k" = "true" ]; then
        if [ "$ctx_size" -gt 200000 ]; then
            warn_info="\033[36m📚 long-ctx\033[0m"   # cyan — informational (1M models)
        else
            warn_info="\033[31m⚠️  200k+\033[0m"       # red — at the 200k ceiling
        fi
    fi

    # Percentages are *used*, not remaining; the ↻ countdown says when the
    # window rolls over and the used share drops back to zero.
    rl_parts=""
    [ -n "$rate_5h" ] && rl_parts="5h:$(rl_pct "$(printf '%.0f' "$rate_5h")")$(until_str "$rate_5h_reset")"
    [ -n "$rate_7d" ] && rl_parts="${rl_parts:+$rl_parts }7d:$(rl_pct "$(printf '%.0f' "$rate_7d")")$(until_str "$rate_7d_reset")"
    [ -n "$rl_parts" ] && rate_info="📊 ${rl_parts}"

    # Prompt cache: hit ratio of the main conversation. "cold" when the cache
    # has expired (1h TTL) — the next request will re-write the whole prefix.
    if [ -n "$cache_hit" ] && [ "${cache_req:-0}" -gt 0 ]; then
        if [ "$cache_warm" = "true" ]; then
            # cache_hit is already 0–100 (rounded in jq); ↻ is the TTL left
            cache_info="♻️ $(cache_pct "$cache_hit")$(until_str "$cache_expires")"
        else
            cache_info="\033[90m♻️ cold\033[0m"
        fi
    fi
fi

# === OUTPUT ===

if [ "$STATUSLINE_PROFILE" = "minimal" ]; then
    # Compact single line: model + effort + cost + bar% + duration + git + folder.
    # Drop speed (FAST), API count, line diff, and token detail for space.
    # LAYOUT=2 is ignored here — minimal is always one line by design.
    output="🤖 ${model_colored}"
    [ -n "$effort_info" ] && output="${output} ${effort_info}"
    output="${output} │ ${cost_formatted} │ ${tokens_info} │ ${duration_str}"
    output="${output} │ 🌿 ${git_info} │ ${folder_info}"
    printf "%b" "$output"
elif [ "$STATUSLINE_LAYOUT" = "2" ]; then
    # Two-line layout — identity on row 1, metrics on row 2.
    row1="🤖 ${model_colored}"
    [ -n "$speed_info" ]  && row1="${row1} ${speed_info}"
    [ -n "$effort_info" ] && row1="${row1} ${effort_info}"
    [ -n "$style_info" ]  && row1="${row1} │ ${style_info}"
    [ -n "$agent_info" ]  && row1="${row1} │ ${agent_info}"
    [ -n "$sess_info" ]   && row1="${row1} │ ${sess_info}"
    row1="${row1} │ 🌿 ${git_info}"
    row1="${row1} │ ${folder_info}"
    [ -n "$wt_info" ]     && row1="${row1} │ ${wt_info}"

    row2="${cost_formatted} │ ${tokens_info} │ ${duration_str}"
    [ -n "$api_info" ]    && row2="${row2} │ ${api_info}"
    [ -n "$cache_info" ]  && row2="${row2} │ ${cache_info}"
    [ -n "$rate_info" ]   && row2="${row2} │ ${rate_info}"
    [ -n "$warn_info" ]  && row2="${row2} │ ${warn_info}"
    row2="${row2} │ ${lines_info}"

    printf "%b\n%b" "$row1" "$row2"
else
    # Single-line layout (default, backward-compatible)
    output="🤖 ${model_colored}"
    [ -n "$speed_info" ]  && output="${output} ${speed_info}"
    [ -n "$effort_info" ] && output="${output} ${effort_info}"
    [ -n "$style_info" ]  && output="${output} │ ${style_info}"
    [ -n "$agent_info" ]  && output="${output} │ ${agent_info}"
    [ -n "$sess_info" ]   && output="${output} │ ${sess_info}"
    [ -n "$warn_info" ]   && output="${output} │ ${warn_info}"

    output="${output} │ ${cost_formatted} │ ${tokens_info} │ ${duration_str}"

    [ -n "$api_info" ]    && output="${output} │ ${api_info}"
    [ -n "$cache_info" ]  && output="${output} │ ${cache_info}"
    [ -n "$rate_info" ]   && output="${output} │ ${rate_info}"

    output="${output} │ ${lines_info} │ 🌿 ${git_info}"
    output="${output} │ ${folder_info}"

    [ -n "$wt_info" ]  && output="${output} │ ${wt_info}"

    printf "%b" "$output"
fi
