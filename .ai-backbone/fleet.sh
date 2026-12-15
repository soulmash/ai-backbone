#!/usr/bin/env bash
# The fleet (spec 050): many `just delegate` jobs from a queue, one machine.
#
#   fleet.sh status                  one page: running jobs, quota, queues, today's events (`just fleet`)
#   fleet.sh panel [--json]          the maintainer's one screen, in brain_lang (`just panel`; no config: the fleet's part left out)
#   fleet.sh init                    write the config from the example (FLEET_EXAMPLE)
#   fleet.sh dispatch                one pass: start queued jobs while their pool has free slots
#   fleet.sh govern                  one pass of the quota governor: read each pool's usage, write its allowance
#   fleet.sh monitor                 one pass of the system monitor: load, memory and disk; hot holds new starts
#   fleet.sh watch                   wait for the next event a managing session must see, print it, exit
#   fleet.sh refill <pool>           one refill: when the pool's queue is low, a planner writes new jobs
#                                    (the dispatcher starts it in the background; REFILL=on in the config)
#   fleet.sh lane <started job>      run one job in its own worktree (the dispatcher starts it)
#   fleet.sh regate <repo> <branch> [gate]   gate a kept branch again and accept it on green
#   fleet.sh wait <job>              return when that job's lane has ended
#   fleet.sh install | uninstall     the timers (the dispatcher and the monitor every minute, the governor every 5)
#                                    (`just fleet-install`: launchd on macOS, systemd user timers on Linux,
#                                    Task Scheduler tasks on Windows)
#
# Config: FLEET_CONF (a shell file the project owns; .ai-backbone/examples/fleet.conf).
# State: FLEET_HOME (default ~/.cache/ai-backbone/fleet): jobs/<pool>/*.job wait there,
# jobs/started/<date>/ holds what was started, run/<job> names each running lane by PID.
# Logs: LOG_DIR (default <project>/brain/logs/fleet): fleet.log, one line per event,
# and <job>.log, .out (the worker) and .gate (the gate) per job.
#
# Rules learned the hard way, each with a self-test check (fleet-test.sh):
#   - an empty gate is refused, by the dispatcher, the lane and regate;
#   - a worktree gets its own copy of node_modules (a clone where the disk can), never a link,
#     and a frozen install in the worktree when its package.json or lockfile is not what the
#     copy was installed from;
#   - an ignored reference checkout a gate reads is linked in, never copied, a gate writes
#     none of it, and one pinned to a commit at another commit refuses the gate (REF-DRIFT);
#   - work a worker did not commit is kept as a WIP commit, never removed with its worktree;
#   - a lane says ACCEPTED only after main really holds the gated commit, else STOP;
#   - a lane writes its log file first: a terminal that is gone costs it nothing;
#   - a lane ends by stopping the CPU-load helpers its job started and the simulators and
#     emulators it booted, by PID, never with a broad pkill;
#   - a wait reads a PID file, never `pgrep -f`, which matches the waiting command itself;
#   - this script reaches the lanes as a new file renamed into place, never rewritten
#     under a bash that is reading it;
#   - a lane takes its own free port for each port variable its project declares, and so
#     does a regate: never another live lane's, never one something listens on;
#   - a running lane holds the machine awake (caffeinate on macOS, systemd-inhibit on Linux);
#   - the quota governor only holds new starts back: it never stops a running job;
#   - a hot machine (the system monitor) only holds new starts back, too;
#   - a start reserves the disk the running lanes' builds will still write (DISK-RESERVE),
#     measured at each lane's end, never guessed;
#   - the event watcher reads the log from the byte it started at and matches the event
#     word at its place in the line, never a word anywhere or a line it saw before;
#   - a refill planner writes only into a staging folder, and every file it wrote is checked
#     like a queued job before it joins the queue; a refused one never does.
# bash 3.2 and BSD tools (macOS) or GNU tools (Linux). Windows only through WSL2 (spec 055):
# the dispatcher and the lanes need it. Git Bash on Windows runs `govern` and `status` by
# hand, the quota reading, and fleet-install / fleet-uninstall with schtasks (spec 061).

FLEET_HOME=${FLEET_HOME:-$HOME/.cache/ai-backbone/fleet}
J=$FLEET_HOME/jobs
SELF=${BASH_SOURCE[0]}
case "$SELF" in /*) ;; *) SELF=$(cd "$(dirname "$SELF")" && pwd -P)/$(basename "$SELF") ;; esac

stamp() { date '+%Y-%m-%d %H:%M'; }
today() { date +%F; }

# ── config ───────────────────────────────────────────────────
load_conf() {
  POOLS="" MAX_PER_REPO=2 SERIAL_REPOS="" SANDBOXED_WORKERS="opencode kimi" DISK_MIN_GB=60
  STAGGER_SEC=120 BUILD_CAP=3 MAIN_BUSY_WAIT_SEC=120 PUSH=off TASK_RULES="" LOG_DIR=""
  LOAD_HELPERS="yes stress stress-ng" LOCK_POLL_SEC=10 EFFORT_CEILING="" SCCACHE_CHECK_SEC=5
  QUOTA_HOLD_SHORT=80 QUOTA_HOLD_LONG=80 QUOTA_STOP=95 QUOTA_RESERVE=15 QUOTA_WEEK_PACE=1.2
  QUOTA_SPARE_MIN=45 QUOTA_JOB_MIN=60 QUOTA_TAIL_MIN=30 QUOTA_RATE_SHORT=0.25 QUOTA_RATE_LONG=0.005
  QUOTA_TIMEOUT_SEC=120 LOAD_PER_CPU_MAX=2 MEM_MIN_PCT=10 MOBILE_REPOS="" DEVICES_OFF_CMD=""
  REFILL=off REFILL_EVERY_MIN=60 REFILL_COUNT=4 REFILL_LOW=1 REFILL_FOCUS="" REFILL_PLANNER=""
  REFILL_PROMPT="" REFILL_MODEL="" REFILL_QUOTA_POOL="" REFILL_TIMEOUT_MIN=20
  PORT_RANGE=20000-29999
  [ -n "${FLEET_CONF:-}" ] && [ -f "$FLEET_CONF" ] || { echo "fleet: no config at ${FLEET_CONF:-(FLEET_CONF unset)}; just fleet init writes one" >&2; exit 1; }
  # shellcheck disable=SC1090
  . "$FLEET_CONF"
  local cdir; cdir=$(cd "$(dirname "$FLEET_CONF")" && pwd -P)
  [ "$(basename "$cdir")" = .ai-backbone ] && cdir=$(dirname "$cdir")
  CONF_ROOT=$cdir
  if [ -z "$LOG_DIR" ]; then
    if [ -d "$CONF_ROOT/brain" ]; then LOG_DIR=$CONF_ROOT/brain/logs/fleet; else LOG_DIR=$FLEET_HOME/logs; fi
  fi
  mkdir -p "$LOG_DIR" "$J/started" "$J/refused" "$FLEET_HOME/run" "$FLEET_HOME/locks" "$FLEET_HOME/gates"
  FLOG=$LOG_DIR/fleet.log
}
pool_var() { local v="$1_$2"; case "$2" in ''|*[!a-z0-9_]*) return 0 ;; esac; printf '%s' "${!v:-}"; }

# ── logging: the file first, the terminal only if it is still there ──
LOG=""
say() {   # a line in this job's log
  local line; line="$(stamp) $*"
  [ -n "$LOG" ] && printf '%s\n' "$line" >> "$LOG"
  # The terminal through cat: bash keeps a line its own printf could not write and
  # flushes it into the next file a builtin writes (measured with a closed pipe).
  [ -n "${FLEET_QUIET:-}" ] || { printf '%s\n' "$line" | cat 2>/dev/null; } || true
}
event() { # a line in this job's log and in fleet.log, which the status page and the watchers read
  say "$*"
  [ -n "${FLOG:-}" ] && printf '%s %s %s\n' "$(stamp)" "${job:-fleet}" "$*" >> "$FLOG"
}

# ── jobs ─────────────────────────────────────────────────────
field() { awk -v k="$2" '/^---[[:space:]]*$/ { exit } index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' "$1"; }
body() { awk 'f { print } /^---[[:space:]]*$/ { f = 1 }' "$1"; }
expand_path() { case "$1" in "~") printf '%s' "$HOME" ;; "~/"*) printf '%s/%s' "$HOME" "${1#\~/}" ;; *) printf '%s' "$1" ;; esac; }
blank() { [ -z "$(printf '%s' "$1" | tr -d ' \t')" ]; }
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }

# ── process helpers (spec 061): every look at, or stop of, another process goes through these ──
# Linux and macOS read ps and /proc as they always did. Git Bash on Windows has no ps -o and
# its kill reaches MSYS processes only, so its branch reads Git Bash's own /proc (MSYS
# processes, each with ppid, cwd, environ, exename and winpid) and stops a tree by walking
# MSYS parents: Windows' own parent of a forked or exec'd MSYS process is a stub already gone
# (measured on Windows 11 10.0.26300: `taskkill /T` on the child's Windows pid left the
# grandchild running), so each member gets `taskkill /T /F` on its Windows pid, which takes
# the native programs it started too. MSYS_NO_PATHCONV keeps /T and /PID from turning into paths.
gitbash() { case "$(os)" in MINGW*|MSYS*) return 0 ;; esac; return 1; }
proc_alive() { kill -0 "$1" 2>/dev/null; }
proc_cmd() {   # pid: its command line, or nothing
  if gitbash; then [ -r "/proc/$1/cmdline" ] && tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null | sed 's/ $//'
  else ps -p "$1" -o command= 2>/dev/null; fi
}
proc_comm() {  # pid: its program's name, no folder, or nothing
  local c
  if gitbash; then c=$(cat "/proc/$1/exename" 2>/dev/null); else c=$(ps -o comm= -p "$1" 2>/dev/null); fi
  [ -n "$c" ] && basename "$c"
}
proc_ppid() {  # pid: its parent's, or nothing
  if gitbash; then cat "/proc/$1/ppid" 2>/dev/null
  else ps -o ppid= -p "$1" 2>/dev/null | tr -d ' '; fi
}
proc_cwd() {   # pid: its working folder, or nothing
  if [ -e "/proc/$1/cwd" ]; then readlink "/proc/$1/cwd" 2>/dev/null
  elif command -v lsof >/dev/null 2>&1; then lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -1; fi
}
# The environment it was started with, one word a line. macOS: ps -E prints the command and
# then the environment (none for Apple's own binaries), so the command's words come first.
proc_env() {
  if [ -r "/proc/$1/environ" ]; then tr '\0' '\n' < "/proc/$1/environ" 2>/dev/null
  else ps -E -ww -o command= -p "$1" 2>/dev/null | tr ' ' '\n'; fi
}
proc_list() {  # every process this user can see, "pid name" a line (the name may carry its folder)
  # Git Bash: a native program's name ends in .exe, which a name in LOAD_HELPERS does not carry
  if gitbash; then awk 'FNR == 1 { split(FILENAME, a, "/"); sub(/\.exe$/, ""); print a[3], $0 }' /proc/[0-9]*/exename 2>/dev/null
  else ps -A -o pid=,comm= 2>/dev/null; fi
}
proc_named() {  # "name name ...": the pids whose program is one of them. The name is the rest of
  # the line after the pid, since a folder may hold a space (Git Bash: /c/Program Files/...)
  proc_list | awk -v l=" $1 " '{ p = $1; sub(/^[ \t]*[0-9]+[ \t]+/, ""); n = split($0, a, "/"); if (index(l, " " a[n] " ")) print p }'
}
proc_tree() {  # pid: it and every process below it, parents before children
  if gitbash; then awk 'FNR == 1 { split(FILENAME, a, "/"); print a[3], $0 }' /proc/[0-9]*/ppid 2>/dev/null
  else ps -A -o pid=,ppid= 2>/dev/null; fi | awk -v r="$1" '{ k[$2] = k[$2] " " $1 }
    END { q[1] = r; s[r] = 1; n = 1
      for (i = 1; i <= n; i++) { print q[i]; m = split(k[q[i]], c, " ")
        for (j = 1; j <= m; j++) if (!(c[j] in s)) { s[c[j]] = 1; q[++n] = c[j] } } }'
}
# pid: stop it and what it started. Linux and macOS: TERM to its process group, else to it
# alone, as the delegate's timeout does. Git Bash: the tree, at once (taskkill /F; a console
# program ignores a polite close).
proc_kill_tree() {
  local p w
  if ! gitbash; then kill -TERM -"$1" 2>/dev/null || kill -TERM "$1" 2>/dev/null; return; fi
  for p in $(proc_tree "$1"); do
    w=$(cat "/proc/$p/winpid" 2>/dev/null)
    [ -n "$w" ] && MSYS_NO_PATHCONV=1 taskkill /T /F /PID "$w" > /dev/null 2>&1
    kill -KILL "$p" 2>/dev/null
  done
  return 0
}
# Start "bash <script> <args...>" detached, stdin/stdout/stderr empty, and print its PID (spec 061, task 2).
# Linux and macOS: nohup in the background, as before. Git Bash: `nohup ... &` dies with the
# console window, so a hidden, console-less bash is started by PowerShell's Start-Process (it
# is not a child of the Git Bash window, so closing that leaves it running) and its Windows
# pid is mapped back to the MSYS pid that kill, /proc and the run records use.
# FLEET_SPAWN_DRY=1 prints the PowerShell command line instead of running it (the self-test).
proc_spawn_ps() {  # script args...: the PowerShell command text
  local a="" x q="'"
  for x in "$@"; do x=$(cygpath -m "$x" 2>/dev/null || printf '%s' "$x"); a="$a \"$x\""; done
  a=${a# }; a=${a//$q/$q$q}
  printf '%s' "\$p = Start-Process -FilePath '$(cygpath -w "$BASH" 2>/dev/null)' -ArgumentList '$a' -WindowStyle Hidden -PassThru; \$p.Id"
}
proc_spawn() {
  local ps w p i=0
  if ! gitbash; then nohup bash "$@" < /dev/null > /dev/null 2>&1 & echo $!; return 0; fi
  ps=$(proc_spawn_ps "$@")
  [ -n "${FLEET_SPAWN_DRY:-}" ] && { printf '%s\n' "$ps"; return 0; }
  command -v powershell.exe > /dev/null 2>&1 || { nohup bash "$@" < /dev/null > /dev/null 2>&1 & echo $!; return 0; }
  w=$(powershell.exe -NoProfile -NonInteractive -Command "$ps" 2>/dev/null | tr -d '\r' | tail -1)
  case "$w" in ''|*[!0-9]*) return 1 ;; esac
  while [ $i -lt 50 ]; do   # its MSYS pid shows in /proc once it is up
    for p in /proc/[0-9]*; do
      [ "$(cat "$p/winpid" 2>/dev/null)" = "$w" ] && { echo "${p#/proc/}"; return 0; }
    done
    sleep 0.1; i=$((i + 1))
  done
  return 1
}
proc_term() {  # pid: ask it to stop; on Windows its whole tree, which an MSYS TERM would not reach
  if gitbash; then proc_kill_tree "$1"; else kill -TERM "$1" 2>/dev/null; fi
}
# load5= and cpus=: the 5-minute load average and the CPUs online. Windows keeps no load average:
# its branch reports the CPUs' busy share now (Win32_Processor LoadPercentage, through CIM)
# as the load that many busy CPUs would give, so LOAD_PER_CPU_MAX reads the same.
sys_load() {
  local l c w
  c=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null)
  if gitbash && w=$(sys_cim) && [ -n "$w" ]; then
    l=$(printf '%s' "$w" | awk -v c="$c" '$1 ~ /^[0-9]+$/ && c > 0 { printf "%.2f", $1 * c / 100 }')
  elif [ -r /proc/loadavg ]; then l=$(awk '{ print $2 }' /proc/loadavg)
  else l=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | awk '{ print $2 }'); fi
  [ -n "$l" ] || l=$(uptime 2>/dev/null | sed 's/.*load average[s]*: *//' | tr -d ',' | awk '{ print $2 }')
  printf 'load5=%s\ncpus=%s\n' "$l" "$c"
}
# mem_free_pct= and mem_free_mb=: memory a new program could have. Windows: FreePhysicalMemory (CIM).
sys_mem() {
  local t p m w
  if gitbash && w=$(sys_cim) && [ -n "$w" ]; then
    # shellcheck disable=SC2086
    set -- $w; p=${2:-} m=${3:-}
  elif [ -r /proc/meminfo ]; then
    # MemAvailable since Linux 3.14; before it, free + buffers + cache
    # shellcheck disable=SC2046
    set -- $(awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2; h = 1 } /^(MemFree|Buffers|Cached):/ { f += $2 }
      END { if (!h) a = f; if (t > 0) printf "%d %d", a * 100 / t, a / 1024 }' /proc/meminfo)
    p=${1:-} m=${2:-}
  else
    t=$(sysctl -n hw.memsize 2>/dev/null)
    # macOS: the share of memory the kernel counts as available, else vm_stat's free, inactive and speculative pages
    p=$(sysctl -n kern.memorystatus_level 2>/dev/null)
    case "$p" in ''|*[!0-9]*)
      p=$(vm_stat 2>/dev/null | awk -v t="${t:-0}" '/page size of/ { for (i = 1; i < NF; i++) if ($i == "of") s = $(i + 1) }
        /^Pages (free|inactive|speculative):/ { v = $NF; gsub(/\./, "", v); n += v }
        END { if (t > 0 && s > 0) printf "%d", n * s * 100 / t }') ;;
    esac
    case "$t" in ''|*[!0-9]*) m="" ;; *) [ -n "$p" ] && m=$(awk -v t="$t" -v p="$p" 'BEGIN { printf "%d", t * p / 100 / 1048576 }') ;; esac
  fi
  printf 'mem_free_pct=%s\nmem_free_mb=%s\n' "$p" "${m:-}"
}
# Windows: "cpu_busy_pct mem_free_pct mem_free_mb" from one PowerShell (about 1.5 s, measured),
# read once a pass. Nothing without PowerShell: the callers fall back to Git Bash's /proc.
sys_cim() {
  [ -n "${SYS_CIM+x}" ] && { printf '%s' "$SYS_CIM"; return 0; }
  SYS_CIM=""
  command -v powershell.exe > /dev/null 2>&1 || return 0
  SYS_CIM=$(powershell.exe -NoProfile -NonInteractive -Command '$p = Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average; $o = Get-CimInstance Win32_OperatingSystem; "{0} {1} {2}" -f [int]$p.Average, [int]($o.FreePhysicalMemory * 100 / $o.TotalVisibleMemorySize), [int]($o.FreePhysicalMemory / 1024)' 2>/dev/null | tr -d '\r' | awk 'NF == 3 && $0 ~ /^[0-9 ]+$/' | head -1)
  printf '%s' "$SYS_CIM"
}

