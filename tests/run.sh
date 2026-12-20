#!/bin/bash
# Tests for statusline.sh. Usage: tests/run.sh [REFERENCE_SCRIPT]
#
# Segments that did not change are compared byte for byte with v0.6.0 (from git
# history), on input where the segments removed since then are silent.
# Works in a temporary directory only. The parts are independent and run at the
# same time; timing runs last, alone, and only reports unless LIMIT_MS is set.
export LC_ALL=C
if [ -z "${PART:-}" ]; then
    out=$(mktemp -d "${TMPDIR:-/tmp}/statusline-out.XXXXXX") || exit 1
    parts="output segments nolog state git"; rc=0
    for p in $parts; do PART=$p "$0" "$@" > "$out/$p" 2>&1 & done; wait
    PART=timing "$0" "$@" > "$out/timing" 2>&1
    for p in $parts timing; do cat "$out/$p"; tail -n 1 "$out/$p" | grep -q ' 0 failed$' || rc=1; done
    rm -rf "$out"
    [ $rc = 0 ] && echo "ALL PASSED" || echo "FAILED"
    exit $rc
fi
cd "$(dirname "$0")/.." || exit 1
NEW="$PWD/statusline.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/statusline-test.XXXXXX") || exit 1
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
OLD="${1:-$T/old.sh}"
[ -n "${1:-}" ] || git show 8167257:statusline.sh > "$OLD" || { echo "reference v0.6.0 not found"; exit 1; }

