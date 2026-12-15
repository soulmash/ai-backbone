# Sourced by self-test.sh in the fleetwin lane (spec 061, task 7): `fleet status` and one
# dispatched job with a stand-in worker, small enough for the windows-latest job. The same
# checks pass on Linux and macOS. Nothing here reaches a real worker or this machine's fleet.

fw="$tmp/fleetwin"; fwr="$fw/repo"; fleet_sh="$root/.ai-backbone/fleet.sh"
mkdir -p "$fw/logs" "$fw/bin"
cat > "$fw/fleet.conf" <<EOF
POOLS="alpha"
WORKER_alpha=claude
MAX_alpha=1
DAY_MAX_alpha=50
MAX_PER_REPO=1
STAGGER_SEC=0
DISK_MIN_GB=0
MAIN_BUSY_WAIT_SEC=0
LOCK_POLL_SEC=1
LOG_DIR="$fw/logs"
EOF
cat > "$fw/delegate" <<'EOF'
#!/usr/bin/env bash
if [ $# -ge 2 ]; then cd "repos/$1" || exit 1; fi
git checkout -q -b "delegate/w-$AI_BACKBONE_FLEET_JOB"
echo hi > work-win.txt; git add work-win.txt; git commit -q -m "feat: win"
EOF
chmod +x "$fw/delegate"
fwt() { env FLEET_HOME="$fw/home" FLEET_CONF="$fw/fleet.conf" FLEET_DELEGATE="$fw/delegate" FLEET_WAIT_POLL_SEC=0.2 FL="$fw" bash "$fleet_sh" "$@"; }
git init -q -b main "$fwr"
( cd "$fwr" && git config user.name Fixture && git config user.email f@example.invalid && git config commit.gpgsign false && echo hi > README.md && git add -A && git commit -q -m init )

check "fleet status prints the page with nothing running" "says '^Running: 0' fwt status"
mkdir -p "$fw/home/jobs/alpha"
printf 'repo=%s\ngate=%s\n---\n%s\n' "$fwr" "ls work-win.txt" "Title: win" > "$fw/home/jobs/alpha/001-win.job"
fwt dispatch > "$fw/dispatch.out" 2>&1
check "a dispatched stand-in job runs, is gated and merged into main" \
  "fwt wait alpha--win > /dev/null 2>&1; git -C '$fwr' cat-file -e main:work-win.txt"
check "fleet status then shows it done, nothing running" "says 'alpha--win ACCEPTED' fwt status && says '^Running: 0' fwt status"
# The recipe itself (it left _requires-wsl): the same page through `just fleet`, which must not
# say it needs WSL2 even where uname names Git Bash.
fw_just() { env FLEET_HOME="$fw/home" FLEET_CONF="$fw/fleet.conf" FL="$fw" just -f "$root/Justfile" fleet "$@"; }
check "just fleet status runs, the recipe no longer needs WSL2" "says '^Running: 0' fw_just status && ! fw_just status 2>&1 | grep -q 'needs WSL2'"
# Spec 061 task 14: `just fleet-watch tick`, what a scheduled task runs. It leaves _requires-wsl,
# writes the heartbeat file, prints a waking line once and exits 0 without waiting.
fw_tick() { env FLEET_HOME="$fw/home" FLEET_CONF="$fw/fleet.conf" just -f "$root/Justfile" fleet-watch tick; }
fw_tick_run() {
  fw_tick > "$fw/tick.1" 2>&1 || return 1; [ -s "$fw/home/watch.heartbeat" ] || return 1
  printf '2030-01-01 00:00 alpha--tick STOP: gate red\n' >> "$fw/logs/fleet.log"
  fw_tick > "$fw/tick.2" 2>&1 || return 1
  fw_tick > "$fw/tick.3" 2>&1 || return 1
  ! grep -q 'needs WSL2' "$fw/tick.1" && grep -q ' alpha--tick STOP: gate red' "$fw/tick.2" && [ ! -s "$fw/tick.3" ]
}
check "just fleet-watch tick writes watch.heartbeat, prints a STOP line once and exits 0" "fw_tick_run"
