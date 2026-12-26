# Sourced by self-test.sh in the fleet lane (spec 050). A fixture repository, a
# stand-in worker and stand-in device tools: nothing here reaches a real worker,
# a real simulator or this machine's own fleet. The CPU-load helper is sleep
# under the name yes, so it loads nothing; every one is stopped by its PID.

fl="$tmp/fleet"; fr="$fl/repo"; fleet_sh="$root/.ai-backbone/fleet.sh"
# A lane checks the sccache server its gate builds through: the suite's own RUSTC_WRAPPER (a
# person's shell may set it) must not send these lanes to this machine's real server. Empty
# beats every cargo config; the sccache checks below set their own.
fl_rw_had=${RUSTC_WRAPPER+x}; fl_rw=${RUSTC_WRAPPER-}; export RUSTC_WRAPPER=""
mkdir -p "$fl/bin" "$fl/devbin" "$fl/logs"
# The helper must show as yes in ps -o comm. A link to sleep does on macOS, whose ps
# names the process by the path it was started as (a script shows as sh there). On
# Ubuntu 26.04 sleep is uutils coreutils, one binary that refuses to run under another
# name, so the link exits at once (issue #15); Linux names a script by its own file.
ln -s "$(command -v sleep)" "$fl/bin/yes"
if ! "$fl/bin/yes" 0 > /dev/null 2>&1; then
  rm -f "$fl/bin/yes"
  cat > "$fl/bin/yes" <<'EOF'
#!/bin/sh
trap 'kill "$c" 2>/dev/null; exit 0' TERM INT
sleep "$@" & c=$!
wait "$c"
EOF
  chmod +x "$fl/bin/yes"
fi
cat > "$fl/fleet.conf" <<EOF
POOLS="alpha"
WORKER_alpha=claude
MAX_alpha=2
DAY_MAX_alpha=50
MAX_PER_REPO=3
STAGGER_SEC=0
DISK_MIN_GB=0
MAIN_BUSY_WAIT_SEC=0
LOCK_POLL_SEC=1
LOAD_HELPERS="yes"
LOG_DIR="$fl/logs"
EOF
# Stand-ins for xcrun simctl and adb: the booted devices are lines in a file.
cat > "$fl/devbin/xcrun" <<'EOF'
#!/bin/sh
st="$FL/sims"; touch "$st"
case "$1 $2" in
  "simctl list") sed 's/^/    Phone (/; s/$/) (Booted)/' "$st" ;;
  "simctl shutdown") grep -vx "$3" "$st" > "$st.n"; mv "$st.n" "$st"; echo "$3" >> "$FL/sims.off" ;;
esac
EOF
cat > "$fl/devbin/adb" <<'EOF'
#!/bin/sh
st="$FL/emus"; touch "$st"
if [ "$1" = devices ]; then echo "List of devices attached"; sed 's/$/	device/' "$st"; exit 0; fi
if [ "$1" = -s ] && [ "$3 $4" = "emu kill" ]; then grep -vx "$2" "$st" > "$st.n"; mv "$st.n" "$st"; echo "$2" >> "$FL/emus.off"; fi
EOF
# The stand-in for just delegate: it reads words in the task and acts them out.
cat > "$fl/delegate" <<'EOF'
#!/usr/bin/env bash
for task in "$@"; do :; done
# In a group shell, just delegate <project> <task> runs from the shell and works in repos/<project>.
if [ $# -ge 2 ]; then cd "repos/$1" || exit 1; fi
name=${AI_BACKBONE_FLEET_JOB#*--}
git checkout -q -b "delegate/w-$AI_BACKBONE_FLEET_JOB"
case "$task" in *WAITGO*) i=0; while [ ! -e "$FL/go" ] && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done ;; esac
case "$task" in *NMCHECK*) if [ -d node_modules ] && [ ! -L node_modules ]; then cat node_modules/pkg.txt > "$FL/nm-seen"; else echo shared > "$FL/nm-seen"; fi ;; esac
# A helper in a process group of its own whose parent is gone: only the job's mark finds it.
# It returns once the helper runs under its name: a forked shell not yet replaced by
# it is still "bash", and the lane looks for helpers the moment the worker ends.
case "$task" in *HELPER*) ( set -m; "$FL/bin/yes" 300 > /dev/null 2>&1 & h=$!; echo "$h" > "$FL/helper.pid"; i=0
  while [ "$(ps -o comm= -p "$h" 2>/dev/null | sed 's#.*/##')" != yes ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done ) ;; esac
case "$task" in *BOOT*) echo 11111111-2222-3333-4444-555555555555 >> "$FL/sims"; echo emulator-5556 >> "$FL/emus" ;; esac
case "$task" in *HANG*) echo half > half-done.txt; echo $$ > "$FL/worker-$name.pid"; while :; do sleep 0.2; done ;; esac
# A sibling read the way cargo resolves a path dependency: ../ of the real folder, and of the link.
case "$task" in *SIBCHECK*) cat ../delta/x/dep.txt > "$FL/sib-logical-$name"; cat "$(pwd -P)/../delta/x/dep.txt" > "$FL/sib-physical-$name"; ls -1 "$(pwd -P)/.." > "$FL/sib-ls-$name" ;; esac
case "$task" in *COLLIDE*) echo mine > clash.txt; git add clash.txt ;; esac
case "$task" in *LOCKBUMP*) printf '{"lockfileVersion":3,"bump":"%s"}\n' "$name" > package-lock.json; git add package-lock.json ;; esac
# A worker that leaves nothing beyond main (n-3f3bca): main moves while it works, and it ends on
# a new branch at that main, or moves its own branch there; it may print a commit nobody holds.
case "$task" in *MOVEMAIN*) echo "$name" > "$FL/repo/moved-$name.txt"; git -C "$FL/repo" add "moved-$name.txt"; git -C "$FL/repo" commit -q -m "chore: main moved during $name" ;; esac
case "$task" in *NEWATMAIN*) git checkout -q -b "delegate/w-$AI_BACKBONE_FLEET_JOB-2" main ;; esac
case "$task" in *RESETMAIN*) git reset -q --hard main ;; esac
case "$task" in *UNTRACKED*) echo wip > "wip-$name.txt" ;; esac
case "$task" in *GHOST*) echo "Done: commit 3f50c44, tree clean" ;; esac
case "$task" in *NOCOMMIT*) exit 0 ;; esac
printf '%s\n' "${DELEGATE_EFFORT:-unset}" > "$FL/effort-$name"
echo "$name" > "work-$name.txt"; git add "work-$name.txt"; git commit -q -m "feat: $name"
# A real commit said the ways git says it, beside hashes that claim nothing: a URL and a test name.
case "$task" in *SAYCOMMIT*) printf '[%s %s] feat: %s\n' "$(git branch --show-current)" "$(git rev-parse --short HEAD)" "$name"; git log -1 --format='commit %H'
  echo "see https://example.invalid/o/r/commit/3f50c44 and ok test_commit_3f50c44_parses" ;; esac
EOF
chmod +x "$fl/devbin/xcrun" "$fl/devbin/adb" "$fl/delegate"
# Stand-ins for what holds the machine awake and for the two schedulers: each writes what it
# was asked to a file. No test holds this machine awake or loads a timer into it.
cat > "$fl/devbin/caffeinate" <<'EOF'
#!/bin/sh
echo "holder $$" >> "$FL/awake.log"; echo "caffeinate $*" >> "$FL/awake.log"
while [ $# -gt 0 ]; do [ "$1" = -w ] && p=$2; shift; done
echo "watching: $(ps -o command= -p "$p")" >> "$FL/awake.log"
while kill -0 "$p" 2>/dev/null; do sleep 0.1; done
echo "released $p" >> "$FL/awake.log"
EOF
cat > "$fl/devbin/systemd-inhibit" <<'EOF'
#!/bin/sh
echo "holder $$" >> "$FL/awake.log"; echo "systemd-inhibit $*" >> "$FL/awake.log"
while [ $# -gt 0 ]; do case "$1" in --*) shift ;; *) break ;; esac; done
echo "watching: $(ps -o command= -p "$5")" >> "$FL/awake.log"
"$@"
echo "released $5" >> "$FL/awake.log"
EOF
cat > "$fl/devbin/launchctl" <<'EOF'
#!/bin/sh
echo "$*" >> "$FL/launchctl.log"; st="$FL/launchd.loaded"; touch "$st"
case "$1" in
  print) grep -qx "${2##*/}" "$st" ;;
  bootstrap) basename "$3" .plist >> "$st" ;;
  bootout) grep -vx "${2##*/}" "$st" > "$st.n"; mv "$st.n" "$st" ;;
esac
EOF
printf '#!/bin/sh\necho "$*" >> "$FL/systemctl.log"\n' > "$fl/devbin/systemctl"
# The stand-in for Task Scheduler: /Create /TN <name> /XML <file> /F keeps a copy of the file it was given.
cat > "$fl/devbin/schtasks" <<'EOF'
#!/bin/sh
echo "$*" >> "$FL/schtasks.log"; st="$FL/schtasks.loaded"; touch "$st"
case "$1" in
  /Query) grep -qxF "$3" "$st" ;;
  /Create) echo "$3" >> "$st"; cp "$5" "$FL/schtasks-$3.xml" ;;
  /Delete) grep -vxF "$3" "$st" > "$st.n"; mv "$st.n" "$st" ;;
esac
EOF
chmod +x "$fl/devbin/schtasks"
# The stand-in for CodexBar: `codexbar usage --provider <id> --json` prints the sample file of that id.
cat > "$fl/devbin/codexbar" <<'EOF'
#!/bin/sh
echo "$*" >> "$FL/codexbar.log"
cat "$FL/usage-$3.json"
EOF
# The stand-in for the system monitor's sampler: fixed numbers from $FL/sample, calm without
# one, so no check depends on how loaded the machine running the suite is.
cat > "$fl/devbin/sampler" <<'EOF'
#!/bin/sh
if [ -f "${FL:-/nonexistent}/sample" ]; then cat "$FL/sample"; else printf 'load5=0.5\ncpus=4\nmem_free_pct=60\nmem_free_mb=9600\ndisk_free_gb=500\n'; fi
EOF
# The stand-in for npm: it writes the folder it ran in and its words, then installs a
# node_modules that says fresh, or fails when $FL/npm-fail exists.
cat > "$fl/devbin/npm" <<'EOF'
#!/bin/sh
printf '%s|%s\n' "$(pwd -P)" "$*" >> "$FL/npm.log"
rm -rf node_modules
if [ -e "$FL/npm-fail" ]; then echo "npm ERR! the stand-in fails on purpose"; exit 1; fi
mkdir node_modules && echo fresh > node_modules/pkg.txt
EOF
chmod +x "$fl/devbin/caffeinate" "$fl/devbin/systemd-inhibit" "$fl/devbin/npm" "$fl/devbin/launchctl" "$fl/devbin/systemctl" "$fl/devbin/codexbar" "$fl/devbin/sampler"
export FLEET_SAMPLER="$fl/devbin/sampler"
flt() { env FLEET_HOME="$fl/home" FLEET_CONF="$fl/fleet.conf" FLEET_DELEGATE="$fl/delegate" FLEET_WAIT_POLL_SEC=0.2 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_job() {  # name gate body: a job as the dispatcher leaves it in started/, its path printed
  local d; d="$fl/home/jobs/started/$(date +%F)"; mkdir -p "$d"
  printf 'repo=%s\ngate=%s\n---\n%s\n' "$fr" "$2" "$3" > "$d/alpha--$1.job"
  printf '%s' "$d/alpha--$1.job"
}
fl_queue() {  # file gate body: a job in the alpha queue
  mkdir -p "$fl/home/jobs/alpha"
  printf 'repo=%s\ngate=%s\n---\n%s\n' "$fr" "$2" "$3" > "$fl/home/jobs/alpha/$1.job"
}
fl_within() {  # seconds command...: the command ends in time, or it is stopped and this fails
  local s=$1 p i=0; shift
  "$@" > "$tmp/says.out" 2>&1 & p=$!
  while kill -0 "$p" 2>/dev/null && [ $i -lt $((s * 10)) ]; do sleep 0.1; i=$((i + 1)); done
  if kill -0 "$p" 2>/dev/null; then suite_stop "$p"; return 1; fi
  wait "$p"
}
fl_just() { env FLEET_HOME="$fl/home" FLEET_CONF="$fl/fleet.conf" FL="$fl" PATH="$fl/devbin:$PATH" just -f "$root/Justfile" fleet "$@"; }
fl_le120() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; [ "$1" -gt 0 ] && [ "$1" -le 120 ]; }  # a timer's seconds: a job waits at most two minutes
fl_until() { local i=0 n=${2:-100}; while ! eval "$1" && [ $i -lt "$n" ]; do sleep 0.1; i=$((i + 1)); done; eval "$1"; }  # n tenths of a second, 10 s unless given
fl_log() { cat "$fl/logs/alpha--$1.log" 2>/dev/null; }
fl_has() { grep -q -- "$2" "$fl/logs/alpha--$1.log" 2>/dev/null; }
git init -q -b main "$fr"
( cd "$fr" && printf 'node_modules/\n' > .gitignore && echo hi > README.md && mkdir app && echo app > app/main.txt && git add -A && git commit -q -m init )
mkdir -p "$fr/node_modules" "$fr/app/node_modules"
echo orig > "$fr/node_modules/pkg.txt"; echo orig > "$fr/app/node_modules/pkg.txt"

# Slot math, before any job is on record.
check "a pool's free slots are its MAX when nothing runs" "[ \"\$(flt _slots alpha)\" = 2 ]"
mkdir -p "$fl/home/run"
bash -c 'sleep 30; :' fleet.sh lane > /dev/null 2>&1 & fl_fake=$!
sh -c 'exit 0' & fl_dead=$!; wait "$fl_dead" 2>/dev/null
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_fake" "$fr" "$(date +%s)" > "$fl/home/run/alpha--live"
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_dead" "$fr" "$(date +%s)" > "$fl/home/run/alpha--gone"
check "a live lane takes a slot; a dead one's record takes none and is removed" "[ \"\$(flt _slots alpha)\" = 1 ] && [ ! -e '$fl/home/run/alpha--gone' ]"
sed 's/^DAY_MAX_alpha=50/DAY_MAX_alpha=1/' "$fl/fleet.conf" > "$fl/day.conf"
mkdir -p "$fl/home/jobs/started/$(date +%F)"; : > "$fl/home/jobs/started/$(date +%F)/alpha--early.job"
check "no slot is free past the pool's daily cap" "[ \"\$(env FLEET_HOME='$fl/home' FLEET_CONF='$fl/day.conf' bash '$fleet_sh' _slots alpha)\" = 0 ]"
rm -f "$fl/home/jobs/started/$(date +%F)/alpha--early.job"

