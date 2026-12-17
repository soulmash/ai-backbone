# Sourced by self-test.sh in the fleetdisk lane (backlog n-467806): the dispatcher reserves the
# disk a running lane of a Rust repository is still going to fill. A fixture Cargo repository
# (no real cargo), a stand-in worker that writes a target/ of a size it is told, a stand-in
# sampler for the free disk and a stand-in sizer for `du -sk`: no check reads this machine's
# disk, starts a real worker or holds the machine awake. The stand-in lanes are sleeps named
# "fleet.sh lane", each stopped by its PID.

fd="$tmp/fleetdisk"; fleet_sh="$root/.ai-backbone/fleet.sh"; GB=1048576
mkdir -p "$fd/devbin" "$fd/logs" "$fd/home/run"
cat > "$fd/fleet.conf" <<EOF
POOLS="alpha"
WORKER_alpha=claude
MAX_alpha=9
DAY_MAX_alpha=50
MAX_PER_REPO=9
STAGGER_SEC=0
DISK_MIN_GB=60
MAIN_BUSY_WAIT_SEC=0
LOCK_POLL_SEC=1
LOAD_HELPERS="yes"
LOG_DIR="$fd/logs"
EOF
# The free disk is the number in $FD/free; the machine is otherwise calm.
cat > "$fd/devbin/sampler" <<'EOF'
#!/bin/sh
printf 'load5=0.5\ncpus=4\nmem_free_pct=60\nmem_free_mb=9600\ndisk_free_gb=%s\n' "$(cat "$FD/free")"
EOF
# du -sk: a build folder's KB is the number in its .kb file; every reading is logged.
cat > "$fd/devbin/sizer" <<'EOF'
#!/bin/sh
echo "$1" >> "$FD/du.log"
printf '%s\t%s\n' "$(cat "$1/.kb" 2>/dev/null || echo 0)" "$1"
EOF
# The worker: a commit, and in a Cargo repository a target/ of $FD/build-kb KB.
cat > "$fd/delegate" <<'EOF'
#!/usr/bin/env bash
name=${AI_BACKBONE_FLEET_JOB#*--}
git checkout -q -b "delegate/w-$AI_BACKBONE_FLEET_JOB"
if [ -f Cargo.toml ]; then mkdir -p target; cat "$FD/build-kb" > target/.kb; fi
echo "$name" > "work-$name.txt"; git add "work-$name.txt"; git commit -q -m "feat: $name"
EOF
printf '#!/bin/sh\nexit 0\n' > "$fd/devbin/caffeinate"
printf '#!/bin/sh\nexit 0\n' > "$fd/devbin/systemd-inhibit"
printf '#!/bin/sh\nexit 0\n' > "$fd/devbin/xcrun"
printf '#!/bin/sh\nexit 0\n' > "$fd/devbin/adb"
chmod +x "$fd/devbin/"* "$fd/delegate"
echo 500 > "$fd/free"
fdt() { env FLEET_HOME="$fd/home" FLEET_CONF="$fd/fleet.conf" FLEET_DELEGATE="$fd/delegate" FLEET_SAMPLER="$fd/devbin/sampler" \
  FLEET_SIZER="$fd/devbin/sizer" FLEET_QUIET=1 FD="$fd" PATH="$fd/devbin:$PATH" bash "$fleet_sh" "$@"; }
fd_repo() {  # folder, cargo|plain
  git init -q -b main "$1"
  ( cd "$1" && printf 'target/\n' > .gitignore && echo hi > README.md \
    && { [ "$2" = cargo ] && printf '[package]\nname = "x"\n' > Cargo.toml || true; } && git add -A && git commit -q -m init )
}
fd_repo "$fd/rust" cargo; fd_repo "$fd/plain" plain
rr=$(cd "$fd/rust" && pwd -P); rp=$(cd "$fd/plain" && pwd -P)
rkey=$(printf '%s' "$rr" | tr '/ ' '__')
fd_peak() { awk -v k="$rkey" '$1 == k { print $2 }' "$fd/home/build-peak" 2>/dev/null; }
fd_count() { grep -c -- "$1" "$fd/logs/fleet.log" 2>/dev/null || true; }
fd_queue() {  # name repo: a job in the alpha queue
  mkdir -p "$fd/home/jobs/alpha"
  printf 'repo=%s\ngate=true\n---\nTitle: %s\n' "$2" "$1" > "$fd/home/jobs/alpha/$1.job"
}
fd_lane() {  # job repo started-seconds-ago [worktree KB]: a stand-in running lane, with its worktree's target/ when KB is given
  bash -c 'while :; do sleep 1; done' fleet.sh lane > /dev/null 2>&1 &
  fd_pids="${fd_pids:-} $!"
  printf 'pid=%s\npool=alpha\nrepo=%s\nstarted=%s\n' "$!" "$2" "$(( $(date +%s) - $3 ))" > "$fd/home/run/alpha--$1"
  if [ -n "${4:-}" ]; then mkdir -p "$2/.cache-wt/fleet-$1/target"; echo "$4" > "$2/.cache-wt/fleet-$1/target/.kb"; fi
}
fd_wait_done() {
  local name=$1 repo=$2 deadline=$((SECONDS + 60)) log="$fd/logs/alpha--$1.log"
  # A PID record shows a launch. Wait for success and for the worktree to go,
  # which happens after the build peak is recorded.
  until grep -q 'LANE DONE' "$log" 2>/dev/null && [ ! -d "$repo/.cache-wt/fleet-$name" ]; do
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "Timed out waiting for alpha--$name to finish"
      tail -8 "$log"
      return 1
    fi
    sleep 0.1
  done
}

# 1. The peak: a lane's end measures its worktree's target/ and keeps the largest seen.
d="$fd/home/jobs/started/$(date +%F)"; mkdir -p "$d"
printf 'repo=%s\ngate=true\n---\nTitle: build one\n' "$rr" > "$d/alpha--b1.job"
echo $((50 * GB)) > "$fd/build-kb"
fdt lane "$d/alpha--b1.job" > /dev/null 2>&1
check "a lane's end records the size of its worktree's target/ as the repository's peak" \
  "[ \"\$(fd_peak)\" = $((50 * GB)) ] && grep -q 'BUILD-PEAK' '$fd/logs/alpha--b1.log' && [ ! -d '$rr/.cache-wt/fleet-b1' ]"
printf 'repo=%s\ngate=true\n---\nTitle: plain one\n' "$rp" > "$d/alpha--p1.job"
fdt lane "$d/alpha--p1.job" > /dev/null 2>&1
check "a repository with no build folder (no Cargo.toml, no [fleet] build_dirs) gets no peak" \
  "grep -q ACCEPTED '$fd/logs/alpha--p1.log' && ! grep -q \"^\$(printf '%s' '$rp' | tr '/ ' '__') \" '$fd/home/build-peak'"
mkdir -p "$fd/wt60/target" "$fd/wt30/target" "$fd/wtlink"; echo $((60 * GB)) > "$fd/wt60/target/.kb"; echo $((30 * GB)) > "$fd/wt30/target/.kb"
ln -s "$fd/wt60/target" "$fd/wtlink/target"
fdt _peak "$rr" "$fd/wt60"
check "a larger build raises the peak" "[ \"\$(fd_peak)\" = $((60 * GB)) ]"
fdt _peak "$rr" "$fd/wt30"
check "a smaller build never lowers it: the peak only grows" "[ \"\$(fd_peak)\" = $((60 * GB)) ] && [ \"\$(grep -c . '$fd/home/build-peak')\" = 1 ]"
fdt _peak "$rr" "$fd/wtlink"; fdt _peak "$rr" "$fd/nowhere"
check "a target/ that is a link, or no worktree, is measured as nothing, never guessed" "[ \"\$(fd_peak)\" = $((60 * GB)) ]"

# 2. The reservation: two running lanes at 5 GB of a 60 GB peak, 120 GB free, floor 60.
fd_lane r1 "$rr" 600 $((5 * GB)); fd_lane r2 "$rr" 600 $((5 * GB))
echo 120 > "$fd/free"; fdt monitor
fd_queue rust-c "$rr"; : > "$fd/du.log"
fdt dispatch; fdt dispatch
check "120 GB free, 2 x 55 GB still to come and 60 GB for the job: a third start waits, untouched in the queue" \
  "[ -f '$fd/home/jobs/alpha/rust-c.job' ] && [ ! -e '$fd/home/run/alpha--rust-c' ] && [ \"\$(fd_count 'DISPATCH alpha -> rust')\" = 0 ]"
check "it says DISK-RESERVE once, with the job, the free space, the reserved space and the floor" \
  "[ \"\$(fd_count ' DISK-RESERVE: ')\" = 1 ] && grep -qE 'rust-c DISK-RESERVE: rust-c waits: 120 GB free, 110 GB reserved .* 60 GB for its own .*under DISK_MIN_GB=60' '$fd/logs/fleet.log'"
check "two passes inside a minute read each lane's size once (the reading is cached)" \
  "[ \"\$(grep -c 'fleet-r1/target' '$fd/du.log')\" = 1 ] && [ \"\$(grep -c 'fleet-r2/target' '$fd/du.log')\" = 1 ]"
fdt status > "$fd/status.out" 2>&1
check "just fleet shows the reserved figure beside the free one" "grep -q 'disk 120 GB free, 110 GB reserved for running builds' '$fd/status.out'"
( cd "$fd" && fdt panel --json ) > "$fd/panel.json" 2>&1
check "the panel's limits carry it too" "grep -q '\"disk_reserved_gb\": 110' '$fd/panel.json'"

# 3. A repository with no peak starts as today, at the same 120 GB.
fd_queue plain-a "$rp"; fdt dispatch
check "a repository with no recorded peak starts as before, beside the waiting job" \
  "fd_wait_done plain-a '$rp' && [ ! -f '$fd/home/jobs/alpha/plain-a.job' ] && grep -q ACCEPTED '$fd/logs/alpha--plain-a.log' && [ -f '$fd/home/jobs/alpha/rust-c.job' ]"

# 4. A lane whose worktree is gone counts nothing: 180 - 55 - 0 - 60 = 65, at or above 60.
echo 180 > "$fd/free"; fdt monitor; fdt dispatch
check "at 180 GB with both lanes building, the job still waits" "[ -f '$fd/home/jobs/alpha/rust-c.job' ]"
rm -rf "$rr/.cache-wt/fleet-r2"
check "a lane whose worktree is gone counts as zero" "[ \"\$(fdt _reserved)\" = $((55 * GB)) ]"
fd_lane r3 "$rr" 5
check "a lane started a moment ago with no worktree yet counts its whole peak" "[ \"\$(fdt _reserved)\" = $((115 * GB)) ]"
suite_stop "$(sed -n 's/^pid=//p' "$fd/home/run/alpha--r3")"
check "a lane that ended counts nothing" "[ \"\$(fdt _reserved)\" = $((55 * GB)) ]"

# 5. 250 GB free: 250 - 110 - 60 = 80, so the job starts.
mkdir -p "$rr/.cache-wt/fleet-r2/target"; echo $((5 * GB)) > "$rr/.cache-wt/fleet-r2/target/.kb"
echo 250 > "$fd/free"; fdt monitor; echo $GB > "$fd/build-kb"
fdt dispatch
check "at 250 GB free the same job starts" \
  "fd_wait_done rust-c '$rr' && [ ! -f '$fd/home/jobs/alpha/rust-c.job' ] && [ \"\$(fd_count 'DISPATCH alpha -> rust')\" = 1 ] && grep -q ACCEPTED '$fd/logs/alpha--rust-c.log'"
check "its 1 GB build left the 60 GB peak as it was" "[ \"\$(fd_peak)\" = $((60 * GB)) ]"
sed -i.bak 's/^DISK_MIN_GB=60$/DISK_MIN_GB=0/' "$fd/fleet.conf"
echo 100 > "$fd/free"; fdt monitor; fd_queue rust-d "$rr"; fdt dispatch
check "DISK_MIN_GB=0 turns the reservation off with the floor" "fd_wait_done rust-d '$rr' && [ ! -f '$fd/home/jobs/alpha/rust-d.job' ]"
sed -i.bak 's/^DISK_MIN_GB=0$/DISK_MIN_GB=60/' "$fd/fleet.conf"

# 6. [fleet] build_dirs names another stack's folders, in place of target/.
mkdir -p "$rp/.ai-backbone" "$fd/wtp/build" "$fd/wtp/.dart_tool" "$fd/wtp/target"
printf '[fleet]\nbuild_dirs = ["build", ".dart_tool", "../up"]  # a comment\n' > "$rp/.ai-backbone/project.toml"
echo $((2 * GB)) > "$fd/wtp/build/.kb"; echo $((3 * GB)) > "$fd/wtp/.dart_tool/.kb"; echo $((9 * GB)) > "$fd/wtp/target/.kb"
fdt _peak "$rp" "$fd/wtp"
check "a repository's [fleet] build_dirs is what is measured, a path out of the worktree left out" \
  "grep -qx \"\$(printf '%s' '$rp' | tr '/ ' '__') $((5 * GB))\" '$fd/home/build-peak'"

for p in $fd_pids; do suite_stop "$p"; done