# ── lanes on record: run/<job> holds pid=, pool=, repo=, started= ──
alive_lane() {  # the PID is alive and is a fleet lane, so a reused PID is not counted
  local c; proc_alive "$1" || return 1
  gitbash && return 0   # Git Bash's ps knows no -o: kill -0 alone, as the routine's lock does
  c=$(proc_cmd "$1")
  case "$c" in *"fleet.sh lane"*) return 0 ;; esac
  return 1
}
lanes() {   # the live lanes, "<job> <pool> <repo> <started>" a line; a dead one's record is removed
  local f pid
  for f in "$FLEET_HOME"/run/*; do
    [ -f "$f" ] || continue
    pid=$(sed -n 's/^pid=//p' "$f")
    if [ -n "$pid" ] && alive_lane "$pid"; then
      printf '%s %s %s %s\n' "$(basename "$f")" "$(sed -n 's/^pool=//p' "$f")" "$(sed -n 's/^repo=//p' "$f")" "$(sed -n 's/^started=//p' "$f")"
    else rm -f "$f"; fi
  done
  ports_held > /dev/null
}
started_today() { local n; n=$(ls "$J/started/$(today)" 2>/dev/null | grep -c "^$1--.*\.job$"); echo "${n:-0}"; }
# Free slots of a pool: MAX_<pool> minus its live lanes, never past DAY_MAX_<pool> starts a day.
slots() {
  local pool=$1 max day run used free
  max=$(pool_var MAX "$pool"); case "$max" in ''|*[!0-9]*) max=0 ;; esac
  day=$(pool_var DAY_MAX "$pool"); case "$day" in ''|*[!0-9]*) day=999999 ;; esac
  run=$(lanes | awk -v p="$pool" '$2 == p' | wc -l | tr -d ' ')
  used=$(started_today "$pool")
  free=$((max - run)); [ $((day - used)) -lt "$free" ] && free=$((day - used))
  [ "$free" -gt 0 ] || free=0
  echo "$free"
}
on_repo() { lanes | awk -v r="$1" '$3 == r' | wc -l | tr -d ' '; }
# What the quota governor lets a pool start now: its cap (running jobs plus the allowance it
# wrote) minus the pool's live lanes. Nothing when no rule applies: no provider, no reading yet,
# or a reading that failed.
quota_room() {
  local st=$FLEET_HOME/quota/$1.state s cap run
  has_provider "$1" && [ -f "$st" ] || return 0
  s=$(sed -n 's/^state=//p' "$st"); cap=$(sed -n 's/^cap=//p' "$st")
  case "$s" in OK|SPARE|HOLD|STOP) ;; *) return 0 ;; esac
  case "$cap" in ''|*[!0-9]*) return 0 ;; esac
  run=$(lanes | awk -v p="$1" '$2 == p' | wc -l | tr -d ' ')
  [ "$cap" -gt "$run" ] && echo $((cap - run)) || echo 0
}
# Free slots, never more than the quota governor allows.
room() {
  local f q; f=$(slots "$1"); q=$(quota_room "$1")
  [ -n "$q" ] && [ "$q" -lt "$f" ] && f=$q
  echo "$f"
}

# ── locks: a folder with the holder's PID; a dead holder's lock is taken over ──
lock_take() {  # name [try]: try returns 1 at once when it is held
  local d="$FLEET_HOME/locks/$1" p
  while ! mkdir "$d" 2>/dev/null; do
    p=$(cat "$d/pid" 2>/dev/null)
    if [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; then rm -rf "$d"; continue; fi
    [ "${2:-}" = try ] && return 1
    sleep "$LOCK_POLL_SEC"
  done
  echo $$ > "$d/pid"
}
lock_drop() { local d="$FLEET_HOME/locks/$1"; [ "$(cat "$d/pid" 2>/dev/null)" = $$ ] && rm -rf "$d"; return 0; }
repo_key() { printf '%s' "$1" | tr '/ ' '__'; }

# ── install: a new file renamed into place, so a bash reading the old one reads it to the end ──
install_copy() {
  local src=$1 dst=$2 t
  mkdir -p "$(dirname "$dst")"; t="$dst.new.$$"
  cp "$src" "$t" && chmod +x "$t" && mv -f "$t" "$dst"
}
install_self() {
  local bin=$FLEET_HOME/bin/fleet.sh
  if [ "$SELF" = "$bin" ]; then
    # A timer runs this copy; the project's, changed by a backbone update, reaches the lanes it starts.
    [ -n "${FLEET_SRC:-}" ] && [ -f "$FLEET_SRC" ] && ! cmp -s "$FLEET_SRC" "$bin" && install_copy "$FLEET_SRC" "$bin"
    return 0
  fi
  cmp -s "$SELF" "$bin" 2>/dev/null || install_copy "$SELF" "$bin"
}

# ── git helpers ──────────────────────────────────────────────
main_of() { local d; for d in main master; do git -C "$1" show-ref --verify --quiet "refs/heads/$d" && { echo "$d"; return; }; done; git -C "$1" symbolic-ref -q --short HEAD; }
main_worktree() { git -C "$repo" worktree list --porcelain | awk -v b="refs/heads/$MAIN" '/^worktree / { w = substr($0, 10) } $1 == "branch" && $2 == b { print w; exit }'; }
dirty() { [ -n "$(git -C "$1" status --porcelain ${2:-} 2>/dev/null)" ]; }
# The group shell a repository sits in (<shell>/repos/<name>, layout group or forks), else nothing.
shell_of() {
  local p; p=$(dirname "$1")
  [ "$(basename "$p")" = repos ] || return 0
  grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"(group|forks)"' "$(dirname "$p")/.ai-backbone/project.toml" && dirname "$p"
  return 0
}
exclude_line() { local ex; ex="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)/info/exclude"; mkdir -p "$(dirname "$ex")"; grep -qxF "$2" "$ex" 2>/dev/null || echo "$2" >> "$ex"; }
# node_modules at any depth, copied into the worktree: a clone on APFS (cp -c) or a reflink
# filesystem, a plain copy elsewhere. A link shared the main checkout's folder, and one
# gate's `npm ci` emptied it under every other job.
clone_dir() {
  case "$(uname)" in
    Darwin) cp -cR "$1" "$2" 2>/dev/null || cp -R "$1" "$2" ;;
    *) cp -R --reflink=auto "$1" "$2" 2>/dev/null || cp -R "$1" "$2" ;;
  esac
}
give_ignored() {  # $1 repo, $2 worktree; NM names each node_modules given, with what it was installed from
  local m list
  for x in node_modules /.env /.env.local /.envrc; do exclude_line "$1" "$x"; done
  list=$(cd "$1" && find . -maxdepth 5 \( -path ./target -o -path ./.cache-wt -o -path ./.git \) -prune -o -name node_modules -type d -prune -print)
  NM=""
  while IFS= read -r m; do
    m=${m#./}
    [ -n "$m" ] && [ -d "$2/$(dirname "$m")" ] && [ ! -e "$2/$m" ] || continue
    clone_dir "$1/$m" "$2/$m" && NM="$NM$(nm_from "$1" "$m") $m
"
  done <<EOF
$list
EOF
  # Secrets stay one file: linked, never copied.
  for x in .env .env.local .envrc; do [ -e "$1/$x" ] && [ ! -e "$2/$x" ] && ln -s "$1/$x" "$2/$x"; done
  return 0
}
# node_modules follows the worktree's lockfile (n-d7efb8). A clone of the main checkout's
# folder holds what main's files installed; when main gained a dependency the clone lacks
# it, and every gate failed with "Cannot find package" until someone reinstalled main.
# For each folder given, NM keeps "<fingerprint> <path>": the fingerprint of the
# package.json and lockfile it was installed from. nm_follow compares that with the
# worktree's files, when the lane starts and before each gate, and on a difference runs
# that package manager's frozen install in the worktree's folder only, as the lane's own
# child (so at its niceness), its output in the job's log. A failed install is one line;
# the gate then runs and fails as it would.
NM_FILES="package.json package-lock.json bun.lock bun.lockb pnpm-lock.yaml yarn.lock"
nm_print() {  # folder: one word for its package.json and lockfiles, names and contents
  local f; for f in $NM_FILES; do [ -f "$1/$f" ] && { printf '== %s\n' "$f"; cat "$1/$f"; }; done | cksum | tr -s ' \t' '__'
}
# What a node_modules clone was installed from: the main checkout's files beside it, unless
# that folder is older than they are (main moved by a fast-forward and nobody reinstalled
# it): then nothing matches, and the lane installs.
nm_from() {  # repo, node_modules path
  local d m f t=0 n
  d=$1/$(dirname "$2"); m=$1/$2
  for f in "$m/.package-lock.json" "$m/.modules.yaml" "$m/.yarn-state.yml" "$m/.yarn-integrity"; do
    [ -f "$f" ] && { n=$(mtime "$f"); [ "$n" -gt "$t" ] && t=$n; }
  done
  [ "$t" -gt 0 ] || t=$(mtime "$m")
  for f in $NM_FILES; do [ -f "$d/$f" ] && [ "$(mtime "$d/$f")" -gt "$t" ] && { echo stale; return 0; }; done
  nm_print "$d"
}
nm_tool() {  # folder: the frozen install its lockfile asks for
  if [ -f "$1/package-lock.json" ]; then echo "npm ci"
  elif [ -f "$1/bun.lock" ] || [ -f "$1/bun.lockb" ]; then echo "bun install --frozen-lockfile"
  elif [ -f "$1/pnpm-lock.yaml" ]; then echo "pnpm install --frozen-lockfile"
  elif [ -f "$1/yarn.lock" ]; then echo "yarn install --immutable"
  fi
}
nm_follow() {  # worktree
  local line had want m d tool real top rest=""
  [ -n "${NM:-}" ] || return 0
  top=$(cd "$1" && pwd -P)
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    had=${line%% *} m=${line#* }; d=$1/$(dirname "$m")
    want=$(nm_print "$d")
    if [ "$want" != "$had" ]; then
      tool=$(nm_tool "$d"); real=$(cd "$d" 2>/dev/null && pwd -P)
      case "$real/" in "$top"/*) ;; *) tool=""; say "node_modules: $m: not inside the worktree; nothing installed" ;; esac
      if [ -z "$real" ]; then :
      elif [ -z "$tool" ]; then say "node_modules: $m: package.json differs from what it was installed from, and no lockfile is there; nothing installed"
      else
        say "node_modules: $m: package.json or its lockfile differs from what it was installed from; $tool in the worktree"
        # shellcheck disable=SC2086
        if ( cd "$real" && $tool ) >> "$LOG" 2>&1 < /dev/null; then say "node_modules: $m: $tool done"
        else event "node_modules: $m: ${tool%% *} install failed, see log"; fi
      fi
      had=$want
    fi
    rest="$rest$had $m
"
  done <<EOF
$NM
EOF
  NM=$rest
}

# The one reader of the fleet's tables in a project.toml: "<key><tab>s<tab><string>" for a
# string value, "<key><tab>a<tab><item>" for each item of a list, which may span lines (one
# "<key><tab>a<tab>" line for an empty list). A key is bare or quoted; another value is skipped.
toml_pairs() {  # file, table as written ("[fleet_refs]", "[repos.gamma]")
  [ -f "$1" ] || return 0
  awk -v want="$2" '
    function emit() { if (has) { print key "\ta\t" item; n++ } item = ""; has = 0 }
    function scan(s,   i, c) {
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") { if (c == q) q = ""; else item = item c; continue }
        if (c == "\"" || c == "\047") { q = c; has = 1; continue }
        if (c == "#") return
        if (c == ",") { emit(); continue }
        if (c == "]") { emit(); if (n == 0) print key "\ta\t"; inarr = 0; return }
        if (c ~ /[[:space:]]/) continue
        item = item c; has = 1
      }
    }
    inarr { scan($0); next }
    /^[[:space:]]*\[/ { t = $0; sub(/#.*/, "", t); gsub(/[[:space:]]/, "", t); intab = (t == want); next }
    !intab || /^[[:space:]]*(#|$)/ { next }
    { line = $0
      if (match(line, /^[[:space:]]*"[^"]*"/)) { k = substr(line, RSTART, RLENGTH); sub(/^[[:space:]]*"/, "", k); sub(/"$/, "", k) }
      else if (match(line, /^[[:space:]]*[A-Za-z0-9_-]+/)) { k = substr(line, RSTART, RLENGTH); gsub(/[[:space:]]/, "", k) }
      else next
      rest = substr(line, RSTART + RLENGTH)
      if (match(rest, /^[[:space:]]*=[[:space:]]*("[^"]*"|\047[^\047]*\047)/)) {
        v = substr(rest, RSTART, RLENGTH); sub(/^[[:space:]]*=[[:space:]]*./, "", v); v = substr(v, 1, length(v) - 1)
        print k "\ts\t" v; next }
      if (match(rest, /^[[:space:]]*=[[:space:]]*\[/)) { key = k; inarr = 1; n = 0; item = ""; has = 0; q = ""; scan(substr(rest, RSTART + RLENGTH)) } }' "$1"
}
# Reference checkouts (n-9a8f0b, n-f99423): another repository a gate reads, checked out and
# ignored in the main checkout (a fork's target/refs/<upstream>). A fresh worktree lacks
# it, so the lane links each one in, a link and never a copy. A project names them in its
# .ai-backbone/project.toml, or a group shell's repository in the shell's, and may pin each
# to a commit:
#     [fleet_refs]                      # in a group shell: [repos.<name>.fleet_refs]
#     google-A2UI = "36725ee"           # a name alone is target/refs/<name>
#     "vendor/spec" = ""                # a path from the repository's root; "" is no pin
# Without that table: every folder in target/refs/, no pin. Before each gate a pinned one is
# read (git -C <ref> rev-parse HEAD): at another commit the gate is refused with one
# REF-DRIFT line, the branch kept for the desk; the lane never moves the reference itself.
# The gate reads through the link and writes none of it: on macOS it runs under a Seatbelt
# profile that denies writes there; where no such sandbox applies, a write found in a
# reference after the gate stops the lane with REF-WRITE before main moves.
refs_decl() {  # repo, shell, project: "<path><tab><pin>" a line
  local toml=$1/.ai-backbone/project.toml want="[fleet_refs]" k v d
  if ! grep -qsE '^[[:space:]]*\[fleet_refs\][[:space:]]*(#.*)?$' "$toml"; then
    toml=""
    [ -n "$2" ] && grep -qsE "^[[:space:]]*\[repos\.$3\.fleet_refs\][[:space:]]*(#.*)?$" "$2/.ai-backbone/project.toml" \
      && toml=$2/.ai-backbone/project.toml want="[repos.$3.fleet_refs]"
  fi
  if [ -z "$toml" ]; then
    for d in "$1"/target/refs/*; do [ -d "$d" ] && printf 'target/refs/%s\t\n' "$(basename "$d")"; done
    return 0
  fi
  toml_pairs "$toml" "$want" | awk -F '\t' '$2 == "s" { print $1 "\t" $3 }' |
    while IFS="$(printf '\t')" read -r k v; do
      case "$k" in */*) ;; *) k=target/refs/$k ;; esac
      printf '%s\t%s\n' "$k" "$v"
    done
}
give_refs() {  # repo, worktree: REFS the declared ones, REF_LINKS the links made, GUARD what a gate runs under
  local p pin
  REFS=$(refs_decl "$1" "${shell:-}" "${proj:-}"); REF_LINKS=""
  while IFS="$(printf '\t')" read -r p pin; do
    [ -n "$p" ] || continue
    case "/$p/" in *"/../"*|*"/./"*|//*) say "REF: $p is not a path inside the repository; nothing linked"; continue ;; esac
    [ -d "$1/$p" ] || { say "REF: $p is not in the main checkout; nothing linked"; continue; }
    { [ -e "$2/$p" ] || [ -L "$2/$p" ]; } && continue
    exclude_line "$1" "/$p"
    mkdir -p "$2/$(dirname "$p")" && ln -s "$1/$p" "$2/$p" && REF_LINKS="$REF_LINKS$2/$p
"
  done <<EOF
$REFS
EOF
  ref_guard
}
sb_str() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
ref_guard() {
  local l real prof='(version 1)(allow default)'
  GUARD=() REF_WATCH=""
  [ -n "$REF_LINKS" ] || return 0
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    real=$(cd "$l" && pwd -P) || continue
    prof="$prof(deny file-write* (subpath \"$(sb_str "$real")\"))"
    REF_WATCH="$REF_WATCH$real
"
  done <<EOF
$REF_LINKS
EOF
  if [ "${FLEET_REF_GUARD:-auto}" != none ] && [ "$(os)" = Darwin ] && [ -x /usr/bin/sandbox-exec ] \
     && /usr/bin/sandbox-exec -p '(version 1)(allow default)' /usr/bin/true 2>/dev/null; then
    GUARD=(/usr/bin/sandbox-exec -p "$prof"); REF_WATCH=""
    say "REF: linked $(printf '%s' "$REF_LINKS" | grep -c .) reference checkout(s); the gate reads them under a sandbox that refuses writes"
  else
    say "REF: linked $(printf '%s' "$REF_LINKS" | grep -c .) reference checkout(s); no sandbox here refuses writes, so a write found in one after the gate stops the lane"
  fi
}
unlink_refs() { printf '%s' "${REF_LINKS:-}" | while IFS= read -r l; do [ -n "$l" ] && [ -L "$l" ] && rm -f "$l"; done; REF_LINKS=""; return 0; }
refs_pinned() {  # branch: 0 when every pinned reference is at its pin, else one REF-DRIFT line each and 1
  local p pin at head top bad=0
  while IFS="$(printf '\t')" read -r p pin; do
    [ -n "$p" ] && [ -n "$pin" ] || continue
    at=$repo/$p head="" top=""
    [ -d "$at" ] && top=$(git -C "$at" rev-parse --show-toplevel 2>/dev/null) && [ "$(cd "$top" && pwd -P)" = "$(cd "$at" && pwd -P)" ] \
      && head=$(git -C "$at" rev-parse -q --verify HEAD 2>/dev/null)
    pin=$(printf '%s' "$pin" | tr 'A-F' 'a-f')
    case "$pin" in *[!0-9a-f]*) head="bad" ;; esac
    [ ${#pin} -ge 7 ] && [ ${#pin} -le 40 ] || head="bad"
    if [ "$head" = bad ]; then event "REF-DRIFT: $p pinned at '$pin', which is no commit id (7 to 40 hex digits); gate refused, branch $1 kept for the desk"; bad=1
    elif [ -z "$head" ]; then event "REF-DRIFT: $p pinned at $pin, found no checkout of its own there; gate refused, branch $1 kept for the desk"; bad=1
    else case "$head" in "$pin"*) ;; *)
      event "REF-DRIFT: $p pinned at $pin, found $(printf '%s' "$head" | cut -c1-${#pin}); gate refused, branch $1 kept for the desk (the reference checkout is left as it is)"; bad=1 ;; esac
    fi
  done <<EOF
${REFS:-}
EOF
  return $bad
}
# ── sccache: the server a gate builds through answers, and its temp folder is still there ──
# 28.11: the machine's server ran with the TMPDIR of a sandboxed job (tmp.vHk9De5p8H), deleted
# when the job ended, so every rustc call through it failed and every Rust gate on the machine
# went red. just delegate guards its worker with _sccache-stable (n-31cb42); before each gate a
# lane and regate check the server their gate will use, and restart a broken one through that
# same recipe. This runs in the lane's own process, which a timer's pass or just fleet regate
# starts; a worker's sandbox is around the worker, a child of just delegate, never around this.
SCCACHE_STABLE_SAID='~/.cache/sccache-tmp'
scc_wrapper_in() {  # cargo config file: the rustc-wrapper it sets, or nothing
  sed -n 's/^[[:space:]]*\(build\.\)\{0,1\}rustc-wrapper[[:space:]]*=[[:space:]]*["'"'"']\([^"'"'"']*\)["'"'"'].*/\2/p' "$1" 2> /dev/null | head -1
}
sccache_wrapped() {  # worktree: 0 when its gate builds through sccache, as cargo picks its wrapper
  local w="" d f
  if [ -n "${RUSTC_WRAPPER+x}" ]; then w=$RUSTC_WRAPPER
  elif [ -n "${CARGO_BUILD_RUSTC_WRAPPER+x}" ]; then w=$CARGO_BUILD_RUSTC_WRAPPER
  else
    # cargo reads .cargo/config.toml in the folder it runs in and in each folder above, then CARGO_HOME's
    d=$1
    while [ -z "$w" ]; do
      for f in "$d/.cargo/config.toml" "$d/.cargo/config"; do [ -n "$w" ] || w=$(scc_wrapper_in "$f"); done
      { [ "$d" = / ] || [ -z "$d" ]; } && break
      d=$(dirname "$d")
    done
    for f in "${CARGO_HOME:-$HOME/.cargo}/config.toml" "${CARGO_HOME:-$HOME/.cargo}/config"; do [ -n "$w" ] || w=$(scc_wrapper_in "$f"); done
  fi
  [ "$(basename "${w:-none}")" = sccache ]
}
scc_call() {  # seconds port args...: one sccache call, stopped after the seconds (then 124)
  local s=$1 port=$2 pid watch rc; shift 2
  # The stable folder and no idle timeout, as _sccache-stable gives: a call that starts a server starts that kind.
  ( unset SCCACHE_SERVER_UDS; export TMPDIR="$HOME/.cache/sccache-tmp" SCCACHE_IDLE_TIMEOUT=0 SCCACHE_SERVER_PORT="$port"; exec sccache "$@" ) > /dev/null 2>&1 < /dev/null &
  pid=$!
  ( sleep "$s"; kill "$pid" 2> /dev/null ) > /dev/null 2>&1 < /dev/null &
  watch=$!
  wait "$pid"; rc=$?
  if kill -0 "$watch" 2> /dev/null; then kill "$watch" 2> /dev/null; wait "$watch" 2> /dev/null; else rc=124; fi
  return $rc
}
scc_pid() {  # port: the PID listening on it, or nothing
  local p
  p=$(lsof -nP -iTCP:"$1" -sTCP:LISTEN -t 2> /dev/null | head -1)
  [ -n "$p" ] || p=$(ss -Hltnp "sport = :$1" 2> /dev/null | sed -n 's/.*pid=\([0-9][0-9]*\).*/\1/p' | head -1)
  printf '%s' "$p"
}
# The TMPDIR a process was started with. Measured on macOS 27.2.1 (sccache 0.20.1, the
# machine's server on 4226), as its own user, no root: ps -E -ww -o command= -p <pid> prints
# the command and then its environment, TMPDIR=... among the words; lsof shows its cwd (/)
# and no temp folder. ps -E prints no environment for Apple's own binaries (/usr/bin/perl,
# measured there too); sccache is never one. On Linux /proc/<pid>/environ is readable by the same user (not
# measured here: no Linux machine). Nothing printed when it cannot be read or was unset.
scc_tmpdir() { proc_env "$1" | sed -n 's/^TMPDIR=//p' | tail -1; }
backbone_just() {  # the core.just that holds _sccache-stable: beside this script, the project's, the config's
  local d
  for d in "$(dirname "$SELF")" "$(dirname "${FLEET_SRC:-/nonexistent/fleet.sh}")" "${CONF_ROOT:-/nonexistent}/.ai-backbone"; do
    [ -f "$d/core.just" ] && { printf '%s' "$d/core.just"; return 0; }
  done
  return 1
}
# Under a machine-wide lock per port: the repository lock does not cover another
# repository's gate, which may build through the same server right now. Only a broken
# server is stopped: one whose temp folder is gone fails every compile sent to it, and one
# that does not answer --show-stats serves nobody, so no gate loses a working server; the
# lock keeps two lanes from restarting it at once (the second finds it healthy).
sccache_fresh() {  # worktree
  sccache_wrapped "$1" || return 0
  command -v sccache > /dev/null 2>&1 || { say "SCCACHE: the gate builds through sccache and none is on PATH; nothing checked"; return 0; }
  local port=${SCCACHE_SERVER_PORT:-4226} why="" pid tdir core n
  lock_take "sccache-$port"
  pid=$(scc_pid "$port")
  if [ -n "$pid" ]; then
    tdir=$(scc_tmpdir "$pid")
    [ -n "$tdir" ] && [ ! -d "$tdir" ] && why="its temp folder $tdir is gone"
  fi
  if [ -z "$why" ] && ! scc_call "$SCCACHE_CHECK_SEC" "$port" --show-stats; then why="it did not answer --show-stats within $SCCACHE_CHECK_SEC s"; fi
  if [ -n "$why" ]; then
    scc_call 10 "$port" --stop-server
    # A server that ignored the stop is stopped by its PID, and only when that PID is sccache.
    if [ -n "$pid" ] && [ "$(scc_pid "$port")" = "$pid" ] && [ "$(proc_comm "$pid")" = sccache ]; then
      kill "$pid" 2> /dev/null; n=0
      while kill -0 "$pid" 2> /dev/null && [ $n -lt 20 ]; do sleep 0.1; n=$((n + 1)); done
    fi
    if ! core=$(backbone_just); then
      event "SCCACHE-RESTART: $port $why; stopped, and no core.just with _sccache-stable was found to start it"
    elif just --justfile "$core" --working-directory "$1" _sccache-stable "$port" > /dev/null 2>&1; then
      event "SCCACHE-RESTART: $port $why; started again with TMPDIR=$SCCACHE_STABLE_SAID"
    else
      event "SCCACHE-RESTART: $port $why; started again with TMPDIR=$SCCACHE_STABLE_SAID, and it still does not answer"
    fi
  fi
  lock_drop "sccache-$port"
}
# What a gate reads, made right just before it runs: 1 when a pinned reference has drifted.
gate_ready() { nm_follow "$wt"; sccache_fresh "$wt"; refs_pinned "$1"; }
take_back_links() { for x in .env .env.local .envrc; do [ -L "$1/$x" ] && rm -f "$1/$x"; done; return 0; }
# The shell's other repositories beside the job's worktree, so a path dependency on a
# sibling (a Rust fork's ../<sibling>/crates) resolves: a link to each main checkout in repos/
# (a sandboxed worker's ../) and in .wt/ (everyone else's ../, cargo's too: it resolves
# ../ from the real folder, not the repos/<name> link). Two links per sibling, because
# the worktree's folder name stays unique for the delegate's lock. Read only: just
# delegate lets a sandboxed worker read through them, never write. SIBS names the links
# this lane made, one a line; the end removes those and nothing else.
link_siblings() {
  local d s at
  SIBS=""
  for d in "$shell"/repos/*; do
    s=$(basename "$d")
    [ "$s" = "$proj" ] || [ -L "$d" ] || [ ! -d "$d" ] || [ ! -e "$d/.git" ] && continue
    for at in "$swt/repos" "$swt/.wt"; do
      [ -e "$at/$s" ] || [ -L "$at/$s" ] && continue
      ln -s "$d" "$at/$s" && SIBS="$SIBS$at/$s
"
    done
  done
  return 0
}
unlink_siblings() {
  local l
  printf '%s' "${SIBS:-}" | while IFS= read -r l; do [ -n "$l" ] && [ -L "$l" ] && rm -f "$l"; done
  SIBS=""
}

# ── ports: each lane its own free port for every port variable its project declares ──
# A project names the variables its tests read: [fleet] ports = ["E2E_PORT", ...] in its
# project.toml; a repository of a group or forks shell with no such key, the shell's
# [repos.<name>] fleet_ports = [...]. For each name the lane (and a regate) takes a port in
# PORT_RANGE that nothing listens on and no other live lane holds, records it in
# ports/<job> under its PID, and exports it to the worker, the prepare command and every
# gate. The record goes at the lane's end, and a dead PID's in lanes() and at the next
# pick. Nothing declared: nothing set, as before.
ports_decl() {  # repo, shell, project: "ok<tab>NAME" or "bad<tab><item><tab><why>" a line
  local pairs k ty v seen=" "
  pairs=$(toml_pairs "$1/.ai-backbone/project.toml" "[fleet]" | awk -F '\t' '$1 == "ports"')
  [ -z "$pairs" ] && [ -n "$2" ] && [ -n "$3" ] \
    && pairs=$(toml_pairs "$2/.ai-backbone/project.toml" "[repos.$3]" | awk -F '\t' '$1 == "fleet_ports"')
  while IFS="$(printf '\t')" read -r k ty v; do
    [ -n "$v" ] || continue
    if ! printf '%s\n' "$v" | LC_ALL=C grep -qxE '[A-Z_][A-Z0-9_]*'; then
      printf 'bad\t%s\tis not an upper-case shell variable name (A-Z, 0-9 and _, no digit first)\n' "$v"; continue
    fi
    case "$v" in
      PATH|HOME|SHELL|USER|LOGNAME|PWD|OLDPWD|IFS|TMPDIR|TERM|LANG|CDPATH|ENV|BASH_ENV|WORKER|BASH*|LC_*|GIT_*|FLEET_*|DELEGATE_*|AI_BACKBONE_*)
        printf 'bad\t%s\tis a variable the shell, git or the fleet itself reads\n' "$v"; continue ;;
    esac
    case "$seen" in *" $v "*) continue ;; esac
    seen="$seen$v "; printf 'ok\t%s\n' "$v"
  done <<EOF
$pairs
EOF
}
port_range() {  # PORT_LO and PORT_HI from PORT_RANGE; one that is no range is said, and the default applies
  local lo=${PORT_RANGE%%-*} hi=${PORT_RANGE#*-}
  case "$lo:$hi" in *[!0-9:]*|:*|*:) lo=0 ;; esac
  if [ "$lo" -ge 1024 ] && [ "$hi" -le 65535 ] && [ "$lo" -le "$hi" ]; then PORT_LO=$lo PORT_HI=$hi; return 0; fi
  say "PORT: PORT_RANGE=$PORT_RANGE is not <low>-<high> within 1024-65535; 20000-29999 applies"
  PORT_LO=20000 PORT_HI=29999
}
listening() {  # the TCP ports something listens on, one a line, as far as lsof (or ss) shows this user
  if command -v lsof > /dev/null 2>&1; then lsof -nP -iTCP -sTCP:LISTEN -Fn 2>/dev/null | sed -n 's/^n.*:\([0-9][0-9]*\)$/\1/p'
  elif command -v ss > /dev/null 2>&1; then ss -Hltn 2>/dev/null | awk '{ n = split($4, a, ":"); print a[n] }'; fi
  return 0
}
# A connection to the port on this machine is taken: something listens there, whoever owns it.
port_answers() { ( exec 3<>"/dev/tcp/127.0.0.1/$1" ) 2>/dev/null || ( exec 3<>"/dev/tcp/::1/$1" ) 2>/dev/null; }
alive_fleet() {  # the PID is alive and is a fleet lane or a regate
  local c; proc_alive "$1" || return 1
  gitbash && return 0
  c=$(proc_cmd "$1")
  case "$c" in *"fleet.sh lane"*|*"fleet.sh regate"*) return 0 ;; esac
  return 1
}
ports_held() {  # the ports live lanes hold, one a line; a dead one's record is removed
  local f pid
  for f in "$FLEET_HOME"/ports/*; do
    [ -f "$f" ] || continue
    pid=$(sed -n 's/^pid=//p' "$f")
    if [ -n "$pid" ] && alive_fleet "$pid"; then awk -F= '$1 != "pid" { print $2 }' "$f"; else rm -f "$f"; fi
  done
}
ports_take() {  # repo, shell, project: PORTS the "NAME=port" lines this job holds; 1 when the range is full
  local k n why p l busy want=""
  PORTS=""
  while IFS="$(printf '\t')" read -r k n why; do
    case "$k" in
      ok) want="$want $n" ;;
      bad) say "PORT: '$n' in the project's port list $why; refused, nothing set for it" ;;
    esac
  done <<EOF
$(ports_decl "$1" "$2" "$3")
EOF
  [ -n "$want" ] || return 0
  port_range; mkdir -p "$FLEET_HOME/ports"
  lock_take ports
  busy=" $(listening | tr '\n' ' ') $(ports_held | tr '\n' ' ') "
  p=$PORT_LO
  for n in $want; do
    while [ "$p" -le "$PORT_HI" ]; do
      case "$busy" in *" $p "*) ;; *) port_answers "$p" || break ;; esac
      p=$((p + 1))
    done
    if [ "$p" -gt "$PORT_HI" ]; then lock_drop ports; PORTS=""; event "STOP: no free port in $PORT_LO-$PORT_HI for $n"; return 1; fi
    PORTS="$PORTS$n=$p
"; p=$((p + 1))
  done
  { echo "pid=$$"; printf '%s' "$PORTS"; } > "$FLEET_HOME/ports/$job"
  lock_drop ports
  while IFS= read -r l; do [ -n "$l" ] && say "PORT: $l, free and held for this job until it ends"; done <<EOF
$PORTS
EOF
  return 0
}
ports_export() {  # in the subshell of a worker, a prepare command or a gate
  local l
  while IFS= read -r l; do [ -n "$l" ] && export "${l?}"; done <<EOF
${PORTS:-}
EOF
  return 0
}
ports_free() {  # this job's record, when this process wrote it
  local f="$FLEET_HOME/ports/${job:-none}"
  [ -f "$f" ] && [ "$(sed -n 's/^pid=//p' "$f")" = "$$" ] && rm -f "$f"
  lock_drop ports
}

# ── what a job started: CPU-load helpers and devices ─────────
# A helper is the job's when its working folder is inside the job's worktree, when its
# environment carries this job's mark (every process the lane starts inherits it), or
# when it descends from the lane. Nothing else is touched. macOS shows no environment
# for its own binaries (/usr/bin/yes among them; measured on macOS 27.2), and a helper
# a worker sent to the background has lost its parent and often its process group;
# the folder it was started in is what it keeps.
owned() {
  local p=$1 e c d i=0
  c=$(proc_cwd "$p")
  if [ -n "$c" ]; then
    for d in "${wt:-}" "${swt:-}"; do [ -n "$d" ] && case "$c/" in "$d"/*) return 0 ;; esac; done
  fi
  e=$(proc_env "$p")
  case "
$e
" in *"
AI_BACKBONE_FLEET_JOB=$job
"*) return 0 ;; esac
  while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null && [ $i -lt 40 ]; do
    [ "$p" = $$ ] && return 0
    p=$(proc_ppid "$p"); i=$((i + 1))
  done
  return 1
}
stop_helpers() {
  local p list="" left
  for p in $(proc_named "$LOAD_HELPERS"); do
    [ "$p" = $$ ] && continue
    owned "$p" || continue
    proc_term "$p" && list="$list $p"
  done
  [ -n "$list" ] || return 0
  sleep 1
  for p in $list; do proc_alive "$p" && kill -KILL "$p" 2>/dev/null; done
  event "HELPERS-STOPPED: load helpers this job started, by PID:$list"
}
booted() {   # sim:<udid> and emu:<serial>, one a line
  if command -v xcrun >/dev/null 2>&1; then
    xcrun simctl list devices booted 2>/dev/null | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | sed 's/^/sim:/'
  fi
  if command -v adb >/dev/null 2>&1; then adb devices 2>/dev/null | awk '/^emulator-[0-9]+/ { print "emu:" $1 }'; fi
  return 0
}
# What this lane booted joins devices.pending. The last lane to end shuts every pending
# device still up: tests leave a device booted for the next test on purpose. One booted
# before the lane began (by hand, or by another job) is never this lane's.
devices_end() {
  local now d off="" pend=$FLEET_HOME/devices.pending
  [ -n "${dev_before+x}" ] || return 0
  now=$(booted)
  for d in $now; do
    printf '%s\n' "$dev_before" | grep -qxF "$d" || printf '%s\n' "$d" >> "$pend"
  done
  [ -s "$pend" ] || return 0
  [ "$(lanes | awk -v me="$job" '$1 != me' | wc -l | tr -d ' ')" -eq 0 ] || return 0
  devices_off
}
devices_off() {
  local pend=$FLEET_HOME/devices.pending now d off=""
  [ -s "$pend" ] || return 0
  now=$(booted)
  for d in $(sort -u "$pend"); do
    printf '%s\n' "$now" | grep -qxF "$d" || continue
    case "$d" in
      sim:*) xcrun simctl shutdown "${d#sim:}" >/dev/null 2>&1 && off="$off $d" ;;
      emu:*) adb -s "${d#emu:}" emu kill >/dev/null 2>&1 && off="$off $d" ;;
    esac
  done
  : > "$pend"
  [ -n "$off" ] && event "DEVICES-OFF: no fleet job left;$off"
  return 0
}

# ── accept: main moves, then it is read back ─────────────────
main_holds() {  # gated sha, main's checkout (or nothing)
  [ "$(git -C "$repo" rev-parse -q --verify "refs/heads/$MAIN")" = "$1" ] || return 1
  [ -z "$2" ] || { [ "$(git -C "$2" rev-parse HEAD)" = "$1" ] && ! dirty "$2" --untracked-files=no; }
}
move_main() {  # branch -> 0 only when main holds what was gated
  local gated old mwt
  gated=$(git -C "$repo" rev-parse "refs/heads/$1") old=$(git -C "$repo" rev-parse "refs/heads/$MAIN") mwt=$(main_worktree)
  if [ -n "$mwt" ]; then git -C "$mwt" merge --ff-only -q "$1" >/dev/null 2>&1 || return 1
  else git -C "$repo" update-ref "refs/heads/$MAIN" "$gated" "$old" || return 1; fi
  main_holds "$gated" "$mwt"
}
main_busy() { local mwt; mwt=$(main_worktree); [ -n "$mwt" ] && dirty "$mwt" --untracked-files=no; }
push_main() {
  [ "$PUSH" = publish ] || return 0
  local out
  if [ -n "${shell:-}" ]; then out=$(cd "$shell" && just publish "$proj" 2>&1) || { event "PUSH-WARN: just publish $proj failed: $(printf '%s' "$out" | tail -1)"; return 0; }
  else out=$(cd "$(main_worktree)" && just publish 2>&1) || { event "PUSH-WARN: just publish failed: $(printf '%s' "$out" | tail -1)"; return 0; }; fi
  say "PUSHED: just publish"
}
gate_run() {
  local rc st="" l hit slots="" core
  # A gate's cargo waits for a build slot, as a worker's does (n-1891bb).
  core=$(backbone_just) && slots=$(DELEGATE_BUILD_CAP=$BUILD_CAP just --justfile "$core" --working-directory "$wt" _build-slot 2>/dev/null) || slots=""
  [ -n "$slots" ] || say "GATE: no build slots here (no core.just with _build-slot); its cargo is not counted"
  [ -n "${REF_WATCH:-}" ] && st=$(mktemp "${TMPDIR:-/tmp}/fleet-ref.XXXXXX")
  ( cd "$wt" && ports_export && export DELEGATE_BUILD_CAP="$BUILD_CAP" PATH="${slots:+$slots:}$PATH" && AI_BACKBONE_FLEET_JOB=$job "${GUARD[@]}" bash -c "$gate" ) > "$LOG_DIR/$job.gate" 2>&1 < /dev/null; rc=$?
  [ -n "$st" ] || return $rc
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    hit=$(find "$l" -newer "$st" -print 2>/dev/null | head -1)
    [ -n "$hit" ] || continue
    rm -f "$st"; record_gate "${br:-}"
    event "REF-WRITE: the gate wrote into the reference checkout $l ($hit); branch ${br:-} kept for the desk, $MAIN not moved"; exit 10
  done <<EOF
$REF_WATCH
EOF
  rm -f "$st"; return $rc
}
record_gate() { printf '%s\n' "$gate" > "$FLEET_HOME/gates/$(repo_key "$repo")--$(repo_key "$1")"; }

# The commit ids a worker's output claims, one a line (n-3f3bca). Two shapes only: the word
# commit (or Commit) at a line's start or after a space, tab, quote, backtick, (, *, : or a
# comma, then spaces and 7 to 64 lowercase hex digits ending at the line's end or a character
# that is no letter, digit, _, - or /, as git log and the workers' reports print it; and git
# commit's summary, [<branch> <hex>] or [<branch> (root-commit) <hex>], at a line's start. A
# hash in a URL (.../commit/<hex>), in a name (test_commit_<hex>) or glued to letters is no claim.
claimed_commits() {  # file
  grep -oE '(^|[[:space:]"`(*:,])[Cc]ommit +[0-9a-f]{7,64}([^0-9A-Za-z_/-]|$)|^\[[^] ]+( \(root-commit\))? [0-9a-f]{7,64}\]' "$1" 2>/dev/null \
    | sed -E 's/^.*[^0-9a-f]([0-9a-f]{7,64})[^0-9a-f]*$/\1/' | sort -u
}
keep_work() {  # commit what is in the worktree as WIP; prints the branch
  local b; b=$(git -C "$wt" branch --show-current)
  if [ -z "$b" ]; then b="fleet/$name-wip"; git -C "$wt" checkout -q -b "$b" || return 1; fi
  git -C "$wt" add -A && git -C "$wt" commit -q --no-verify -m "wip: $1 (fleet job $name, not gated)" >/dev/null 2>&1 || return 1
  printf '%s' "$b"
}

# ── the lane ─────────────────────────────────────────────────
lane() {
  local jf=$1
  [ -f "$jf" ] || { echo "fleet lane: no job file $jf" >&2; exit 2; }
  load_conf
  trap '' HUP PIPE
  job=$(basename "$jf" .job); pool=${job%%--*}; name=${job#*--}
  LOG=$LOG_DIR/$job.log
  trap 'exit 143' TERM; trap 'exit 130' INT
  trap lane_end EXIT
  { echo "pid=$$"; echo "pool=$pool"; echo "repo=$(field "$jf" repo)"; echo "started=$(date +%s)"; } > "$FLEET_HOME/run/$job"
  repo=$(expand_path "$(field "$jf" repo)"); mode=$(field "$jf" mode); gate=$(field "$jf" gate); mode=${mode:-merge}
  if blank "$gate"; then event "REFUSED: empty gate= (a job without a gate would merge work nobody tested)"; exit 2; fi
  [ -d "$repo" ] && repo=$(cd "$repo" && pwd -P)
  case "$repo" in /*) ;; *) repo=""; event "REFUSED: repo= is not an absolute path"; exit 2 ;; esac
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || { event "REFUSED: no repository at $repo"; repo=""; exit 2; }
  worker=$(pool_var WORKER "$pool")
  [ -n "$worker" ] || { event "REFUSED: pool $pool has no WORKER_$pool"; exit 2; }
  hold_awake
  { echo "pid=$$"; echo "pool=$pool"; echo "repo=$repo"; echo "started=$(date +%s)"; } > "$FLEET_HOME/run/$job"
  taskf=${jf%.job}.task; [ -f "$taskf" ] || body "$jf" > "$taskf"
  MAIN=$(main_of "$repo")
  shell=$(shell_of "$repo"); proj=""; swt=""
  [ -n "$shell" ] && proj=$(basename "$repo")
  ports_take "$repo" "$shell" "$proj" || exit 2
  base="fleet/$name"; git -C "$repo" show-ref --verify --quiet "refs/heads/$base" && base="fleet/$name-$(date +%H%M%S)"
  exclude_line "$repo" /.cache-wt/
  if [ -n "$shell" ]; then
    exclude_line "$shell" /.cache-wt/
    swt=$shell/.cache-wt/fleet/$name
    # A sandboxed worker cannot enter a link, so it gets the real folder repos/<name>, a
    # worktree of its own; everyone else gets .wt/<name>--<job> and repos/<name> links to
    # it. `just delegate` keys its lock by the worktree, so lanes of one project never
    # share a lock either way.
    wt=$swt/.wt/$proj--$name
    case " $SANDBOXED_WORKERS " in *" $worker "*) wt=$swt/repos/$proj ;; esac
    git -C "$shell" worktree add -q --detach "$swt" HEAD || { event "STOP: the shell's worktree was refused"; exit 2; }
    ln -s "$shell/brain" "$swt/brain" 2>/dev/null
    mkdir -p "$swt/.wt" "$swt/repos"
    # The shell's backbone may be newer than its last commit: the job uses today's.
    cp -R "$shell/.ai-backbone/." "$swt/.ai-backbone/"
    for x in Justfile stack.just; do [ -f "$shell/$x" ] && cp "$shell/$x" "$swt/$x"; done
  else
    wt=$repo/.cache-wt/fleet-$name
  fi
  git -C "$repo" worktree add -q -b "$base" "$wt" "$MAIN" || { wt=""; event "STOP: the repository's worktree was refused"; exit 2; }
  [ -n "$shell" ] && [ "$wt" != "$swt/repos/$proj" ] && ln -s "$wt" "$swt/repos/$proj"
  [ -n "$shell" ] && link_siblings
  give_ignored "$repo" "$wt"
  give_refs "$repo" "$wt"
  nm_follow "$wt"
  dev_before=$(booted)
  local prep; prep=$(fleet_prepare "$(basename "$repo")" 2>/dev/null || true)
  if [ -n "$prep" ]; then ( cd "$wt" && ports_export && bash -c "$prep" ) > "$LOG_DIR/$job.prep" 2>&1 || say "prepare '$prep' failed (see $job.prep)"; fi
  job_effort "$jf" "$pool"
  local title; title=$(grep -m1 '^Title:' "$taskf" | sed 's/^Title: *//'); [ -n "$title" ] || title=$(head -c 80 "$taskf" | tr '\n' ' ')
  event "START ($worker, $mode${EFFORT:+, effort $EFFORT}): $title"
  local before; before=$(git -C "$wt" rev-parse HEAD)
  run_worker
  stop_helpers
  br=$(git -C "$wt" branch --show-current)
  # A commit the worker says it made that this repository does not hold: its work is elsewhere,
  # or nowhere. The worktree stays for the desk to look at, nothing is gated.
  local id
  for id in $(claimed_commits "$LOG_DIR/$job.out"); do
    git -C "$repo" cat-file -e "$id^{commit}" 2>/dev/null && continue
    KEEP_WT=1; event "STOP: the worker named commit $id, which this repository does not hold (see $job.out); worktree kept at $wt"; exit 3
  done
  if [ -z "$br" ] || [ "$br" = "$base" ] || [ "$(git -C "$wt" rev-parse HEAD)" = "$before" ]; then
    if dirty "$wt"; then
      local kept; kept=$(keep_work "uncommitted work") || { event "STOP: the worker did not commit and its work could not be kept; worktree left at $wt"; KEEP_WT=1; exit 3; }
      event "STOP: the worker did not commit; its work is kept as a WIP commit on $kept"; exit 3
    fi
    event "STOP: no commit (see $job.out)"; exit 3
  fi
  # A branch that moved from where the lane started can still hold nothing main does not: main
  # moved during the run and the worker ended on a new branch at it, or moved its own onto it.
  # Its gate would test main's own tree, and its accept would merge nothing (n-3f3bca).
  if [ "$(git -C "$wt" rev-list --count "$MAIN..$br" --)" = 0 ]; then
    KEEP_WT=1
    local wip=""
    if dirty "$wt"; then
      wip=$(keep_work "uncommitted work on a branch with no commit") && wip="; its uncommitted work is kept as a WIP commit on $wip" || wip="; its uncommitted work could not be committed"
    fi
    event "STOP: the branch holds no commit beyond $MAIN (see $job.out); worktree kept at $wt$wip"; exit 3
  fi
  if dirty "$wt" --untracked-files=no; then
    keep_work "left uncommitted after the worker's commits" >/dev/null
    event "STOP: tracked changes left on $br, kept as a WIP commit there; not gated"; exit 4
  fi
  # One lock per repository from the rebase to the accept: gates start servers on fixed
  # ports, and what was gated is what main becomes.
  lock_take "repo-$(repo_key "$repo")"; HELD="repo-$(repo_key "$repo")"
  if ! git -C "$repo" merge-base --is-ancestor "$MAIN" "$br"; then
    if git -C "$wt" rebase -q "$MAIN" >/dev/null 2>&1; then say "REBASED on $MAIN before the gate"
    else git -C "$wt" rebase --abort >/dev/null 2>&1; say "the rebase before the gate conflicts; gating the branch as it is"; fi
  fi
  gate_ready "$br" || { record_gate "$br"; exit 9; }
  say "GATE on $br: $gate"
  if ! gate_run; then
    record_gate "$br"
    event "STOP: gate red on $br (see $job.gate); after a load failure: just fleet regate $repo $br"; exit 5
  fi
  if [ "$mode" != merge ]; then event "READY: branch $br kept for a pull request"; exit 0; fi
  accept_loop "$br"
}
# ── effort: the job's effort= line, else EFFORT_<pool>, never above EFFORT_CEILING ──
effort_rank() { case "$1" in low) echo 1 ;; medium) echo 2 ;; high) echo 3 ;; xhigh) echo 4 ;; max) echo 5 ;; *) echo 0 ;; esac; }
job_effort() {  # job file, pool: sets EFFORT; a value that is no level, and a clamp, are said once in the job's log
  local want from ceil
  want=$(field "$1" effort | tr -d ' \t'); from="the job's effort= line"
  if [ -n "$want" ] && [ "$(effort_rank "$want")" = 0 ]; then
    say "EFFORT: effort=$want is not a level (low, medium, high, xhigh, max); the pool's default applies"; want=""
  fi
  if [ -z "$want" ]; then
    want=$(pool_var EFFORT "$2"); from="EFFORT_$2"
    if [ -n "$want" ] && [ "$(effort_rank "$want")" = 0 ]; then say "EFFORT: EFFORT_$2=$want is not a level; the worker's own default applies"; want=""; fi
  fi
  ceil=$EFFORT_CEILING
  if [ -n "$ceil" ] && [ "$(effort_rank "$ceil")" = 0 ]; then say "EFFORT: EFFORT_CEILING=$ceil is not a level; no ceiling applies"; ceil=""; fi
  if [ -n "$want" ] && [ -n "$ceil" ] && [ "$(effort_rank "$want")" -gt "$(effort_rank "$ceil")" ]; then
    say "EFFORT: $want from $from is above the ceiling EFFORT_CEILING=$ceil; the job runs at $ceil"; want=$ceil
  fi
  EFFORT=$want
}
run_worker() {
  local model cwd; model=$(pool_var MODEL "$pool")
  set -- "$(cat "$taskf")"
  if [ -n "$shell" ]; then cwd=$swt; set -- "$proj" "$1"; else cwd=$wt; fi
  (
    cd "$cwd" || exit 1
    export AI_BACKBONE_FLEET_JOB="$job" WORKER="$worker" DELEGATE_BASE="$base" DELEGATE_WAIT=1 DELEGATE_BUILD_CAP="$BUILD_CAP"
    [ -n "$model" ] && export DELEGATE_MODEL="$model" WORKER_MODEL="$model"
    [ -n "$EFFORT" ] && export DELEGATE_EFFORT="$EFFORT"
    ports_export
    if [ -n "${FLEET_DELEGATE:-}" ]; then exec "$FLEET_DELEGATE" "$@"; else exec just delegate "$@"; fi
  ) > "$LOG_DIR/$job.out" 2>&1 < /dev/null &
  # waited in the background, so a TERM to the lane is handled now, not when the worker ends
  WPID=$!
  wait "$WPID"; local rc=$?; WPID=""
  say "worker ended (exit $rc)"
}
# An accept runs no git hook, so the code map is asked for here (n-78b5f0).
map_after() {  # main's commit before the accept
  local core mwt
  mwt=$(main_worktree)
  [ -n "$mwt" ] && core=$(backbone_just) || return 0
  just --justfile "$core" --working-directory "$mwt" _map-after "$mwt" "$1" >/dev/null 2>&1 || true
}
accept_loop() {
  local br=$1 try sha old
  for try in 1 2 3; do
    if git -C "$repo" merge-base --is-ancestor "$MAIN" "$br"; then
      if main_busy; then say "WAIT: $MAIN's checkout has uncommitted changes"; sleep "$MAIN_BUSY_WAIT_SEC"; continue; fi
      old=$(git -C "$repo" rev-parse "refs/heads/$MAIN")
      if move_main "$br"; then
        map_after "$old"
        sha=$(git -C "$repo" rev-parse --short "refs/heads/$MAIN")
        git -C "$wt" checkout -q --detach; git -C "$repo" branch -D "$br" >/dev/null 2>&1
        event "ACCEPTED -> $MAIN $sha"
        push_main
        event "LANE DONE"; exit 0
      fi
      event "STOP: the gate was green but $MAIN does not hold $br (its checkout refused the fast-forward); branch kept"; exit 6
    fi
    # main moved while the job worked: replay the branch on it, and the gate passes again.
    if ! git -C "$wt" rebase -q "$MAIN" >/dev/null 2>&1; then
      git -C "$wt" rebase --abort >/dev/null 2>&1
      event "STOP: the rebase on $MAIN conflicts; branch $br kept"; exit 7
    fi
    gate_ready "$br" || { record_gate "$br"; exit 9; }
    say "REGATE after the rebase ($try): $gate"
    gate_run || { record_gate "$br"; event "STOP: gate red after the rebase on $br (see $job.gate)"; exit 5; }
  done
  event "STOP: $MAIN kept moving or its checkout stayed busy; branch $br kept"; exit 8
}
lane_end() {
  local rc=$?
  set +e
  trap '' TERM INT
  # A stopped lane stops its worker first, so the work it keeps is the work as it stood.
  if [ -n "${WPID:-}" ] && proc_alive "$WPID"; then
    proc_term "$WPID"; local i=0
    while proc_alive "$WPID" && [ $i -lt 50 ]; do sleep 0.2; i=$((i + 1)); done
  fi
  [ -n "${HELD:-}" ] && lock_drop "$HELD"
  ports_free
  stop_helpers
  if [ -z "${repo:-}" ] || [ ! -d "$repo" ]; then rm -f "$FLEET_HOME/run/$job"; [ -n "${AWAKE:-}" ] && kill "$AWAKE" 2>/dev/null; exit "$rc"; fi
  rm -f "$FLEET_HOME/sizes/$job"
  if [ -n "${wt:-}" ] && [ -d "$wt" ]; then
    # its build folders' size, the repository's peak if the largest yet; no lock is held here
    peak_note "$repo" "$wt"
    if dirty "$wt"; then
      local kept; kept=$(keep_work "the lane was stopped") && event "STOP: the lane was stopped; its work is kept as a WIP commit on $kept" || KEEP_WT=1
    fi
    take_back_links "$wt"; unlink_refs
    if [ -n "${KEEP_WT:-}" ]; then say "worktree kept at $wt"
    else git -C "$repo" worktree remove --force "$wt" >/dev/null 2>&1; fi
  fi
  if [ -n "${swt:-}" ] && [ -d "$swt" ]; then
    rm -f "$swt/brain"; [ -L "$swt/repos/$proj" ] && rm -f "$swt/repos/$proj"
    unlink_siblings
    [ -n "${KEEP_WT:-}" ] || git -C "$shell" worktree remove --force "$swt" >/dev/null 2>&1
  fi
  # The start branch goes when main holds all of it; one that carries a WIP commit stays.
  if [ -n "${base:-}" ] && [ -n "${MAIN:-}" ] && git -C "$repo" show-ref --verify --quiet "refs/heads/$base" \
     && git -C "$repo" merge-base --is-ancestor "refs/heads/$base" "refs/heads/$MAIN" 2>/dev/null; then
    git -C "$repo" branch -D "$base" >/dev/null 2>&1
  fi
  git -C "$repo" worktree prune 2>/dev/null
  devices_end
  mobile_end
  rm -f "$FLEET_HOME/run/$job"
  [ -n "${AWAKE:-}" ] && kill "$AWAKE" 2>/dev/null
  exit "$rc"
}

