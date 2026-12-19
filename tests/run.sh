#!/bin/bash
# Tests for statusline.sh. Usage: tests/run.sh [REFERENCE_SCRIPT]
#
# Output is compared byte for byte with a naive reference: the v0.5.1 script
# (from git history), which re-read the whole transcript on every refresh.
# Uses synthetic transcripts in a temporary directory only.
# BIG_MB=500 tests/run.sh   also measures a transcript of that size.
# The parts are independent and run at the same time; timing runs last, alone.
export LC_ALL=C
if [ -z "${PART:-}" ]; then
    out=$(mktemp -d "${TMPDIR:-/tmp}/statusline-out.XXXXXX") || exit 1
    parts="output reading failure git"; rc=0
    for p in $parts; do PART=$p "$0" "$@" > "$out/$p" 2>&1 & done; wait
    [ -n "${BIG_MB:-}" ] && { parts="$parts timing"; PART=timing "$0" "$@" > "$out/timing" 2>&1; }
    for p in $parts; do cat "$out/$p"; tail -n 1 "$out/$p" | grep -q ' 0 failed$' || rc=1; done
    rm -rf "$out"
    [ $rc = 0 ] && echo "ALL PASSED" || echo "FAILED"
    exit $rc
fi
cd "$(dirname "$0")/.." || exit 1
NEW="$PWD/statusline.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/statusline-test.XXXXXX") || exit 1
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
OLD="${1:-$T/old.sh}"
[ -n "${1:-}" ] || git show 889af91:statusline.sh > "$OLD" || { echo "reference v0.5.1 not found"; exit 1; }