# Slot math in a dispatcher's pass (spec 050): the pool's MAX, priority then age, MAX_PER_REPO
# across pools, SERIAL_REPOS, sandboxed workers side by side, STAGGER_SEC and DAY_MAX_<pool>.
# Each case has a FLEET_HOME and a config of its own; its stand-in worker holds the lane until
# <FLEET_HOME>/go and commits nothing, so the lanes stop with "no commit" and merge nothing.
fs="$fl/slot"; mkdir -p "$fs"
for n in s1 s2 s3; do git init -q -b main "$fs/$n"; ( cd "$fs/$n" && echo "$n" > README.md && git add -A && git commit -q -m init ); done
cat > "$fl/sdelegate" <<'EOF'
#!/bin/sh
i=0; while [ ! -e "$FLEET_HOME/go" ] && [ $i -lt 600 ]; do sleep 0.1; i=$((i + 1)); done
EOF
chmod +x "$fl/sdelegate"
fls() { local n=$1; shift; env FLEET_HOME="$fs/$n" FLEET_CONF="$fs/$n.conf" FLEET_DELEGATE="$fl/sdelegate" FLEET_WAIT_POLL_SEC=0.2 FL="$fs" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fs_conf() {  # case lines...: the case's config, its own logs, no stagger unless a line says one
  local n=$1; shift; mkdir -p "$fs/$n"
  { printf 'STAGGER_SEC=0\nDISK_MIN_GB=0\nLOCK_POLL_SEC=1\nMAIN_BUSY_WAIT_SEC=0\nLOG_DIR="%s"\n' "$fs/$n-logs"; printf '%s\n' "$@"; } > "$fs/$n.conf"
}
fs_q() {  # case pool name repo minute [prio]: a queued job, its file dated 2020-01-01 00:<minute>
  local d="$fs/$1/jobs/$2"; mkdir -p "$d"
  { printf 'repo=%s\ngate=true\n' "$fs/$4"; [ -n "${6:-}" ] && printf 'prio=%s\n' "$6"; printf -- '---\nTitle: %s\n' "$3"; } > "$d/$3.job"
  touch -t "2020010100$5" "$d/$3.job"
}
fs_started() { awk '$4 == "DISPATCH" { print $3 }' "$fs/$1-logs/fleet.log" 2>/dev/null | tr '\n' ' '; }  # case: the jobs started, in order
fs_end() {  # case: let its lanes go and wait for each to end
  local f; touch "$fs/$1/go"
  for f in "$fs/$1"/run/*; do [ -f "$f" ] && fls "$1" wait "$(basename "$f")" > /dev/null 2>&1; done; return 0
}

fs_conf cap 'POOLS="alpha"' 'WORKER_alpha=claude' 'MAX_alpha=2' 'MAX_PER_REPO=5'
fs_q cap alpha capold s1 01; fs_q cap alpha capmid s1 02; fs_q cap alpha capurgent s1 03 5
fls cap dispatch > /dev/null 2>&1
check "one pass starts no more than the pool's MAX: 3 queued, MAX_alpha=2, 2 start, the third waits in its queue" \
  "[ \"\$(fs_started cap)\" = 'alpha--capurgent alpha--capold ' ] && [ -f '$fs/cap/jobs/alpha/capmid.job' ] && [ \"\$(fls cap _slots alpha)\" = 0 ]"
check "a higher prio= starts first, then the oldest file: the newest job with prio=5, then the oldest, the middle one left" \
  "[ \"\$(fs_started cap | cut -d' ' -f1)\" = alpha--capurgent ] && [ \"\$(fs_started cap | cut -d' ' -f2)\" = alpha--capold ]"
fls cap dispatch > /dev/null 2>&1
check "a second pass while both run starts nothing" "[ \"\$(fs_started cap)\" = 'alpha--capurgent alpha--capold ' ] && [ -f '$fs/cap/jobs/alpha/capmid.job' ]"
fs_end cap; fls cap dispatch > /dev/null 2>&1
check "once they end, the next pass starts the one that waited" "[ \"\$(fs_started cap)\" = 'alpha--capurgent alpha--capold alpha--capmid ' ]"
fs_end cap

fs_conf repo 'POOLS="alpha beta"' 'WORKER_alpha=claude' 'MAX_alpha=4' 'WORKER_beta=claude' 'MAX_beta=2' 'MAX_PER_REPO=2' 'SERIAL_REPOS="s3"'
fs_q repo alpha ra s1 01; fs_q repo alpha rb s1 02; fs_q repo alpha rc s3 03; fs_q repo alpha rd s3 04
fs_q repo beta re s1 05; fs_q repo beta rf s2 06
fls repo dispatch > /dev/null 2>&1
check "MAX_PER_REPO counts every pool's lanes on a repository: s1 holds alpha's two, beta's s1 job waits and its s2 job starts" \
  "fs_started repo | grep -q 'alpha--ra alpha--rb' && fs_started repo | grep -q 'beta--rf' && ! fs_started repo | grep -q 'beta--re' && [ -f '$fs/repo/jobs/beta/re.job' ]"
check "a repository in SERIAL_REPOS runs one job at a time: the second s3 job waits, with a slot of its pool free" \
  "fs_started repo | grep -q 'alpha--rc' && ! fs_started repo | grep -q 'alpha--rd' && [ -f '$fs/repo/jobs/alpha/rd.job' ] && [ \"\$(fls repo _slots alpha)\" = 1 ]"
check "a job held back by its repository is left in its queue, not refused" "[ -z \"\$(ls '$fs/repo/jobs/refused' 2>/dev/null)\" ] && ! grep -q REFUSED '$fs/repo-logs/fleet.log'"
fs_end repo

fs_conf sbx 'POOLS="kappa"' 'WORKER_kappa=kimi' 'MAX_kappa=3' 'MAX_PER_REPO=3'
fs_q sbx kappa ka s1 01; fs_q sbx kappa kb s1 02; fs_q sbx kappa kc s2 03
fls sbx dispatch > /dev/null 2>&1
# Each lane is its own worktree and just delegate locks per worktree, so two sandboxed
# lanes of one repository run side by side (2026-11-30).
check "a sandboxed worker (kimi) runs two lanes of one repository at once: s1's two jobs and s2's start, under MAX_PER_REPO=3" \
  "[ \"\$(fs_started sbx)\" = 'kappa--ka kappa--kb kappa--kc ' ] && [ ! -e '$fs/sbx/jobs/kappa/kb.job' ]"
fs_end sbx

fs_conf stag 'POOLS="alpha"' 'WORKER_alpha=claude' 'MAX_alpha=3' 'MAX_PER_REPO=3' 'STAGGER_SEC=3600'
fs_q stag alpha sa s1 01; fs_q stag alpha sb s2 02
fls stag dispatch > /dev/null 2>&1; fls stag dispatch > /dev/null 2>&1
check "starts are STAGGER_SEC apart: two passes with slots free start one job, the other waits" \
  "[ \"\$(fs_started stag)\" = 'alpha--sa ' ] && [ -f '$fs/stag/jobs/alpha/sb.job' ] && [ \"\$(fls stag _slots alpha)\" = 2 ]"
touch -t 202001010000 "$fs/stag/.last-start"; fls stag dispatch > /dev/null 2>&1
check "and once the last start is STAGGER_SEC old the next pass starts the next" "[ \"\$(fs_started stag)\" = 'alpha--sa alpha--sb ' ]"
fs_end stag

fs_conf day 'POOLS="alpha"' 'WORKER_alpha=claude' 'MAX_alpha=3' 'DAY_MAX_alpha=1' 'MAX_PER_REPO=3'
fs_q day alpha da s1 01; fs_q day alpha db s2 02
fls day dispatch > /dev/null 2>&1; fls day dispatch > /dev/null 2>&1
check "DAY_MAX_<pool> starts a day: 1 starts, the other waits, and one DAY-CAP line says why across two passes" \
  "[ \"\$(fs_started day)\" = 'alpha--da ' ] && [ -f '$fs/day/jobs/alpha/db.job' ] && [ \"\$(grep -c 'DAY-CAP: pool alpha started DAY_MAX_alpha=1 jobs today' '$fs/day-logs/fleet.log')\" = 1 ]"
fs_end day; fls day dispatch > /dev/null 2>&1
check "and a lane that ended frees no slot past the day's cap" "[ \"\$(fs_started day)\" = 'alpha--da ' ] && [ -f '$fs/day/jobs/alpha/db.job' ]"
fs_end day

# A wait reads the lane's PID, never a process list matched by name.
check "a wait never matches its own command line: a job that is not running returns at once" \
  "fl_within 5 bash -c \"FLEET_HOME='$fl/home' bash '$fleet_sh' wait alpha--ghost # fleet.sh lane alpha--ghost\" && grep -q 'alpha--ghost: not running' '$tmp/says.out'"
bash -c 'sleep 1; :' fleet.sh lane > /dev/null 2>&1 & fl_slow=$!
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_slow" "$fr" "$(date +%s)" > "$fl/home/run/alpha--slow"
check "and a running one is waited for until it ends" "fl_within 10 flt wait alpha--slow && grep -q 'alpha--slow: ended' '$tmp/says.out' && ! kill -0 $fl_slow 2>/dev/null"
check "no wait in the fleet runs pgrep" "! grep -qE '^[^#]*pgrep' '$fleet_sh'"
suite_stop "$fl_fake"; rm -f "$fl/home/run/alpha--live" "$fl/home/run/alpha--slow"

# A gate's cargo is the build slots' (n-1891bb): the cap counts gates too.
fl_f=$(fl_job slotgate "command -v cargo > '$fl/gate-cargo'; echo \"\$DELEGATE_BUILD_CAP\" >> '$fl/gate-cargo'" "plain")
flt lane "$fl_f" > /dev/null 2>&1
check "a gate's cargo takes a build slot, under the fleet's cap" "sed -n 1p '$fl/gate-cargo' | grep -q '/build-slots/bin/cargo\$' && [ \"\$(sed -n 2p '$fl/gate-cargo')\" = 3 ]"

# An empty gate is refused everywhere.
fl_queue 001-nogate "" "Title: no gate"
flt dispatch > /dev/null 2>&1
check "a queued job with an empty gate= is refused, with a line saying why" \
  "[ -f '$fl/home/jobs/refused/alpha--001-nogate.job' ] && grep -q 'REFUSED: empty gate= in 001-nogate.job (a job without a gate would merge work nobody tested)' '$fl/logs/fleet.log'"
fl_f=$(fl_job lanegate "  " "Title: lane gate")
check "the lane refuses an empty gate before any worktree" "! flt lane '$fl_f' > /dev/null 2>&1 && fl_has lanegate 'REFUSED: empty gate=' && [ ! -e '$fr/.cache-wt/fleet-lanegate' ]"
check "and so does regate when no gate was recorded for the branch" "! says 'empty gate refused' flt regate '$fr' main; grep -q 'empty gate refused' '$tmp/says.out'"

# Installing: a new file renamed into place.
printf 'sleep 1\necho first-end\n' > "$fl/v1"; printf 'sleep 1\necho second-end-of-a-longer-line\n' > "$fl/v2"
flt _install "$fl/v1" "$fl/inst/run.sh"
bash "$fl/inst/run.sh" > "$fl/inst.out" 2>&1 & fl_ip=$!
sleep 0.3; fl_ino1=$(ls -i "$fl/inst/run.sh" | awk '{ print $1 }')
flt _install "$fl/v2" "$fl/inst/run.sh"; wait "$fl_ip"
check "a script is installed as a new file renamed into place: a bash reading the old one reads it to its end" \
  "[ \"\$(cat '$fl/inst.out')\" = first-end ] && [ \"\$(ls -i '$fl/inst/run.sh' | awk '{ print \$1 }')\" != '$fl_ino1' ] && grep -q second-end '$fl/inst/run.sh'"

# A dispatched job: running, gated, merged, done.
fl_queue 002-first "ls work-first.txt > /dev/null && rm -rf node_modules && mkdir node_modules && echo fresh > node_modules/pkg.txt" "Title: first
WAITGO NMCHECK"
flt dispatch > /dev/null 2>&1
fl_until "[ -f '$fl/home/run/alpha--first' ]"
check "a dispatched job shows under Running in the status page" "fl_until \"says 'alpha--first' flt status\" && says '^Running: 1' flt status"
check "and just fleet, the recipe, shows it under Running too" "says '^  alpha--first ' fl_just && says '^Running: 1' fl_just"
touch "$fl/go"
flt wait alpha--first > /dev/null
check "it was gated and merged: main holds its commit, ACCEPTED came after the gate" \
  "git -C '$fr' cat-file -e main:work-first.txt && fl_has first 'ACCEPTED -> main' && fl_has first 'LANE DONE' && [ \"\$(git -C '$fr' rev-parse HEAD)\" = \"\$(git -C '$fr' rev-parse main)\" ]"
check "and the status page then shows it done, nothing running" "says 'alpha--first ACCEPTED' flt status && says '^Running: 0' flt status"
check "and just fleet, the recipe, shows it done, nothing running" "says 'alpha--first ACCEPTED' fl_just && says '^Running: 0' fl_just"
check "the worktree had a copy of node_modules, not a link, and the gate's fresh install left the main checkout's alone" \
  "[ \"\$(cat '$fl/nm-seen')\" = orig ] && [ \"\$(cat '$fr/node_modules/pkg.txt')\" = orig ] && [ \"\$(cat '$fr/app/node_modules/pkg.txt')\" = orig ]"
check "the worktree, its start branch and the accepted branch are gone" \
  "[ ! -e '$fr/.cache-wt/fleet-first' ] && ! git -C '$fr' show-ref --verify --quiet refs/heads/fleet/first && ! git -C '$fr' show-ref --verify --quiet refs/heads/delegate/w-alpha--first"
check "the lane ran from the copy the dispatcher installed" "cmp -s '$fl/home/bin/fleet.sh' '$fleet_sh'"

# An accept runs no git hook, so the lane asks for the code map itself (n-78b5f0).
mkdir -p "$fr/graphify-out" "$fl/mapbin"; printf '{}\n' > "$fr/graphify-out/graph.json"
printf '#!/bin/sh\necho "$PWD $*" >> "%s"\n' "$fl/map-calls" > "$fl/mapbin/graphify"; chmod +x "$fl/mapbin/graphify"
fl_f=$(fl_job mapped true "Title: mapped")
env -u AI_BACKBONE_NO_MAP PATH="$fl/mapbin:$PATH" FLEET_HOME="$fl/home" FLEET_CONF="$fl/fleet.conf" FLEET_DELEGATE="$fl/delegate" FL="$fl" bash "$fleet_sh" lane "$fl_f" > /dev/null 2>&1
check "a fleet accept redraws the repository's code map in the background" \
  "fl_has mapped 'ACCEPTED -> main' && fl_until \"grep -q '/repo extract . --code-only --no-cluster' '$fl/map-calls'\""
fl_until "[ ! -d '$fr/graphify-out/.refresh.lock' ]"
rm -f "$fr/graphify-out/graph.json"

# ACCEPTED only when main really holds the gated commit.
echo theirs > "$fr/clash.txt"
flt lane "$(fl_job collide true "COLLIDE")" > /dev/null 2>&1
check "a fast-forward main's checkout refuses is a STOP, never ACCEPTED, and the branch is kept" \
  "! fl_has collide ACCEPTED && fl_has collide 'STOP: the gate was green but main does not hold' && git -C '$fr' show-ref --verify --quiet refs/heads/delegate/w-alpha--collide && ! git -C '$fr' cat-file -e main:clash.txt && [ \"\$(cat '$fr/clash.txt')\" = theirs ]"
rm -f "$fr/clash.txt"

# A terminal that is gone: the log is written first.
( flt lane "$(fl_job pipe true "plain")" | true )
check "a lane whose terminal is gone still logs to its end" "fl_log pipe; fl_has pipe 'START' && fl_has pipe 'LANE DONE'"

# CPU-load helpers: the job's, by PID; no other.
"$fl/bin/yes" 300 > /dev/null 2>&1 & fl_other=$!
# Until the fork has become the helper it is still named bash, and a fixed 0.3 s
# is not always enough on a busy runner (issue #15).
fl_until "[ \"\$(ps -o comm= -p $fl_other | sed 's#.*/##')\" = yes ]"
check "the stand-in load helper runs under the name yes" "kill -0 $fl_other && [ \"\$(ps -o comm= -p $fl_other | sed 's#.*/##')\" = yes ]"
flt lane "$(fl_job helper true "HELPER")" > /dev/null 2>&1
fl_hp=$(cat "$fl/helper.pid" 2>/dev/null)
check "a lane stops the load helper its worker started, by PID, and leaves one it did not start" \
  "fl_log helper; [ -n '$fl_hp' ] && ! kill -0 '$fl_hp' 2>/dev/null && kill -0 $fl_other && fl_has helper 'HELPERS-STOPPED: .* $fl_hp'"
suite_stop "$fl_other"; [ -n "$fl_hp" ] && suite_stop "$fl_hp"

# Devices: the last lane shuts what its jobs booted, never one booted by hand.
echo AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE > "$fl/sims"; echo emulator-5554 > "$fl/emus"
flt lane "$(fl_job boot true "BOOT")" > /dev/null 2>&1
check "the last lane to end shuts the simulator and emulator its job booted, and only those" \
  "grep -qx 11111111-2222-3333-4444-555555555555 '$fl/sims.off' && grep -qx emulator-5556 '$fl/emus.off' && grep -qx AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE '$fl/sims' && grep -qx emulator-5554 '$fl/emus' && fl_has boot DEVICES-OFF"

# Work a worker did not commit survives: the worker killed, or the lane stopped.
flt lane "$(fl_job hang true "HANG")" > /dev/null 2>&1 & fl_lp=$!
fl_until "[ -s '$fl/worker-hang.pid' ]"; kill -TERM "$(cat "$fl/worker-hang.pid")" 2>/dev/null; wait "$fl_lp"
check "killing the worker mid-job leaves its changes on a WIP commit, and the lane says where" \
  "says '^wip: uncommitted work' git -C '$fr' log -1 --format=%s delegate/w-alpha--hang && git -C '$fr' cat-file -e delegate/w-alpha--hang:half-done.txt && fl_has hang 'kept as a WIP commit on delegate/w-alpha--hang' && [ ! -e '$fr/.cache-wt/fleet-hang' ]"
flt lane "$(fl_job stopped true "HANG")" > /dev/null 2>&1 & fl_lp=$!
fl_until "[ -s '$fl/worker-stopped.pid' ]"; fl_wp=$(cat "$fl/worker-stopped.pid")
kill -TERM "$(sed -n 's/^pid=//p' "$fl/home/run/alpha--stopped")"; wait "$fl_lp"
check "stopping the lane stops its worker and keeps the work as a WIP commit" \
  "fl_log stopped; ! kill -0 $fl_wp 2>/dev/null && says '^wip: the lane was stopped' git -C '$fr' log -1 --format=%s delegate/w-alpha--stopped && git -C '$fr' cat-file -e delegate/w-alpha--stopped:half-done.txt && [ ! -e '$fl/home/run/alpha--stopped' ]"
suite_stop "$fl_wp"

# Regate: a red gate's branch, gated again with one command.
flt lane "$(fl_job red "test -e '$fl/quiet'" "plain")" > /dev/null 2>&1
check "a red gate stops the lane, keeps the branch and names the regate command" \
  "fl_has red 'STOP: gate red on delegate/w-alpha--red' && fl_has red 'just fleet regate' && ! git -C '$fr' cat-file -e main:work-red.txt"
touch "$fl/quiet"
flt regate "$fr" delegate/w-alpha--red > /dev/null 2>&1
check "regate takes the recorded gate, and on green main holds the branch" \
  "git -C '$fr' cat-file -e main:work-red.txt && grep -q 'ACCEPTED delegate/w-alpha--red -> main' '$fl/logs/fleet.log' && ! git -C '$fr' show-ref --verify --quiet refs/heads/delegate/w-alpha--red"

# A branch with nothing beyond main is never gated (n-3f3bca): main moves while the worker works,
# and the worker ends on a new branch at that main or moves its own branch onto it. A commit the
# worker names that the repository does not hold stops the lane too. Each keeps its worktree.
fl_kept() { [ -d "$fr/.cache-wt/fleet-$1" ] && fl_has "$1" "worktree kept at .*/repo/\.cache-wt/fleet-$1"; }  # the lane names the real path
fl_unkeep() { git -C "$fr" worktree remove --force "$fr/.cache-wt/fleet-$1" > /dev/null 2>&1; }
flt lane "$(fl_job atmain "touch '$fl/atmain-gate-ran'" "MOVEMAIN NEWATMAIN NOCOMMIT")" > /dev/null 2>&1
check "a worker that leaves a new branch at a main that moved is refused with the no-commit STOP, ungated, and its worktree is still there" \
  "fl_log atmain; fl_has atmain 'STOP: the branch holds no commit beyond main (see alpha--atmain.out); worktree kept at' && fl_kept atmain && [ ! -e '$fl/atmain-gate-ran' ] && ! fl_has atmain ACCEPTED && git -C '$fr' cat-file -e main:moved-atmain.txt"
fl_unkeep atmain
flt lane "$(fl_job tomain "touch '$fl/tomain-gate-ran'" "MOVEMAIN RESETMAIN NOCOMMIT")" > /dev/null 2>&1
check "and so is one that moved its own branch onto that main" \
  "fl_log tomain; fl_has tomain 'STOP: the branch holds no commit beyond main' && fl_kept tomain && [ ! -e '$fl/tomain-gate-ran' ] && ! fl_has tomain ACCEPTED"
fl_unkeep tomain
flt lane "$(fl_job wipmain "touch '$fl/wipmain-gate-ran'" "MOVEMAIN NEWATMAIN UNTRACKED NOCOMMIT")" > /dev/null 2>&1
check "a worker whose dirty tree sits on a commitless branch has its work kept as a WIP commit there, ungated" \
  "fl_log wipmain; fl_has wipmain 'STOP: the branch holds no commit beyond main' && fl_has wipmain 'kept as a WIP commit on delegate/w-alpha--wipmain-2' && says '^wip: ' git -C '$fr' log -1 --format=%s delegate/w-alpha--wipmain-2 && git -C '$fr' cat-file -e delegate/w-alpha--wipmain-2:wip-wipmain.txt && [ ! -e '$fl/wipmain-gate-ran' ] && ! git -C '$fr' cat-file -e main:wip-wipmain.txt"
fl_unkeep wipmain
flt lane "$(fl_job ghost "touch '$fl/ghost-gate-ran'" "GHOST")" > /dev/null 2>&1
check "a worker that names a commit this repository does not hold is refused with that STOP, ungated, its worktree kept" \
  "fl_log ghost; ! git -C '$fr' cat-file -e '3f50c44^{commit}' 2>/dev/null && fl_has ghost 'STOP: the worker named commit 3f50c44, which this repository does not hold' && fl_kept ghost && [ ! -e '$fl/ghost-gate-ran' ] && ! git -C '$fr' cat-file -e main:work-ghost.txt"
fl_unkeep ghost
flt lane "$(fl_job saycommit "ls work-saycommit.txt" "SAYCOMMIT")" > /dev/null 2>&1
check "an ordinary worker with one real commit, which it names, beside a hash in a URL and a test name, is still gated and merged" \
  "fl_log saycommit; grep -q '^commit ' '$fl/logs/alpha--saycommit.out' && fl_has saycommit 'GATE on delegate/w-alpha--saycommit' && fl_has saycommit 'ACCEPTED -> main' && git -C '$fr' cat-file -e main:work-saycommit.txt && [ ! -e '$fr/.cache-wt/fleet-saycommit' ]"
git -C "$fr" branch fl-even main
check "regate of a branch equal to main is refused with the no-commit STOP, and the gate never runs" \
  "! flt regate '$fr' fl-even \"touch '$fl/even-gate-ran'\" > /dev/null 2>&1 && grep -q 'STOP fl-even: the branch holds no commit beyond main' '$fl/logs/fleet.log' && [ ! -e '$fl/even-gate-ran' ] && ! grep -q 'ACCEPTED fl-even' '$fl/logs/fleet.log' && git -C '$fr' show-ref --verify --quiet refs/heads/fl-even"
git -C "$fr" branch -D fl-even > /dev/null 2>&1

# A repository in a group shell: the shell gets a worktree of its own, repos/<name> in it
# leads to the job's worktree, and the shell is left as it was.
fg="$fl/group"; mkdir -p "$fg/.ai-backbone"
printf 'layout = "group"\n\n[repos.gamma]\nkind = "own"\n' > "$fg/.ai-backbone/project.toml"
( cd "$fg" && git init -q -b main && printf 'repos/\n' > .gitignore && git add -A && git commit -q -m init )
git init -q -b main "$fg/repos/gamma"
( cd "$fg/repos/gamma" && echo g > README.md && git add -A && git commit -q -m init )
fl_d="$fl/home/jobs/started/$(date +%F)"
printf 'repo=%s\ngate=%s\n---\n%s\n' "$fg/repos/gamma" "ls work-ingroup.txt" "plain" > "$fl_d/alpha--ingroup.job"
flt lane "$fl_d/alpha--ingroup.job" > /dev/null 2>&1
check "a job on a group shell's repository runs from a worktree of the shell and lands on that repository's main" \
  "fl_log ingroup; git -C '$fg/repos/gamma' cat-file -e main:work-ingroup.txt && fl_has ingroup 'ACCEPTED -> main' && [ \"\$(git -C '$fg' worktree list | wc -l | tr -d ' ')\" = 1 ] && [ \"\$(git -C '$fg/repos/gamma' worktree list | wc -l | tr -d ' ')\" = 1 ] && [ -z \"\$(git -C '$fg' status --porcelain)\" ]"

# A sibling in the same shell: the lane links it beside the worktree, in repos/ and .wt/, so a
# path dependency on ../delta resolves for the worker and the gate; the end removes the links
# and leaves delta as it was. A folder under repos/ that is no checkout gets no link.
git init -q -b main "$fg/repos/delta"
( cd "$fg/repos/delta" && mkdir x && echo dep-v1 > x/dep.txt && git add -A && git commit -q -m init )
mkdir -p "$fg/repos/notes"
fl_sib_gate="test \"\$(cat ../delta/x/dep.txt)\" = dep-v1 && ls work-sib.txt"
printf 'repo=%s\ngate=%s\n---\n%s\n' "$fg/repos/gamma" "$fl_sib_gate" "SIBCHECK" > "$fl_d/alpha--sib.job"
flt lane "$fl_d/alpha--sib.job" > /dev/null 2>&1
fl_delta_ok="[ -d '$fg/repos/delta' ] && [ ! -L '$fg/repos/delta' ] && [ \"\$(cat '$fg/repos/delta/x/dep.txt')\" = dep-v1 ] && [ -z \"\$(git -C '$fg/repos/delta' status --porcelain)\" ] && [ \"\$(git -C '$fg/repos/delta' worktree list | wc -l | tr -d ' ')\" = 1 ]"
check "a lane in a group shell sees the shell's other repository at ../ of its worktree, the link and the real folder, and the gate does too" \
  "fl_log sib; [ \"\$(cat '$fl/sib-logical-sib')\" = dep-v1 ] && [ \"\$(cat '$fl/sib-physical-sib')\" = dep-v1 ] && fl_has sib 'ACCEPTED -> main' && git -C '$fg/repos/gamma' cat-file -e main:work-sib.txt"
check "only checkouts are linked, and the end removes the links and leaves the sibling untouched" \
  "grep -qx delta '$fl/sib-ls-sib' && ! grep -qx notes '$fl/sib-ls-sib' && [ ! -e '$fg/.cache-wt/fleet/sib' ] && $fl_delta_ok && [ -d '$fg/repos/notes' ]"
# A sandboxed worker's worktree is repos/<name> itself: its ../ is repos/, linked the same way.
{ cat "$fl/fleet.conf"; echo 'SANDBOXED_WORKERS="claude"'; } > "$fl/sbx.conf"
printf 'repo=%s\ngate=%s\n---\n%s\n' "$fg/repos/gamma" "test \"\$(cat ../delta/x/dep.txt)\" = dep-v1 && ls work-sibsbx.txt" "SIBCHECK" > "$fl_d/alpha--sibsbx.job"
env FLEET_HOME="$fl/home" FLEET_CONF="$fl/sbx.conf" FLEET_DELEGATE="$fl/delegate" FLEET_WAIT_POLL_SEC=0.2 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" lane "$fl_d/alpha--sibsbx.job" > /dev/null 2>&1
check "a sandboxed worker's lane sees the sibling at ../ of repos/<name>, and its end leaves the sibling untouched" \
  "fl_log sibsbx; [ \"\$(cat '$fl/sib-physical-sibsbx')\" = dep-v1 ] && fl_has sibsbx 'ACCEPTED -> main' && [ ! -e '$fg/.cache-wt/fleet/sibsbx' ] && $fl_delta_ok"

# node_modules follows the worktree's lockfile (n-d7efb8): a repository with package.json, a
# lockfile and main's node_modules installed after them. The stand-in npm writes where it ran.
fj="$fl/js"; git init -q -b main "$fj"
( cd "$fj" && printf 'node_modules/\n' > .gitignore && printf '{"name":"fj"}\n' > package.json && printf '{"lockfileVersion":3}\n' > package-lock.json && git add -A && git commit -q -m init )
mkdir -p "$fj/node_modules"; echo orig > "$fj/node_modules/pkg.txt"; echo '{}' > "$fj/node_modules/.package-lock.json"
touch -t 202601010000 "$fj/package.json" "$fj/package-lock.json"; touch -t 202601020000 "$fj/node_modules/.package-lock.json"
fj_real=$(cd "$fj" && pwd -P)
fl_jobin() {  # repo name gate body: a started job on another repository, its path printed
  local d; d="$fl/home/jobs/started/$(date +%F)"; mkdir -p "$d"
  printf 'repo=%s\ngate=%s\n---\n%s\n' "$1" "$3" "$4" > "$d/alpha--$2.job"
  printf '%s' "$d/alpha--$2.job"
}
fj_main_ok="[ \"\$(cat '$fj/node_modules/pkg.txt')\" = orig ] && ! grep -q '^$fj_real|' '$fl/npm.log' 2>/dev/null"
rm -f "$fl/npm.log"
flt lane "$(fl_jobin "$fj" nmsame "test \"\$(cat node_modules/pkg.txt)\" = orig && ls work-nmsame.txt" plain)" > /dev/null 2>&1
check "with the worktree's package.json and lockfile as main's node_modules was installed from, no install runs" \
  "fl_log nmsame; fl_has nmsame 'ACCEPTED -> main' && [ ! -s '$fl/npm.log' ] && ! fl_has nmsame 'node_modules:'"
touch "$fl/npm-fail"
flt lane "$(fl_jobin "$fj" nmfail "touch '$fl/nmfail-gate-ran' && test \"\$(cat node_modules/pkg.txt)\" = fresh" LOCKBUMP)" > /dev/null 2>&1
rm -f "$fl/npm-fail"
check "a failed install writes one line naming the folder and the tool, its output is in the lane's log, and the gate still runs and fails as it would" \
  "fl_log nmfail; [ \"\$(grep -c 'node_modules: node_modules: npm install failed, see log' '$fl/logs/alpha--nmfail.log')\" = 1 ] && fl_has nmfail 'npm ERR! the stand-in fails on purpose' && [ -e '$fl/nmfail-gate-ran' ] && fl_has nmfail 'STOP: gate red on delegate/w-alpha--nmfail' && ! git -C '$fj' cat-file -e main:work-nmfail.txt && $fj_main_ok"
