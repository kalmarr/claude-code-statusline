#!/bin/bash
# Before/after load measurement for statusline changes. Linux, read-only:
# reads /proc, writes only under /srv/tmp (or $MEASURE_DIR).
#   tools/measure.sh before            5 minutes, a sample every 10 seconds
#   DURATION=30 tools/measure.sh try   shorter run
# Run it twice under similar load: right before installing, and 10 minutes after.
export LC_ALL=C
label=${1:-run}; case "$label" in *[!A-Za-z0-9_-]*) echo "label: letters, digits, - and _ only"; exit 1 ;; esac
DURATION=${DURATION:-300}; STEP=${STEP:-10}; DISKS=${DISKS:-"sda nvme0n1"}
dir=${MEASURE_DIR:-/srv/tmp}/statusline-measure
mkdir -p "$dir" || exit 1
raw=$(mktemp "$dir/raw.XXXXXX") || exit 1
trap 'rm -f "$raw"' EXIT
out="$dir/$label-$(date +%F-%H%M%S).txt"

sample() {
    local p pids
    echo "T $EPOCHREALTIME"
    awk -v d=" $DISKS " 'index(d, " " $3 " ") { print "D", $3, $6, $10, $13 }' /proc/diskstats
    awk '/^cpu /{ print "C", $2 + $3, $4 + $7 + $8, $5, $6 }' /proc/stat
    read -r p _ < /proc/loadavg; echo "L $p"
    for p in cpu memory io; do awk -v p=$p '{ sub("total=", "", $5); print "P", p "-" $1, $5 }' /proc/pressure/$p; done
    # statusline.sh and all its descendants: process count and CPU used so far
    ps -eo pid=,ppid=,comm=,args= | awk '
        { par[$1] = $2; pid[NR] = $1; if ($3 == "claude") print "R", $1
          if ($0 ~ /statusline\.sh/ && $0 !~ /awk|measure\.sh/ && $3 ~ /^(bash|sh|statusline)/) root[$1] = 1 }
        END { for (i = 1; i <= NR; i++) { p = pid[i]; for (g = 0; p > 1 && g < 20; g++) { if (p in root) { print "S", pid[i]; break } p = par[p] } } }' > "$raw.p"
    pids=$(awk '$1 == "S" { print "/proc/" $2 "/stat" }' "$raw.p")
    if [ -n "$pids" ]; then
        cat $pids 2>/dev/null | awk -v hz="$(getconf CLK_TCK)" '{ sub(/.*\) /, ""); c += $12 + $13; n++ } END { print "S", n + 0, c * 1000 / hz }'
    else echo "S 0 0"; fi
    for p in $(awk '$1 == "R" { print $2 }' "$raw.p"); do
        awk -v p="$p" '/^read_bytes/ { print "R", p, $2 }' "/proc/$p/io" 2>/dev/null
    done
    rm -f "$raw.p"
}

context() {
    echo "claude processes:     $(pgrep -xc claude)"
    echo "largest transcript:   $(find "$HOME/.claude/projects" -name '*.jsonl' -printf '%s\n' 2>/dev/null | sort -n | tail -n 1 | awk '{ printf "%.0f MB", $1 / 1048576 }')"
    echo "test/build processes: $(pgrep -fc '(artisan test|vendor/bin/(pest|phpunit|paratest)|playwright test|(next|vite) build|gradle)')"
    echo "statusline version:   $(bash "$HOME/.claude/statusline.sh" --version 2>/dev/null)"
}

{ echo "label: $label   $(date '+%F %T')   ${DURATION}s, every ${STEP}s"; echo "-- at start"; context; } > "$out"
end=$((SECONDS + DURATION))
sample >> "$raw"
while [ "$SECONDS" -lt "$end" ]; do sleep "$STEP"; sample >> "$raw"; done
{
    echo "-- at end"; context; echo "-- result"
    awk '
    $1 == "T" { if (!t0) t0 = $2; t = $2; n++ }
    $1 == "D" { if (!($2 in r0)) { r0[$2] = $3; w0[$2] = $4; b0[$2] = $5; o[++k] = $2 } r[$2] = $3; w[$2] = $4; b[$2] = $5 }
    $1 == "C" { if (!c) { c = 1; u0 = $2; s0 = $3; i0 = $4; x0 = $5 } u = $2; s = $3; i = $4; x = $5 }
    $1 == "L" { load += $2 }
    $1 == "P" { if (!($2 in p0)) { p0[$2] = $3; q[++m] = $2 } pv[$2] = $3 }
    $1 == "S" { sn += $2; sc += $3; if ($2 > smax) smax = $2 }
    $1 == "R" { if ($2 in rb && $3 > rb[$2]) tot += $3 - rb[$2]; rb[$2] = $3 }
    END {
        e = t - t0; all = u - u0 + s - s0 + i - i0 + x - x0
        for (j = 1; j <= k; j++) { d = o[j]; printf "%-10s read %.1f MB/s, write %.1f MB/s, busy %.1f%%\n", d, (r[d]-r0[d])*512/1e6/e, (w[d]-w0[d])*512/1e6/e, (b[d]-b0[d])/10/e }
        printf "cpu        user %.1f%%, system %.1f%%, iowait %.1f%%; load1 average %.2f\n", (u-u0)*100/all, (s-s0)*100/all, (x-x0)*100/all, load/n
        for (j = 1; j <= m; j++) printf "psi %-12s +%.2f s (%.1f%%)\n", q[j], (pv[q[j]]-p0[q[j]])/1e6, (pv[q[j]]-p0[q[j]])/1e4/e
        printf "statusline processes per sample: average %.1f, max %d; CPU time seen per sample: %.0f ms\n", sn/n, smax, sc/n
        printf "claude processes read_bytes: +%.1f MB (%.2f MB/s)\n", tot/1e6, tot/1e6/e
        printf "samples %d, %.0f s\n", n, e
    }' "$raw"
} >> "$out"
cat "$out"
echo "saved: $out"