export HOME="$T/home" XDG_RUNTIME_DIR="$T/run" STATUSLINE_TMPDIR="$T/tmp" STATUSLINE_GIT_TTL=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$T/tmp" "$T/plain" "$T/bin"
STATE="$XDG_RUNTIME_DIR/claude-statusline"
pass=0; fail=0
ok()   { pass=$((pass + 1)); echo "ok    $1"; }
bad()  { fail=$((fail + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/        /'; }
is()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected: $3
got:      $2"; fi; }
plain() { sed 's/\x1b\[[0-9;]*m//g'; }
# The log holds three assistant lines and no mode, which v0.6.0 counted as 3 API calls.
L="$T/log.jsonl"; for i in 1 2 3; do echo '{"type":"assistant"}'; done > "$L"
input() { # [JQ FILTER] [CWD]: base input, modified by the filter
    jq -nc --arg t "$L" --arg c "${2:-$T/plain}" '{session_id:"s1",transcript_path:$t,
      model:{id:"claude-opus-5-5",display_name:"Opus 5.5"},workspace:{current_dir:$c},session_name:"x",
      cost:{total_cost_usd:1.234,total_duration_ms:3700000,total_lines_added:5,total_lines_removed:2},
      context_window:{used_percentage:42,total_input_tokens:420000,context_window_size:1000000},
      effort:{level:"high"},prompt_cache:{warm:true,hit_ratio:0.91,requests:3},
      rate_limits:{five_hour:{used_percentage:61}}} | '"${1:-.}"
}
run() { input "$@" | bash "$NEW" 2>&1 | plain; }
each() { # COMMAND...: run it for every profile and layout
    local p l
    for p in minimal standard full; do for l in 1 2; do
        STATUSLINE_PROFILE=$p STATUSLINE_LAYOUT=$l "$@"
    done; done
}
compare() { # OLD-INPUT NEW-INPUT
    local o n
    o=$(bash "$OLD" <<< "$1" 2>/dev/null; echo .); n=$(bash "$NEW" <<< "$2" 2>&1; echo .)
    [ "$o" = "$n" ] || echo "[$STATUSLINE_PROFILE/$STATUSLINE_LAYOUT] old: $o new: $n"
}
same() { # NAME [JQ FILTER] [CWD]: v0.6.0 and the new script agree
    local in err; in=$(input "${2:-.}" "${3:-$T/plain}"); err=$(each compare "$in" "$in")
    if [ -z "$err" ]; then ok "$1"; else bad "$1" "$err"; fi
}

[ "$PART" = output ] && {
echo "== unchanged segments: identical to v0.6.0"
same "base"
same "model tiers: Fable" '.model={id:"claude-fable-5-2",display_name:"Fable 5.2"}'
same "model tiers: Sonnet, by id only" '.model={id:"claude-sonnet-5-5",display_name:"S"}'
same "model tiers: Haiku" '.model={id:"claude-haiku-5-5",display_name:"Haiku 5.5"}'
for e in max xhigh medium low other; do same "effort $e" ".effort.level=\"$e\""; done
same "fast mode, style, agent" '.fast_mode=true|.output_style.name="Learning"|.agent.name="a"'
same "cold cache" '.prompt_cache.warm=false'
same "cache ratio, low" '.prompt_cache.hit_ratio=0.2'
same "rate limits with countdown" '.rate_limits={five_hour:{used_percentage:96,resets_at:(now|floor+9000)},seven_day:{used_percentage:83,resets_at:(now|floor+200000)}}'
same "cache countdown" '.prompt_cache.expires_at=(now|floor+2730)'
same "long context" '.exceeds_200k_tokens=true'
same "200k ceiling" '.exceeds_200k_tokens=true|.context_window={used_percentage:95,total_input_tokens:190000,context_window_size:200000}'
same "no lines changed, short session" '.cost={total_cost_usd:0,total_duration_ms:5000}'
same "worktree with another name" '.workspace.git_worktree="wt"'
git init -q -b main "$T/repo"
git -C "$T/repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
same "git: clean" . "$T/repo"; touch "$T/repo/new"; same "git: untracked file = dirty" . "$T/repo"
git -C "$T/repo" checkout -q --detach; same "git: detached HEAD" . "$T/repo"; git -C "$T/repo" checkout -q main
mkdir "$T/repo/sub"; same "git: subdirectory" . "$T/repo/sub"; same "missing directory" . "$T/gone"
}

[ "$PART" = segments ] && {
echo "== removed segments leave no trace"
base=$(input)
echo '{"type":"permission-mode","permissionMode":"plan"}' > "$T/mode.jsonl"
for f in '.transcript_path="'"$T"'/mode.jsonl"' '.version="2.1.353"' '.vim.mode="NORMAL"' \
         '.pr={number:42,review_state:"approved"}' '.pr={number:42,kind:"mr"}'; do
    err=$(each compare "$base" "$(input "$f")"); if [ -z "$err" ]; then ok "$f"; else bad "$f" "$err"; fi
done

echo "== API count"
is "from prompt_cache.requests" "$(run '.prompt_cache.requests=14' | grep -o '📡 [0-9]*')" "📡 14"
for f in 'del(.prompt_cache)' '.prompt_cache.requests=null' '.prompt_cache.requests=0'; do
    is "absent: $f" "$(STATUSLINE_PROFILE=standard run "$f")" \
        "🤖 Opus 5.5 🧠 high │ 📛 x │ \$1.23 │ [████████░░░░░░░░░░░░] 42% (420k/1000k) │ ⏱ 1h1m │ +5/-2 │ 🌿  │ 📁 plain"
done

echo "== context tokens"
ctx() { run ".context_window=$1" | grep -oP '\] \K[0-9]+%( \([^)]*\))?'; }
is "tokens are not derived from the percentage" "$(ctx '{used_percentage:80,total_input_tokens:120000,context_window_size:1000000}')" "80% (120k/1000k)"
is "rounded" "$(ctx '{used_percentage:33,total_input_tokens:134612,context_window_size:1000000}')" "33% (135k/1000k)"
is "missing: no detail" "$(ctx '{used_percentage:80,context_window_size:1000000}')" "80%"
is "zero: no detail" "$(ctx '{used_percentage:null,total_input_tokens:0,context_window_size:1000000}')" "0%"

echo "== folder and worktree"
place() { run "$1" | grep -oE '(📁|🌳) [a-z]+' | tr '\n' ' '; }
for l in 1 2; do export STATUSLINE_LAYOUT=$l
    is "layout $l: no worktree" "$(place .)" "📁 plain "
    is "layout $l: same name, shown once" "$(place '.workspace.git_worktree="plain"')" "🌳 plain "
    is "layout $l: worktree session" "$(place '.worktree.name="plain"')" "🌳 plain "
    is "layout $l: different names" "$(place '.worktree.name="wt"')" "📁 plain 🌳 wt "
done; unset STATUSLINE_LAYOUT

echo "== incomplete input"
part() { local o; o=$(bash "$NEW" <<< "$1" 2>"$T/err"); [ -n "$o" ] && [ ! -s "$T/err" ] || echo "$STATUSLINE_PROFILE/$STATUSLINE_LAYOUT: '$o' $(cat "$T/err")"; }
for j in '{}' '{"model":{"display_name":"Opus"}}' "$(input 'map_values(null)')" \
         "$(input 'walk(if type=="object" or type=="array" then . else null end)')"; do
    is "output and no error: ${j:0:60}" "$(each part "$j")" ""
done
}

[ "$PART" = nolog ] && {
echo "== the session log is never opened"
is "no reference in the script" "$(grep -c transcript "$NEW")" 0
# Opening a FIFO without a writer blocks, so a run that touches it hits the timeout.
mkfifo "$T/fifo"; L="$T/fifo"
timeout 1 cat "$T/fifo" > /dev/null; is "control: reading the FIFO does block" "$?" 124
fifo() { timeout 5 bash "$NEW" <<< "$1" > "$T/o" 2>&1; local rc=$?; [ $rc = 0 ] && [ -s "$T/o" ] || echo "$STATUSLINE_PROFILE/$STATUSLINE_LAYOUT: exit $rc"; }
is "log is a FIFO: every profile finishes" "$(each fifo "$(input)")" ""
# A script could skip a FIFO by testing for a regular file: also count the bytes read.
L="$T/big.jsonl"; yes '{"type":"assistant"}' | head -c 5242880 > "$L"; big=$(input)
rchar() { bash -c 'bash "$1" <<< "$2" > /dev/null 2>&1; while read -r k v; do [ "$k" = rchar: ] && echo "$v"; done < /proc/$$/io' _ "$1" "$big"; }
if [ -r /proc/self/io ]; then
    o=$(rchar "$OLD"); n=$(rchar "$NEW")
    if [ "$o" -gt 5242880 ] && [ "$n" -lt 1048576 ]; then ok "5 MB log: $n bytes read in all (control, v0.6.0: $o)"
    else bad "bytes read with a 5 MB log" "new: $n, v0.6.0: $o"; fi
fi
is "no per-session state written" "$(rm -rf "$STATE"; bash "$NEW" <<< "$big" > /dev/null; ls "$STATE" | grep -cE '^[sm]-')" 0
}

[ "$PART" = state ] && {
export STATUSLINE_GIT_TTL=10
git init -q -b main "$T/repo"
branch() { run . "$T/repo" | grep -o '🌿 main'; }
echo "== state directory"
branch > /dev/null; is "state dir is private" "$(stat -c %a "$STATE")" 700
rm -rf "$STATE"; chmod 500 "$XDG_RUNTIME_DIR"
is "unwritable: /tmp is used" "$(branch) $(ls "$T"/tmp/claude-statusline-*/g-* | grep -vc lock)" "🌿 main 1"
rm -rf "$T"/tmp/*; chmod 500 "$T/tmp"; is "nothing writable: branch still shown" "$(branch)" "🌿 main"
chmod 700 "$T/tmp" "$XDG_RUNTIME_DIR"; ln -s "$T/plain" "$STATE"
branch > /dev/null; is "symlinked state dir refused" "$(ls -A "$T/plain" | wc -l)" 0; rm "$STATE"
mkdir "$T/min"; for c in bash jq cat date basename git mv rm find cksum mkdir; do ln -s "$(command -v $c)" "$T/min/$c"; done
is "without flock" "$(input . "$T/repo" | PATH="$T/min" bash "$NEW" 2>&1 | grep -o '🌿 main')" "🌿 main"

echo "== cleanup"
branch > /dev/null
touch "$STATE/s-new" "$STATE/s-new.lock" "$STATE/m-new" "$STATE/g-recent"
touch -d '25 hours ago' "$STATE/s-old" "$STATE/g-old" "$STATE/g-old.lock" "$STATE/foreign"
touch "$T/run/s-outside"; mkdir "$STATE/s-dir"; touch "$STATE/s-dir/s-inner"
seen() { (cd "$STATE" && find . -type f | grep -E 'new|old|recent|foreign|inner' | sort | tr '\n' ' '); }
before=$(seen); branch > /dev/null; is "runs at most hourly" "$(seen)" "$before"
echo 1000 > "$STATE/.cleanup"; branch > /dev/null
is "v0.6.0 session files and idle git entries removed, rest kept" "$(seen)" "./foreign ./g-recent ./s-dir/s-inner "
is "git cache of this directory kept, nothing outside touched" "$(ls "$STATE" | grep -cE '^g-[0-9]+-[0-9]+$') $(ls "$T/run" | grep -c outside)" "1 1"
}

[ "$PART" = git ] && {
echo "== git cache"
git init -q -b main "$T/repo"
git -C "$T/repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x; touch "$T/repo/new"
REAL_GIT=$(command -v git)
printf '#!/bin/bash\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$T/git.log" "$REAL_GIT" > "$T/bin/git"; chmod +x "$T/bin/git"
gitrun() { input . "$T/repo" | STATUSLINE_GIT_TTL=${1:-10} PATH="$T/bin:$PATH" bash "$NEW" 2>&1; }
: > "$T/git.log"; for i in 1 2 3; do gitrun > "$T/g$i" & done; wait; gitrun > "$T/g4"
is "4 refreshes, one git status" "$(grep -c 'status --porcelain' "$T/git.log")" 1
is "all of them show the branch" "$(cat "$T"/g[1-4] | grep -o '🌿 main\*' | wc -l)" 4
is "git never takes optional locks" "$(grep 'status --porcelain' "$T/git.log" | grep -vc -- --no-optional-locks)" 0
rm "$T/repo/new"; sleep 1.1
is "expired entry is refreshed" "$(gitrun 1 | grep -o '🌿 main[* ]')" "🌿 main "
}

if [ "$PART" = timing ]; then
    echo "== timing, warm git cache"
    export STATUSLINE_GIT_TTL=600; git init -q -b main "$T/repo"
    for size in 5 500; do
        L="$T/log$size"; truncate -s "${size}M" "$L"; in=$(input . "$T/repo"); bash "$NEW" <<< "$in" > /dev/null
        times=$(for i in $(seq 21); do s=$(date +%s%N); bash "$NEW" <<< "$in" > /dev/null; e=$(date +%s%N); echo $(((e - s) / 1000000)); done | sort -n)
        med=$(sed -n 11p <<< "$times")
        echo "      $size MB log: median $med ms, max $(tail -n 1 <<< "$times") ms (21 runs)"
        [ -z "${LIMIT_MS:-}" ] || { [ "$med" -le "$LIMIT_MS" ]; is "$size MB: median within $LIMIT_MS ms" "$?" 0; }
    done
fi

echo "$PART: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