rm -f "$fl/npm.log"
flt lane "$(fl_jobin "$fj" nmbump "test \"\$(cat node_modules/pkg.txt)\" = fresh && ls work-nmbump.txt" LOCKBUMP)" > /dev/null 2>&1
check "a lockfile the branch changed makes the lane run npm ci once, in the worktree only, before the gate; main's node_modules is untouched" \
  "fl_log nmbump; cat '$fl/npm.log'; fl_has nmbump 'ACCEPTED -> main' && [ \"\$(grep -c . '$fl/npm.log')\" = 1 ] && grep -qx '$fj_real/.cache-wt/fleet-nmbump|ci' '$fl/npm.log' && $fj_main_ok"
# Main took that lockfile by a fast-forward and nobody reinstalled it: its node_modules is now
# older than its lockfile, so the next lane installs in its worktree when it starts.
rm -f "$fl/npm.log"
flt lane "$(fl_jobin "$fj" nmstale "test \"\$(cat node_modules/pkg.txt)\" = fresh && ls work-nmstale.txt" plain)" > /dev/null 2>&1
check "main's node_modules older than main's own lockfile: the lane installs in its worktree at its start, once, and main's stays as it was" \
  "fl_log nmstale; cat '$fl/npm.log'; fl_has nmstale 'ACCEPTED -> main' && [ \"\$(grep -c . '$fl/npm.log')\" = 1 ] && grep -qx '$fj_real/.cache-wt/fleet-nmstale|ci' '$fl/npm.log' && $fj_main_ok"

# Reference checkouts (n-9a8f0b, n-f99423): target/refs/upstream is an ignored checkout of
# another repository in the main checkout, at v2; v1 is the commit before.
frf="$fl/refs"; git init -q -b main "$frf"
( cd "$frf" && printf 'target/\n' > .gitignore && echo r > README.md && git add -A && git commit -q -m init )
fr_up="$frf/target/refs/upstream"; git init -q -b main "$fr_up"
( cd "$fr_up" && echo v1 > spec.txt && git add -A && git commit -q -m v1 && echo v2 > spec.txt && git commit -q -am v2 )
fr_v1=$(git -C "$fr_up" rev-parse HEAD~1); fr_v2=$(git -C "$fr_up" rev-parse HEAD)
fr_v1s=$(printf '%s' "$fr_v1" | cut -c1-7); fr_v2s=$(printf '%s' "$fr_v2" | cut -c1-7)
fr_up_ok="[ \"\$(cat '$fr_up/spec.txt')\" = v2 ] && [ ! -e '$fr_up/new.txt' ] && [ -z \"\$(git -C '$fr_up' status --porcelain)\" ] && [ \"\$(git -C '$fr_up' rev-parse HEAD)\" = $fr_v2 ]"
fr_gate="if [ -L target/refs/upstream ]; then echo link; else echo copy; fi > '$fl/ref-seen-'\$AI_BACKBONE_FLEET_JOB && test \"\$(cat target/refs/upstream/spec.txt)\" = v2 && { ( echo hacked > target/refs/upstream/spec.txt; echo new > target/refs/upstream/new.txt ) 2>/dev/null || true; } && ls work-\${AI_BACKBONE_FLEET_JOB#*--}.txt"
flt lane "$(fl_jobin "$frf" refro "$fr_gate" plain)" > /dev/null 2>&1
if [ "$(uname)" = Darwin ]; then
  check "with nothing declared, target/refs/* is a link in the worktree, the gate reads it, and its writes through the link are refused: main's reference is as it was" \
    "fl_log refro; [ \"\$(cat '$fl/ref-seen-alpha--refro')\" = link ] && fl_has refro 'under a sandbox that refuses writes' && fl_has refro 'ACCEPTED -> main' && $fr_up_ok && [ ! -e '$frf/.cache-wt/fleet-refro' ]"
else
  check "with nothing declared, target/refs/* is a link in the worktree, the gate reads it, and a write through it stops the lane before main moves (no sandbox here)" \
    "fl_log refro; [ \"\$(cat '$fl/ref-seen-alpha--refro')\" = link ] && fl_has refro 'REF-WRITE: the gate wrote into the reference checkout' && ! git -C '$frf' cat-file -e main:work-refro.txt && git -C '$frf' show-ref --verify --quiet refs/heads/delegate/w-alpha--refro"
  ( cd "$fr_up" && git checkout -q -- spec.txt && rm -f new.txt )
fi
FLEET_REF_GUARD=none flt lane "$(fl_jobin "$frf" refwr "$fr_gate" plain)" > /dev/null 2>&1
check "where no sandbox refuses the write, a write the gate made in a reference stops the lane with REF-WRITE: main does not move and the branch is kept" \
  "fl_log refwr; fl_has refwr 'REF-WRITE: the gate wrote into the reference checkout' && ! fl_has refwr 'ACCEPTED' && ! git -C '$frf' cat-file -e main:work-refwr.txt && git -C '$frf' show-ref --verify --quiet refs/heads/delegate/w-alpha--refwr && grep -q 'alpha--refwr REF-WRITE' '$fl/logs/fleet.log'"
( cd "$fr_up" && git checkout -q -- spec.txt && rm -f new.txt )
mkdir -p "$frf/.ai-backbone"
printf '[backbone]\npublish = false\n\n[fleet_refs]   # what the gate reads\nupstream = "%s"\n' "$fr_v1s" > "$frf/.ai-backbone/project.toml"
( cd "$frf" && git add .ai-backbone/project.toml && git commit -q -m pin )
flt lane "$(fl_jobin "$frf" refdrift "touch '$fl/refdrift-gate-ran'; ls work-refdrift.txt" plain)" > /dev/null 2>&1
check "a reference pinned in project.toml at another commit refuses the gate with one REF-DRIFT line naming it, the pin and what it found; the branch is kept, the reference not moved" \
  "fl_log refdrift; [ \"\$(grep -c 'REF-DRIFT: target/refs/upstream pinned at $fr_v1s, found $fr_v2s; gate refused, branch delegate/w-alpha--refdrift kept for the desk' '$fl/logs/alpha--refdrift.log')\" = 1 ] && [ ! -e '$fl/refdrift-gate-ran' ] && ! fl_has refdrift 'GATE on' && git -C '$frf' show-ref --verify --quiet refs/heads/delegate/w-alpha--refdrift && ! git -C '$frf' cat-file -e main:work-refdrift.txt && $fr_up_ok"
printf '2026-11-28 10:00 alpha--x REF-DRIFT: x\n' > "$fl/wake-drift.log"; printf '2026-11-28 10:00 alpha--x REF-WRITE: x\n' > "$fl/wake-write.log"
check "the REF-DRIFT line is in fleet.log, and REF-DRIFT and REF-WRITE wake the desk" \
  "grep -q 'alpha--refdrift REF-DRIFT: ' '$fl/logs/fleet.log' && [ -n \"\$(flt _wake '$fl/wake-drift.log')\" ] && [ -n \"\$(flt _wake '$fl/wake-write.log')\" ]"