# ── regate ───────────────────────────────────────────────────
regate() {
  load_conf
  trap '' HUP PIPE
  repo=$(expand_path "$1"); local br=$2; gate=${3:-}
  [ -d "$repo" ] && repo=$(cd "$repo" && pwd -P)
  [ -n "$br" ] && git -C "$repo" show-ref --verify --quiet "refs/heads/$br" || { echo "regate: no branch '$br' in $repo"; exit 2; }
  if blank "$gate"; then gate=$(cat "$FLEET_HOME/gates/$(repo_key "$repo")--$(repo_key "$br")" 2>/dev/null); fi
  if blank "$gate"; then echo "regate: empty gate refused (an accept without a gate would skip the tests); name it: just fleet regate <repo> <branch> \"<gate>\""; exit 2; fi
  name="regate-$(printf '%s' "${br##*/}" | tr -c 'A-Za-z0-9-' '-' | cut -c1-40)"; job=$name; LOG=$LOG_DIR/$job.log
  MAIN=$(main_of "$repo"); shell=$(shell_of "$repo"); proj=""; [ -n "$shell" ] && proj=$(basename "$repo")
  # A branch main already holds whole: its gate would test main's own tree (n-3f3bca).
  if [ "$(git -C "$repo" rev-list --count "refs/heads/$MAIN..refs/heads/$br" --)" = 0 ]; then
    event "STOP $br: the branch holds no commit beyond $MAIN; nothing to gate"; exit 3
  fi
  # Beside the repository in a group shell, so project recipes reach the shell's Justfile.
  if [ -n "$shell" ]; then wt=$repo--$name; else exclude_line "$repo" /.cache-wt/; wt=$repo/.cache-wt/$name; fi
  trap 'exit 143' TERM; trap 'exit 130' INT
  trap regate_end EXIT
  hold_awake
  # Its own ports, picked again: the lane's went with it, and main's default may be taken.
  ports_take "$repo" "$shell" "$proj" || exit 2
  git -C "$repo" worktree add -q "$wt" "$br" || { wt=""; event "STOP $br: worktree refused"; exit 2; }
  give_ignored "$repo" "$wt"
  give_refs "$repo" "$wt"
  nm_follow "$wt"
  lock_take "repo-$(repo_key "$repo")"; HELD="repo-$(repo_key "$repo")"
  git -C "$wt" rebase -q "$MAIN" >/dev/null 2>&1 || { git -C "$wt" rebase --abort >/dev/null 2>&1; event "STOP $br: the rebase on $MAIN conflicts"; exit 7; }
  local prep; prep=$(fleet_prepare "$(basename "$repo")" 2>/dev/null || true)
  if [ -n "$prep" ]; then ( cd "$wt" && ports_export && bash -c "$prep" ) > "$LOG_DIR/$job.prep" 2>&1 || say "prepare '$prep' failed"; fi
  gate_ready "$br" || exit 9
  say "GATE $br on $MAIN $(git -C "$repo" rev-parse --short "refs/heads/$MAIN"): $gate"
  gate_run || { event "STOP $br: gate red (see $job.gate)"; exit 5; }
  if main_busy; then event "STOP $br: $MAIN's checkout has uncommitted changes; run again"; exit 8; fi
  if git -C "$repo" merge-base --is-ancestor "$MAIN" "$br" && move_main "$br"; then
    local sha; sha=$(git -C "$repo" rev-parse --short "refs/heads/$MAIN")
    git -C "$wt" checkout -q --detach; git -C "$repo" branch -D "$br" >/dev/null 2>&1
    rm -f "$FLEET_HOME/gates/$(repo_key "$repo")--$(repo_key "$br")"
    event "ACCEPTED $br -> $MAIN $sha"; push_main; exit 0
  fi
  event "STOP $br: $MAIN did not take the gated branch; run again"; exit 6
}
regate_end() {
  local rc=$?
  set +e
  [ -n "${HELD:-}" ] && lock_drop "$HELD"
  ports_free
  stop_helpers
  if [ -n "${wt:-}" ] && [ -d "$wt" ]; then take_back_links "$wt"; unlink_refs; git -C "$repo" worktree remove --force "$wt" >/dev/null 2>&1; fi
  git -C "$repo" worktree prune 2>/dev/null
  [ -n "${AWAKE:-}" ] && kill "$AWAKE" 2>/dev/null
  exit "$rc"
}

# ── the dispatcher: one pass; the system scheduler runs it every minute ──
refuse() {  # job file, reason
  local to; to="$J/refused/$2--$(basename "$1")"
  mv "$1" "$to"; job=$(basename "$1" .job); event "REFUSED: $3 (moved to jobs/refused/)"; job=""
}
denied() {  # pool, repo: a path in DENY_<pool> that the repository path contains
  local d; for d in $(pool_var DENY "$1"); do case "$2" in *"$d"*) echo "$d"; return 0 ;; esac; done; return 1
}
# What the dispatcher checks in a queued job, and the refill in a staged one: 1 and the reason
# in JC_WHY, else 0 and the repository's real path in JC_REPO.
job_check() {  # pool, job file
  local f=$2 b r mode gate why; b=$(basename "$2"); JC_WHY="" JC_REPO=""
  r=$(expand_path "$(field "$f" repo)"); mode=$(field "$f" mode); gate=$(field "$f" gate)
  if blank "$gate"; then JC_WHY="empty gate= in $b (a job without a gate would merge work nobody tested)"; return 1; fi
  case "${mode:-merge}" in merge|keep) ;; *) JC_WHY="mode=$mode in $b (merge or keep)"; return 1 ;; esac
  case "$r" in /*) ;; *) JC_WHY="repo=$r in $b is not an absolute path"; return 1 ;; esac
  git -C "$r" rev-parse --git-dir >/dev/null 2>&1 || { JC_WHY="no repository at $r ($b)"; return 1; }
  r=$(cd "$r" && pwd -P)
  if why=$(denied "$1" "$r"); then JC_WHY="pool $1 may not touch $why ($b)"; return 1; fi
  JC_REPO=$r
}
dispatch() {
  load_conf
  lock_take dispatch try || exit 0
  trap 'lock_drop dispatch' EXIT
  install_self
  [ -n "$(lanes)" ] || devices_off
  # A hot machine (load, memory or disk; the system monitor) starts nothing new.
  monitor_hot && return 0
  local pool worker f r mode n
  for pool in $POOLS; do
    case "$pool" in *[!a-z0-9_]*) event "REFUSED: pool name '$pool' (lowercase letters, digits and _ only)"; continue ;; esac
    worker=$(pool_var WORKER "$pool"); [ -n "$worker" ] || continue
    mkdir -p "$J/$pool"
    # The queue, read at the loop's end: priority first (a higher prio= number), then the
    # oldest file, then the name; one path a line, so a FLEET_HOME with a space stays one path.
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      # running jobs are never stopped here: a pool the quota governor holds starts nothing new
      [ "$(room "$pool")" -gt 0 ] || { [ "$(started_today "$pool")" -ge "$(pool_var DAY_MAX "$pool" | tr -cd 0-9)" ] 2>/dev/null && day_cap "$pool"; break; }
      # starts are staggered: at most one every STAGGER_SEC seconds
      if [ "$STAGGER_SEC" -gt 0 ] && [ -e "$FLEET_HOME/.last-start" ] && [ $(( $(date +%s) - $(mtime "$FLEET_HOME/.last-start") )) -lt "$STAGGER_SEC" ]; then break 2; fi
      job_check "$pool" "$f" || { refuse "$f" "$pool" "$JC_WHY"; continue; }
      r=$JC_REPO; mode=$(field "$f" mode)
      # The job waits, untouched, while its repository is full.
      [ "$(on_repo "$r")" -lt "$MAX_PER_REPO" ] || continue
      for n in $SERIAL_REPOS; do [ "$(basename "$r")" = "$n" ] && [ "$(on_repo "$r")" -ge 1 ] && continue 2; done
      # ...and while the running lanes' builds would take the disk under its floor (n-467806).
      disk_room "$r" "$f" || continue
      start_job "$pool" "$f" "$r"
    done < <(for f in "$J/$pool"/*.job; do [ -f "$f" ] || continue; p=$(field "$f" prio | tr -cd 0-9); printf '%s %s %s\n' "${p:-0}" "$(mtime "$f")" "$f"; done | sort -k1,1nr -k2,2n -k3 | cut -d' ' -f3-)
  done
  refill_kick
}
day_cap() {
  local s="$FLEET_HOME/.day-cap-$1-$(today)"
  [ -e "$s" ] || { touch "$s"; job=""; event "DAY-CAP: pool $1 started DAY_MAX_$1=$(pool_var DAY_MAX "$1") jobs today"; }
}
start_job() {  # pool, queued file, repository
  local pool=$1 f=$2 nm q dst pid
  nm=$(basename "$f" .job | sed 's/^[0-9]*-//'); nm=$(printf '%s' "$nm" | tr -c 'A-Za-z0-9._-' '-')
  q="$J/started/$(today)"; mkdir -p "$q"
  [ -e "$q/$pool--$nm.job" ] && nm="$nm-$(date +%H%M%S)"
  dst="$q/$pool--$nm.job"
  { body "$f"; [ -n "$TASK_RULES" ] && printf '\n%s\n' "$TASK_RULES"; } > "${dst%.job}.task"
  mv "$f" "$dst"
  pid=$(FLEET_HOME=$FLEET_HOME FLEET_CONF=$FLEET_CONF proc_spawn "$FLEET_HOME/bin/fleet.sh" lane "$dst") || { event "LANE-START: could not start a lane for $nm"; return 0; }
  # On record before the next slot is counted, so one pass never starts past the cap.
  { echo "pid=$pid"; echo "pool=$pool"; echo "repo=$3"; echo "started=$(date +%s)"; } > "$FLEET_HOME/run/$pool--$nm"
  touch "$FLEET_HOME/.last-start"
  job="$pool--$nm"; event "DISPATCH $pool -> $(basename "$3") ($(pool_var WORKER "$pool"), ${mode:-merge})"; job=""
  # give the lane a moment to show as a lane, so the count above sees it
  local i=0; while [ $i -lt 20 ] && ! alive_lane "$pid"; do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; i=$((i + 1)); done
}

# ── refill (spec 050): a planner writes new jobs when a pool's queue runs low ──
# A pass of the dispatcher looks once a pool: REFILL=on, the pool on (a worker, MAX above 0),
# its queue at REFILL_LOW jobs or fewer, no planner for it in the last REFILL_EVERY_MIN
# minutes, and the governor saying neither STOP nor HOLD (low) for it or REFILL_QUOTA_POOL.
# Then it starts one refill in the background, and no second while one runs. The planner
# reads the project's prompt (REFILL_PROMPT, its placeholders filled) and writes job files
# into a staging folder, never the queue. Every staged file is checked like a queued job; a
# good one moves into the queue, each other one is refused with a line, and one line ends it:
# REFILL <pool>: done, <n> added. REFILL_PLANNER is the seam: a command run with the filled
# prompt on stdin and FLEET_REFILL_PROMPT, _STAGE, _POOL and _COUNT set; empty, the claude CLI.
queue_len() { ls "$J/$1"/*.job 2>/dev/null | wc -l | tr -d ' '; }
int_or() { case "$1" in ''|*[!0-9]*) echo "$2" ;; *) echo "$1" ;; esac; }
lock_held() { local p; p=$(cat "$FLEET_HOME/locks/$1/pid" 2>/dev/null); [ -n "$p" ] && kill -0 "$p" 2>/dev/null; }
refill_why_not() {  # pool: why no planner runs for it now, or nothing when one is due
  local pool=$1 max q low every last p s
  [ "$REFILL" = on ] || { echo "REFILL=$REFILL"; return 0; }
  case "$pool" in ''|*[!a-z0-9_]*) echo "no pool named '$pool'"; return 0 ;; esac
  case " $POOLS " in *" $pool "*) ;; *) echo "$pool is not in POOLS"; return 0 ;; esac
  [ -n "$(pool_var WORKER "$pool")" ] || { echo "pool $pool has no WORKER_$pool"; return 0; }
  max=$(int_or "$(pool_var MAX "$pool")" 0); [ "$max" -gt 0 ] || { echo "pool $pool is off (MAX_$pool=0)"; return 0; }
  q=$(queue_len "$pool"); low=$(int_or "$REFILL_LOW" 1)
  [ "$q" -le "$low" ] || { echo "its queue holds $q jobs, more than REFILL_LOW=$low"; return 0; }
  every=$(int_or "$REFILL_EVERY_MIN" 60); last=$FLEET_HOME/refill/$pool.last
  if [ -e "$last" ] && [ $(( $(date +%s) - $(mtime "$last") )) -lt $((every * 60)) ]; then
    echo "a planner ran for it less than REFILL_EVERY_MIN=$every minutes ago"; return 0
  fi
  for p in "$pool" $REFILL_QUOTA_POOL; do
    has_provider "$p" || continue
    s=$(sed -n 's/^state=//p' "$FLEET_HOME/quota/$p.state" 2>/dev/null)
    case "$s" in STOP|HOLD|LOW) echo "the quota governor says $s for $p"; return 0 ;; esac
  done
  return 0
}
refill_kick() {  # the dispatcher's look: one refill at a time, in the background, so the pass ends now
  [ "$REFILL" = on ] || return 0
  lock_held refill && return 0
  local pool
  for pool in $POOLS; do
    [ -z "$(refill_why_not "$pool")" ] || continue
    FLEET_HOME=$FLEET_HOME FLEET_CONF=$FLEET_CONF proc_spawn "$FLEET_HOME/bin/fleet.sh" refill "$pool" > /dev/null
    return 0
  done
}
# The prompt: the project's template with {{POOL}}, {{WORKER}}, {{COUNT}}, {{FOCUS}},
# {{JOB_FORMAT}}, {{RULES}}, {{STAGE}}, {{QUEUE}}, {{STARTED}} and {{PROJECT}} filled in,
# by awk from the environment, so no character in the focus list means anything. A comment
# that opens the template (its notes for the project) is left out.
refill_job_format() {
  cat <<'EOF'
One file a job, named <short-kebab-name>.job, written into the staging folder:

    repo=<the repository: an absolute path, or one starting with ~/>
    gate=<the command that must pass before main moves; never empty>
    mode=merge
    prio=<optional: a number, higher starts first>
    effort=<optional: low, medium, high, xhigh or max>
    ---
    Title: <one line: what is true when the job is done>
    <the task, as a worker reads it: what to change, where, why, and how to check it>

mode=keep instead keeps the branch for a pull request; no other header line is taken.
EOF
}
refill_rules() {  # pool, count
  local d; d=$(pool_var DENY "$1")
  echo "- Write at most $2 files, only into the staging folder. Never edit, commit or push anything, and never start a worker."
  echo "- The fleet checks each file before it joins the queue and refuses one with a header line other than repo=, gate=, mode=, prio= or effort=, no --- line, no task after it, an empty gate=, a mode= other than merge or keep, or a repo= that is not a git repository."
  if [ -n "$d" ]; then echo "- The pool $1 may not touch a repository whose path contains any of: $d. Such a job is refused."
  else echo "- No path is closed to the pool $1."; fi
  echo "- A job already in the queue, started in the last days or already done on main is not written again."
  [ -z "$TASK_RULES" ] || echo "- Every task gets this line when it starts: $TASK_RULES"
}
refill_prompt_path() {
  local t=$REFILL_PROMPT
  [ -n "$t" ] || t=$(dirname "$FLEET_CONF")/refill-prompt.md
  t=$(expand_path "$t"); case "$t" in /*) ;; *) t=$CONF_ROOT/$t ;; esac
  printf '%s' "$t"
}
fill_prompt() {  # template, pool, count, stage
  (
    export FR_POOL="$2" FR_WORKER="$(pool_var WORKER "$2")" FR_COUNT="$3" FR_FOCUS="$REFILL_FOCUS" FR_STAGE="$4" \
      FR_QUEUE="$J/$2" FR_STARTED="$J/started" FR_PROJECT="$CONF_ROOT" FR_JOB_FORMAT="$(refill_job_format)" FR_RULES="$(refill_rules "$2" "$3")"
    awk '!fill && /^<!--/ { skip = 1 }
      skip { if (index($0, "-->")) skip = 0; next }
      { fill = 1
      line = $0; out = ""
      while ((i = index(line, "{{")) > 0) {
        j = index(substr(line, i + 2), "}}")
        if (j == 0) break
        k = "FR_" substr(line, i + 2, j - 1)
        if (k in ENVIRON) { out = out substr(line, 1, i - 1) ENVIRON[k]; line = substr(line, i + j + 3) }
        else { out = out substr(line, 1, i + 1); line = substr(line, i + 2) }
      }
      print out line
    }' "$1"
  )
}
# The default planner: the claude CLI, headless (claude --help on 2.1.332). Its working folder
# is the staging folder; only Read, Glob, Grep and Write exist in it (--tools), so it has no
# Edit, no shell (no git commit or push) and no Agent; acceptEdits takes a write inside the
# working folder, and anything else would ask, which --permission-prompts none denies.
planner_claude() {  # prompt file, stage
  command -v claude > /dev/null 2>&1 || { echo "refill: the claude CLI is not installed; REFILL_PLANNER names another planner"; exit 127; }
  cd "$2" || exit 1
  local -a args=(-p "$(cat "$1")" --tools "Read,Glob,Grep,Write" --allowedTools "Read Glob Grep Write"
    --disallowedTools "Edit NotebookEdit Agent Bash WebFetch WebSearch"
    --permission-mode acceptEdits --permission-prompts none --no-session-persistence)
  [ -n "$REFILL_MODEL" ] && args+=(--model "$REFILL_MODEL")
  exec claude "${args[@]}" < /dev/null
}
planner_run() {  # pool, prompt file, stage: the planner's exit, 124 after REFILL_TIMEOUT_MIN
  local pid i=0 lim
  lim=$(( $(int_or "$REFILL_TIMEOUT_MIN" 20) * 300 ))
  (
    export FLEET_REFILL_POOL="$1" FLEET_REFILL_PROMPT="$2" FLEET_REFILL_STAGE="$3" FLEET_REFILL_COUNT="$REFILL_COUNT_N"
    if [ -n "$REFILL_PLANNER" ]; then cd "$CONF_ROOT" && exec bash -c "$REFILL_PLANNER" < "$2"
    else planner_claude "$2" "$3"; fi
  ) > "$LOG_DIR/refill-$1.out" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null && [ $i -lt "$lim" ]; do sleep 0.2; i=$((i + 1)); done
  if proc_alive "$pid"; then proc_term "$pid"; sleep 1; kill -KILL "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; return 124; fi
  wait "$pid"
}
stage_check() {  # pool, staged file: what job_check checks, after the file's own shape
  local f=$2 bad
  JC_WHY=""
  if [ -L "$f" ] || [ ! -f "$f" ]; then JC_WHY="not a plain file"; return 1; fi
  case "$f" in *.job) ;; *) JC_WHY="not a .job file"; return 1 ;; esac
  grep -qE '^---[[:space:]]*$' "$f" || { JC_WHY="no --- line between the header and the task"; return 1; }
  bad=$(awk '/^---[[:space:]]*$/ { exit } /^[[:space:]]*$/ { next }
    { k = $0; sub(/=.*/, "", k); if (index($0, "=") == 0 || k !~ /^(repo|mode|gate|prio|effort)$/) { print substr(k, 1, 40); exit } }' "$f")
  [ -z "$bad" ] || { JC_WHY="the header line '$bad' is not repo=, gate=, mode=, prio= or effort="; return 1; }
  [ -n "$(field "$f" repo)" ] || { JC_WHY="no repo= line"; return 1; }
  blank "$(body "$f" | tr -d '\n')" && { JC_WHY="no task after ---"; return 1; }
  job_check "$1" "$f"
}
refill() {
  load_conf
  trap '' HUP PIPE
  local pool=$1 why stage tpl rc f nm dst ok added=0
  job=""
  why=$(refill_why_not "$pool")
  if [ -n "$why" ]; then [ -n "${FLEET_QUIET:-}" ] || echo "refill $pool: not now: $why"; return 0; fi
  lock_take refill try || { [ -n "${FLEET_QUIET:-}" ] || echo "refill $pool: another planner runs; one at a time"; return 0; }
  trap 'lock_drop refill' EXIT
  # again under the lock: the planner before this one may have filled the queue
  why=$(refill_why_not "$pool"); [ -z "$why" ] || return 0
  mkdir -p "$FLEET_HOME/refill"; touch "$FLEET_HOME/refill/$pool.last"
  LOG=$LOG_DIR/refill-$pool.log
  REFILL_COUNT_N=$(int_or "$REFILL_COUNT" 4)
  tpl=$(refill_prompt_path)
  if [ ! -f "$tpl" ]; then
    event "REFILL $pool: no prompt template at $tpl (just fleet init copies the backbone's examples/refill-prompt.md there)"; return 0
  fi
  stage=$FLEET_HOME/refill/$pool.stage; rm -rf "$stage"; mkdir -p "$stage" "$J/$pool"
  fill_prompt "$tpl" "$pool" "$REFILL_COUNT_N" "$stage" > "$FLEET_HOME/refill/$pool.prompt"
  say "REFILL $pool: planner started (${REFILL_PLANNER:-claude}), up to $REFILL_COUNT_N jobs; its output in refill-$pool.out"
  planner_run "$pool" "$FLEET_HOME/refill/$pool.prompt" "$stage"; rc=$?
  case $rc in
    0) say "REFILL $pool: the planner ended" ;;
    124) event "REFILL $pool: the planner ran past REFILL_TIMEOUT_MIN and was stopped; what it staged is checked" ;;
    *) event "REFILL $pool: the planner failed (exit $rc, see refill-$pool.out); what it staged is checked" ;;
  esac
  for f in "$stage"/* "$stage"/.[!.]*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    ok=0
    if [ "$added" -ge "$REFILL_COUNT_N" ]; then JC_WHY="over REFILL_COUNT=$REFILL_COUNT_N"
    elif stage_check "$pool" "$f"; then ok=1; fi
    if [ $ok = 0 ]; then
      event "REFILL $pool: refused $(basename "$f"): $JC_WHY"
      mv -f "$f" "$J/refused/refill-$pool--$(basename "$f")" 2>/dev/null || rm -rf "$f"
      continue
    fi
    nm=$(basename "$f" .job); nm=$(printf '%s' "$nm" | tr -c 'A-Za-z0-9._-' '-' | cut -c1-60); dst=$J/$pool/$nm.job
    [ -e "$dst" ] && dst=$J/$pool/$nm-$(date +%H%M%S).job
    mv "$f" "$dst" && added=$((added + 1)) && say "REFILL $pool: queued $(basename "$dst")"
  done
  event "REFILL $pool: done, $added added"
}

# ── wait: a PID file and kill -0, never a match on command lines ──
wait_job() {
  local f="$FLEET_HOME/run/$1" pid
  [ -n "$1" ] || { echo "wait: name the job"; exit 2; }
  pid=$(sed -n 's/^pid=//p' "$f" 2>/dev/null)
  [ -n "$pid" ] || { echo "$1: not running"; return 0; }
  while alive_lane "$pid"; do sleep "${FLEET_WAIT_POLL_SEC:-2}"; done
  echo "$1: ended"
}

# ── the status page ──────────────────────────────────────────
status() {
  if [ -z "${FLEET_CONF:-}" ] || [ ! -f "$FLEET_CONF" ]; then
    echo "No fleet here: ${FLEET_CONF:-the config} does not exist. just fleet init writes one from the example."
    return 0
  fi
  load_conf
  local now l j p r s age last pool q next
  now=$(date +%s)
  echo "Fleet, $(stamp). Config: $FLEET_CONF"
  echo "Machine: $(monitor_line)"
  l=$(lanes)
  echo
  echo "Running: $(printf '%s' "$l" | grep -c .)"
  printf '%s\n' "$l" | while read -r j p r s; do
    [ -n "$j" ] || continue
    age=$(( (now - ${s:-$now}) / 60 ))
    last=$(tail -1 "$LOG_DIR/$j.log" 2>/dev/null | cut -c18-)
    printf '  %-34s %-9s %-16s %4sm  %s\n' "$j" "$p" "$(basename "$r")" "$age" "$last"
  done
  echo
  echo "Quota:"
  local st qs qa
  for pool in $POOLS; do
    st=$FLEET_HOME/quota/$pool.state
    if ! has_provider "$pool"; then printf '  %-10s no provider: no quota rule\n' "$pool"; continue; fi
    if [ ! -f "$st" ]; then printf '  %-10s no reading yet (just fleet govern, or its timer)\n' "$pool"; continue; fi
    qs=$(sed -n 's/^state=//p' "$st"); qa=$(sed -n 's/^at=//p' "$st" | tr -cd 0-9); qa=$(( (now - ${qa:-$now}) / 60 ))
    case "$qs" in
      OK|SPARE|HOLD|STOP) printf '  %-10s %s, may start %s now (read %sm ago): %s%s\n' "$pool" "$qs" "$(quota_room "$pool")" "$qa" \
          "$(sed -n 's/^text=//p' "$st")" "$(sed -n 's/^reason=\(..*\)/; \1/p' "$st")" ;;
      *) printf '  %-10s unreadable (read %sm ago): %s; no quota rule\n' "$pool" "$qa" "$(sed -n 's/^reason=//p' "$st")" ;;
    esac
  done
  echo
  echo "Queues:"
  for pool in $POOLS; do
    q=$(ls "$J/$pool"/*.job 2>/dev/null | wc -l | tr -d ' ')
    next=$(ls "$J/$pool"/*.job 2>/dev/null | head -3 | xargs -n1 basename 2>/dev/null | tr '\n' ' ')
    printf '  %-10s %2s queued, %s free of %s, %s started today%s\n' "$pool" "$q" "$(slots "$pool")" "$(pool_var MAX "$pool")" "$(started_today "$pool")" "${next:+ (next: ${next% })}"
  done
  q=$(ls "$J/refused" 2>/dev/null | wc -l | tr -d ' ')
  [ "$q" -eq 0 ] || echo "  refused: $q in $J/refused"
  if [ "$REFILL" = on ]; then
    echo "  refill: on, a planner writes up to $(int_or "$REFILL_COUNT" 4) jobs when a queue holds $(int_or "$REFILL_LOW" 1) or fewer, at most every $(int_or "$REFILL_EVERY_MIN" 60) minutes a pool"
  else echo "  refill: off (REFILL=on in the config turns it on)"; fi
  echo
  echo "Today:"
  if grep -q "^$(today) " "$FLOG" 2>/dev/null; then grep "^$(today) " "$FLOG" | tail -15 | cut -c12- | sed 's/^/  /'
  else echo "  nothing yet"; fi
}

init() {
  local to=${FLEET_CONF:-} pt pf
  [ -n "$to" ] || { echo "init: FLEET_CONF names where the config goes"; exit 2; }
  # The refill planner's prompt template sits beside the config; one missing is copied, never one there.
  pt=$(dirname "$to")/refill-prompt.md; pf=$(dirname "${FLEET_EXAMPLE:-.}")/refill-prompt.md
  if [ -f "$to" ]; then
    echo "$to already exists. Edit it."
    if [ ! -f "$pt" ] && [ -n "${FLEET_EXAMPLE:-}" ] && [ -f "$pf" ]; then cp "$pf" "$pt"; echo "Wrote $pt, the refill planner's prompt, from the example."; fi
    return 0
  fi
  [ -n "${FLEET_EXAMPLE:-}" ] && [ -f "$FLEET_EXAMPLE" ] || { echo "init: no example config found (is the backbone nearby?)"; exit 1; }
  mkdir -p "$(dirname "$to")"; cp "$FLEET_EXAMPLE" "$to"
  [ -f "$pt" ] || { [ -f "$pf" ] && cp "$pf" "$pt"; }
  echo "Wrote $to from the example. Name the pools and the paths each may not touch, then: just fleet"
  [ -f "$pt" ] && echo "The refill planner's prompt is $pt: fill it in before REFILL=on."
  return 0
}

# ── the quota governor (spec 050): every few minutes, one usage reading a pool ──
# A pool's provider is a command whose JSON the forecast reads (PROVIDER_<pool>): "codexbar <id>"
# runs `codexbar usage --provider <id> --json`; "claude" reads Claude Code's own meter
# (claude_usage below); "none", or nothing, means no quota rule and never a hold. The forecast writes quota/<pool>.state; the dispatcher reads its cap. A
# running job is never stopped: a hold and the last-resort QUOTA-STOP only keep new starts back.
has_provider() { local p; p=$(pool_var PROVIDER "$1"); case "${p%% *}" in ''|none) return 1 ;; esac; return 0; }
provider_read() {  # pool, out file: the usage JSON in the file, else 1 and the reason printed
  local spec kind arg pid watch rc i
  spec=$(pool_var PROVIDER "$1"); kind=${spec%% *}; arg=$(printf '%s' "${spec#"$kind"}" | tr -d ' \t'); arg=${arg:-$1}
  case "$kind" in
    codexbar) command -v codexbar > /dev/null 2>&1 || { echo "codexbar is not installed"; return 1; }
      codexbar usage --provider "$arg" --json > "$2" 2> /dev/null < /dev/null & ;;
    claude) command -v claude > /dev/null 2>&1 || { echo "claude is not installed"; return 1; }
      claude_usage > "$2" 2> "$2.err" < /dev/null & ;;
    *) echo "unknown provider '$kind' (codexbar, claude or none)"; return 1 ;;
  esac
  pid=$!
  # One watcher sleeps the limit, then stops the provider; a sleep polled five times a second
  # started a program that often, and on Windows a 1 s limit took over 5 s. When the provider
  # ends first, the sleep is stopped by its own number, kept in a file, and a .done file keeps
  # a finished provider's number, which may be somebody else's by then, from being killed.
  rm -f "$2.sleep" "$2.done" "$2.timeout"
  ( sleep "$QUOTA_TIMEOUT_SEC" & echo "$!" > "$2.sleep"; wait "$!"; [ -e "$2.done" ] || { : > "$2.timeout"; kill "$pid" 2> /dev/null; } ) > /dev/null 2>&1 &
  watch=$!
  wait "$pid"; rc=$?
  : > "$2.done"
  i=0; until [ -s "$2.sleep" ] || [ "$i" -ge 100 ]; do sleep 0.02; i=$((i + 1)); done
  kill "$(cat "$2.sleep" 2> /dev/null)" 2> /dev/null; wait "$watch" 2> /dev/null
  if [ -e "$2.timeout" ]; then rm -f "$2.sleep" "$2.done" "$2.timeout"; echo "$kind gave no answer in $QUOTA_TIMEOUT_SEC s"; return 1; fi
  rm -f "$2.sleep" "$2.done"
  [ $rc -eq 0 ] || { echo "$kind failed (exit $rc)$([ -s "$2.err" ] && printf ': %s' "$(tail -n 1 "$2.err")")"; return 1; }
  [ -s "$2" ] || { echo "$kind printed nothing"; return 1; }
}
# The provider "claude": Claude Code's own usage meter, in CodexBar's shape, on every system
# Claude Code runs on (no CodexBar on Windows). `claude -p /usage` makes Claude Code fetch the
# meter into its config (cachedUsageUtilization in ~/.claude.json, or $CLAUDE_CONFIG_DIR's)
# without a model call; a plain `claude -p` does not refresh it. It runs in the temporary
# folder, so no project's session hooks start. A meter older than 20 minutes is no reading.
claude_usage() {
  # Git Bash on Windows turns a lone /usage into a path, and the call becomes
  # a paid prompt that refreshes nothing; MSYS_NO_PATHCONV keeps it a command.
  (cd "${TMPDIR:-/tmp}" 2> /dev/null || cd /; MSYS_NO_PATHCONV=1 claude -p /usage > /dev/null 2>&1 < /dev/null) || true
  python3 - "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" "${FLEET_NOW:-}" <<'PY'
import json
import sys
import time

path, now = sys.argv[1], float(sys.argv[2] or time.time())
try:
    with open(path, encoding="utf-8") as f:
        meter = json.load(f).get("cachedUsageUtilization") or {}
except (OSError, ValueError) as exc:
    sys.exit(f"cannot read Claude Code's config ({exc.__class__.__name__})")
use = meter.get("utilization") or {}
if not use:
    sys.exit("Claude Code keeps no usage meter here (not signed in, or a plan without limits)")
age = now - (meter.get("fetchedAtMs") or 0) / 1000
if age > 20 * 60:
    sys.exit(f"Claude Code's usage meter is {int(age // 60)} min old")


def window(key, minutes):
    w = use.get(key) or {}
    used = w.get("utilization_precise", w.get("utilization"))
    if used is None:
        return None
    return {"usedPercent": used, "windowMinutes": minutes, "resetsAt": w.get("resets_at")}


print(json.dumps([{"provider": "claude", "usage": {
    "primary": window("five_hour", 300), "secondary": window("seven_day", 10080)}}]))
PY
}
gov_conf_args() {  # pool: the config's thresholds as key=value words
  local w
  w=$(pool_var WINDOWS "$1")
  # shellcheck disable=SC2086
  set -- $w
  echo "short=${1:-primary} long=${2:-secondary} hold_short=$QUOTA_HOLD_SHORT hold_long=$QUOTA_HOLD_LONG stop=$QUOTA_STOP" \
    "reserve=$QUOTA_RESERVE pace=$QUOTA_WEEK_PACE spare_min=$QUOTA_SPARE_MIN job_min=$QUOTA_JOB_MIN tail_min=$QUOTA_TAIL_MIN" \
    "rate_short=$QUOTA_RATE_SHORT rate_long=$QUOTA_RATE_LONG"
}
govern() {
  load_conf
  lock_take govern try || exit 0
  trap 'lock_drop govern' EXIT
  install_self
  mkdir -p "$FLEET_HOME/quota"
  local pool
  for pool in $POOLS; do
    case "$pool" in *[!a-z0-9_]*) continue ;; esac
    govern_pool "$pool"
  done
}
govern_pool() {
  local pool=$1 q=$FLEET_HOME/quota st old new why out run reason
  st=$q/$pool.state
  old=$(sed -n 's/^state=//p' "$st" 2> /dev/null)
  if ! has_provider "$pool"; then
    printf 'state=NONE\nat=%s\n' "$(date +%s)" > "$st.new" && mv -f "$st.new" "$st"; return 0
  fi
  run=$(lanes | awk -v p="$pool" '$2 == p' | wc -l | tr -d ' ')
  if ! why=$(provider_read "$pool" "$q/$pool.json"); then out=$(printf 'state=UNREAD\nreason=%s' "$why")
  elif ! command -v python3 > /dev/null 2>&1; then out=$(printf 'state=UNREAD\nreason=python3 is missing')
  else
    # shellcheck disable=SC2046
    out=$(gov_forecast $(gov_conf_args "$pool") usage="$q/$pool.json" hist="$q/$pool.hist" prev="$st" running="$run" now="${FLEET_NOW:-}" 2>&1) \
      || out=$(printf 'state=UNREAD\nreason=the forecast failed: %s' "$(printf '%s' "$out" | tail -1)")
  fi
  { printf '%s\n' "$out"; echo "at=$(date +%s)"; } > "$st.new" && mv -f "$st.new" "$st"
  new=$(sed -n 's/^state=//p' "$st"); reason=$(sed -n 's/^reason=//p' "$st")
  [ "$new" = "$old" ] && return 0
  case "$new" in
    HOLD) event "QUOTA-HOLD $pool $reason" ;;
    STOP) event "QUOTA-STOP $pool $reason" ;;
    SPARE) event "QUOTA-SPARE $pool $reason" ;;
    UNREAD) event "QUOTA-UNREAD $pool $reason (no quota rule until a reading works)" ;;
    OK) case "$old" in HOLD|STOP|UNREAD) event "QUOTA-OK $pool $(sed -n 's/^allow=//p' "$st") may start" ;; esac ;;
  esac
  return 0
}
# The Python the forecast runs: what `just _py` of the backbone's core.just answers (issue #18),
# 3.11 or later when there is one, else any Python 3 that runs. A copy with no core.just beside it
# asks python3 alone, as it always did. Nothing printed, exit 1, when the answer does not run.
fleet_py() {
  local core py
  core=$(backbone_just) && py=$(just --justfile "$core" _py 2> /dev/null) || py=$(command -v python3 2> /dev/null) || return 1
  "$py" -c 'import sys' > /dev/null 2>&1 || return 1
  printf '%s
' "$py"
}
# The forecast: key=value words in, key=value lines out. Python 3.9 or later (a Mac's own).
gov_forecast() {
  local py
  py=$(fleet_py) || { echo "python is missing"; return 1; }
  "$py" - "$@" <<'PY'
import datetime as dt
import json
import math
import os
import re
import sys
import time

a = {}
for x in sys.argv[1:]:
    k, _, v = x.partition("=")
    a[k] = v


def num(k, d=0.0):
    try:
        return float(a.get(k) or d)
    except ValueError:
        return float(d)


now = num("now") or time.time()
running = int(num("running"))
reserve, pace, stop = num("reserve"), num("pace", 1), num("stop", 100)
spare_min, job_min, tail_min = num("spare_min"), max(num("job_min", 60), 1), num("tail_min")
# minutes: the least and the most to measure a burn over, and a window's length when it names no reset
SPAN = {"short": (10, 60, 300), "long": (60, 360, 10080)}


def epoch(s):
    if isinstance(s, (int, float)):
        return float(s)
    if not s:
        return None
    s = str(s).strip()
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    m = re.match(r"^(.*T\d\d:\d\d:\d\d)(\.\d+)?(.*)$", s)   # Python before 3.11 takes 0, 3 or 6 digits
    if m:
        s = m.group(1) + (m.group(2)[:7].ljust(7, "0") if m.group(2) else "") + m.group(3)
    try:
        t = dt.datetime.fromisoformat(s)
    except ValueError:
        return None
    if t.tzinfo is None:
        t = t.replace(tzinfo=dt.timezone.utc)
    return t.timestamp()


def pick(u, sel):
    if not sel or sel == "none":
        return None
    if sel.startswith("extra:"):
        for w in u.get("extraRateWindows") or []:
            wid = str(w.get("id", ""))
            if wid == sel[6:] or wid.endswith(sel[6:]):
                return w.get("window") or w
        return None
    return u.get(sel)


def out(**kv):
    for k, v in kv.items():
        print(f"{k}={v}")


try:
    with open(a.get("usage", "")) as f:
        d = json.load(f)
except (OSError, ValueError) as e:
    out(state="UNREAD", reason=f"the usage is not JSON ({e.__class__.__name__})")
    sys.exit(0)
if isinstance(d, list):
    d = d[0] if d else {}
u = d.get("usage") if isinstance(d, dict) and isinstance(d.get("usage"), dict) else d
if not isinstance(u, dict):
    u = {}

cur = {"t": now, "n": running}
for key, label in (("s", "short"), ("l", "long")):
    w = pick(u, a.get(label, ""))
    v = w.get("usedPercent") if isinstance(w, dict) else None
    try:
        cur[key] = None if v is None else float(v)
    except (TypeError, ValueError):
        cur[key] = None
    cur[key + "r"] = epoch(w.get("resetsAt")) if isinstance(w, dict) else None
if cur["s"] is None and cur["l"] is None:
    out(state="UNREAD", reason=f"no usedPercent in the {a.get('short')} or the {a.get('long')} window")
    sys.exit(0)

hist = []
hp = a.get("hist", "")
if hp and os.path.exists(hp):
    with open(hp) as f:
        for line in f:
            try:
                x = json.loads(line)
                if 0 < now - float(x["t"]) <= 8 * 3600:
                    hist.append(x)
            except (ValueError, KeyError, TypeError):
                pass
if hp:
    with open(hp + ".new", "w") as f:
        f.writelines(json.dumps(x) + "\n" for x in hist + [cur])
    os.replace(hp + ".new", hp)

prev = {}
if a.get("prev") and os.path.exists(a["prev"]):
    with open(a["prev"]) as f:
        for line in f:
            k, _, v = line.rstrip("\n").partition("=")
            prev[k] = v


def same_window(r1, r2):
    if r1 is None or r2 is None:
        return r1 is None and r2 is None
    return abs(float(r1) - float(r2)) <= 120   # a provider may report one reset a second apart


def measure(k, label):
    least, most, _ = SPAN[label]
    same = [x for x in hist if x.get(k) is not None and cur["t"] - x["t"] <= most * 60 and same_window(x.get(k + "r"), cur[k + "r"])]
    if not same:
        return None
    first = min(same, key=lambda x: x["t"])
    minutes = (cur["t"] - first["t"]) / 60
    pts = same + [cur]
    jobs = sum(float(x.get("n") or 0) for x in pts) / len(pts)
    burned = cur[k] - float(first[k])
    if minutes < least or burned <= 0 or jobs <= 0:
        return None   # too short, nothing moved, or no job to charge it to
    return burned / minutes / max(jobs, 1.0)


def clock(m):
    m = int(round(m))
    if m >= 1440:
        return f"{m // 1440}d{m % 1440 // 60:02d}h"
    return f"{m // 60}h{m % 60:02d}m" if m >= 60 else f"{m}m"


plan = {}
for k, label in (("s", "short"), ("l", "long")):
    if cur[k] is None:
        continue
    rate, src = measure(k, label), "measured"
    if rate is None:
        try:
            last = float(prev.get(label + "_rate", ""))
        except ValueError:
            last = 0.0
        if last > 0 and prev.get(label + "_src") in ("measured", "last measured"):
            rate, src = last, "last measured"
        else:
            rate, src = num("rate_" + label), "default"
    rate = max(rate, 0.0001)
    reset = cur[k + "r"]
    mins = max((reset - now) / 60 if reset and reset > now else SPAN[label][2], 1.0)
    used = cur[k]
    free = 100 - used - reserve                       # above the managing session's reserve
    tail = rate * running * min(mins, tail_min)       # what the running jobs will still burn
    room = free - tail
    fit = int(math.floor(room / (rate * min(mins, job_min)) + 1e-9)) if room > 0 else 0
    p = {"used": used, "mins": mins, "rate": rate, "src": src, "free": free, "tail": tail, "fit": fit, "new": fit}
    if label == "long":
        # even pace: no more jobs at once than the rest of the window carries to its reset, times the factor
        p["sustain"] = int(math.floor(pace * free / (rate * mins) + 1e-9)) if free > 0 else 0
        p["new"] = min(fit, max(p["sustain"] - running, 0))
    plan[label] = p

s, lw = plan.get("short"), plan.get("long")
spare = bool(s) and s["mins"] <= spare_min and s["free"] > 0
state, reason = "OK", ""
for label, p in plan.items():
    if p["used"] >= stop:
        state, reason = "STOP", f"{label} window {p['used']:g}% used, past the last-resort line QUOTA_STOP={stop:g}%; no new job, nothing running is stopped"
        break
if state == "OK":
    if lw and lw["used"] >= num("hold_long", 100):
        state, reason = "HOLD", f"long window {lw['used']:g}% used, holding from QUOTA_HOLD_LONG={num('hold_long'):g}%"
    elif s and s["used"] >= num("hold_short", 100) and not spare:
        state, reason = "HOLD", f"short window {s['used']:g}% used, holding from QUOTA_HOLD_SHORT={num('hold_short'):g}%"
allow = min(p["new"] for p in plan.values())
if state != "OK":
    allow = 0
elif allow <= 0:
    allow, state = 0, "HOLD"
    label = min(plan, key=lambda x: plan[x]["new"])
    p = plan[label]
    if label == "long" and p["fit"] > 0:
        reason = f"long window even pace: {p['sustain']} jobs at once to its reset in {clock(p['mins'])} (QUOTA_WEEK_PACE={pace:g}), {running} running"
    else:
        reason = f"{label} window: {running} running jobs will still burn {p['tail']:.1f}% of the {max(p['free'], 0):.1f}% above the reserve before its reset in {clock(p['mins'])}"
elif spare:
    state = "SPARE"
    reason = f"the short window resets in {clock(s['mins'])} and {s['free']:.0f}% above the reserve would be lost: {allow} may start"

parts = []
for label, p in plan.items():
    t = f"{label} {p['used']:g}% used, resets in {clock(p['mins'])}, {p['rate']:.4g}%/job-min ({p['src']}), room for {p['fit']}"
    if label == "long":
        t += f", even pace {p['sustain']} at once"
    parts.append(t)
parts.append(f"{running} running")
out(state=state, allow=allow, cap=0 if state in ("HOLD", "STOP") else running + allow, reason=reason, running=running)
for label, p in plan.items():
    out(**{label + "_used": f"{p['used']:g}", label + "_min": int(round(p["mins"])), label + "_rate": f"{p['rate']:.6g}",
           label + "_src": p["src"], label + "_new": p["new"]})
    if label == "long":
        out(long_sustain=p["sustain"])
out(text=" · ".join(parts))
PY
}

# ── the system monitor (spec 050): every minute, load, memory and disk ──
# Hot means no new job starts: one HOT line when it turns hot, one COOL line when it
# clears. Nothing running is ever stopped. The dispatcher reads monitor.state; when the
# monitor's timer is not running (the state is older than 3 minutes) it reads once itself.
# A sample is key=value lines: load5 (the 5-minute load average), cpus, mem_free_pct,
# mem_free_mb, disk_free_gb (the disk of HOME). FLEET_SAMPLER names a command that prints
# them instead (the self-test's fixed numbers). A value it cannot read holds nothing back.
sample() {
  if [ -n "${FLEET_SAMPLER:-}" ]; then "$FLEET_SAMPLER"; return; fi
  local d
  gitbash && sys_cim > /dev/null   # one PowerShell for both readings below
  sys_load; sys_mem
  d=$(df -Pk "$HOME" 2>/dev/null | awk 'END { if ($4 ~ /^[0-9]+$/) printf "%d", $4 / 1048576 }')
  printf 'disk_free_gb=%s\n' "$d"
}
sval() { printf '%s\n' "$1" | sed -n "s/^$2=//p" | head -1; }
isint() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; }
isnum() { case "$1" in ''|.|*[!0-9.]*|*.*.*) return 1 ;; esac; }
monitor_pass() {
  local st=$FLEET_HOME/monitor.state job="" s load cpus memp memmb disk why="" hot=no old calm
  lock_take monitor try || return 0
  s=$(sample 2>/dev/null)
  load=$(sval "$s" load5); cpus=$(sval "$s" cpus); memp=$(sval "$s" mem_free_pct); memmb=$(sval "$s" mem_free_mb); disk=$(sval "$s" disk_free_gb)
  if isnum "$load" && isint "$cpus" && [ "$cpus" -gt 0 ] && isnum "$LOAD_PER_CPU_MAX" \
     && awk -v l="$load" -v c="$cpus" -v x="$LOAD_PER_CPU_MAX" 'BEGIN { exit !(l > c * x) }'; then
    why="load $load on $cpus CPUs, over LOAD_PER_CPU_MAX=$LOAD_PER_CPU_MAX a CPU"
  fi
  if isint "$memp" && isint "$MEM_MIN_PCT" && [ "$memp" -lt "$MEM_MIN_PCT" ]; then
    why="${why:+$why; }memory $memp% free${memmb:+ ($memmb MB)}, under MEM_MIN_PCT=$MEM_MIN_PCT"
  fi
  if isint "$disk" && isint "$DISK_MIN_GB" && [ "$disk" -lt "$DISK_MIN_GB" ]; then
    why="${why:+$why; }disk $disk GB free, under DISK_MIN_GB=$DISK_MIN_GB"
    [ -n "$(find "$FLEET_HOME/.disk-low" -mmin -30 2>/dev/null)" ] || { touch "$FLEET_HOME/.disk-low"; event "DISK-LOW: $disk GB free, under DISK_MIN_GB=$DISK_MIN_GB: no new job"; }
  fi
  [ -n "$why" ] && hot=yes
  old=$(sed -n 's/^hot=//p' "$st" 2>/dev/null)
  { echo "hot=$hot"; echo "reason=$why"; echo "load5=$load"; echo "cpus=$cpus"; echo "mem_free_pct=$memp"
    echo "mem_free_mb=$memmb"; echo "disk_free_gb=$disk"; echo "at=$(date +%s)"; } > "$st.new.$$" && mv -f "$st.new.$$" "$st"
  calm="load ${load:-?} on ${cpus:-?} CPUs, memory ${memp:-?}% free, disk ${disk:-?} GB free"
  if [ $hot = yes ] && [ "$old" != yes ]; then event "HOT $why: no new job starts, nothing running is stopped"
  elif [ $hot = no ] && [ "$old" = yes ]; then event "COOL $calm: new jobs may start"; fi
  lock_drop monitor
}
monitor_hot() {
  local st=$FLEET_HOME/monitor.state at
  at=$(sed -n 's/^at=//p' "$st" 2>/dev/null | tr -cd 0-9)
  if [ -z "$at" ] || [ $(( $(date +%s) - at )) -gt 180 ]; then monitor_pass; fi
  [ "$(sed -n 's/^hot=//p' "$st" 2>/dev/null)" = yes ]
}
mon_v() { sed -n "s/^$1=//p" "$FLEET_HOME/monitor.state" 2>/dev/null; }
monitor_line() {  # the status page's line
  local at age
  [ -f "$FLEET_HOME/monitor.state" ] || { echo "no reading yet (just fleet monitor, or its timer)"; return 0; }
  at=$(mon_v at | tr -cd 0-9); age=$(( ($(date +%s) - ${at:-0}) / 60 ))
  if [ "$(mon_v hot)" = yes ]; then echo "HOT, no new job starts (read ${age}m ago): $(mon_v reason)$([ -s "$FLEET_HOME/build-peak" ] && printf '; disk %s GB free%s' "$(mon_v disk_free_gb)" "$(reserve_text)")"
  else echo "calm (read ${age}m ago): load $(mon_v load5) on $(mon_v cpus) CPUs, memory $(mon_v mem_free_pct)% free, disk $(mon_v disk_free_gb) GB free$(reserve_text)"; fi
}
# ── the disk a running lane is still going to fill (backlog n-467806) ──
# Each worktree lane of a Rust repository builds its own target/ (about 60 GB), and the
# monitor sees free disk only once it is written: on 2026-11-28 three lanes started minutes
# apart took the disk from 79 to 53 GB in 40 minutes. A lane's end measures its worktree's
# build folders and keeps the largest seen per repository in build-peak ("<repo key> <KB>"
# a line, a measured value only, never lowered). The dispatcher, before it starts a job of a
# repository with a peak, counts each running lane of a repository with a peak as that peak
# minus what its worktree holds now (never below 0), and starts the job only while free disk
# minus those minus the job's own peak stays at DISK_MIN_GB or above. A repository with no
# peak starts as before. The build folders: target/ when the repository has a Cargo.toml,
# else (and instead) the ones build_dirs = [...] names in [fleet] of its
# .ai-backbone/project.toml. FLEET_SIZER names a command that prints a folder's KB first
# on its line, as `du -sk` does (the self-test's fixed sizes). A lane's reading is cached a
# minute, and no reading is taken under a lock a gate waits on.
build_dirs() {  # repository: the build folders a worktree of it fills, relative, one a line
  local toml=$1/.ai-backbone/project.toml named=""
  if grep -qsE '^[[:space:]]*\[fleet\][[:space:]]*(#.*)?$' "$toml"; then
    named=$(awk '/^[[:space:]]*\[/ { t = $0; sub(/#.*/, "", t); gsub(/[[:space:]]/, "", t); intab = (t == "[fleet]"); next }
      intab && /^[[:space:]]*build_dirs[[:space:]]*=/ { l = $0; sub(/^[^=]*=/, "", l)
        while (match(l, /"[^"]*"/)) { d = substr(l, RSTART + 1, RLENGTH - 2); l = substr(l, RSTART + RLENGTH)
          if (d != "" && d !~ /^\// && ("/" d "/") !~ /\/\.\.?\//) print d } }' "$toml")
  fi
  if [ -n "$named" ]; then printf '%s\n' "$named"; elif [ -f "$1/Cargo.toml" ]; then echo target; fi
}
dir_kb() {  # folder: its KB, or nothing
  local n
  if [ -n "${FLEET_SIZER:-}" ]; then n=$("$FLEET_SIZER" "$1" 2>/dev/null | awk 'NR == 1 { print $1 }')
  else n=$(du -sk "$1" 2>/dev/null | awk 'NR == 1 { print $1 }'); fi
  isint "$n" && printf '%s' "$n"
}
wt_kb() {  # repository, worktree: the KB its build folders hold; nothing when it has none (a link is not its own)
  local d n t=0 seen=""
  while IFS= read -r d; do
    [ -n "$d" ] && [ -d "$2/$d" ] && [ ! -L "$2/$d" ] || continue
    n=$(dir_kb "$2/$d"); [ -n "$n" ] || continue
    t=$((t + n)); seen=1
  done <<EOF
$(build_dirs "$1")
EOF
  [ -n "$seen" ] && printf '%s' "$t"
  return 0
}
peak_kb() { awk -v k="$(repo_key "$1")" '$1 == k { print $2; exit }' "$FLEET_HOME/build-peak" 2>/dev/null; }
gb_of() { printf '%s' $(( ($1 + 524288) / 1048576 )); }   # KB -> GB, rounded
peak_note() {  # repository, worktree: at a lane's end; the peak a repository has only grows
  local kb old k f=$FLEET_HOME/build-peak
  kb=$(wt_kb "$1" "$2"); [ -n "$kb" ] || return 0
  k=$(repo_key "$1")
  lock_take peak
  old=$(peak_kb "$1")
  if ! isint "$old" || [ "$kb" -gt "$old" ]; then
    { awk -v k="$k" '$1 != k' "$f" 2>/dev/null; printf '%s %s\n' "$k" "$kb"; } > "$f.new.$$" && mv -f "$f.new.$$" "$f"
    say "BUILD-PEAK: $(basename "$1")'s build folders held $(gb_of "$kb") GB at this lane's end, its largest yet"
  fi
  lock_drop peak
}
# The worktree lane() made for a job (its naming, kept in step): beside the repository, or in
# a group shell the lane's repos/<name>, the worktree itself or a link to it.
lane_wt() {  # job, repository
  local name=${1#*--} sh
  sh=$(shell_of "$2")
  if [ -n "$sh" ]; then printf '%s' "$sh/.cache-wt/fleet/$name/repos/$(basename "$2")"
  else printf '%s' "$2/.cache-wt/fleet-$name"; fi
}
lane_kb() {  # job, repository: what its worktree's build folders hold now (cached a minute); - when it has no worktree
  local c=$FLEET_HOME/sizes/$1 w kb
  w=$(lane_wt "$1" "$2")
  [ -d "$w" ] || { rm -f "$c"; echo -; return 0; }
  if [ -f "$c" ] && [ $(( $(date +%s) - $(mtime "$c") )) -lt 60 ] && isint "$(cat "$c")"; then cat "$c"; return 0; fi
  kb=$(wt_kb "$2" "$w"); kb=${kb:-0}
  mkdir -p "$FLEET_HOME/sizes"; printf '%s\n' "$kb" > "$c.new.$$" && mv -f "$c.new.$$" "$c"
  echo "$kb"
}
# KB the running lanes are still going to write: each lane of a repository with a peak, its
# peak minus what it holds. A lane with no worktree yet (started under two minutes ago) is
# making one and counts its whole peak; a lane whose worktree is gone counts nothing.
reserved_kb() {
  local j p r s pk kb t=0 now; now=$(date +%s)
  while read -r j p r s; do
    [ -n "$j" ] || continue
    pk=$(peak_kb "$r"); isint "$pk" || continue
    kb=$(lane_kb "$j" "$r")
    if [ "$kb" = - ]; then isint "$s" && [ $((now - s)) -lt 120 ] && t=$((t + pk)); continue; fi
    [ "$kb" -lt "$pk" ] && t=$((t + pk - kb))
  done <<EOF
$(lanes)
EOF
  echo "$t"
}
# 0 when a job of the repository may start against the disk; else 1 and, at most every 30
# minutes, one DISK-RESERVE line. No floor (DISK_MIN_GB=0), no peak, or no reading: 0.
disk_room() {  # repository, queued file
  local pk free res left
  isint "$DISK_MIN_GB" && [ "$DISK_MIN_GB" -gt 0 ] || return 0
  pk=$(peak_kb "$1"); isint "$pk" || return 0
  free=$(mon_v disk_free_gb); isint "$free" || return 0
  res=$(reserved_kb)
  left=$(( free * 1048576 - res - pk ))
  [ "$left" -lt $(( DISK_MIN_GB * 1048576 )) ] || return 0
  if [ -z "$(find "$FLEET_HOME/.disk-reserve" -mmin -30 2>/dev/null)" ]; then
    touch "$FLEET_HOME/.disk-reserve"; job=$(basename "$2" .job)
    event "DISK-RESERVE: $job waits: $free GB free, $(gb_of "$res") GB reserved for the running lanes' builds and $(gb_of "$pk") GB for its own would leave $(( left / 1048576 )) GB, under DISK_MIN_GB=$DISK_MIN_GB"
    job=""
  fi
  return 1
}
reserve_text() {  # ", <n> GB reserved ..." once a repository has a peak, else nothing
  [ -s "$FLEET_HOME/build-peak" ] || return 0
  printf ', %s GB reserved for running builds' "$(gb_of "$(reserved_kb)")"
}

# ── the event watcher: a managing session runs it in the background and is woken ──
# It reads fleet.log from the byte it started at, so an older line never wakes it, and it
# never looks at a process list, so it cannot match its own command line (n-8e0eb9). The
# event is the word after the date, the time and the job; the same word later in a line,
# and an informational event (QUOTA-OK, HOT, COOL, a refused refill), wake nothing.
WAKE_EVENTS="STOP READY REF-DRIFT REF-WRITE PUSH-WARN QUOTA-STOP QUOTA-SPARE QUOTA-HOLD DISK-LOW"
wake_line() {
  awk -v w=" $WAKE_EVENTS " '{ e = $4; sub(/:$/, "", e); if (e != "" && (index(w, " " e " ") || (e == "LANE" && $5 == "DONE"))) { print; exit } }' "$1"
}
fsize() { if [ -f "$1" ]; then wc -c < "$1" | tr -d ' '; else echo 0; fi; }
watch() {
  load_conf
  local off size n line tf=$FLEET_HOME/.watch.$$
  trap 'rm -f "$tf" "$tf.l"' EXIT
  off=$(fsize "$FLOG")
  [ -n "${FLEET_QUIET:-}" ] || echo "fleet watch: waiting for a line that wakes a session, in $FLOG from byte $off" >&2
  while :; do
    size=$(fsize "$FLOG")
    [ "$size" -lt "$off" ] && off=0   # the log was cut: read it again from its start
    if [ "$size" -gt "$off" ]; then
      tail -c +$((off + 1)) "$FLOG" 2>/dev/null | head -c $((size - off)) > "$tf"
      # whole lines only: a line still being written is read on the next look
      n=$(tr -cd '\n' < "$tf" | wc -c | tr -d ' ')
      if [ "$n" -gt 0 ]; then
        head -n "$n" "$tf" > "$tf.l"
        off=$((off + $(fsize "$tf.l")))
        line=$(wake_line "$tf.l")
        [ -n "$line" ] && { printf '%s\n' "$line"; exit 0; }
      fi
    fi
    sleep "${FLEET_WATCH_POLL_SEC:-2}"
  done
}
# One look for a scheduled task (spec 061, task 14; the spec names no tick, so this is the
# smallest one): writes the heartbeat file FLEET_HOME/watch.heartbeat (the time and the pid),
# reads fleet.log from the byte the last tick stopped at (the first tick starts at the end),
# prints the first line that wakes a session, keeps the offset and exits 0.
watch_tick() {
  load_conf
  mkdir -p "$FLEET_HOME"
  local offf=$FLEET_HOME/.watch.offset off size n line tf=$FLEET_HOME/.watch-tick.$$
  trap 'rm -f "$tf" "$tf.l"' EXIT
  printf '%s pid %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" > "$FLEET_HOME/watch.heartbeat"
  size=$(fsize "$FLOG")
  off=$(cat "$offf" 2>/dev/null); isint "$off" || off=$size
  [ "$size" -lt "$off" ] && off=0
  if [ "$size" -gt "$off" ]; then
    tail -c +$((off + 1)) "$FLOG" 2>/dev/null | head -c $((size - off)) > "$tf"
    n=$(tr -cd '\n' < "$tf" | wc -c | tr -d ' ')
    if [ "$n" -gt 0 ]; then
      head -n "$n" "$tf" > "$tf.l"
      off=$((off + $(fsize "$tf.l")))
      line=$(wake_line "$tf.l")
      [ -n "$line" ] && printf '%s\n' "$line"
    fi
  fi
  printf '%s\n' "$off" > "$offf"
  exit 0
}

# ── mobile devices: the last running job on a mobile repository shuts them down ──
# MOBILE_REPOS names the repositories (by folder name) whose tests boot simulators and
# emulators and leave them up for the next test. When the last running lane on one of
# them ends, DEVICES_OFF_CMD runs; empty, "xcrun simctl shutdown all" (macOS, when xcrun
# is there) and "adb -s <serial> emu kill" for each running emulator (when adb is there).
# Never while another mobile job still runs.
is_mobile() { local n; for n in $MOBILE_REPOS; do [ "$(basename "$1")" = "$n" ] && return 0; done; return 1; }
mobile_end() {
  [ -n "$MOBILE_REPOS" ] && is_mobile "$repo" || return 0
  local j p r s rc
  while read -r j p r s; do
    [ -n "$j" ] && [ "$j" != "$job" ] && is_mobile "$r" && return 0
  done <<EOF
$(lanes)
EOF
  if [ -n "$DEVICES_OFF_CMD" ]; then
    bash -c "$DEVICES_OFF_CMD" < /dev/null > /dev/null 2>&1; rc=$?
    event "DEVICES-OFF: the last mobile job ended; DEVICES_OFF_CMD ran (exit $rc)"
    return 0
  fi
  local off="" e
  if [ "$(os)" = Darwin ] && command -v xcrun > /dev/null 2>&1; then
    xcrun simctl shutdown all < /dev/null > /dev/null 2>&1 && off=" simulators (simctl shutdown all)"
  fi
  if command -v adb > /dev/null 2>&1; then
    for e in $(adb devices 2>/dev/null | awk '/^emulator-[0-9]+/ { print $1 }'); do
      adb -s "$e" emu kill < /dev/null > /dev/null 2>&1 && off="$off $e"
    done
  fi
  [ -n "$off" ] && event "DEVICES-OFF: the last mobile job ended;$off"
  return 0
}

# ── the scheduler: the fleet's timers, installed for this user ──
# One line per timer: its name, seconds between runs, the fleet.sh command it runs.
# Install and uninstall need nothing else.
fleet_timers() {
  echo "dispatch 60 dispatch"
  echo "govern 300 govern"
  echo "monitor 60 monitor"
}
os() { printf '%s' "${FLEET_OS:-$(uname)}"; }
unit_esc() { printf '%s' "$1" | sed 's/%/%%/g'; }   # % starts a systemd specifier
xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
TIMER_MARK="written by ai-backbone fleet-install (spec 050); just fleet-uninstall removes it"
TIMER_ENV="PATH FLEET_HOME FLEET_CONF FLEET_SRC FLEET_QUIET"
timers_rec() { printf '%s' "$FLEET_HOME/timers.installed"; }
agents_dir() { printf '%s' "$HOME/Library/LaunchAgents"; }
units_dir() { printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"; }
# A launchd agent: every N seconds, the installed copy runs one command. AbandonProcessGroup:
# launchd kills what is left in a job's process group when the job ends, and the lanes a
# pass starts must outlive it.
plist_text() {  # name seconds command
  local k
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- $TIMER_MARK -->
<plist version="1.0">
<dict>
  <key>Label</key><string>ai-backbone.fleet.$1</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$(xml "$FLEET_HOME/bin/fleet.sh")</string><string>$3</string></array>
  <key>StartInterval</key><integer>$2</integer>
  <key>AbandonProcessGroup</key><true/>
  <key>EnvironmentVariables</key>
  <dict>
EOF
  for k in $TIMER_ENV; do
    [ -n "${!k:-}" ] && printf '    <key>%s</key><string>%s</string>\n' "$k" "$(xml "${!k}")"
  done
  cat <<EOF
  </dict>
  <key>StandardOutPath</key><string>$(xml "$LOG_DIR/timer-$1.log")</string>
  <key>StandardErrorPath</key><string>$(xml "$LOG_DIR/timer-$1.log")</string>
</dict>
</plist>
EOF
}
# A systemd user service and its timer. KillMode=process: systemd stops what is left in a
# oneshot service's group when its main process ends, and the lanes must outlive the pass.
service_text() {  # name seconds command
  local k
  printf '# %s\n[Unit]\nDescription=ai-backbone fleet: %s\n\n[Service]\nType=oneshot\nKillMode=process\n' "$TIMER_MARK" "$1"
  for k in $TIMER_ENV; do
    [ -n "${!k:-}" ] && printf 'Environment="%s=%s"\n' "$k" "$(unit_esc "${!k}")"
  done
  printf 'ExecStart=/bin/bash "%s" %s\nStandardOutput=append:%s\nStandardError=append:%s\n' \
    "$(unit_esc "$FLEET_HOME/bin/fleet.sh")" "$3" "$(unit_esc "$LOG_DIR/timer-$1.log")" "$(unit_esc "$LOG_DIR/timer-$1.log")"
}
timer_text() {  # name seconds
  printf '# %s\n[Unit]\nDescription=ai-backbone fleet: %s every %s seconds\n\n[Timer]\nOnActiveSec=%s\nOnUnitActiveSec=%s\nAccuracySec=1s\n\n[Install]\nWantedBy=timers.target\n' \
    "$TIMER_MARK" "$1" "$2" "$2" "$2"
}
# Windows (spec 061): a Task Scheduler task per timer, ai-backbone-fleet-<name>, registered
# with schtasks from an XML file kept in FLEET_HOME/timers. The XML carries the mark in its
# Description (schtasks /Create has no description flag), so uninstall deletes only a task
# whose own XML says the backbone wrote it. Measured on Windows 11 10.0.26300: schtasks
# refuses a UTF-8 file that declares its encoding and reads one that does not in the ANSI
# code page, so it gets a UTF-16 copy; a task's bash has no /usr/bin on PATH, so it runs a
# small script that sets the installer's environment first; and a task that runs while the
# user is signed in opens its program's window, so it starts mintty hidden (-w hide), which
# Git for Windows ships. No stored password: InteractiveToken, so it runs only while the
# user is signed in. MSYS_NO_PATHCONV keeps /Create, /TN and /XML from turning into paths.
windows() { case "$(os)" in MINGW*|MSYS*|CYGWIN*) return 0 ;; esac; return 1; }
winpath() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }
timers_dir() { printf '%s' "$FLEET_HOME/timers"; }
runner_text() {  # name command: the script the task runs, with the installer's environment
  local k
  printf '#!/bin/bash\n# %s\n' "$TIMER_MARK"
  for k in $TIMER_ENV; do
    [ -n "${!k:-}" ] && printf 'export %s=%q\n' "$k" "${!k}"
  done
  printf 'exec /bin/bash %q %s >> %q 2>&1\n' "$FLEET_HOME/bin/fleet.sh" "$2" "$LOG_DIR/timer-$1.log"
}
task_text() {  # name seconds: the task, every N seconds rounded to whole minutes (at least 1)
  local m=$(( $2 / 60 )); [ "$m" -ge 1 ] || m=1
  cat <<EOF
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>$(xml "$TIMER_MARK")</Description></RegistrationInfo>
  <Triggers>
    <TimeTrigger>
      <StartBoundary>2000-01-01T00:00:00</StartBoundary>
      <Repetition><Interval>PT${m}M</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition>
      <Enabled>true</Enabled>
    </TimeTrigger>
  </Triggers>
  <Principals><Principal id="Author"><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <ExecutionTimeLimit>PT1H</ExecutionTimeLimit>
    <StartWhenAvailable>true</StartWhenAvailable>
    <Enabled>true</Enabled>
  </Settings>
  <Actions Context="Author">
    <Exec><Command>$(xml "$(winpath /usr/bin/mintty.exe)")</Command><Arguments>-w hide -e /bin/bash "$(xml "$(timers_dir)/$1.sh")"</Arguments></Exec>
  </Actions>
</Task>
EOF
}
task_has_mark() {  # task name: it exists and its XML carries the mark
  MSYS_NO_PATHCONV=1 schtasks /Query /TN "$1" /XML 2>/dev/null | tr -d '\0' | grep -qF "$TIMER_MARK"
}
task_register() {  # task name, its XML file
  local u="$2.utf16.$$" rc
  { printf '\377\376'; { printf '<?xml version="1.0" encoding="UTF-16"?>\n'; cat "$2"; } | iconv -f UTF-8 -t UTF-16LE; } > "$u" || { rm -f "$u"; return 1; }
  MSYS_NO_PATHCONV=1 schtasks /Create /TN "$1" /XML "$(winpath "$u")" /F > /dev/null 2>&1; rc=$?
  rm -f "$u"; return $rc
}
fleet_tasks() {  # the fleet's task names in the scheduler's root folder, as record lines
  MSYS_NO_PATHCONV=1 schtasks /Query /FO CSV /NH 2>/dev/null | tr -d '\0\r' | sed -n 's/^"\\\(ai-backbone-fleet-[^"\\]*\)".*/schtasks:\1/p'
}
put_file() {  # path text: written only when it differs; prints new, changed or unchanged
  local t
  mkdir -p "$(dirname "$1")" || return 1
  if [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; then echo unchanged; return 0; fi
  if [ -f "$1" ]; then t=changed; else t=new; fi
  printf '%s\n' "$2" > "$1.new.$$" && mv -f "$1.new.$$" "$1" && echo "$t"
}
fleet_install() {
  load_conf
  local sys name sec cmd f g st g_st uid rec loaded tn
  sys=$(os)
  case "$sys" in Darwin|Linux) ;;
    MINGW*|MSYS*|CYGWIN*)
      command -v schtasks > /dev/null 2>&1 || { echo "fleet-install: schtasks is not on PATH; the timers are Windows Task Scheduler tasks"; exit 2; }
      command -v iconv > /dev/null 2>&1 || { echo "fleet-install: iconv is not on PATH; schtasks reads the task file in UTF-16 only"; exit 2; }
      if command -v cygpath > /dev/null 2>&1 && [ ! -x /usr/bin/mintty.exe ]; then
        echo "fleet-install: /usr/bin/mintty.exe is missing; the tasks start it hidden (Git for Windows ships it)"; exit 2
      fi ;;
    *) echo "fleet-install: $sys has no scheduler the fleet knows (launchd on macOS, systemd on Linux, Task Scheduler on Windows)"; exit 2 ;;
  esac
  # The timers run the installed copy; FLEET_SRC lets a pass bring it up to date after a backbone update.
  install_self
  FLEET_CONF=$(cd "$(dirname "$FLEET_CONF")" && pwd)/$(basename "$FLEET_CONF")
  FLEET_SRC=""; [ "$SELF" = "$FLEET_HOME/bin/fleet.sh" ] || FLEET_SRC=$SELF
  FLEET_QUIET=1
  rec=$(timers_rec); : > "$rec.new"
  uid=$(id -u)
  echo "The fleet's timers ($sys), for this user:"
  while read -r name sec cmd; do
    [ -n "$name" ] || continue
    if [ "$sys" = Darwin ]; then
      f="$(agents_dir)/ai-backbone.fleet.$name.plist"
      st=$(put_file "$f" "$(plist_text "$name" "$sec" "$cmd")") || { echo "fleet-install: could not write $f"; exit 1; }
      echo "$f" >> "$rec.new"
      loaded=0; launchctl print "gui/$uid/ai-backbone.fleet.$name" > /dev/null 2>&1 && loaded=1
      if [ "$st" != unchanged ] || [ $loaded = 0 ]; then
        [ $loaded = 1 ] && launchctl bootout "gui/$uid/ai-backbone.fleet.$name" > /dev/null 2>&1
        launchctl bootstrap "gui/$uid" "$f" > /dev/null 2>&1 || echo "  launchctl bootstrap gui/$uid $f failed: the file is written, the timer is not loaded"
      fi
      echo "  $name every $sec s: $f ($st)"
    elif windows; then
      tn="ai-backbone-fleet-$name"; f="$(timers_dir)/$name.sh"; g="$(timers_dir)/$tn.xml"
      st=$(put_file "$f" "$(runner_text "$name" "$cmd")") || { echo "fleet-install: could not write $f"; exit 1; }
      g_st=$(put_file "$g" "$(task_text "$name" "$sec")") || { echo "fleet-install: could not write $g"; exit 1; }
      printf '%s\n%s\nschtasks:%s\n' "$f" "$g" "$tn" >> "$rec.new"
      if [ "$g_st" != unchanged ] || ! task_has_mark "$tn"; then
        task_register "$tn" "$g" || echo "  schtasks /Create /TN $tn failed: the file is written, the task is not registered"
      fi
      echo "  $name every $sec s: scheduled task $tn from $g ($g_st), running $f ($st)"
    else
      f="$(units_dir)/ai-backbone-fleet-$name.service"; g="$(units_dir)/ai-backbone-fleet-$name.timer"
      st=$(put_file "$f" "$(service_text "$name" "$sec" "$cmd")") || { echo "fleet-install: could not write $f"; exit 1; }
      printf '%s\n' "$f" >> "$rec.new"
      g_st=$(put_file "$g" "$(timer_text "$name" "$sec")") || { echo "fleet-install: could not write $g"; exit 1; }
      printf '%s\n' "$g" >> "$rec.new"
      echo "  $name every $sec s: $f ($st) and $g ($g_st)"
    fi
  done <<EOF
$(fleet_timers)
EOF
  if [ "$sys" = Linux ]; then
    systemctl --user daemon-reload > /dev/null 2>&1 || echo "  systemctl --user daemon-reload failed: the files are written, the timers are not loaded"
    while read -r name sec cmd; do
      [ -n "$name" ] || continue
      systemctl --user enable --now "ai-backbone-fleet-$name.timer" > /dev/null 2>&1 || echo "  systemctl --user enable --now ai-backbone-fleet-$name.timer failed"
    done <<EOF
$(fleet_timers)
EOF
    echo "  They run while you are logged in; to keep them running after you log out: loginctl enable-linger"
  fi
  windows && echo "  They run while you are signed in (no stored password), on battery too; schtasks /Query /TN ai-backbone-fleet-dispatch shows one."
  sort -u "$rec.new" > "$rec"; rm -f "$rec.new"
  echo "  They run $FLEET_HOME/bin/fleet.sh with $FLEET_CONF."
  echo "  Their own output: $LOG_DIR/timer-<name>.log; the events: $FLOG"
  echo "  What was written is listed in $rec; just fleet-uninstall removes exactly that."
}
fleet_uninstall() {
  local sys rec f uid n=0 base units=0 tn
  sys=$(os); rec=$(timers_rec); uid=$(id -u)
  mkdir -p "$FLEET_HOME"
  # What install wrote, by its record; with no record, the fleet's own names that carry its mark.
  { [ -f "$rec" ] && cat "$rec"
    ls "$(agents_dir)"/ai-backbone.fleet.*.plist "$(units_dir)"/ai-backbone-fleet-*.service "$(units_dir)"/ai-backbone-fleet-*.timer "$(timers_dir)"/* 2>/dev/null
    windows && fleet_tasks
  } | sort -u > "$rec.todo"
  while read -r f; do
    case "$f" in
      schtasks:*)  # a task goes only when its own XML carries the mark, whatever its name
        tn=${f#schtasks:}
        windows && task_has_mark "$tn" || continue
        MSYS_NO_PATHCONV=1 schtasks /Delete /TN "$tn" /F > /dev/null 2>&1 && { echo "removed scheduled task $tn"; n=$((n + 1)); }
        continue ;;
    esac
    [ -f "$f" ] && grep -qF "$TIMER_MARK" "$f" || continue
    base=$(basename "$f")
    case "$base" in
      *.plist) launchctl bootout "gui/$uid/${base%.plist}" > /dev/null 2>&1 ;;
      *.timer) systemctl --user disable --now "$base" > /dev/null 2>&1; units=1 ;;
      *.service) systemctl --user stop "$base" > /dev/null 2>&1; units=1 ;;
    esac
    rm -f "$f" && { echo "removed $f"; n=$((n + 1)); }
  done < "$rec.todo"
  rm -f "$rec.todo" "$rec"
  if [ "$n" -eq 0 ]; then echo "No fleet timers are installed for this user: nothing to remove."; return 0; fi
  [ $units = 1 ] && systemctl --user daemon-reload > /dev/null 2>&1
  echo "The fleet's timers are gone. Running lanes finish on their own; queued jobs wait for just fleet dispatch."
  return 0
}

# ── awake: a running lane holds the machine awake ──
# 2026-11-26: on AC power a Mac slept after one idle minute and a night's lanes froze for
# eight hours, because only the managing session's own turn held an assertion. The holder
# watches the lane's PID, so it ends with the lane, a killed one too.
hold_awake() {
  local me=$$
  case "$(os)" in
    Darwin) command -v caffeinate > /dev/null 2>&1 || { say "AWAKE: no caffeinate; the machine may sleep under this lane"; return 0; }
      caffeinate -s -w "$me" < /dev/null > /dev/null 2>&1 & ;;
    Linux) command -v systemd-inhibit > /dev/null 2>&1 || { say "AWAKE: no systemd-inhibit; the machine may sleep under this lane"; return 0; }
      systemd-inhibit --what=sleep --who=ai-backbone-fleet --why="fleet lane $job" --mode=block \
        bash -c 'while kill -0 "$1" 2>/dev/null; do sleep 5; done' fleet-awake "$me" < /dev/null > /dev/null 2>&1 & ;;
    *) return 0 ;;
  esac
  AWAKE=$!
}
# ── the panel (the owner, 2026-11-28): the maintainer's one screen, short tables in brain_lang ──
# just panel runs it from the project's root. The fleet's half (lanes, queues, quota, machine,
# the last day's events) is read here, one tab-separated record a line, and only when a config
# exists; the rest (specs, notes, owner tasks) the renderer reads from the project itself.
# PANEL_PY names the Python (just _py); PANEL_EXTRA a file whose text goes at the end (the
# project's optional panel-extra recipe); PANEL_ROOT the project (default: here).
job_title() {  # a job file: its Title: line, else its first words
  local t; t=$(body "$1" | grep -m1 '^Title:' | sed 's/^Title: *//')
  [ -n "$t" ] || t=$(body "$1" | grep -m1 . | cut -c1-80)
  printf '%s' "$t" | tr '\t' ' '
}
panel_data() {
  local j p r s t f pool worker max n prio
  printf 'conf\t%s\nhome\t%s\nlog\t%s\ndisk_min\t%s\nmax_per_repo\t%s\nrefill\t%s\n' \
    "$FLEET_CONF" "$FLEET_HOME" "$FLOG" "$DISK_MIN_GB" "$MAX_PER_REPO" "$REFILL"
  # what the running lanes' builds will still write, once a repository has a measured peak
  [ -s "$FLEET_HOME/build-peak" ] && printf 'disk_reserved\t%s\n' "$(gb_of "$(reserved_kb)")"
  while read -r j p r s; do
    [ -n "$j" ] || continue
    t=""
    for f in "$J"/started/*/"$j".task; do
      [ -f "$f" ] || continue
      t=$(grep -m1 '^Title:' "$f" | sed 's/^Title: *//'); [ -n "$t" ] || t=$(grep -m1 . "$f" | cut -c1-80)
    done
    printf 'lane\t%s\t%s\t%s\t%s\t%s\n' "$j" "$p" "$(basename "$r")" "$s" "$(printf '%s' "$t" | tr '\t' ' ')"
  done <<EOF
$(lanes)
EOF
  for pool in $POOLS; do
    case "$pool" in *[!a-z0-9_]*) continue ;; esac
    worker=$(pool_var WORKER "$pool"); max=$(int_or "$(pool_var MAX "$pool")" 0)
    n=$(lanes | awk -v p="$pool" '$2 == p' | wc -l | tr -d ' ')
    printf 'pool\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$pool" "${worker:-}" "$max" "$(queue_len "$pool")" "$n" "$(room "$pool")" "$(has_provider "$pool" && echo yes || echo no)"
    # the queue in the dispatcher's order: priority first, then the oldest file, then the name
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      prio=$(field "$f" prio | tr -cd 0-9)
      printf 'queued\t%s\t%s\t%s\t%s\t%s\n' "$pool" "${prio:-0}" "$(basename "$f" .job)" "$(basename "$(field "$f" repo)")" "$(job_title "$f")"
    done < <(for f in "$J/$pool"/*.job; do [ -f "$f" ] || continue; p=$(field "$f" prio | tr -cd 0-9); printf '%s %s %s\n' "${p:-0}" "$(mtime "$f")" "$f"; done | sort -k1,1nr -k2,2n -k3 | cut -d' ' -f3-)
  done
}
panel() {
  local data py=${PANEL_PY:-$(fleet_py || echo python3)} rc
  data=$(mktemp "${TMPDIR:-/tmp}/fleet-panel.XXXXXX") || exit 1
  if [ -n "${FLEET_CONF:-}" ] && [ -f "$FLEET_CONF" ]; then ( load_conf; panel_data ) > "$data" 2> /dev/null; fi
  "$py" - "$data" "$@" <<'PY'
import datetime as dt
import glob
import json
import os
import re
import shutil
import sys
import time

TEXT = {
    "en": {
        "title": "Panel", "no_fleet": "No fleet here (.ai-backbone/fleet.conf): lanes, queues and the last 24 hours are left out.",
        "lanes": "Lanes: {n} running", "lanes_cols": ["Job", "Pool", "Repo", "Time"], "lanes_none": "_Nothing running._",
        "queue": "Up next", "queue_cols": ["Pool", "Running", "Queued", "First 5 (★ priority)"], "queue_none": "_No pools._",
        "more": "+{n} more", "limits": "Limits", "limits_cols": ["What", "State"],
        "quota_row": "Quota {pool}", "disk": "Disk", "machine": "Machine",
        "approvals": "Waiting for your approval", "approvals_cols": ["What", "Title"],
        "kind_spec": "draft spec", "kind_note": "decision waits", "kind_backlog": "backlog",
        "approvals_none": "_Nothing waits for your approval._",
        "owner": "Waiting for you", "owner_cols": ["#", "Task"], "owner_none": "_brain/owner-tasks.md is empty or missing._",
        "last": "Last 24 hours: {a} accepted, {s} stopped", "last_cols": ["Result", "Job", "At"],
        "accepted": "accepted", "stopped": "stopped", "last_none": "_No job ended in the last 24 hours._",
        "suggest": "Suggestion",
        "d": "{}d{:02d}h", "h": "{}h{:02d}m", "m": "{}m", "pct": "{}%",
        "q_none_all": "no quota rule", "q_wait": "no reading yet (just fleet govern)",
        "q_short": "5-hour: {p} left, resets in {t}", "q_long": "week: {p} left, resets in {t}",
        "q_may": "{n} may start now", "q_bad": "unreadable: {r}", "read_ago": "(read {t} ago)",
        "disk_free": "{f} GB free", "disk_reserved": ", {r} GB reserved for running builds", "disk_min": " (floor {m} GB)", "disk_low": "LOW: ",
        "mon_none": "no reading yet (just fleet monitor)", "mon_hot": "HOT, no new job starts: {r}",
        "mon_cool": "COOL: load {l} on {c} CPUs, memory {m} free",
        "s_hot": "The machine is hot and starts nothing new ({r}). Let a heavy job finish, or wait.",
        "s_disk": "The disk is filling up: {f} GB free. just trim-build clears old builds.",
        "s_quota": "Pool {pool}'s quota says {s}: nothing new starts; running jobs go on.",
        "s_empty": "Pool {pool} has an empty queue: write a job, or turn REFILL=on.",
        "s_pile": "{n} jobs wait on {repo}, and at most {m} run there at once. Move some to another repo or to later.",
        "s_stopped": "{n} jobs stopped in the last 24 hours: just fleet shows why.",
        "s_approve": "{n} things wait for your approval; the first: {t}.",
        "s_owner": "The first thing waiting for you: {t}.",
        "s_ok": "All is well; nothing waits for you.",
    },
    "tr": {
        "title": "Admin tablosu", "no_fleet": "Filo yok (.ai-backbone/fleet.conf): hatlar, sıra ve son 24 saat atlandı.",
        "lanes": "Hatlar: {n} iş çalışıyor", "lanes_cols": ["İş", "Havuz", "Repo", "Süre"], "lanes_none": "_Çalışan iş yok._",
        "queue": "Sıradakiler", "queue_cols": ["Havuz", "Çalışan", "Sırada", "İlk 5 (★ öncelikli)"], "queue_none": "_Havuz yok._",
        "more": "+{n} daha", "limits": "Limitler", "limits_cols": ["Ne", "Durum"],
        "quota_row": "Kota {pool}", "disk": "Disk", "machine": "Makine",
        "approvals": "Onayını bekleyenler", "approvals_cols": ["Ne", "Başlık"],
        "kind_spec": "taslak spec", "kind_note": "karar bekliyor", "kind_backlog": "backlog",
        "approvals_none": "_Onayını bekleyen bir şey yok._",
        "owner": "Seni bekleyenler", "owner_cols": ["#", "İş"], "owner_none": "_brain/owner-tasks.md boş ya da yok._",
        "last": "Son 24 saat: {a} kabul, {s} durdu", "last_cols": ["Sonuç", "İş", "Zaman"],
        "accepted": "kabul", "stopped": "durdu", "last_none": "_Son 24 saatte biten iş yok._",
        "suggest": "Öneri",
        "d": "{} gün {} sa", "h": "{} sa {:02d} dk", "m": "{} dk", "pct": "%{}",
        "q_none_all": "kota kuralı yok", "q_wait": "henüz okunmadı (just fleet govern)",
        "q_short": "5 saat: {p} kalan, {t} sonra yenilenir", "q_long": "hafta: {p} kalan, {t} sonra yenilenir",
        "q_may": "şimdi {n} iş başlayabilir", "q_bad": "okunamadı: {r}", "read_ago": "({t} önce okundu)",
        "disk_free": "{f} GB boş", "disk_reserved": ", {r} GB süren derlemelere ayrıldı", "disk_min": " (alt sınır {m} GB)", "disk_low": "DOLUYOR: ",
        "mon_none": "okuma yok (just fleet monitor)", "mon_hot": "HOT, yeni iş başlamaz: {r}",
        "mon_cool": "COOL: yük {l}, {c} CPU, bellek {m} boş",
        "s_hot": "Makine sıcak, yeni iş başlamıyor ({r}). Ağır bir iş bitsin ya da bekle.",
        "s_disk": "Disk doluyor: {f} GB boş. just trim-build eski derlemeleri temizler.",
        "s_quota": "{pool} havuzunun kotası {s}: yeni iş başlamıyor, çalışanlar sürüyor.",
        "s_empty": "{pool} havuzunun sırası boş: yeni iş yaz ya da REFILL=on aç.",
        "s_pile": "{repo} reposunda {n} iş sırada, orada aynı anda en çok {m} çalışır. Bir kısmını başka repoya ya da sonraya al.",
        "s_stopped": "Son 24 saatte {n} iş durdu: nedenini just fleet gösterir.",
        "s_approve": "{n} şey onayını bekliyor; ilki: {t}.",
        "s_owner": "Seni bekleyen ilk iş: {t}.",
        "s_ok": "Her şey yolunda; senden bir şey beklemiyor.",
    },
}
DECIDE = {"karar bekliyor", "decision", "needs decision", "awaiting decision", "decision waits"}
SKIP_BRAIN = {"secrets", "04-chat-archive", "05-files", "logs", "_templates"}

try:
    sys.stdout.reconfigure(encoding="utf-8")
except (AttributeError, ValueError):
    pass
args = sys.argv[2:]
if [a for a in args if a != "--json"]:
    print("panel: --json is the only option (just panel, just panel --json)")
    sys.exit(2)
as_json = "--json" in args
root = os.environ.get("PANEL_ROOT") or os.getcwd()
now = time.time()


def lang_of():
    try:
        with open(os.path.join(root, "AGENTS.md"), encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.match(r"^\|\s*brain_lang\s*\|\s*`?([A-Za-z_-]+)`?\s*\|", line)
                if m:
                    return m.group(1).lower()
    except OSError:
        pass
    return "en"


lang = lang_of()
T = TEXT["tr"] if lang == "tr" else TEXT["en"]


def kv(path):
    d = {}
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                k, _, v = line.rstrip("\n").partition("=")
                if k:
                    d[k] = v
    except OSError:
        return None
    return d


def num(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def whole(v):
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return 0


def dur(minutes):
    m = max(int(round(minutes)), 0)
    if m >= 1440:
        return T["d"].format(m // 1440, m % 1440 // 60)
    if m >= 60:
        return T["h"].format(m // 60, m % 60)
    return T["m"].format(m)


def pct(v):
    return T["pct"].format(int(round(max(min(v, 100), 0))))


def cell(s, width=60):
    s = re.sub(r"\s+", " ", str(s)).replace("|", "/").strip()
    return s if len(s) <= width else s[: width - 1].rstrip() + "…"


def table(cols, rows, width=60):
    out = ["| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
    out += ["| " + " | ".join(cell(c, width) for c in r) + " |" for r in rows]
    return out


# ── the fleet's records (fleet.sh panel_data) ──
fleet, lanes, pools, queued = {}, [], [], []
try:
    with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
        for line in fh:
            f = line.rstrip("\n").split("\t")
            if f[0] == "lane" and len(f) >= 6:
                lanes.append({"job": f[1], "pool": f[2], "repo": f[3], "started": num(f[4]) or now, "title": f[5]})
            elif f[0] == "pool" and len(f) >= 8:
                pools.append({"pool": f[1], "worker": f[2], "max": whole(f[3]), "queued": whole(f[4]),
                              "running": whole(f[5]), "room": whole(f[6]), "provider": f[7] == "yes"})
            elif f[0] == "queued" and len(f) >= 6:
                queued.append({"pool": f[1], "prio": whole(f[2]), "name": f[3], "repo": f[4], "title": f[5]})
            elif len(f) == 2:
                fleet[f[0]] = f[1]
except OSError:
    pass
has_fleet = "conf" in fleet
home = fleet.get("home", "")


def short_name(job):
    return re.sub(r"^[0-9]+-", "", job.split("--", 1)[-1])


# 1. lanes
lane_rows = []
for x in sorted(lanes, key=lambda x: x["started"]):
    x["minutes"] = int((now - x["started"]) // 60)
    lane_rows.append([x["title"] or short_name(x["job"]), x["pool"], x["repo"], dur(x["minutes"])])

# 2. queues
queue_rows = []
for p in pools:
    mine = [q for q in queued if q["pool"] == p["pool"]]
    p["next"] = [{"title": q["title"] or short_name(q["name"]), "prio": q["prio"], "repo": q["repo"]} for q in mine[:5]]
    shown = " · ".join(("★ " if q["prio"] > 0 else "") + cell(q["title"], 32) for q in p["next"]) or "—"
    if len(mine) > 5:
        shown += " · " + T["more"].format(n=len(mine) - 5)
    queue_rows.append([p["pool"], "{}/{}".format(p["running"], p["max"]), str(p["queued"]), shown])

# 3. limits
limit_rows, quota = [], []
for p in pools:
    q = {"pool": p["pool"], "may_start": p["room"], "state": None}
    st = kv(os.path.join(home, "quota", p["pool"] + ".state")) if home else None
    if not p["provider"]:
        q["state"] = "NONE"
        text = ""
    elif st is None:
        text = T["q_wait"]
    elif st.get("state") in ("OK", "SPARE", "HOLD", "STOP"):
        q["state"] = st["state"]
        age = max((now - (num(st.get("at")) or now)) / 60, 0)
        parts = [st["state"]]
        for label, key in (("short", "q_short"), ("long", "q_long")):
            used, mins = num(st.get(label + "_used")), num(st.get(label + "_min"))
            if used is None:
                continue
            left = max(100 - used, 0)
            left = round(left, 1)
            q[label + "_left_pct"] = int(left) if left == int(left) else left
            q[label + "_resets_min"] = int(round(max((mins or 0) - age, 0)))
            parts.append(T[key].format(p=pct(left), t=dur(q[label + "_resets_min"])))
        parts.append(T["q_may"].format(n=p["room"]))
        if age > 15:
            parts.append(T["read_ago"].format(t=dur(age)))
        text = " · ".join(parts)
    else:
        q["state"] = "UNREAD"
        q["reason"] = st.get("reason", "")
        text = T["q_bad"].format(r=q["reason"] or "?")
    quota.append(q)
    if p["provider"]:
        limit_rows.append([T["quota_row"].format(pool=p["pool"]), text])
free_pools = [p["pool"] for p in pools if not p["provider"]]
if free_pools:   # pools with no quota rule share one row
    limit_rows.append([T["quota_row"].format(pool=", ".join(free_pools)), T["q_none_all"]])

mon = kv(os.path.join(home, "monitor.state")) if home else None
disk_min = whole(fleet.get("disk_min")) if has_fleet else 0
disk_reserved = whole(fleet.get("disk_reserved")) if has_fleet and fleet.get("disk_reserved", "").isdigit() else None
disk = whole(mon.get("disk_free_gb")) if mon and mon.get("disk_free_gb", "").isdigit() else None
if disk is None:
    try:
        disk = int(shutil.disk_usage(os.path.expanduser("~")).free // 1073741824)
    except OSError:
        disk = None
# The fleet's DISK_MIN_GB is the floor (0 turns it off); with no fleet, 20 GB.
disk_floor = disk_min if has_fleet else 20
disk_low = disk is not None and disk_floor > 0 and disk < disk_floor * 1.5
if disk is not None:
    limit_rows.append([T["disk"], (T["disk_low"] if disk_low else "") + T["disk_free"].format(f=disk)
                       + (T["disk_reserved"].format(r=disk_reserved) if disk_reserved is not None else "")
                       + (T["disk_min"].format(m=disk_min) if disk_min > 0 else "")])
machine = None
if has_fleet:
    if mon is None:
        text = T["mon_none"]
    else:
        machine = {"hot": mon.get("hot") == "yes", "reason": mon.get("reason", ""), "load5": mon.get("load5", ""),
                   "cpus": mon.get("cpus", ""), "mem_free_pct": mon.get("mem_free_pct", "")}
        if machine["hot"]:
            text = T["mon_hot"].format(r=machine["reason"])
        else:
            text = T["mon_cool"].format(l=machine["load5"] or "?", c=machine["cpus"] or "?",
                                        m=pct(num(machine["mem_free_pct"]) or 0) if machine["mem_free_pct"] else "?")
        age = max((now - (num(mon.get("at")) or now)) / 60, 0)
        if age > 3:
            text += " " + T["read_ago"].format(t=dur(age))
    limit_rows.append([T["machine"], text])


# 4. approvals: draft specs, then notes and backlog lines a decision waits on
def front(path):
    fm, title = {}, None
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read(16384).splitlines()
    except OSError:
        return fm, title
    body = lines
    if lines and lines[0].strip() == "---":
        for i in range(1, len(lines)):
            if lines[i].strip() == "---":
                body = lines[i + 1:]
                break
            k, _, v = lines[i].partition(":")
            fm[k.strip().lower()] = v.strip().strip("\"'")
    for line in body:
        if line.startswith("# "):
            title = line[2:].strip()
            break
    return fm, title


approvals = []
spec_files = sorted(glob.glob(os.path.join(root, "docs", "specs", "*.md")))
spec_files += sorted(glob.glob(os.path.join(root, "repos", "*", "docs", "specs", "*.md")))
for f in spec_files:
    if os.path.basename(f).lower() == "readme.md":
        continue
    fm, title = front(f)
    if fm.get("status", "").lower() != "draft":
        continue
    rel = os.path.relpath(f, root)
    where = rel.split(os.sep)[1] + ": " if rel.startswith("repos" + os.sep) else ""
    approvals.append({"kind": "spec", "title": where + (title or os.path.basename(f)[:-3]), "path": rel})
brain = os.path.join(root, "brain")
for d, dirs, files in os.walk(brain):
    dirs[:] = sorted(x for x in dirs if x not in SKIP_BRAIN and not x.startswith("."))
    for n in sorted(files):
        if not n.endswith(".md") or n == "owner-tasks.md":
            continue
        f = os.path.join(d, n)
        fm, title = front(f)
        if re.sub(r"[-_]+", " ", fm.get("status", "").lower()).strip() in DECIDE:
            approvals.append({"kind": "note", "title": fm.get("title") or title or n[:-3], "path": os.path.relpath(f, root)})
try:
    with open(os.path.join(root, "docs", "backlog.md"), encoding="utf-8", errors="replace") as fh:
        for line in fh:
            low = line.lower()
            if line.startswith("- [ ]") and ("karar bekliyor" in low or "decision waits" in low):
                approvals.append({"kind": "backlog", "title": line[5:].strip(), "path": "docs/backlog.md"})
except OSError:
    pass
kind_word = {"spec": T["kind_spec"], "note": T["kind_note"], "backlog": T["kind_backlog"]}
approval_rows = [[kind_word[a["kind"]], a["title"]] for a in approvals[:5]]
if len(approvals) > 5:
    approval_rows.append(["", T["more"].format(n=len(approvals) - 5)])

# 5. the owner's own list: brain/owner-tasks.md, its open items (or its plain lines)
owner = []
try:
    with open(os.path.join(brain, "owner-tasks.md"), encoding="utf-8", errors="replace") as fh:
        lines = [x.rstrip("\n") for x in fh]
except OSError:
    lines = []
items, plain, fence = [], [], 0
for i, line in enumerate(lines):
    s = line.strip()
    if s == "---" and (i == 0 or fence == 1):
        fence += 1
        continue
    if fence == 1 or not s or s.startswith("#"):
        continue
    m = re.match(r"^(?:[-*+]|\d+[.)])\s+(?:\[(.)\]\s*)?(.*)$", s)
    if m:
        if (m.group(1) or "").lower() != "x" and m.group(2):
            items.append(m.group(2))
    else:
        plain.append(s)
owner = items if items else plain
owner_rows = [[str(i + 1), t] for i, t in enumerate(owner[:5])]
if len(owner) > 5:
    owner_rows.append(["", T["more"].format(n=len(owner) - 5)])

# 6. the last 24 hours, from fleet.log: accepted and stopped, newest first
titles, ended = {}, []
cut = dt.datetime.fromtimestamp(now - 86400).strftime("%Y-%m-%d %H:%M")
if has_fleet:
    try:
        with open(fleet.get("log", ""), encoding="utf-8", errors="replace") as fh:
            for line in fh:
                p = line.rstrip("\n").split(" ", 4)
                if len(p) < 4 or not re.match(r"^\d{4}-\d\d-\d\d$", p[0]):
                    continue
                stamp, job, word, rest = p[0] + " " + p[1], p[2], p[3], p[4] if len(p) > 4 else ""
                if word == "START":
                    m = re.match(r"^\([^)]*\): (.*)$", rest)
                    if m:
                        titles[job] = m.group(1)
                if stamp < cut:
                    continue
                if word == "ACCEPTED":
                    ended.append({"result": "accepted", "at": stamp, "job": job})
                elif word in ("STOP", "STOP:"):
                    ended.append({"result": "stopped", "at": stamp, "job": job})
    except OSError:
        pass
for e in ended:
    e["title"] = titles.get(e["job"]) or short_name(e["job"])
ended.reverse()
accepted = sum(1 for e in ended if e["result"] == "accepted")
stopped = len(ended) - accepted
today = dt.datetime.fromtimestamp(now).strftime("%Y-%m-%d")
last_rows = [[T[e["result"]], e["title"], e["at"][11:] if e["at"].startswith(today) else e["at"][5:]] for e in ended[:8]]


# 7. one suggestion: the first that applies
def suggestion():
    if machine and machine["hot"]:
        return T["s_hot"].format(r=machine["reason"])
    if disk_low:
        return T["s_disk"].format(f=disk)
    for q in quota:
        if q["state"] in ("HOLD", "STOP"):
            return T["s_quota"].format(pool=q["pool"], s=q["state"])
    if has_fleet:
        for p in pools:
            if p["worker"] and p["max"] > 0 and p["queued"] == 0 and fleet.get("refill") != "on":
                return T["s_empty"].format(pool=p["pool"])
        per = {}
        for q in queued:
            per[q["repo"]] = per.get(q["repo"], 0) + 1
        mpr = max(whole(fleet.get("max_per_repo")), 1)
        for repo, n in sorted(per.items(), key=lambda x: -x[1]):
            if n >= 3 and n > mpr:
                return T["s_pile"].format(repo=repo, n=n, m=mpr)
            break
    if stopped:
        return T["s_stopped"].format(n=stopped)
    if approvals:
        return T["s_approve"].format(n=len(approvals), t=cell(approvals[0]["title"], 70))
    if owner:
        return T["s_owner"].format(t=cell(owner[0], 70))
    return T["s_ok"]


advice = suggestion()
extra = ""
xf = os.environ.get("PANEL_EXTRA", "")
if xf and os.path.isfile(xf):
    with open(xf, encoding="utf-8", errors="replace") as fh:
        extra = fh.read().rstrip()

if as_json:
    print(json.dumps({
        "lang": "tr" if lang == "tr" else "en", "at": dt.datetime.fromtimestamp(now).strftime("%Y-%m-%d %H:%M"),
        "fleet": has_fleet,
        "lanes": [{k: x[k] for k in ("job", "pool", "repo", "minutes", "title")} for x in lanes] if has_fleet else None,
        "queues": [{k: p[k] for k in ("pool", "worker", "max", "running", "queued", "room", "next")} for p in pools] if has_fleet else None,
        "limits": {"quota": quota, "disk_free_gb": disk, "disk_reserved_gb": disk_reserved, "disk_min_gb": disk_min or None, "machine": machine},
        "approvals": approvals, "owner_tasks": owner,
        "last_24h": {"accepted": accepted, "stopped": stopped, "items": ended[:8]} if has_fleet else None,
        "suggestion": advice, "extra": extra or None,
    }, ensure_ascii=False, indent=2))
    sys.exit(0)

# Sections, each a heading and a table (or one line when empty). A blank line between
# them while the page fits in 40 lines; past that, none: a heading ends a table anyway.
parts = [["## {} · {}".format(T["title"], dt.datetime.fromtimestamp(now).strftime("%Y-%m-%d %H:%M"))]]
if not has_fleet:
    parts.append(["_" + T["no_fleet"] + "_"])
else:
    parts.append(["### " + T["lanes"].format(n=len(lane_rows))] + (table(T["lanes_cols"], lane_rows) if lane_rows else [T["lanes_none"]]))
    parts.append(["### " + T["queue"]] + (table(T["queue_cols"], queue_rows) if queue_rows else [T["queue_none"]]))
parts.append(["### " + T["limits"]] + table(T["limits_cols"], limit_rows, 200))
parts.append(["### " + T["approvals"]] + (table(T["approvals_cols"], approval_rows) if approval_rows else [T["approvals_none"]]))
parts.append(["### " + T["owner"]] + (table(T["owner_cols"], owner_rows) if owner_rows else [T["owner_none"]]))
if has_fleet:
    parts.append(["### " + T["last"].format(a=accepted, s=stopped)] + (table(T["last_cols"], last_rows) if last_rows else [T["last_none"]]))
parts.append(["**{}:** {}".format(T["suggest"], advice)])
lines = sum(len(p) for p in parts)
gap = [""] if lines + len(parts) - 1 <= 40 else []
out = []
for p in parts:
    out += (gap if out else []) + p
if extra:
    out += ["", extra]
print("\n".join(out))
PY
  rc=$?
  rm -f "$data"
  return "$rc"
}

cmd=${1:-status}; [ $# -gt 0 ] && shift
case "$cmd" in
  status) status ;;
  panel) panel "$@" ;;
  init) init ;;
  dispatch) dispatch ;;
  govern) govern ;;
  monitor) load_conf; monitor_pass ;;
  _peak) load_conf; peak_note "$1" "$2" ;;
  _reserved) load_conf; reserved_kb ;;
  watch) watch ;;
  watch-tick) watch_tick ;;
  refill) refill "${1:-}" ;;
  _prompt) load_conf; fill_prompt "$(refill_prompt_path)" "$1" "$(int_or "$REFILL_COUNT" 4)" "$FLEET_HOME/refill/$1.stage" ;;
  _sample) sample ;;
  # one process helper, for the self-test: _proc alive|cmd|comm|ppid|cwd|env|list|tree|kill_tree|term [pid], named "<names>", spawn <script> [args], or load|mem
  _proc) case "${1:-}" in
      alive|cmd|comm|ppid|cwd|env|list|named|tree|kill_tree|term) "proc_$1" "${2:-}" ;;
      spawn) shift; proc_spawn "$@" ;;
      load|mem) "sys_$1" ;;
      *) echo "fleet: _proc alive|cmd|comm|ppid|cwd|env|list|tree|kill_tree|term <pid>, named <names>, spawn <script> [args], load, mem" >&2; exit 2 ;;
    esac ;;
  _wake) wake_line "$1" ;;
  lane) lane "$@" ;;
  regate) regate "$@" ;;
  _refs) refs_decl "$1" "${2:-}" "${3:-}" ;;
  _ports) ports_decl "$1" "${2:-}" "${3:-}" ;;
  wait) wait_job "${1:-}" ;;
  _slots) load_conf; slots "$1" ;;
  _room) load_conf; room "$1" ;;
  # shellcheck disable=SC2046
  _forecast) load_conf; gov_forecast $(gov_conf_args "${1:-}") "${@:2}" ;;
  install) fleet_install ;;
  uninstall) fleet_uninstall ;;
  _install) install_copy "$1" "$2" ;;
  *) echo "fleet: status, panel [--json], init, dispatch, govern, monitor, watch, refill <pool>, install, uninstall, regate <repo> <branch> [gate], wait <job>"; exit 2 ;;
esac