export HOME="$T/home" XDG_RUNTIME_DIR="$T/run" STATUSLINE_TMPDIR="$T/tmp" STATUSLINE_GIT_TTL=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$T/tmp" "$T/plain" "$T/bin"
pass=0; fail=0
ok()   { pass=$((pass + 1)); echo "ok    $1"; }
bad()  { fail=$((fail + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/        /'; }
is()   { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected: $3
got:      $2"; fi; }
input() { # SESSION TRANSCRIPT CWD
    jq -nc --arg s "$1" --arg t "$2" --arg c "$3" '{session_id:$s,transcript_path:$t,version:"2.1.0",
      model:{id:"claude-opus-5-5",display_name:"Opus 5.5"},workspace:{current_dir:$c},session_name:"x",
      cost:{total_cost_usd:1.234,total_duration_ms:3700000,total_lines_added:5,total_lines_removed:2},
      context_window:{used_percentage:42,context_window_size:1000000},effort:{level:"high"},
      rate_limits:{five_hour:{used_percentage:61}}}'
}
A='{"type":"assistant","message":{"content":"hi"}}'
U='{"type":"user","message":{"content":"say \"type\":\"assistant\" \\\"permissionMode\\\":\\\"plan\\\""}}'
mode() { echo '{"type":"permission-mode","permissionMode":"'"$1"'"}'; }
L="$T/log.jsonl"
same() { # NAME [CWD] [SESSION]: old and new agree, with no stderr, in every profile and layout
    local p l o n i err="" in
    in=$(input "${3:-s1}" "$L" "${2:-$T/plain}")
    for p in minimal standard full; do for l in 1 2; do
        o=$(STATUSLINE_PROFILE=$p STATUSLINE_LAYOUT=$l bash "$OLD" <<< "$in" 2>/dev/null; echo .)
        for i in 1 2; do
            n=$(STATUSLINE_PROFILE=$p STATUSLINE_LAYOUT=$l bash "$NEW" <<< "$in" 2>&1; echo .)
            [ "$o" = "$n" ] || err="$err[$p/$l run $i] old: $o new: $n"
        done
    done; done
    if [ -z "$err" ]; then ok "$1"; else bad "$1" "$err"; fi
}
# rendered API count / mode of the new script; empty when the segment is absent
run()   { input "$1" "$L" "${2:-$T/plain}" | bash "$NEW" 2>&1; }
count() { grep -oP '📡 \K[0-9]+'; }
truth() { grep -c '"type":"assistant"' "$L"; }
# Bytes of the transcript actually read: tail, the only reader, is wrapped.
REAL_TAIL=$(command -v tail)
cat > "$T/bin/tail" <<W
#!/bin/bash
"$REAL_TAIL" "\$@" | tee >(wc -c >> "$T/read.log")
W
chmod +x "$T/bin/tail"
bytes_read() { # SESSION: refresh once, print bytes read from the transcript
    : > "$T/read.log"; input "$1" "$L" "$T/plain" | PATH="$T/bin:$PATH" bash "$NEW" > /dev/null 2>&1
    sleep 0.1; awk '{s+=$1} END{print s+0}' "$T/read.log"
}
set_state() { rm -rf "$XDG_RUNTIME_DIR/claude-statusline" "$T"/tmp/*; }

[ "$PART" = output ] && {
echo "== identical output"
: > "$L";                                        same "empty transcript"
echo "$A" >> "$L";                               same "append: assistant"
{ echo "$U"; mode plan; echo "$A"; } >> "$L";    same "append: mode plan, escaped text ignored"
mode auto >> "$L";                               same "mode plan -> auto"
{ mode acceptEdits; echo "$A"; } >> "$L";        same "mode auto -> acceptEdits"
printf '%s' "${A:0:20}" >> "$L";                 same "unterminated line, cut inside the pattern"
printf '%s' "${A:20}" >> "$L";                   same "unterminated line, complete text"
                                                 same "unterminated line, unchanged file"
echo >> "$L";                                    same "unterminated line finished: counted once"
mode default >> "$L";                            same "unknown mode is silent"
echo '{"permissionMode":"plan","x":{"permissionMode":"auto"}}' >> "$L"; same "two modes on one line"
mode bypassPermissions >> "$L";                  same "mode bypassPermissions"
for i in $(seq 3000); do echo "$A"; echo "$U"; done >> "$L"; same "long transcript"
cp "$L" "$L.n"; echo "$A" >> "$L.n"; mode plan >> "$L.n"; mv "$L.n" "$L"; same "replaced file (new inode, larger)"
head -n 5 "$L" > "$L.n"; cat "$L.n" > "$L"; rm "$L.n"; same "truncated in place"
printf '%s' "$A" >> "$L"; same "partial tail added"; truncate -s -${#A} "$L"; same "partial tail removed again"
rm "$L"; for i in 1 2 3; do echo "$U"; done > "$L"; same "no match at all"
L="$T/none.jsonl";                               same "missing transcript"
L="$T/log.jsonl"; { mode auto; echo "$A"; } > "$L"
mkdir "$T/repo"; git -C "$T/repo" init -q -b main
git -C "$T/repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
same "git: clean" "$T/repo"; touch "$T/repo/new"; same "git: untracked file = dirty" "$T/repo"
git -C "$T/repo" checkout -q --detach; same "git: detached HEAD" "$T/repo"; git -C "$T/repo" checkout -q main
mkdir "$T/repo/sub"; same "git: subdirectory" "$T/repo/sub"; same "missing directory" "$T/gone"
same "session id unusable as a file name" "$T/plain" '../../x y'; same "no session id" "$T/plain" ''

echo "== intended difference from v0.5.1"
# With modes on both the last complete line and the unterminated line after it,
# v0.5.1 showed no mode at all: tac glued the two lines together. Now the last
# mode is shown. Expected deviation, the only one.
{ echo "$A"; mode plan; mode auto | tr -d '\n'; } > "$L"
in=$(input dev "$L" "$T/plain")
is "unterminated mode line: v0.5.1 shows no mode" "$(bash "$OLD" <<< "$in" | grep -cE 'AUTO|PLAN')" 0
is "unterminated mode line: now shows the last mode" "$(bash "$NEW" <<< "$in" | grep -oE 'AUTO|PLAN')" AUTO
echo >> "$L"; same "both agree again once the line is finished" "$T/plain" dev

}
[ "$PART" = reading ] && {
echo "== bytes read"
for i in $(seq 2000); do echo "$A"; done > "$L"
is "first refresh reads the file once" "$(bytes_read r)" "$(stat -c %s "$L")"
is "unchanged transcript: 0 bytes" "$(bytes_read r)" 0
echo "$A" >> "$L"; is "growth: only the new bytes" "$(bytes_read r)" $((${#A} + 1))
printf '%s' "$A" >> "$L"; bytes_read r > /dev/null; is "unchanged partial line: 0 bytes" "$(bytes_read r)" 0

echo "== concurrency"
for i in $(seq 20); do
    for j in 1 2 3; do echo "$A"; done >> "$L"
    run par > "$T/o1" & run par > "$T/o2" & wait
    [ -s "$T/o1" ] && [ -s "$T/o2" ] || { bad "parallel refresh: empty output"; break; }
done
is "parallel refreshes keep the count right" "$(run par | count)" "$(truth)"
L1=$L; L2="$T/log2.jsonl"; for i in 1 2 3 4 5 6 7; do echo "$A"; done > "$L2"
run a > /dev/null; L=$L2; run b > /dev/null; L=$L1
n1=$(run a | count); L=$L2; n2=$(run b | count); L=$L1
is "two sessions in one directory stay apart" "$n1 $n2" "$(grep -c assistant "$L1") 7"
before=$(run par | count); echo "$A" >> "$L"
exec 8> "$XDG_RUNTIME_DIR/claude-statusline/s-par.lock"; flock 8
is "lock held: draws the stored count" "$(run par | count)" "$before"
flock -u 8; exec 8>&-; is "lock released: catches up" "$(run par | count)" "$(truth)"

echo "== cancelled first scan"
rm "$L"; for i in $(seq 10000); do echo "$A"; done > "$L"
sed 's/^SCAN_CHUNK=.*/SCAN_CHUNK=1000/' "$NEW" > "$T/small.sh"
in=$(input cancel "$L" "$T/plain"); sf="$XDG_RUNTIME_DIR/claude-statusline/s-cancel"
for i in 1 2; do timeout -s KILL 0.25 bash "$T/small.sh" <<< "$in" > /dev/null 2>&1; done 2>/dev/null
c=$(grep -c '^complete=0' "$sf"); o=$(grep -oP '^offset=\K.*' "$sf")
if [ "$c" = 1 ] && [ "$o" -gt 0 ]; then ok "cancelled scan kept its progress (offset $o)"; else bad "cancelled scan progress" "complete=0: $c, offset: $o"; fi
: > "$T/read.log"; n=$(PATH="$T/bin:$PATH" bash "$NEW" <<< "$in" | count); sleep 0.1
is "resumed scan: correct count" "$n" 10000
is "resumed scan: reads the rest only" "$(awk '{s+=$1} END{print s}' "$T/read.log")" $(($(stat -c %s "$L") - o))

}
[ "$PART" = failure ] && {
echo "== failure handling"
for i in $(seq 50); do echo "$A"; done > "$L"; mode auto >> "$L"
set_state; chmod 500 "$XDG_RUNTIME_DIR"
is "state dir unwritable: /tmp is used, count right" "$(run f | count)" 50
is "fallback dir, unchanged: 0 bytes" "$(bytes_read f)" 0
set_state; r=0; for i in $(seq 10); do r=$((r + $(STATUSLINE_FULLSCAN_MAX_MB=0 bytes_read f))); done
is "fallback dir, above the size limit: never scanned" "$r" 0
set_state; chmod 500 "$T/tmp"; r=0; for i in $(seq 10); do r=$((r + $(bytes_read f))); done
is "nothing writable: 10 refreshes read 0 bytes" "$r" 0
o=$(run f); is "nothing writable: no count, rest intact" "$(grep -c '📡' <<< "$o") $(grep -c 'Opus 5.5.*🌿.*📁 plain' <<< "$o")" "0 1"
chmod 700 "$T/tmp" "$XDG_RUNTIME_DIR"; ln -s "$T/plain" "$XDG_RUNTIME_DIR/claude-statusline"
run f > /dev/null; is "symlinked state dir refused" "$(ls -A "$T/plain" | wc -l)" 0
rm "$XDG_RUNTIME_DIR/claude-statusline"; set_state; run f > /dev/null
sf="$XDG_RUNTIME_DIR/claude-statusline/s-f"; is "state dir is private" "$(stat -c %a "${sf%/*}")" 700
printf 'v=1\noffset=x\ngarbage' > "$sf"; is "corrupt state is rebuilt" "$(run f | count)" 50
sed -i 's/^offset=.*/offset=0/; s/^complete=.*/complete=0/; s/^tries=.*/tries=3/' "$sf"
is "scan that keeps failing is paused" "$(bytes_read f)" 0
sed -i 's/^scan_at=.*/scan_at=1000/' "$sf"; is "and retried after the interval" "$(run f | count)" 50
mkdir "$T/noflock"; for c in bash jq stat cat date basename git tail head awk mv rm find cksum mkdir wc; do ln -s "$(command -v $c)" "$T/noflock/$c"; done
echo "$A" >> "$L"; is "without flock" "$(input f "$L" "$T/plain" | PATH="$T/noflock" bash "$NEW" 2>&1 | count)" 51
rm "$T/noflock/stat"; echo "$A" >> "$L"; is "without stat" "$(input nostat "$L" "$T/plain" | PATH="$T/noflock" bash "$NEW" 2>&1 | count)" 52

echo "== cleanup"
d="$XDG_RUNTIME_DIR/claude-statusline"
touch -d '25 hours ago' "$d/s-old" "$d/s-old.lock" "$d/g-old" "$d/m-old" "$d/foreign"; touch -d '23 hours ago' "$d/s-recent"
run f > /dev/null; is "cleanup runs at most hourly" "$(ls "$d" | grep -c old)" 4
echo 1000 > "$d/.cleanup"; run f > /dev/null
is "24h idle state removed, recent and foreign kept" "$(ls "$d" | grep -E 'old|recent|foreign' | tr '\n' ' ')" "foreign s-recent "
sed -i 's/^checked_at=.*/checked_at=1000/' "$d/s-f"; touch -d '23 hours ago' "$d/s-f"; run f > /dev/null
is "open but idle session is kept alive" "$(find "$d/s-f" -mmin -5 | wc -l)" 1

}
[ "$PART" = git ] && {
echo "== git cache"
echo "$A" > "$L"; mkdir "$T/repo"; git -C "$T/repo" init -q -b main
git -C "$T/repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x; touch "$T/repo/new"
REAL_GIT=$(command -v git)
printf '#!/bin/bash\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$T/git.log" "$REAL_GIT" > "$T/bin/git"; chmod +x "$T/bin/git"
gitrun() { input "$1" "$L" "$T/repo" | STATUSLINE_GIT_TTL=${2:-10} PATH="$T/bin:$PATH" bash "$NEW" 2>&1; }
: > "$T/git.log"; for i in 1 2 3; do gitrun "g$i" > "$T/g$i" & done; wait; gitrun g4 > "$T/g4"
is "4 refreshes, 4 sessions, one git status" "$(grep -c 'status --porcelain' "$T/git.log")" 1
is "all of them show the branch" "$(cat "$T"/g[1-4] | grep -o '🌿 main\*' | wc -l)" 4
is "git never takes optional locks" "$(grep 'status --porcelain' "$T/git.log" | grep -vc -- --no-optional-locks)" 0
rm "$T/repo/new"; sleep 1.1
is "expired entry is refreshed" "$(gitrun g1 1 | grep -o '🌿 main[* ]')" "🌿 main "

}
if [ "$PART" = timing ]; then
    echo "== timing"
    L="$T/big.jsonl"; pad=$(printf '%01000d' 0)
    line='{"type":"assistant","message":{"content":"'$pad'"}}'
    for size in 5 "$BIG_MB"; do
        yes "$line" | head -c $((size * 1048576)) > "$L"; echo >> "$L"
        s=$(date +%s%N); run "big$size" > /dev/null; e=$(date +%s%N); first=$(((e - s) / 1000000))
        times=$(for i in $(seq 11); do s=$(date +%s%N); run "big$size" > /dev/null; e=$(date +%s%N); echo $(((e - s) / 1000000)); done | sort -n)
        echo "      $size MB: first $first ms; unchanged, 11 runs: median $(sed -n 6p <<< "$times") ms, max $(sed -n 11p <<< "$times") ms, $(bytes_read "big$size") bytes read"
        is "$size MB: count right" "$(run "big$size" | count)" "$(truth)"
    done
fi

echo "$PART: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