printf '[backbone]\npublish = false\n\n[fleet_refs]\n"target/refs/upstream" = "%s"\n' "$fr_v2" > "$frf/.ai-backbone/project.toml"
( cd "$frf" && git add .ai-backbone/project.toml && git commit -q -m repin )
flt lane "$(fl_jobin "$frf" refpin "touch '$fl/refpin-gate-ran' && test -L target/refs/upstream && ls work-refpin.txt" plain)" > /dev/null 2>&1
check "at its pin (a full commit id, the key a path) the gate runs and the branch is accepted" \
  "fl_log refpin; [ -e '$fl/refpin-gate-ran' ] && fl_has refpin 'GATE on' && ! fl_has refpin 'REF-DRIFT' && fl_has refpin 'ACCEPTED -> main' && $fr_up_ok"
flt regate "$frf" delegate/w-alpha--refdrift > /dev/null 2>&1
check "the refused branch, regated once the pin matches, takes its recorded gate and lands on main" \
  "fl_log regate-w-alpha--refdrift; [ -e '$fl/refdrift-gate-ran' ] && git -C '$frf' cat-file -e main:work-refdrift.txt && grep -q 'ACCEPTED delegate/w-alpha--refdrift -> main' '$fl/logs/fleet.log'"
# How a project names them: its own [fleet_refs] table, else its group shell's [repos.<name>.fleet_refs].
printf 'layout = "group"\n\n[repos.gamma.fleet_refs]\n# a comment\ngoogle-A2UI = "36725ee"\n"vendor/spec" = \047\047\n\n[repos.other.fleet_refs]\nnope = "1234567"\n' > "$fl/refs-shell.toml"
mkdir -p "$fl/refs-shell/.ai-backbone"; cp "$fl/refs-shell.toml" "$fl/refs-shell/.ai-backbone/project.toml"
check "a group shell's [repos.<name>.fleet_refs] names that repository's references: a bare name under target/refs/, a quoted path, an empty pin" \
  "[ \"\$(flt _refs '$fl/nowhere' '$fl/refs-shell' gamma)\" = \"\$(printf 'target/refs/google-A2UI\t36725ee\nvendor/spec\t')\" ]"
mkdir -p "$fl/refdef/target/refs/one" "$fl/refdef/target/refs/two"; : > "$fl/refdef/target/refs/loose.txt"
check "with no table anywhere, every folder in target/refs/ is a reference with no pin, and a repository without one has none" \
  "[ \"\$(flt _refs '$fj')\" = '' ] && [ \"\$(flt _refs '$fl/refdef')\" = \"\$(printf 'target/refs/one\t\ntarget/refs/two\t')\" ]"

# just fleet, from the project.
check "just fleet without a config says how to start" "says 'just fleet init' env FLEET_CONF='$fl/none.conf' FLEET_HOME='$fl/home2' just -f '$root/Justfile' fleet"
check "just fleet init writes the config from the example, once" \
  "env FLEET_CONF='$fl/p/.ai-backbone/fleet.conf' just -f '$root/Justfile' fleet init > /dev/null && cmp -s '$fl/p/.ai-backbone/fleet.conf' '$root/.ai-backbone/examples/fleet.conf' && says 'already exists' env FLEET_CONF='$fl/p/.ai-backbone/fleet.conf' just -f '$root/Justfile' fleet init"
check "and just fleet then prints its page" "says '^Queues:' env FLEET_CONF='$fl/p/.ai-backbone/fleet.conf' FLEET_HOME='$fl/home2' just -f '$root/Justfile' fleet"
check "init puts the refill planner's prompt template beside the config, for the project to fill in" "cmp -s '$fl/p/.ai-backbone/refill-prompt.md' '$root/.ai-backbone/examples/refill-prompt.md'"


# Refill (task 5): a fake planner writes fixed files into the staging folder, so no check
# calls a model or the network. STAGGER_SEC holds every start back, so the queue the planner
# fills stays as it wrote it.
frh="$fl/rhome"; mkdir -p "$fl/rlogs" "$fl/rsrc" "$frh/quota"
git init -q -b main "$fl/secret-repo"
cat > "$fl/refill.conf" <<EOF
POOLS="alpha"
WORKER_alpha=claude
MAX_alpha=1
DAY_MAX_alpha=50
STAGGER_SEC=3600
DISK_MIN_GB=0
LOCK_POLL_SEC=1
LOG_DIR="$fl/rlogs"
DENY_alpha="secret-repo"
PROVIDER_alpha="codexbar alpha-id"
REFILL=on
REFILL_EVERY_MIN=60
REFILL_COUNT=2
REFILL_LOW=3
REFILL_FOCUS="1. the basket & its # totals \\ first
2. then the search"
REFILL_PROMPT="$root/.ai-backbone/examples/refill-prompt.md"
REFILL_PLANNER="$fl/planner"
EOF
cat > "$fl/planner" <<'EOF'
#!/bin/sh
echo "$FLEET_REFILL_POOL $FLEET_REFILL_COUNT" >> "$FL/planner.log"
cat > "$FL/planner.prompt"
cp "$FL/rsrc/"* "$FLEET_REFILL_STAGE/"
EOF
chmod +x "$fl/planner"
fl_stage() { printf '%b' "$2" > "$fl/rsrc/$1"; }
fl_stage 1-good.job "repo=$fr\ngate=true\nmode=merge\n---\nTitle: good one\nplain\n"
fl_stage 2-nogate.job "repo=$fr\ngate=\n---\nTitle: no gate\nplain\n"
fl_stage 3-denied.job "repo=$fl/secret-repo\ngate=true\n---\nTitle: a closed path\nplain\n"
fl_stage 4-badkey.job "shell=~/x\nrepo=$fr\ngate=true\n---\nTitle: an unknown key\nplain\n"
fl_stage 5-notask.job "repo=$fr\ngate=true\n---\n\n"
fl_stage 6-notes.txt "a note, no job\n"
fl_stage 7-good2.job "repo=$fr\ngate=true\n---\nTitle: good two\nplain\n"
fl_stage 8-good3.job "repo=$fr\ngate=true\n---\nTitle: good three, one too many\nplain\n"
flr() { env FLEET_HOME="$frh" FLEET_CONF="$fl/refill.conf" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_runs() { [ "$(cat "$fl/planner.log" 2>/dev/null | wc -l | tr -d ' ')" = "$1" ]; }
fl_rlog=$fl/rlogs/fleet.log
touch "$frh/.last-start"
flr dispatch > /dev/null 2>&1
check "a low queue makes the dispatcher run the planner once, for that pool, with REFILL_COUNT" \
  "fl_until \"grep -q 'REFILL alpha: done, ' '$fl_rlog'\" && fl_runs 1 && grep -qx 'alpha 2' '$fl/planner.log'"
check "the planner reads the template with the pool, the count, the focus list as written, the job format and the rules filled in" \
  "grep -qF 'pool **alpha**' '$fl/planner.prompt' && grep -qF '(worker: claude)' '$fl/planner.prompt' && grep -qF 'up to 2 new job files' '$fl/planner.prompt' && grep -qxF '1. the basket & its # totals \ first' '$fl/planner.prompt' && grep -qx '2. then the search' '$fl/planner.prompt' && grep -qF 'gate=<the command that must pass' '$fl/planner.prompt' && grep -qF 'contains any of: secret-repo' '$fl/planner.prompt' && grep -qF '$frh/refill/alpha.stage/' '$fl/planner.prompt' && ! grep -qF '{{' '$fl/planner.prompt' && ! grep -qF '<!--' '$fl/planner.prompt'"
check "good staged jobs join the queue, and one line ends the refill: REFILL alpha: done, 2 added" \
  "[ -f '$frh/jobs/alpha/1-good.job' ] && [ -f '$frh/jobs/alpha/7-good2.job' ] && [ \"\$(grep -c 'REFILL alpha: done' '$fl_rlog')\" = 1 ] && grep -q ' fleet REFILL alpha: done, 2 added$' '$fl_rlog'"
check "a staged job with an empty gate is refused with a line and never queued" \
  "grep -q 'REFILL alpha: refused 2-nogate.job: empty gate= in 2-nogate.job' '$fl_rlog' && [ ! -e '$frh/jobs/alpha/2-nogate.job' ] && [ -f '$frh/jobs/refused/refill-alpha--2-nogate.job' ]"
check "and so is one on a path its pool may not touch" \
  "grep -q 'REFILL alpha: refused 3-denied.job: pool alpha may not touch secret-repo' '$fl_rlog' && [ ! -e '$frh/jobs/alpha/3-denied.job' ]"
check "an unknown header key, no task, a file that is no job and one past REFILL_COUNT are refused, one line each" \
  "grep -q \"refused 4-badkey.job: the header line 'shell' is not repo=\" '$fl_rlog' && grep -q 'refused 5-notask.job: no task after ---' '$fl_rlog' && grep -q 'refused 6-notes.txt: not a .job file' '$fl_rlog' && grep -q 'refused 8-good3.job: over REFILL_COUNT=2' '$fl_rlog' && [ \"\$(grep -c 'REFILL alpha: refused' '$fl_rlog')\" = 6 ] && [ \"\$(ls '$frh/jobs/alpha' | wc -l | tr -d ' ')\" = 2 ] && [ -z \"\$(ls -A '$frh/refill/alpha.stage')\" ]"
check "no refill line wakes a managing session" "[ -z \"\$(flr _wake '$fl_rlog')\" ]"
check "just fleet says the refill is on and when it runs" "says '^  refill: on, a planner writes up to 2 jobs when a queue holds 3 or fewer, at most every 60 minutes' flr status"
flr dispatch > /dev/null 2>&1; sleep 1
check "a second pass inside REFILL_EVERY_MIN, the queue still low, runs no planner" \
  "fl_runs 1 && says 'not now: a planner ran for it less than REFILL_EVERY_MIN=60 minutes ago' flr refill alpha && fl_runs 1"
rm -f "$frh/refill/alpha.last"
sleep 30 & fl_rlock=$!
mkdir -p "$frh/locks/refill"; echo "$fl_rlock" > "$frh/locks/refill/pid"
flr dispatch > /dev/null 2>&1; sleep 1
check "one planner at a time: while one runs, a pass starts none and a refill by hand says so" \
  "fl_runs 1 && says 'another planner runs; one at a time' flr refill alpha && fl_runs 1"
suite_stop "$fl_rlock"; rm -rf "$frh/locks/refill"
printf 'state=STOP\ncap=0\nat=%s\n' "$(date +%s)" > "$frh/quota/alpha.state"
flr dispatch > /dev/null 2>&1; sleep 1
check "while the quota governor says STOP for the pool no planner runs" "fl_runs 1 && says 'not now: the quota governor says STOP for alpha' flr refill alpha"
printf 'state=HOLD\ncap=0\nat=%s\n' "$(date +%s)" > "$frh/quota/alpha.state"
flr dispatch > /dev/null 2>&1; sleep 1
check "nor while it holds the pool, quota low (HOLD)" "fl_runs 1 && says 'not now: the quota governor says HOLD for alpha' flr refill alpha"
rm -f "$frh/quota/alpha.state"
{ cat "$fl/refill.conf"; printf 'POOLS="alpha beta"\nWORKER_beta=claude\nMAX_beta=0\nPROVIDER_beta="codexbar beta-id"\nREFILL_QUOTA_POOL=beta\n'; } > "$fl/refill-q.conf"
printf 'state=HOLD\ncap=0\nat=%s\n' "$(date +%s)" > "$frh/quota/beta.state"
check "nor while it holds REFILL_QUOTA_POOL, the pool whose quota the planner spends" \
  "env FLEET_HOME='$frh' FLEET_CONF='$fl/refill-q.conf' FL='$fl' PATH='$fl/devbin:$PATH' bash '$fleet_sh' dispatch > /dev/null 2>&1 && sleep 1 && fl_runs 1 && says 'the quota governor says HOLD for beta' env FLEET_HOME='$frh' FLEET_CONF='$fl/refill-q.conf' bash '$fleet_sh' refill alpha"
rm -f "$frh/quota/beta.state"
flr dispatch > /dev/null 2>&1
fl_dones() { [ "$(grep -c 'REFILL alpha: done, 2 added' "$fl_rlog")" = "$1" ]; }
check "and once the governor lets go, the next pass runs it" "fl_until 'fl_runs 2' && fl_until 'fl_dones 2'"
rm -f "$frh/refill/alpha.last" "$frh/jobs/alpha/"*.job
sed 's/^REFILL=on$/REFILL=off/' "$fl/refill.conf" > "$fl/refill-off.conf"
env FLEET_HOME="$frh" FLEET_CONF="$fl/refill-off.conf" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" dispatch > /dev/null 2>&1; sleep 1
check "with REFILL=off no pass runs the planner, an empty queue too, and a refill by hand says why" \
  "fl_runs 2 && says 'not now: REFILL=off' env FLEET_HOME='$frh' FLEET_CONF='$fl/refill-off.conf' bash '$fleet_sh' refill alpha && fl_runs 2 && says '^  refill: off' env FLEET_HOME='$frh' FLEET_CONF='$fl/refill-off.conf' bash '$fleet_sh' status"
check "the example config ships with REFILL=off" "grep -qE '^REFILL=off( |\$)' '$root/.ai-backbone/examples/fleet.conf'"
# The default planner, against a stand-in claude that records how it was called.
mkdir -p "$fl/cbin"
cat > "$fl/cbin/claude" <<'EOF'
#!/bin/sh
pwd > "$FL/claude.cwd"; for a in "$@"; do printf '%s\n' "$a"; done > "$FL/claude.args"
printf 'repo=%s\ngate=true\n---\nTitle: from the default planner\nplain\n' "$FL/repo" > default.job
EOF
chmod +x "$fl/cbin/claude"
{ cat "$fl/refill.conf"; printf 'REFILL_PLANNER=""\nREFILL_MODEL=planner-model\n'; } > "$fl/refill-d.conf"
env FLEET_HOME="$frh" FLEET_CONF="$fl/refill-d.conf" FL="$fl" PATH="$fl/cbin:$fl/devbin:$PATH" bash "$fleet_sh" refill alpha > /dev/null 2>&1
check "the default planner is claude -p in the staging folder with Read, Glob, Grep and Write alone, no Edit, shell or Agent, nothing asked" \
  "[ \"\$(cat '$fl/claude.cwd')\" = '$frh/refill/alpha.stage' ] && grep -qx -- '-p' '$fl/claude.args' && grep -A1 -x -- '--tools' '$fl/claude.args' | grep -qx 'Read,Glob,Grep,Write' && grep -A1 -x -- '--disallowedTools' '$fl/claude.args' | grep -qx 'Edit NotebookEdit Agent Bash WebFetch WebSearch' && grep -A1 -x -- '--permission-mode' '$fl/claude.args' | grep -qx acceptEdits && grep -A1 -x -- '--permission-prompts' '$fl/claude.args' | grep -qx none && grep -A1 -x -- '--model' '$fl/claude.args' | grep -qx planner-model && ! grep -qE -- '^--(allow-)?dangerously' '$fl/claude.args' && ! grep -qx bypassPermissions '$fl/claude.args'"
check "and what it wrote there is checked and queued like any staged job" "[ -f '$frh/jobs/alpha/default.job' ] && grep -q 'REFILL alpha: done, 1 added' '$fl_rlog'"

# A lane holds the machine awake while it runs, and lets go when it ends (2026-11-26: on AC a
# Mac slept after one idle minute and a night's lanes froze for eight hours).
fl_released() { local p; p=$(sed -n 's/^holder //p' "$fl/awake.log" | tail -1); [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; }
flo() { local o=$1; shift; env FLEET_OS="$o" FLEET_HOME="$fl/home" FLEET_CONF="$fl/fleet.conf" FLEET_DELEGATE="$fl/delegate" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
: > "$fl/awake.log"
flo Darwin lane "$(fl_job awakemac true "plain")" > /dev/null 2>&1
check "on macOS a lane runs under caffeinate -s -w <the lane's own PID>, released when the lane ends" \
  "fl_until fl_released && grep -qE '^caffeinate -s -w [0-9]+$' '$fl/awake.log' && grep -q '^watching: .*fleet.sh lane .*alpha--awakemac.job' '$fl/awake.log' && fl_has awakemac 'LANE DONE'"
: > "$fl/awake.log"
flo Linux lane "$(fl_job awakelinux true "plain")" > /dev/null 2>&1
check "on Linux a lane runs under systemd-inhibit --what=sleep, released when the lane ends" \
  "fl_until fl_released && grep -q '^systemd-inhibit --what=sleep ' '$fl/awake.log' && grep -q '^watching: .*fleet.sh lane .*alpha--awakelinux.job' '$fl/awake.log'"

# Effort: the job's effort= line, else the pool's default, never above the ceiling; a clamp is
# said once in the job's log, and the worker gets the level as DELEGATE_EFFORT.
cat "$fl/fleet.conf" > "$fl/effort.conf"; printf 'EFFORT_alpha=medium\nEFFORT_CEILING=xhigh\n' >> "$fl/effort.conf"
fle() { env FLEET_HOME="$fl/home" FLEET_CONF="$fl/effort.conf" FLEET_DELEGATE="$fl/delegate" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_d="$fl/home/jobs/started/$(date +%F)"
printf 'repo=%s\ngate=true\neffort=max\n---\nplain\n' "$fr" > "$fl_d/alpha--emax.job"
fle lane "$fl_d/alpha--emax.job" > /dev/null 2>&1
check "a job with effort=max under a ceiling of xhigh runs at xhigh, and the clamp is said once in its log" \
  "fl_log emax; [ \"\$(cat '$fl/effort-emax')\" = xhigh ] && [ \"\$(grep -c 'EFFORT:' '$fl/logs/alpha--emax.log')\" = 1 ] && fl_has emax 'EFFORT: max from the job.s effort= line is above the ceiling EFFORT_CEILING=xhigh; the job runs at xhigh' && fl_has emax 'START (claude, merge, effort xhigh)' && fl_has emax 'LANE DONE'"
fle lane "$(fl_job edefault true "plain")" > /dev/null 2>&1
check "a job without an effort= line takes the pool's default, with nothing to say" \
  "fl_log edefault; [ \"\$(cat '$fl/effort-edefault')\" = medium ] && ! fl_has edefault 'EFFORT:' && fl_has edefault 'effort medium'"
printf 'repo=%s\ngate=true\neffort=low\n---\nplain\n' "$fr" > "$fl_d/alpha--elow.job"
fle lane "$fl_d/alpha--elow.job" > /dev/null 2>&1
check "an effort under the ceiling runs as asked; without any effort the worker gets none" \
  "[ \"\$(cat '$fl/effort-elow')\" = low ] && ! fl_has elow 'EFFORT:' && [ \"\$(cat '$fl/effort-pipe')\" = unset ]"

# The quota governor: a provider's usage sample in a file, read through a stand-in codexbar.
# 2030-01-01T00:00:00Z is 1893456000: the forecast is fed that moment as now.
fq="$fl/qhome"; fl_t0=1893456000
cat > "$fl/quota.conf" <<EOF
POOLS="alpha beta"
WORKER_alpha=claude
MAX_alpha=2
PROVIDER_alpha="codexbar alpha-id"
WORKER_beta=claude
MAX_beta=2
PROVIDER_beta=none
MAX_PER_REPO=5
STAGGER_SEC=0
DISK_MIN_GB=0
LOCK_POLL_SEC=1
LOG_DIR="$fl/qlogs"
QUOTA_HOLD_SHORT=80
QUOTA_HOLD_LONG=80
QUOTA_STOP=95
QUOTA_RESERVE=10
QUOTA_WEEK_PACE=1.5
QUOTA_SPARE_MIN=45
QUOTA_JOB_MIN=60
QUOTA_TAIL_MIN=30
QUOTA_RATE_SHORT=0.25
QUOTA_RATE_LONG=0.025
EOF
flq() { env FLEET_HOME="$fq" FLEET_CONF="$fl/quota.conf" FLEET_DELEGATE="$fl/delegate" FLEET_WAIT_POLL_SEC=0.2 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_usage() {  # file short-used short-reset long-used long-reset, in CodexBar's shape
  printf '[{"provider":"claude","usage":{"primary":{"usedPercent":%s,"windowMinutes":300,"resetsAt":%s},"secondary":{"usedPercent":%s,"windowMinutes":10080,"resetsAt":%s}}}]\n' "$2" "$3" "$4" "$5" > "$1"
}
fl_fc() { flq _forecast alpha "$@" now=$fl_t0 > "$fl/fc.out" 2>&1; }
fl_fv() { [ "$(sed -n "s/^$1=//p" "$fl/fc.out")" = "$2" ]; }

# The forecast on three fixed samples, two jobs running throughout: in the hour the short window
# went 10 -> 22 -> 34% (24% / 60 min / 2 jobs = 0.2 a job-minute) and the long 30 -> 32%
# (2% / 60 / 2 = 1/60). Short: 100 - 34 - reserve 10 = 56; the two running jobs still burn
# 0.2 * 2 * 30 min = 12; 44 / (0.2 * 60 min a new job) = 3 new. Long, its reset a day away:
# 58 - 1 left is room for 57, but even pace carries 1.5 * 58 / (1/60 * 1440 min) = 3 at once,
# 2 of them running: 1 new. The allowance is the lower one, 1; the cap, 2 running + 1 = 3.
printf '{"t": %s, "n": 2, "s": 10, "sr": %s, "l": 30, "lr": %s}\n{"t": %s, "n": 2, "s": 22, "sr": %s, "l": 31, "lr": %s}\n' \
  $((fl_t0 - 3600)) $((fl_t0 + 7200)) $((fl_t0 + 86400)) $((fl_t0 - 1800)) $((fl_t0 + 7200)) $((fl_t0 + 86400)) > "$fl/hist.fixed"
fl_usage "$fl/u-cur.json" 34 '"2030-01-01T02:00:00.000Z"' 32 '"2030-01-02T00:00:00Z"'
cp "$fl/hist.fixed" "$fl/h1"
fl_fc usage="$fl/u-cur.json" hist="$fl/h1" running=2
check "the forecast measures the burn per running job and minute in both windows from the samples" \
  "fl_fv short_rate 0.2 && fl_fv short_src measured && fl_fv long_rate 0.0166667 && fl_fv long_src measured && fl_fv short_min 120 && fl_fv long_min 1440"
check "it subtracts what the running jobs will still burn and keeps the reserve: 3 new fit the short window" "fl_fv short_new 3"
# A machine with only `python` (a Windows install): python3 is the Store's stub, which exits 49 (issue #18).
mkdir -p "$fl/pybin"; printf '#!/bin/sh\nexit 49\n' > "$fl/pybin/python3"; printf '#!/bin/sh\nexec "%s" "$@"\n' "$py" > "$fl/pybin/python"; chmod +x "$fl/pybin/python3" "$fl/pybin/python"
PATH="$fl/pybin:$PATH" fl_fc usage="$fl/u-cur.json" hist="$fl/h1" running=2
check "the forecast runs on python when python3 is a stub, and says the same" "fl_fv short_new 3 && fl_fv state OK"
check "the long window's even pace allows 3 at once, 2 running: 1 may start, the cap is 3" \
  "fl_fv long_sustain 3 && fl_fv long_new 1 && fl_fv allow 1 && fl_fv cap 3 && fl_fv state OK"
check "and the sample read now joins the history the next reading measures from" "[ \"\$(wc -l < '$fl/h1' | tr -d ' ')\" = 3 ] && tail -1 '$fl/h1' | grep -q '\"s\": 34'"
cp "$fl/hist.fixed" "$fl/h2"
fl_fc usage="$fl/u-cur.json" hist="$fl/h2" running=2 reserve=40 pace=3
check "a larger reserve for the managing session leaves the short window room for 1, not 3" "fl_fv short_new 1 && fl_fv allow 1"
cp "$fl/hist.fixed" "$fl/h3"
fl_fc usage="$fl/u-cur.json" hist="$fl/h3" running=2 reserve=40
check "when the week's even pace carries no more than run now, nothing starts, and the hold says why" \
  "fl_fv allow 0 && fl_fv cap 0 && fl_fv state HOLD && grep -q '^reason=long window even pace: 1 jobs at once' '$fl/fc.out'"
fl_fc usage="$fl/u-cur.json" hist="$fl/h-none0" running=0
check "without samples the default burn applies: 56 / (0.25 * 60) = 3 new with nothing running" "fl_fv short_src default && fl_fv short_rate 0.25 && fl_fv short_new 3"
fl_fc usage="$fl/u-cur.json" hist="$fl/h-none3" running=3
check "and 3 running jobs, still burning 0.25 * 3 * 30 = 22.5, leave room for 2" "fl_fv short_new 2"
fl_usage "$fl/u-spare.json" 85 '"2030-01-01T00:30:00Z"' 30 '"2030-01-02T00:00:00Z"'
fl_fc usage="$fl/u-spare.json" hist="$fl/h-spare" running=0 reserve=5
check "near the short window's reset, past its hold percent, what would be lost may be used (QUOTA-SPARE)" "fl_fv state SPARE && fl_fv allow 1"
fl_usage "$fl/u-hold.json" 85 '"2030-01-01T02:00:00Z"' 30 '"2030-01-02T00:00:00Z"'
fl_fc usage="$fl/u-hold.json" hist="$fl/h-hold" running=0 reserve=5
check "far from the reset the same use is a hold" "fl_fv state HOLD && grep -q '^reason=short window 85% used, holding from QUOTA_HOLD_SHORT=80%' '$fl/fc.out'"
fl_usage "$fl/u-stop.json" 96 '"2030-01-01T00:20:00Z"' 30 '"2030-01-02T00:00:00Z"'
fl_fc usage="$fl/u-stop.json" hist="$fl/h-stop" running=1
check "past the last-resort line it is QUOTA-STOP, and still nothing running is stopped" "fl_fv state STOP && fl_fv allow 0 && grep -q 'nothing running is stopped' '$fl/fc.out'"

# A provider that does not answer is stopped at QUOTA_TIMEOUT_SEC by one background sleep, not by a
# sleep started five times a second (on Windows that took 5 s for a 1 s limit, 3.27.10).
fqs="$tmp/fqslow"; mkdir -p "$fl/slowbin" "$fqs/jobs/alpha" "$fqs/jobs/beta" "$fqs/run"
printf '#!/bin/sh\nexec sleep 30\n' > "$fl/slowbin/codexbar"
printf '#!/bin/sh\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$fl/sleep-calls.log" "$(command -v sleep)" > "$fl/slowbin/sleep"
chmod +x "$fl/slowbin/codexbar" "$fl/slowbin/sleep"
{ cat "$fl/quota.conf"; printf 'QUOTA_TIMEOUT_SEC=1\nLOG_DIR="%s/logs"\n' "$fqs"; } > "$fl/quota-slow.conf"
fl_t_start=$SECONDS
env FLEET_HOME="$fqs" FLEET_CONF="$fl/quota-slow.conf" FLEET_DELEGATE="$fl/delegate" FL="$fl" PATH="$fl/slowbin:$fl/devbin:$PATH" bash "$fleet_sh" govern > /dev/null 2>&1
fl_t_took=$((SECONDS - fl_t_start))
check "a provider that gives no answer ends the reading at its limit, and the pool reads UNREAD with the reason"   "[ $fl_t_took -le 10 ] && grep -qx 'state=UNREAD' '$fqs/quota/alpha.state' && grep -q '^reason=codexbar gave no answer in 1 s' '$fqs/quota/alpha.state'"
check "the wait is one background sleep, not a sleep every fifth of a second, and no helper file is left"   "! grep -qx '0.2' '$fl/sleep-calls.log' && [ -z \"\$(ls '$fqs/quota' | tr ' ' '\n' | grep -E '\.(sleep|done|timeout)$')\" ]"
# A usage that leaves no room: no new job starts and a QUOTA-HOLD line is written, while a
# running job's lane is left alone. A pool with provider none is never held.
mkdir -p "$fq/run" "$fq/jobs/alpha" "$fq/jobs/beta"
bash -c 'sleep 60; :' fleet.sh lane > /dev/null 2>&1 & fl_busy=$!
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_busy" "$fr" "$(date +%s)" > "$fq/run/alpha--busy"
fl_usage "$fl/usage-alpha-id.json" 90 null 20 null
printf 'repo=%s\ngate=true\n---\nplain\n' "$fr" > "$fq/jobs/alpha/001-held.job"
flq govern > /dev/null 2>&1
flq dispatch > /dev/null 2>&1
check "a usage that leaves no room writes QUOTA-HOLD where the fleet's events go" \
  "grep -q ' fleet QUOTA-HOLD alpha short window 90% used, holding from QUOTA_HOLD_SHORT=80%' '$fl/qlogs/fleet.log' && grep -qx 'state=HOLD' '$fq/quota/alpha.state'"
check "no new job starts: the pool has a free slot, the governor allows none, the job waits in its queue" \
  "[ \"\$(flq _slots alpha)\" = 1 ] && [ \"\$(flq _room alpha)\" = 0 ] && [ -f '$fq/jobs/alpha/001-held.job' ] && ! grep -q 'DISPATCH alpha' '$fl/qlogs/fleet.log'"
check "the running job's lane is left alone" "kill -0 $fl_busy && [ -f '$fq/run/alpha--busy' ]"
# Git Bash's ps knows no -o (spec 055): there a lane is alive when kill -0 says so, and the record stays.
mkdir -p "$fl/psfail"; printf '#!/bin/sh\nexit 1\n' > "$fl/psfail/ps"; chmod +x "$fl/psfail/ps"
check "on Git Bash a lane counts by kill -0 alone, so a ps that answers nothing does not empty the pool"   "[ \"\$(env FLEET_OS=MINGW64_NT-10.0 FLEET_HOME='$fq' FLEET_CONF='$fl/quota.conf' FLEET_DELEGATE='$fl/delegate' FL='$fl' PATH='$fl/psfail:$fl/devbin:$PATH' bash '$fleet_sh' _slots alpha)\" = 1 ] && [ -f '$fq/run/alpha--busy' ]"
# Cygwin's ps knows no -o either: gitbash() counts it, as windows() does.
check "on Cygwin a lane counts by kill -0 alone too, so a ps that answers nothing does not empty the pool"   "[ \"\$(env FLEET_OS=CYGWIN_NT-10.0-26100 FLEET_HOME='$fq' FLEET_CONF='$fl/quota.conf' FLEET_DELEGATE='$fl/delegate' FL='$fl' PATH='$fl/psfail:$fl/devbin:$PATH' bash '$fleet_sh' _slots alpha)\" = 1 ] && [ -f '$fq/run/alpha--busy' ]"
check "gitbash() and windows() agree on every Windows uname: MINGW64, MSYS and CYGWIN_NT count, Linux and Darwin do not" \
  "( eval \"\$(grep -E '^(os|gitbash|windows)\\(\\) ' '$fleet_sh')\" && for o in MINGW64_NT-10.0 MSYS_NT-10.0 CYGWIN_NT-10.0-26100; do FLEET_OS=\$o gitbash && FLEET_OS=\$o windows || exit 1; done && for o in Linux Darwin; do ! FLEET_OS=\$o gitbash && ! FLEET_OS=\$o windows || exit 1; done )"
check "the provider was asked for that pool alone, as codexbar usage --provider <id> --json" "[ \"\$(cat '$fl/codexbar.log')\" = 'usage --provider alpha-id --json' ]"
check "just fleet shows each pool's usage, forecast and allowance, or no provider" \
  "says '^  alpha +HOLD, may start 0 now .*short 90% used.*1 running.*holding from QUOTA_HOLD_SHORT' flq status && grep -qE '^  beta +no provider' '$tmp/says.out'"
flq govern > /dev/null 2>&1
check "a hold that goes on is written once" "[ \"\$(grep -c 'QUOTA-HOLD alpha' '$fl/qlogs/fleet.log')\" = 1 ]"
fl_usage "$fl/usage-alpha-id.json" 20 null null null
flq govern > /dev/null 2>&1
check "when room comes back a QUOTA-OK line says how many may start" "grep -q 'QUOTA-OK alpha [1-9][0-9]* may start' '$fl/qlogs/fleet.log' && [ \"\$(flq _room alpha)\" = 1 ]"
rm -f "$fq/jobs/alpha/001-held.job"
printf 'state=HOLD\ncap=0\n' > "$fq/quota/beta.state"
printf 'repo=%s\ngate=true\n---\nplain\n' "$fr" > "$fq/jobs/beta/002-free.job"
flq dispatch > /dev/null 2>&1
fl_until "grep -q 'DISPATCH beta' '$fl/qlogs/fleet.log'"
flq wait beta--free > /dev/null 2>&1
check "a pool with provider none is never held, not even by a hold left in its state, and its provider is never run" \
  "grep -q 'DISPATCH beta' '$fl/qlogs/fleet.log' && grep -q 'LANE DONE' '$fl/qlogs/beta--free.log' && ! grep -q beta '$fl/codexbar.log'"
printf 'not json\n' > "$fl/usage-alpha-id.json"
flq govern > /dev/null 2>&1
check "a reading that fails is said once, and the pool falls back to its slots" "grep -q 'QUOTA-UNREAD alpha the usage is not JSON' '$fl/qlogs/fleet.log' && [ \"\$(flq _room alpha)\" = 1 ]"

# The built-in provider claude: Claude Code's own meter, refreshed by `claude -p /usage`, read
# from the config of a stand-in claude (its own folder, so no other check meets it).
mkdir -p "$fl/ccbin" "$fl/cc"
cat > "$fl/ccbin/claude" <<'EOF'
#!/bin/sh
echo "$*" >> "$FL/claude.log"
[ ! -f "$FL/claude-meter.json" ] || cp "$FL/claude-meter.json" "$CLAUDE_CONFIG_DIR/.claude.json"
EOF
chmod +x "$fl/ccbin/claude"
sed -e 's/^PROVIDER_alpha=.*/PROVIDER_alpha=claude/' -e "s#^LOG_DIR=.*#LOG_DIR=\"$fl/cclogs\"#" "$fl/quota.conf" > "$fl/quota-cc.conf"
flc() { env FLEET_HOME="$fl/cchome" FLEET_CONF="$fl/quota-cc.conf" FLEET_DELEGATE="$fl/delegate" FL="$fl" CLAUDE_CONFIG_DIR="$fl/cc" PATH="$fl/ccbin:$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_meter() {  # fetched-at seconds: Claude Code's meter, 90.4% of the short window and 19.6% of the long used
  printf '{"cachedUsageUtilization":{"fetchedAtMs":%s000,"utilization":{"five_hour":{"utilization":90,"utilization_precise":90.4,"resets_at":"2030-01-01T02:00:00+00:00"},"seven_day":{"utilization":20,"utilization_precise":19.6,"resets_at":"2030-01-02T00:00:00.958286+00:00"}}}}\n' "$1" > "$fl/claude-meter.json"
}
fl_meter "$(date +%s)"
flc govern > /dev/null 2>&1
check "provider claude asks Claude Code for /usage, no prompt, and reads its meter in CodexBar's shape" \
  "[ \"\$(cat '$fl/claude.log')\" = '-p /usage' ] && grep -q '\"usedPercent\": 90.4' '$fl/cchome/quota/alpha.json' && grep -qx 'state=HOLD' '$fl/cchome/quota/alpha.state'"
fl_meter 1000
flc govern > /dev/null 2>&1
check "a meter older than 20 minutes is no reading, and QUOTA-UNREAD says how old" \
  "grep -qE 'QUOTA-UNREAD alpha claude failed \(exit 1\): Claude Code.s usage meter is [0-9]+ min old' '$fl/cclogs/fleet.log' && grep -qx 'state=UNREAD' '$fl/cchome/quota/alpha.state'"
suite_stop "$fl_busy"; rm -f "$fq/run/alpha--busy"


# The system monitor: fixed samples through its sampler seam, a HOME of the test's own. Hot
# starts nothing new and is said once (HOT), its end once (COOL); a running lane is left alone.
check "the real sampler reads the 5-minute load, the CPUs, free memory and free disk on this system" \
  "env -u FLEET_SAMPLER bash '$fleet_sh' _sample > '$fl/real.sample' && grep -qE '^load5=[0-9]+([.,][0-9]+)?$' '$fl/real.sample' && grep -qE '^cpus=[1-9][0-9]*$' '$fl/real.sample' && grep -qE '^mem_free_pct=[0-9]+$' '$fl/real.sample' && grep -qE '^disk_free_gb=[0-9]+$' '$fl/real.sample'"
fm="$fl/mhome"; mkdir -p "$fm/run" "$fm/jobs/alpha"
cat > "$fl/mon.conf" <<EOF
POOLS="alpha"
WORKER_alpha=claude
MAX_alpha=2
DAY_MAX_alpha=50
MAX_PER_REPO=5
STAGGER_SEC=0
DISK_MIN_GB=50
LOAD_PER_CPU_MAX=2
MEM_MIN_PCT=10
LOCK_POLL_SEC=1
LOG_DIR="$fl/mlogs"
EOF
flm() { env FLEET_HOME="$fm" FLEET_CONF="$fl/mon.conf" FLEET_DELEGATE="$fl/delegate" FLEET_WAIT_POLL_SEC=0.2 FLEET_WATCH_POLL_SEC=0.2 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_sample() { printf 'load5=%s\ncpus=4\nmem_free_pct=%s\nmem_free_mb=%s\ndisk_free_gb=%s\n' "$1" "$2" "$(( $2 * 160 ))" "$3" > "$fl/sample"; }
fl_mlog="$fl/mlogs/fleet.log"
bash -c 'sleep 60; :' fleet.sh lane > /dev/null 2>&1 & fl_mbusy=$!
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_mbusy" /elsewhere/web "$(date +%s)" > "$fm/run/alpha--web"
fl_sample 40 60 500
flm monitor > /dev/null 2>&1; flm monitor > /dev/null 2>&1
printf 'repo=%s\ngate=true\n---\nplain\n' "$fr" > "$fm/jobs/alpha/001-hot.job"
flm dispatch > /dev/null 2>&1
check "a hot sample (load 40 on 4 CPUs) writes one HOT line across two passes, with its reason" \
  "[ \"\$(grep -c ' fleet HOT ' '$fl_mlog')\" = 1 ] && grep -q ' fleet HOT load 40 on 4 CPUs, over LOAD_PER_CPU_MAX=2 a CPU: no new job starts, nothing running is stopped' '$fl_mlog' && grep -qx 'hot=yes' '$fm/monitor.state'"
check "while it is hot no new job starts: the pool has a free slot, the job waits in its queue" \
  "[ \"\$(flm _slots alpha)\" = 1 ] && [ -f '$fm/jobs/alpha/001-hot.job' ] && ! grep -q DISPATCH '$fl_mlog'"
check "and the running lane is left alone" "kill -0 $fl_mbusy && [ -f '$fm/run/alpha--web' ]"
check "just fleet shows the machine hot, and why" "says '^Machine: HOT, no new job starts \(read 0m ago\): load 40 on 4 CPUs' flm status"
fl_sample 0.5 60 500; flm monitor > /dev/null 2>&1
check "a calm sample clears it with one COOL line" \
  "[ \"\$(grep -c ' fleet COOL ' '$fl_mlog')\" = 1 ] && grep -q ' fleet COOL load 0.5 on 4 CPUs, memory 60% free, disk 500 GB free: new jobs may start' '$fl_mlog' && grep -qx 'hot=no' '$fm/monitor.state' && says '^Machine: calm \(read 0m ago\): load 0.5 on 4 CPUs, memory 60% free, disk 500 GB free' flm status"
flm dispatch > /dev/null 2>&1
fl_until "grep -q 'DISPATCH alpha' '$fl_mlog'"; flm wait alpha--hot > /dev/null 2>&1
check "and the job waiting in its queue starts on the next pass" "grep -q 'DISPATCH alpha -> repo' '$fl_mlog' && grep -q 'LANE DONE' '$fl/mlogs/alpha--hot.log'"
fl_sample 0.5 60 20; flm monitor > /dev/null 2>&1; flm monitor > /dev/null 2>&1
check "a disk under DISK_MIN_GB is hot too, with one DISK-LOW line in 30 minutes" \
  "[ \"\$(grep -c 'DISK-LOW: 20 GB free, under DISK_MIN_GB=50: no new job' '$fl_mlog')\" = 1 ] && [ \"\$(grep -c ' fleet HOT disk 20 GB free, under DISK_MIN_GB=50' '$fl_mlog')\" = 1 ]"
fl_sample 0.5 5 500; flm monitor > /dev/null 2>&1
check "low memory is hot, and a new reason while hot writes no second HOT line" \
  "grep -qx 'reason=memory 5% free (800 MB), under MEM_MIN_PCT=10' '$fm/monitor.state' && [ \"\$(grep -c ' fleet HOT ' '$fl_mlog')\" = 2 ]"
rm -f "$fm/monitor.state"; fl_sample 40 60 500
printf 'repo=%s\ngate=true\n---\nplain\n' "$fr" > "$fm/jobs/alpha/002-nomon.job"
flm dispatch > /dev/null 2>&1
check "without the monitor's timer the dispatcher reads the machine itself, and a hot one starts nothing" \
  "grep -qx 'hot=yes' '$fm/monitor.state' && [ -f '$fm/jobs/alpha/002-nomon.job' ] && [ \"\$(grep -c 'DISPATCH alpha' '$fl_mlog')\" = 1 ]"
rm -f "$fl/sample" "$fm/jobs/alpha/002-nomon.job"; flm monitor > /dev/null 2>&1

# The event watcher: it follows fleet.log from where it started and wakes on an event word at
# its place in the line, never on an older line, a word elsewhere or an informational event.
fl_ev() { printf '%s %s %s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" "$2" >> "$fl_mlog"; }
fl_ev alpha--old "READY: branch delegate/w-alpha--old kept for a pull request"
flm watch > "$fl/watch.out" 2> "$fl/watch.err" & fl_wp=$!
fl_until "grep -q 'from byte' '$fl/watch.err'"
fl_ev alpha--busy "START (claude, merge): READY STOP LANE DONE QUOTA-HOLD in a title"
fl_ev fleet "QUOTA-OK alpha 2 may start"
fl_ev fleet "HOT load 40 on 4 CPUs, over LOAD_PER_CPU_MAX=2 a CPU: no new job starts, nothing running is stopped"
fl_ev fleet "COOL load 0.5 on 4 CPUs, memory 60% free, disk 500 GB free: new jobs may start"
sleep 1
check "the watcher ignores READY in an older line, the same words in a non-event position, QUOTA-OK, HOT and COOL" \
  "kill -0 $fl_wp && [ ! -s '$fl/watch.out' ]"
fl_ev alpha--new "READY: branch delegate/w-alpha--new kept for a pull request"
check "and exits on a READY line appended after it started, with that line as its output" \
  "fl_until '! kill -0 $fl_wp 2>/dev/null' && [ \"\$(wc -l < '$fl/watch.out' | tr -d ' ')\" = 1 ] && grep -q ' alpha--new READY: branch delegate/w-alpha--new kept' '$fl/watch.out'"
suite_stop "$fl_wp"
flm watch > "$fl/watch.out" 2> "$fl/watch.err" & fl_wp=$!
fl_until "grep -q 'from byte' '$fl/watch.err'"
printf '%s alpha--half LANE' "$(date '+%Y-%m-%d %H:%M')" >> "$fl_mlog"; sleep 1; printf ' DONE\n' >> "$fl_mlog"
check "a line written in two parts is read whole: LANE DONE wakes it once the line ends" \
  "fl_until '! kill -0 $fl_wp 2>/dev/null' && grep -q ' alpha--half LANE DONE$' '$fl/watch.out'"
suite_stop "$fl_wp"
printf '%s\n' '2030-01-01 00:00 alpha--a STOP: gate red' '2030-01-01 00:00 alpha--a READY: branch kept' '2030-01-01 00:00 alpha--a LANE DONE' \
  '2030-01-01 00:00 alpha--a PUSH-WARN: just publish failed' '2030-01-01 00:00 fleet QUOTA-STOP alpha x' '2030-01-01 00:00 fleet QUOTA-SPARE alpha x' \
  '2030-01-01 00:00 fleet QUOTA-HOLD alpha x' '2030-01-01 00:00 fleet DISK-LOW: 20 GB free' > "$fl/wake.all"
printf '%s\n' '2030-01-01 00:00 fleet QUOTA-OK alpha 2 may start' '2030-01-01 00:00 fleet HOT load 9' '2030-01-01 00:00 fleet COOL load 1' \
  '2030-01-01 00:00 fleet REFUSED: refill: web is not a focus project' '2030-01-01 00:00 alpha--a LANE START' '2030-01-01 00:00 alpha--a STOPPED-ish' \
  '2030-01-01 00:00 alpha--a ACCEPTED -> main abc1234' '2030-01-01 00:00 fleet QUOTA-UNREAD alpha x' > "$fl/wake.none"
fl_wake_each() { local l; while IFS= read -r l; do printf '%s\n' "$l" > "$fl/wake.one"; [ "$(flm _wake "$fl/wake.one")" = "$l" ] || return 1; done < "$fl/wake.all"; }
check "each of STOP, READY, LANE DONE, PUSH-WARN, QUOTA-STOP, QUOTA-SPARE, QUOTA-HOLD and DISK-LOW wakes it" "fl_wake_each"
check "and none of QUOTA-OK, HOT, COOL, a refused refill, ACCEPTED or QUOTA-UNREAD does" "[ -z \"\$(flm _wake '$fl/wake.none')\" ]"
env FLEET_CONF="$fl/mon.conf" FLEET_HOME="$fm" FLEET_WATCH_POLL_SEC=0.2 just -f "$root/Justfile" fleet-watch > "$fl/watch.out" 2> "$fl/watch.err" & fl_wp=$!
# just starts slower than a bare bash on a loaded runner. Wait for the watcher to say where it
# started (a line appended before that is an older line and never wakes it), then for the wake
# itself, each up to 60 s; a failure shows what the watcher said and the end of the log.
fl_until "grep -q 'from byte' '$fl/watch.err'" 600
fl_ev alpha--red "STOP: gate red on delegate/w-alpha--red (see alpha--red.gate)"
check "just fleet-watch runs the watcher: a STOP line wakes it" \
  "{ grep -q 'from byte' '$fl/watch.err' && fl_until '! kill -0 $fl_wp 2>/dev/null && grep -q \" alpha--red STOP: gate red on delegate/w-alpha--red\" \"$fl/watch.out\"' 600; } || { echo 'watcher out:'; cat '$fl/watch.out'; echo 'watcher err:'; cat '$fl/watch.err'; echo 'log end:'; tail -5 '$fl_mlog'; false; }"
suite_stop "$fl_wp"

# Mobile devices: the last running job on a repository in MOBILE_REPOS runs the shutdown
# command, never while another mobile job runs; a lane on another repository does not count.
cat "$fl/mon.conf" > "$fl/mob.conf"
printf 'MOBILE_REPOS="%s"\nDEVICES_OFF_CMD="echo off >> %s"\n' "$(basename "$fr")" "'$fl/devoff.log'" >> "$fl/mob.conf"
flb() { local c=$1 o=$2; shift 2; env FLEET_OS="$o" FLEET_HOME="$fm" FLEET_CONF="$fl/$c" FLEET_DELEGATE="$fl/delegate" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
: > "$fl/devoff.log"
bash -c 'sleep 60; :' fleet.sh lane > /dev/null 2>&1 & fl_mob2=$!
printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$fl_mob2" "$fr" "$(date +%s)" > "$fm/run/alpha--mob2"
flb mob.conf "" lane "$(fl_job mob1 true "plain")" > /dev/null 2>&1
check "a mobile job that ends while another mobile job runs shuts nothing down" \
  "grep -q 'LANE DONE' '$fl/mlogs/alpha--mob1.log' && [ ! -s '$fl/devoff.log' ] && ! grep -q DEVICES-OFF '$fl/mlogs/alpha--mob1.log'"
suite_stop "$fl_mob2"; rm -f "$fm/run/alpha--mob2"
flb mob.conf "" lane "$(fl_job mob3 true "plain")" > /dev/null 2>&1
check "the last mobile job to end runs the shutdown command once, while a lane on another repository still runs" \
  "kill -0 $fl_mbusy && [ \"\$(cat '$fl/devoff.log')\" = off ] && grep -q 'DEVICES-OFF: the last mobile job ended; DEVICES_OFF_CMD ran (exit 0)' '$fl/mlogs/alpha--mob3.log'"
grep -v '^DEVICES_OFF_CMD=' "$fl/mob.conf" > "$fl/mobd.conf"
: > "$fl/sims.off"; : > "$fl/emus.off"; echo emulator-5560 > "$fl/emus"
flb mobd.conf Darwin lane "$(fl_job mobmac true "plain")" > /dev/null 2>&1
check "by default it runs xcrun simctl shutdown all on macOS and adb emu kill for each running emulator" \
  "[ \"\$(cat '$fl/sims.off')\" = all ] && [ \"\$(cat '$fl/emus.off')\" = emulator-5560 ] && grep -q 'DEVICES-OFF: the last mobile job ended; simulators (simctl shutdown all) emulator-5560' '$fl/mlogs/alpha--mobmac.log'"
: > "$fl/sims.off"; : > "$fl/emus.off"
flb mobd.conf Linux lane "$(fl_job moblinux true "plain")" > /dev/null 2>&1
check "on Linux, and with no emulator running, it calls neither tool's shutdown and says nothing" \
  "grep -q 'LANE DONE' '$fl/mlogs/alpha--moblinux.log' && [ ! -s '$fl/sims.off' ] && [ ! -s '$fl/emus.off' ] && ! grep -q DEVICES-OFF '$fl/mlogs/alpha--moblinux.log'"
suite_stop "$fl_mbusy"; rm -f "$fm/run/alpha--web"

# The scheduler: the timers' files, written into a HOME of the test's own, and loaded only
# into the stand-in launchctl and systemctl.
fl_ih="$fl/state & co"     # a space and an ampersand: the plist must escape them, the unit quote them
fli() { local h=$1 o=$2; shift 2; env -u XDG_CONFIG_HOME HOME="$h" FLEET_OS="$o" FLEET_HOME="$fl_ih" FLEET_CONF="$fl/fleet.conf" FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_files() { (cd "$1" && find . -type f | sort); }
fl_mh="$fl/home-mac"; fl_pl="$fl_mh/Library/LaunchAgents/ai-backbone.fleet.dispatch.plist"; fl_gp="$fl_mh/Library/LaunchAgents/ai-backbone.fleet.govern.plist"
fl_mp="$fl_mh/Library/LaunchAgents/ai-backbone.fleet.monitor.plist"
mkdir -p "$fl_mh/Library/LaunchAgents"; echo keep > "$fl_mh/Library/LaunchAgents/com.example.other.plist"
fli "$fl_mh" Darwin install > "$fl/inst-mac.out" 2>&1
check "fleet-install on macOS writes three launchd agents, the dispatcher's, the quota governor's and the system monitor's, and prints what it wrote and where" \
  "[ \"\$(fl_files '$fl_mh')\" = \"\$(printf './Library/LaunchAgents/ai-backbone.fleet.dispatch.plist\n./Library/LaunchAgents/ai-backbone.fleet.govern.plist\n./Library/LaunchAgents/ai-backbone.fleet.monitor.plist\n./Library/LaunchAgents/com.example.other.plist')\" ] && grep -qF '$fl_pl (new)' '$fl/inst-mac.out' && grep -qF '$fl_gp (new)' '$fl/inst-mac.out' && grep -qF '$fl_mp (new)' '$fl/inst-mac.out' && grep -qF '$fl/logs/timer-<name>.log' '$fl/inst-mac.out' && grep -qF '$fl/logs/fleet.log' '$fl/inst-mac.out'"
check "the agent runs the installed copy's dispatch every 60 seconds, its lanes outliving the pass, its output in the fleet's logs" \
  "grep -qF '<key>StartInterval</key><integer>60</integer>' '$fl_pl' && grep -qF '<key>AbandonProcessGroup</key><true/>' '$fl_pl' && grep -qF '<string>/bin/bash</string><string>$fl/state &amp; co/bin/fleet.sh</string><string>dispatch</string>' '$fl_pl' && grep -qF '<key>StandardErrorPath</key><string>$fl/logs/timer-dispatch.log</string>' '$fl_pl' && grep -qF '<key>FLEET_CONF</key><string>$fl/fleet.conf</string>' '$fl_pl' && grep -qF '<key>FLEET_SRC</key><string>$fleet_sh</string>' '$fl_pl' && cmp -s '$fl_ih/bin/fleet.sh' '$fleet_sh'"
check "the governor's agent runs the installed copy's govern every 300 seconds, its output beside the dispatcher's" \
  "grep -qF '<key>Label</key><string>ai-backbone.fleet.govern</string>' '$fl_gp' && grep -qF '<key>StartInterval</key><integer>300</integer>' '$fl_gp' && grep -qF '<string>/bin/bash</string><string>$fl/state &amp; co/bin/fleet.sh</string><string>govern</string>' '$fl_gp' && grep -qF '<key>StandardErrorPath</key><string>$fl/logs/timer-govern.log</string>' '$fl_gp' && grep -qF '<key>FLEET_CONF</key><string>$fl/fleet.conf</string>' '$fl_gp'"
check "the monitor's agent runs the installed copy's monitor every 60 seconds, its output beside the others'" \
  "grep -qF '<key>Label</key><string>ai-backbone.fleet.monitor</string>' '$fl_mp' && grep -qF '<key>StartInterval</key><integer>60</integer>' '$fl_mp' && grep -qF '<string>/bin/bash</string><string>$fl/state &amp; co/bin/fleet.sh</string><string>monitor</string>' '$fl_mp' && grep -qF '<key>AbandonProcessGroup</key><true/>' '$fl_mp' && grep -qF '<key>StandardErrorPath</key><string>$fl/logs/timer-monitor.log</string>' '$fl_mp' && grep -qF '<key>FLEET_CONF</key><string>$fl/fleet.conf</string>' '$fl_mp'"
# plutil is macOS's own; where it is missing (Linux) Python's plistlib parses the same files.
if command -v plutil > /dev/null 2>&1; then
  check "and plutil reads all three as valid property lists" "plutil -lint '$fl_pl' > /dev/null && plutil -lint '$fl_gp' > /dev/null && plutil -lint '$fl_mp' > /dev/null"
else
  check "and Python's plistlib reads all three as valid property lists (no plutil on this system)" \
    "'$py' -I -c \"import plistlib,sys; [plistlib.load(open(f, 'rb')) for f in sys.argv[1:]]\" '$fl_pl' '$fl_gp' '$fl_mp'"
fi
check "the dispatcher's agent fires at most 120 seconds apart, the value read from the plist install wrote" \
  "fl_le120 \"\$(sed -n 's#.*<key>StartInterval</key><integer>\([0-9]*\)</integer>.*#\1#p' '$fl_pl')\""
check "all three are loaded into this user's launchd domain" "grep -qxF \"bootstrap gui/\$(id -u) $fl_pl\" '$fl/launchctl.log' && grep -qxF \"bootstrap gui/\$(id -u) $fl_gp\" '$fl/launchctl.log' && grep -qxF \"bootstrap gui/\$(id -u) $fl_mp\" '$fl/launchctl.log'"
fli "$fl_mh" Darwin install > "$fl/inst-mac2.out" 2>&1
check "installing again changes nothing and loads nothing twice" \
  "grep -qF '$fl_pl (unchanged)' '$fl/inst-mac2.out' && grep -qF '$fl_gp (unchanged)' '$fl/inst-mac2.out' && grep -qF '$fl_mp (unchanged)' '$fl/inst-mac2.out' && [ \"\$(grep -c '^bootstrap' '$fl/launchctl.log')\" = 3 ] && [ \"\$(fl_files '$fl_mh' | wc -l | tr -d ' ')\" = 4 ]"
check "install's record lists the three agents" "[ \"\$(cat '$fl_ih/timers.installed')\" = \"\$(printf '%s\n%s\n%s' '$fl_pl' '$fl_gp' '$fl_mp')\" ]"
fli "$fl_mh" Darwin uninstall > "$fl/uninst-mac.out" 2>&1
check "fleet-uninstall unloads the three agents and removes exactly what install wrote, nothing beside it" \
  "grep -qxF \"bootout gui/\$(id -u)/ai-backbone.fleet.dispatch\" '$fl/launchctl.log' && grep -qxF \"bootout gui/\$(id -u)/ai-backbone.fleet.govern\" '$fl/launchctl.log' && grep -qxF \"bootout gui/\$(id -u)/ai-backbone.fleet.monitor\" '$fl/launchctl.log' && [ \"\$(fl_files '$fl_mh')\" = ./Library/LaunchAgents/com.example.other.plist ] && grep -qF 'removed $fl_pl' '$fl/uninst-mac.out' && grep -qF 'removed $fl_gp' '$fl/uninst-mac.out' && grep -qF 'removed $fl_mp' '$fl/uninst-mac.out' && [ ! -e '$fl_ih/timers.installed' ]"
check "and uninstalling again says nothing is installed" "says 'nothing to remove' fli '$fl_mh' Darwin uninstall"

fl_lh="$fl/home-linux"; fl_ud="$fl_lh/.config/systemd/user"
fl_sv="$fl_ud/ai-backbone-fleet-dispatch.service"; fl_tm="$fl_ud/ai-backbone-fleet-dispatch.timer"
fl_gsv="$fl_ud/ai-backbone-fleet-govern.service"; fl_gtm="$fl_ud/ai-backbone-fleet-govern.timer"
fl_msv="$fl_ud/ai-backbone-fleet-monitor.service"; fl_mtm="$fl_ud/ai-backbone-fleet-monitor.timer"
mkdir -p "$fl_ud"; echo keep > "$fl_ud/other.service"
fli "$fl_lh" Linux install > "$fl/inst-linux.out" 2>&1
check "fleet-install on Linux writes the dispatcher's, the governor's and the monitor's user services and timers, and prints them" \
  "[ \"\$(fl_files '$fl_lh')\" = \"\$(printf './.config/systemd/user/ai-backbone-fleet-dispatch.service\n./.config/systemd/user/ai-backbone-fleet-dispatch.timer\n./.config/systemd/user/ai-backbone-fleet-govern.service\n./.config/systemd/user/ai-backbone-fleet-govern.timer\n./.config/systemd/user/ai-backbone-fleet-monitor.service\n./.config/systemd/user/ai-backbone-fleet-monitor.timer\n./.config/systemd/user/other.service')\" ] && grep -qF '$fl_sv (new) and $fl_tm (new)' '$fl/inst-linux.out' && grep -qF '$fl_gsv (new) and $fl_gtm (new)' '$fl/inst-linux.out' && grep -qF '$fl_msv (new) and $fl_mtm (new)' '$fl/inst-linux.out' && grep -qF '$fl/logs/fleet.log' '$fl/inst-linux.out'"
check "the service runs the installed copy's dispatch once, leaves its lanes running, and appends to the fleet's logs" \
  "grep -qx 'Type=oneshot' '$fl_sv' && grep -qx 'KillMode=process' '$fl_sv' && grep -qxF 'ExecStart=/bin/bash \"$fl/state & co/bin/fleet.sh\" dispatch' '$fl_sv' && grep -qxF 'StandardOutput=append:$fl/logs/timer-dispatch.log' '$fl_sv' && grep -qxF 'Environment=\"FLEET_CONF=$fl/fleet.conf\"' '$fl_sv'"
check "the timer starts it every 60 seconds and is wanted by timers.target" \
  "grep -qx 'OnUnitActiveSec=60' '$fl_tm' && grep -qx 'OnActiveSec=60' '$fl_tm' && grep -qx 'WantedBy=timers.target' '$fl_tm'"
check "the governor's service runs the installed copy's govern once, and its timer every 300 seconds" \
  "grep -qx 'Type=oneshot' '$fl_gsv' && grep -qxF 'ExecStart=/bin/bash \"$fl/state & co/bin/fleet.sh\" govern' '$fl_gsv' && grep -qxF 'StandardOutput=append:$fl/logs/timer-govern.log' '$fl_gsv' && grep -qx 'OnUnitActiveSec=300' '$fl_gtm' && grep -qx 'OnActiveSec=300' '$fl_gtm' && grep -qx 'WantedBy=timers.target' '$fl_gtm'"
check "the monitor's service runs the installed copy's monitor once, leaves nothing behind it, and its timer runs it every 60 seconds" \
  "grep -qx 'Type=oneshot' '$fl_msv' && grep -qx 'KillMode=process' '$fl_msv' && grep -qxF 'ExecStart=/bin/bash \"$fl/state & co/bin/fleet.sh\" monitor' '$fl_msv' && grep -qxF 'StandardOutput=append:$fl/logs/timer-monitor.log' '$fl_msv' && grep -qxF 'Environment=\"FLEET_CONF=$fl/fleet.conf\"' '$fl_msv' && grep -qx 'OnUnitActiveSec=60' '$fl_mtm' && grep -qx 'OnActiveSec=60' '$fl_mtm' && grep -qx 'WantedBy=timers.target' '$fl_mtm'"
check "systemd reloads its units and enables the three timers, as this user" \
  "grep -qx -- '--user daemon-reload' '$fl/systemctl.log' && grep -qx -- '--user enable --now ai-backbone-fleet-dispatch.timer' '$fl/systemctl.log' && grep -qx -- '--user enable --now ai-backbone-fleet-govern.timer' '$fl/systemctl.log' && grep -qx -- '--user enable --now ai-backbone-fleet-monitor.timer' '$fl/systemctl.log'"
check "the dispatcher's timer first fires at most 120 seconds after it is enabled and then at most 120 apart, the values read from the timer install wrote" \
  "fl_le120 \"\$(sed -n 's/^OnActiveSec=//p' '$fl_tm')\" && fl_le120 \"\$(sed -n 's/^OnUnitActiveSec=//p' '$fl_tm')\""
# The dispatcher's service run as systemd runs it: its Environment= lines and its ExecStart,
# with only the stand-in worker added. A job dropped in the queue is started, gated and merged.
fl_unit_run() {  # service file
  ( set -f; IFS=$'\n'
    env $(sed -n 's/^Environment="\(.*\)"$/\1/p' "$1" | sed 's/%%/%/g') FLEET_DELEGATE="$fl/delegate" FL="$fl" \
      /bin/bash "$(sed -n 's/^ExecStart=\/bin\/bash "\(.*\)" [a-z]*$/\1/p' "$1")" "$(sed -n 's/^ExecStart=.*" \([a-z]*\)$/\1/p' "$1")" )
}
mkdir -p "$fl_ih/jobs/alpha"
printf 'repo=%s\ngate=%s\n---\n%s\n' "$fr" "ls work-timerjob.txt" "Title: timer job" > "$fl_ih/jobs/alpha/003-timerjob.job"
fl_unit_run "$fl_sv" > /dev/null 2>&1
env FLEET_HOME="$fl_ih" FLEET_WAIT_POLL_SEC=0.2 bash "$fleet_sh" wait alpha--timerjob > /dev/null 2>&1
check "a job file dropped in the queue is started by the pass the dispatcher's timer runs, gated and merged to main" \
  "[ ! -e '$fl_ih/jobs/alpha/003-timerjob.job' ] && [ -f \"$fl_ih/jobs/started/\$(date +%F)/alpha--timerjob.job\" ] && grep -q 'alpha--timerjob DISPATCH alpha' '$fl/logs/fleet.log' && fl_has timerjob 'ACCEPTED -> main' && fl_has timerjob 'LANE DONE' && git -C '$fr' cat-file -e main:work-timerjob.txt"
fli "$fl_lh" Linux install > "$fl/inst-linux2.out" 2>&1
check "installing again rewrites nothing" "grep -qF '(unchanged) and $fl_tm (unchanged)' '$fl/inst-linux2.out' && grep -qF '(unchanged) and $fl_gtm (unchanged)' '$fl/inst-linux2.out' && grep -qF '(unchanged) and $fl_mtm (unchanged)' '$fl/inst-linux2.out' && [ \"\$(fl_files '$fl_lh' | wc -l | tr -d ' ')\" = 7 ]"
fli "$fl_lh" Linux uninstall > "$fl/uninst-linux.out" 2>&1
check "fleet-uninstall disables the three timers and removes the six files install wrote, nothing beside them" \
  "grep -qx -- '--user disable --now ai-backbone-fleet-dispatch.timer' '$fl/systemctl.log' && grep -qx -- '--user disable --now ai-backbone-fleet-govern.timer' '$fl/systemctl.log' && grep -qx -- '--user disable --now ai-backbone-fleet-monitor.timer' '$fl/systemctl.log' && [ \"\$(fl_files '$fl_lh')\" = ./.config/systemd/user/other.service ] && [ \"\$(grep -c '^removed' '$fl/uninst-linux.out')\" = 6 ]"
check "and uninstalling again says nothing is installed" "says 'nothing to remove' fli '$fl_lh' Linux uninstall"
check "a system with neither scheduler is refused with a line saying why" "! fli '$fl_lh' Plan9 install > /dev/null 2>&1 && says 'Plan9 has no scheduler the fleet knows' fli '$fl_lh' Plan9 install"
fl_wh="$fl/home-windows"; fl_td="$fl_ih/timers"; mkdir -p "$fl_wh"
fl_ws="$fl_td/ai-backbone-fleet-dispatch.sh"; fl_wx="$fl_td/ai-backbone-fleet-dispatch.xml"
fl_gx="$fl_td/ai-backbone-fleet-govern.xml"; fl_ms="$fl_td/ai-backbone-fleet-monitor.sh"
fli "$fl_wh" MINGW64_NT-10.0 install > "$fl/inst-win.out" 2>&1; fl_wrc=$?
check "fleet-install on Git Bash writes a script and a task definition per timer in the fleet's state, nothing in HOME, and prints them" \
  "[ $fl_wrc = 0 ] && [ \"\$(fl_files '$fl_td')\" = \"\$(printf './ai-backbone-fleet-dispatch.sh\n./ai-backbone-fleet-dispatch.xml\n./ai-backbone-fleet-govern.sh\n./ai-backbone-fleet-govern.xml\n./ai-backbone-fleet-monitor.sh\n./ai-backbone-fleet-monitor.xml')\" ] && [ -z \"\$(fl_files '$fl_wh')\" ] && grep -qF 'task ai-backbone-fleet-dispatch, $fl_ws (new) and $fl_wx (new)' '$fl/inst-win.out' && grep -qF '$fl/logs/fleet.log' '$fl/inst-win.out'"
check "the script sets the fleet's config and runs the installed copy's dispatch, its output appended to the fleet's logs" \
  "grep -qxF \"export FLEET_CONF='$fl/fleet.conf'\" '$fl_ws' && grep -qxF \"exec /bin/bash '$fl/state & co/bin/fleet.sh' dispatch >> '$fl/logs/timer-dispatch.log' 2>&1\" '$fl_ws'"
check "the task runs the script with no window every 60 seconds, on battery too, a pass never skipped while lanes run; the governor's every 300" \
  "grep -qF '<Interval>PT60S</Interval>' '$fl_wx' && grep -qF '<Interval>PT300S</Interval>' '$fl_gx' && grep -qF '<MultipleInstancesPolicy>Parallel</MultipleInstancesPolicy>' '$fl_wx' && grep -qF '<DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>' '$fl_wx' && grep -qF '<Command>conhost.exe</Command><Arguments>--headless' '$fl_wx' && grep -qF 'state &amp; co' '$fl_wx' && grep -qF 'ai-backbone-fleet-dispatch.sh\"</Arguments>' '$fl_wx' && fl_le120 \"\$(sed -n 's#.*<Interval>PT\([0-9]*\)S</Interval>.*#\1#p' '$fl_wx')\""
check "Task Scheduler gets the three tasks, each definition as UTF-16 that reads back as the file kept, and no copy is left" \
  "( for n in dispatch govern monitor; do grep -qx \"/Create /TN ai-backbone-fleet-\$n /XML .* /F\" '$fl/schtasks.log' && iconv -f UTF-16 -t UTF-8 \"$fl/schtasks-ai-backbone-fleet-\$n.xml\" | cmp -s - \"$fl_td/ai-backbone-fleet-\$n.xml\" || exit 1; done ) && ! ls '$fl_td' | grep -q utf16"
check "and Python reads each kept definition as XML" "'$py' -I -c \"import sys, xml.dom.minidom as m; [m.parseString(open(f, encoding='utf-8').read().replace('encoding=\\\"UTF-16\\\"', '')) for f in sys.argv[1:]]\" '$fl_wx' '$fl_gx'"
env FLEET_OS=MINGW64_NT-10.0 bash "$fl_ms" > /dev/null 2>&1; fl_wmrc=$?
check "the monitor's script, run as Task Scheduler runs it, ends cleanly and logs where install said" "[ $fl_wmrc = 0 ] && [ -f '$fl/logs/timer-monitor.log' ]"
fli "$fl_wh" MINGW64_NT-10.0 install > "$fl/inst-win2.out" 2>&1
check "installing again rewrites nothing and creates no task twice" "[ \"\$(grep -c '(unchanged) and' '$fl/inst-win2.out')\" = 3 ] && [ \"\$(grep -c '^/Create' '$fl/schtasks.log')\" = 3 ]"
fli "$fl_wh" MINGW64_NT-10.0 uninstall > "$fl/uninst-win.out" 2>&1
check "fleet-uninstall deletes the three tasks and removes the six files install wrote and the folder it made" \
  "( for n in dispatch govern monitor; do grep -qx \"/Delete /TN ai-backbone-fleet-\$n /F\" '$fl/schtasks.log' || exit 1; done ) && [ ! -s '$fl/schtasks.loaded' ] && [ ! -e '$fl_td' ] && [ \"\$(grep -c '^removed' '$fl/uninst-win.out')\" = 6 ] && [ ! -e '$fl_ih/timers.installed' ]"
check "and uninstalling again says nothing is installed" "says 'nothing to remove' fli '$fl_wh' MINGW64_NT-10.0 uninstall"

# The project's own watchers (issue #66): a timer each, on every system; their lines in fleet.log.
fl_wt="$fl/watchers"; mkdir -p "$fl_wt/p"; fl_wc="$fl_wt/p/fleet.conf"; fl_wl="$fl_wt/logs/fleet.log"
fl_wconf() { printf 'POOLS=""\nLOG_DIR="%s"\nWATCHERS="\n%s\n"\n' "$fl_wt/logs" "$1" > "$fl_wc"; }
flw() { env -u XDG_CONFIG_HOME HOME="$fl_wt/home" FLEET_OS="${fl_wos:-Linux}" FLEET_HOME="$fl_wt/state" FLEET_CONF="$fl_wc" FLEET_QUIET=1 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fleet_sh" "$@"; }
fl_wconf "news 1800 cat news
# a comment
broken 60 exit 3"
for fl_wos in Darwin Linux MINGW64_NT-10.0; do
  case "$fl_wos" in
    Darwin) fl_wf="$fl_wt/home/Library/LaunchAgents/ai-backbone.fleet.watch-news.plist"; fl_wi='<integer>1800</integer>' ;;
    Linux) fl_wf="$fl_wt/home/.config/systemd/user/ai-backbone-fleet-watch-news.timer"; fl_wi=OnUnitActiveSec=1800 ;;
    *) fl_wf="$fl_wt/state/timers/ai-backbone-fleet-watch-news.xml"; fl_wi='<Interval>PT1800S</Interval>' ;;
  esac
  fl_wconf "news 1800 cat news
# a comment
broken 60 exit 3"
  flw install > "$fl_wt/install.out" 2>&1
  check "fleet-install on $fl_wos gives a project's watcher a timer with its own interval" "grep -qF '$fl_wi' '$fl_wf' && grep -qF watch-broken '$fl_wt/state/timers.installed'"
  fl_wconf "news 1800 cat news"
  flw install > "$fl_wt/install.out" 2>&1
  check "and on $fl_wos a watcher taken out of the config loses its timer, the other keeps its own" \
    "grep -q '^removed .*watch-broken' '$fl_wt/install.out' && ! grep -q watch-broken '$fl_wt/state/timers.installed' && [ -f '$fl_wf' ]"
  flw uninstall > /dev/null 2>&1
done
fl_wos=Linux
fl_wconf "news 1800 cat news
broken 60 exit 3"
: > "$fl_wt/p/news"; flw watch:news
check "a watcher that prints nothing writes nothing" "[ ! -s '$fl_wl' ]"
flw watch > "$fl_wt/woke" 2> /dev/null & fl_wp=$!; sleep 1
printf 'waits | a/b#1 | $(x) "q"\nnews | a/b#2\n' > "$fl_wt/p/news"; flw watch:news
check "each line it prints is a WATCH line in fleet.log, as printed, and wakes fleet-watch" \
  "[ \"\$(cut -c18- '$fl_wl')\" = \"\$(sed 's/^/news WATCH /' '$fl_wt/p/news')\" ] && fl_until '! kill -0 $fl_wp 2>/dev/null' && grep -q 'news WATCH waits' '$fl_wt/woke'"
suite_stop "$fl_wp"
flw watch:broken; flw watch:broken
check "a watcher that starts to fail says so once, and the status page shows its exit code" \
  "[ \"\$(grep -c 'broken WATCH failed (exit 3)' '$fl_wl')\" = 1 ] && says 'broken  *every 60 s: ran 0m ago, exit 3' flw status"
touch -t 202001010000 "$fl_wt/state/watchers/news"
check "and a watcher whose timer stopped is shown LATE" "says 'news .*, LATE' flw status"
for fl_wb in "Bad 60 true" "fast 5 true" "empty 60" "twice 60 true
twice 90 true"; do
  fl_wconf "$fl_wb"
  rm -f "$fl_wt/state/timers.installed"
  flw install > "$fl_wt/install.out" 2>&1; fl_wrc=$?
  fl_wb=$(printf '%s' "$fl_wb" | tail -n 1)
  check "fleet-install refuses the watcher line '$fl_wb' and says why" "[ $fl_wrc != 0 ] && grep '^WATCHERS: ' '$fl_wt/install.out' || { cat '$fl_wt/install.out'; false; }"
  check "and writes no timer for '$fl_wb'" "[ ! -e '$fl_wt/state/timers.installed' ]"
done

# A timer runs the installed copy; after a backbone update its pass installs the project's.
# k23: Claude Code sets MSYS_NO_PATHCONV=1, so a bare /c/... would reach the native just
# unconverted (os error 267). native_path, taken out of fleet.sh, must answer a folder and a
# file of it as drive paths where bash has pwd -W (Git Bash), and unchanged elsewhere.
eval "$(sed -n '/^native_path() {/,/^}/p' "$fleet_sh")"
fl_nd=$(native_path "$fl"); fl_nf=$(native_path "$fl/fleet.conf"); fl_want=$(cd "$fl" && { pwd -W 2>/dev/null || pwd; })
check "native_path gives a folder and a file of it the path a native program opens (pwd -W)" \
  "[ '$fl_nd' = '$fl_want' ] && [ '$fl_nf' = '$fl_want/fleet.conf' ] && [ \"\$(native_path '$fl/no-such-folder/x')\" = '$fl/no-such-folder/x' ]"
check "no just call in fleet.sh gets a folder or justfile that did not pass native_path" "! grep -nE -e 'just --justfile \"\\\$core\"' -e '--working-directory \"\\\$[a-z0-9]+\"' '$fleet_sh'"

mkdir -p "$fl/upd/bin"; printf '# an older copy\n' | cat "$fleet_sh" - > "$fl/upd/bin/fleet.sh"
env FLEET_HOME="$fl/upd" FLEET_CONF="$fl/fleet.conf" FLEET_SRC="$fleet_sh" FLEET_QUIET=1 FL="$fl" PATH="$fl/devbin:$PATH" bash "$fl/upd/bin/fleet.sh" dispatch > /dev/null 2>&1
check "a timer's pass brings the copy the lanes run up to date with the project's" "cmp -s '$fl/upd/bin/fleet.sh' '$fleet_sh'"

# A gate that builds through sccache (2026-11-28): before each gate the lane checks the server
# it will use and restarts a broken one through _sccache-stable. A fake sccache first on PATH, as
# in the n-31cb42 section: its "server" is a loopback listener of its own, started with the
# TMPDIR the fake was called with, so the lane reads a real process's port and environment.
# Nothing here reaches a real sccache or this machine's server.
fsc="$fl/scc"; mkdir -p "$fsc/bin" "$fsc/home" "$fsc/cargo-none" "$fsc/cargo-wrapped" "$fsc/live"
printf '[build]\nrustc-wrapper = "/opt/elsewhere/bin/sccache"\n' > "$fsc/cargo-wrapped/config.toml"
cat > "$fsc/bin/sccache" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s|%s\n' "$*" "${TMPDIR:-}" "${SCCACHE_SERVER_PORT:-}" >> "$FSC/calls"
pidf="$FSC/listener.pid"
up() { [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; }
case "${1:-}" in
  --start-server)
    up && exit 2
    if [ -x "$FSC/scc-server" ]; then "$FSC/scc-server" "$SCCACHE_SERVER_PORT" </dev/null >/dev/null 2>&1 &
    else perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => shift, Proto => "tcp", Listen => 5, ReuseAddr => 1) or exit 1; sleep 300' "$SCCACHE_SERVER_PORT" </dev/null >/dev/null 2>&1 &
    fi
    printf '%s\n' "$!" > "$pidf"
    sleep 0.3 ;;
  --stop-server) if up; then kill "$(cat "$pidf")"; rm -f "$pidf"; fi; : > "$FSC/restarted" ;;
  --show-stats)
    if [ -e "$FSC/hang" ] && [ ! -e "$FSC/restarted" ]; then exec sleep 30; fi
    up || exit 2 ;;
esac
exit 0
EOF
chmod +x "$fsc/bin/sccache"
# The server's process is a tiny listener built here when cc is: macOS ps -E prints no
# environment for Apple's own binaries (measured on 27.2.1 with /usr/bin/perl), and does for
# one built locally, as for Homebrew's or cargo's sccache. Without cc, perl listens and the
# temp-folder checks are skipped.
cat > "$fsc/scc-server.c" <<'EOF'
#include <netinet/in.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
int main(int argc, char **argv) {
  int s = socket(AF_INET, SOCK_STREAM, 0), one = 1;
  struct sockaddr_in a;
  if (s < 0 || argc < 2) return 1;
  setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  memset(&a, 0, sizeof a);
  a.sin_family = AF_INET;
  a.sin_port = htons((unsigned short) atoi(argv[1]));
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (bind(s, (struct sockaddr *) &a, sizeof a) != 0 || listen(s, 5) != 0) return 1;
  sleep(300);
  return 0;
}
EOF
command -v cc > /dev/null 2>&1 && cc -o "$fsc/scc-server" "$fsc/scc-server.c" > /dev/null 2>&1
fsc_port=$(perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => 0, Proto => "tcp", Listen => 1) or exit 1; print $s->sockport')
fsc_stable="$fsc/home/.cache/sccache-tmp"
echo "SCCACHE_CHECK_SEC=1" >> "$fl/fleet.conf"
fsc_stop() { if [ -f "$fsc/listener.pid" ]; then kill "$(cat "$fsc/listener.pid")" 2>/dev/null; rm -f "$fsc/listener.pid"; fi; }
fsc_serve() {  # tmpdir: the fake's server up on the test port, started with that TMPDIR
  fsc_stop; rm -f "$fsc/restarted" "$fsc/hang"; mkdir -p "$1"
  env TMPDIR="$1" SCCACHE_SERVER_PORT="$fsc_port" FSC="$fsc" "$fsc/bin/sccache" --start-server
  rm -f "$fsc/calls"
}
fsc_lane() {  # name wrapper cargo-home: one lane whose gate runs with that RUSTC_WRAPPER (- unset)
  (
    export HOME="$fsc/home" CARGO_HOME="$fsc/$3" SCCACHE_SERVER_PORT="$fsc_port" FSC="$fsc" PATH="$fsc/bin:$PATH"
    unset CARGO_BUILD_RUSTC_WRAPPER SCCACHE_SERVER_UDS
    if [ "$2" = - ]; then unset RUSTC_WRAPPER; else export RUSTC_WRAPPER="$2"; fi
    flt lane "$(fl_job "$1" true "work")"
  ) > /dev/null 2>&1
}
fsc_lines() { grep -c "alpha--$1 SCCACHE-RESTART: " "$fl/logs/fleet.log" 2>/dev/null; }
if [ -x "$fsc/scc-server" ]; then
fsc_serve "$fsc/gone"; rm -rf "$fsc/gone"
fsc_lane sccgone sccache cargo-none
check "a server whose temp folder was removed is restarted once, with the stable folder, and one SCCACHE-RESTART line" \
  "[ \"\$(fsc_lines sccgone)\" = 1 ] && grep -qF 'alpha--sccgone SCCACHE-RESTART: $fsc_port its temp folder $fsc/gone is gone; started again with TMPDIR=~/.cache/sccache-tmp' '$fl/logs/fleet.log' && [ \"\$(grep -c '^--stop-server|' '$fsc/calls')\" = 1 ] && grep -qxF -- '--start-server|$fsc_stable|$fsc_port' '$fsc/calls' && fl_has sccgone 'LANE DONE'"
else
  echo "  skipped: no cc to build the stand-in server, so its temp folder cannot be read the way the lane reads a real one"
fi
fsc_serve "$fsc/live"; : > "$fsc/hang"
fsc_lane scchang sccache cargo-none
check "a server that does not answer --show-stats in time is restarted, with one SCCACHE-RESTART line" \
  "[ \"\$(fsc_lines scchang)\" = 1 ] && grep -qF 'alpha--scchang SCCACHE-RESTART: $fsc_port it did not answer --show-stats within 1 s; started again' '$fl/logs/fleet.log' && grep -qxF -- '--start-server|$fsc_stable|$fsc_port' '$fsc/calls' && fl_has scchang 'LANE DONE'"
fsc_serve "$fsc/live"
fsc_lane sccok sccache cargo-none
check "a healthy server is asked once and left alone, and no line is written" \
  "[ \"\$(fsc_lines sccok)\" = 0 ] && [ \"\$(cat '$fsc/calls')\" = '--show-stats|$fsc_stable|$fsc_port' ] && [ -f '$fsc/listener.pid' ] && fl_has sccok 'LANE DONE'"
fsc_serve "$fsc/live"
fsc_lane scccfg - cargo-wrapped
check "a wrapper named in cargo's config, not the environment, is checked too" \
  "[ \"\$(cat '$fsc/calls')\" = '--show-stats|$fsc_stable|$fsc_port' ] && fl_has scccfg 'LANE DONE'"
fsc_serve "$fsc/gone3"; rm -rf "$fsc/gone3"
fsc_lane sccnone - cargo-none
check "a gate with no sccache wrapper calls the fake not at all, and writes no line" \
  "[ ! -e '$fsc/calls' ] && [ \"\$(fsc_lines sccnone)\" = 0 ] && fl_has sccnone 'LANE DONE'"
fsc_stop

# Last, since a killed lane leaves its worktree behind: the holder ends with a lane that was killed.
: > "$fl/awake.log"
flo Darwin lane "$(fl_job awakekill true "HANG")" > /dev/null 2>&1 & fl_lp=$!
fl_until "[ -s '$fl/worker-awakekill.pid' ] && grep -q '^watching' '$fl/awake.log'"
kill -KILL "$(sed -n 's/^pid=//p' "$fl/home/run/alpha--awakekill")" 2>/dev/null; wait "$fl_lp" 2>/dev/null
check "a lane killed outright lets the machine sleep again" "fl_until fl_released && grep -q '^released' '$fl/awake.log'"
suite_stop "$(cat "$fl/worker-awakekill.pid")"
unset FLEET_SAMPLER

# The desk skill (spec 050 task 6): shipped to every project, copied for Claude Code
# only while the project's fleet.conf says DESK=on. A fresh project of its own, so the
# lane runs alone; nothing here starts a fleet or a model.
fl_dp="$fl/desk-proj"
( cd "$root" && just new-project "$fl_dp" ) > /dev/null 2>&1
fl_dsk() { ( cd "$fl_dp" && env FLEET_HOME="$fl/desk-home" "$@" ); }
fl_desk_off() {
  [ -f "$fl_dp/.agents/skills/desk/SKILL.md" ] && [ ! -e "$fl_dp/.claude/skills/desk" ] \
    && ! grep -q '^desk ' "$fl_dp/.claude/skills/.ai-backbone-owned" \
    && ! grep -q 'skills/desk' "$fl_dp/AGENTS.md" && fl_dsk just _rules-check > /dev/null
}
check "a new project carries the desk skill, off: no Claude Code copy, not in the copies' record or the skill list" "fl_desk_off"
fl_dsk env FLEET_EXAMPLE="$root/.ai-backbone/examples/fleet.conf" just fleet init > /dev/null 2>&1
fl_dsk just sync-rules > "$fl/desk-sync0.out" 2>&1
check "the config fleet init writes says DESK=off, and sync-rules leaves the desk out" \
  "grep -qx 'DESK=off' '$fl_dp/.ai-backbone/fleet.conf' && fl_desk_off && ! grep -q 'desk skill on' '$fl/desk-sync0.out'"
perl -pi -e 's/^DESK=off$/DESK=on   # the desk runs this fleet/' "$fl_dp/.ai-backbone/fleet.conf"
check "with DESK=on and no sync yet, the commit check names the missing copy" \
  "! fl_dsk just _rules-check > '$fl/desk-check.out' 2>&1 && grep -q '.claude/skills/desk is out of date' '$fl/desk-check.out'"
fl_dsk just sync-rules > "$fl/desk-sync1.out" 2>&1
check "with DESK=on, sync-rules copies the desk skill for Claude Code, records it and says so" \
  "cmp -s '$fl_dp/.agents/skills/desk/SKILL.md' '$fl_dp/.claude/skills/desk/SKILL.md' && grep -q '^desk ' '$fl_dp/.claude/skills/.ai-backbone-owned' && grep -q 'copied .claude/skills/desk' '$fl/desk-sync1.out' && grep -q 'desk skill on' '$fl/desk-sync1.out' && fl_dsk just _rules-check > /dev/null"
check "the desk skill's front matter names it and says when to load it" \
  "sed -n 1p '$root/.agents/skills/desk/SKILL.md' | grep -qx -- --- && sed -n 2p '$root/.agents/skills/desk/SKILL.md' | grep -qx 'name: desk' && sed -n 3p '$root/.agents/skills/desk/SKILL.md' | grep -q '^description: .*DESK=on'"
# Every recipe the skill names exists in the fresh project, every fleet subcommand in
# fleet.sh, every event word in the fleet's own code: the skill cannot go stale silently.
fl_desk_names() {
  local s="$fl_dp/.agents/skills/desk/SKILL.md" have r n=0 w
  have=" $(fl_dsk just --summary) "
  for r in $(grep -oE '`just [a-z_][a-z0-9_-]*' "$s" | awk '{print $2}' | sort -u); do
    case "$have" in *" $r "*) n=$((n + 1)) ;; *) echo "desk names just $r, which a new project lacks"; return 1 ;; esac
  done
  for r in $(grep -oE '`just fleet [a-z_-]+' "$s" | awk '{print $3}' | sort -u); do
    grep -qE "^  $r\)" "$fleet_sh" || { echo "desk names just fleet $r, which fleet.sh does not take"; return 1; }
  done
  for w in $(grep -oE '\*\*[A-Z][A-Z -]+\*\*' "$s" | tr -d '*' | tr ' ' '_' | sort -u); do
    grep -qF "${w//_/ }" "$fleet_sh" || { echo "desk names the event ${w//_/ }, which fleet.sh never writes"; return 1; }
  done
  [ "$n" -ge 5 ]
}
check "every just recipe, fleet subcommand and event word the desk skill names exists" "fl_desk_names"
perl -pi -e 's/^DESK=on .*$/DESK=off/' "$fl_dp/.ai-backbone/fleet.conf"
fl_dsk just sync-rules > "$fl/desk-sync2.out" 2>&1
check "turned off again, sync-rules removes the copy it made and its record" \
  "grep -q 'removed .claude/skills/desk' '$fl/desk-sync2.out' && fl_desk_off"
if [ -n "$fl_rw_had" ]; then export RUSTC_WRAPPER="$fl_rw"; else unset RUSTC_WRAPPER; fi
