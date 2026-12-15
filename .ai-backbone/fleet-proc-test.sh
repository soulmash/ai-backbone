# Sourced by self-test.sh in the proc lane (spec 061, task 1): one check per process helper
# in fleet.sh, on Linux, macOS and Git Bash on Windows alike. Every process here is a sleep
# this file started, stopped by its PID; nothing else on the machine is looked at or touched.

pt="$tmp/proc"; mkdir -p "$pt/cwd"
pt_cwd=$(cd "$pt/cwd" && pwd -P)
pt_run() { bash "$fleet_sh" _proc "$@"; }
pt_gone() {  # pid...: true once none of them is alive, within 5 s
  local i=0 p left
  while [ $i -lt 50 ]; do
    left=""; for p in "$@"; do kill -0 "$p" 2>/dev/null && left=1; done
    [ -z "$left" ] && return 0
    sleep 0.1; i=$((i + 1))
  done
  return 1
}
fleet_sh="$root/.ai-backbone/fleet.sh"

# A sleep started from its own folder, with a mark in its environment.
( cd "$pt/cwd" && PT_MARK=proc-test-mark exec sleep 300 ) > /dev/null 2>&1 &
pt_s=$!
sleep 0.5
check "proc_alive: a running process is alive" "pt_run alive $pt_s"
sh -c 'exit 0' & pt_dead=$!; wait "$pt_dead" 2>/dev/null
check "proc_alive: a process that ended is not" "! pt_run alive $pt_dead"
check "proc_cmd: its command line" "says '^sleep 300|/sleep 300' pt_run cmd $pt_s"
check "proc_comm: its program's name, no folder" "[ \"\$(pt_run comm $pt_s)\" = sleep ]"
check "proc_ppid: its parent is this shell" "[ \"\$(pt_run ppid $pt_s)\" = $$ ]"
check "proc_cwd: the folder it was started in" "[ \"\$(pt_run cwd $pt_s)\" = '$pt_cwd' ]"
# macOS's ps -E prints no environment for its own binaries (sleep is one); the fleet
# section's sccache checks read it through a listener built for that.
if [ "$(uname)" = Darwin ]; then
  ok "proc_env: (macOS: Apple's sleep shows no environment; covered by the fleet section)"
else
  check "proc_env: the environment it was started with" "pt_run env $pt_s | grep -qx PT_MARK=proc-test-mark"
fi
check "proc_list: it is listed under its name" "pt_run list > '$pt/list' 2>/dev/null; awk -v p=$pt_s '\$1 == p { n = split(\$2, a, \"/\"); if (a[n] == \"sleep\") f = 1 } END { exit !f }' '$pt/list'"
pt_run term "$pt_s"
check "proc_term: it stops" "pt_gone $pt_s"
wait "$pt_s" 2>/dev/null

# A program whose folder holds a space (Git Bash: /c/Program Files/...) is still found by name.
mkdir -p "$pt/with space"; pt_bin=$(command -v sleep)
cp "$pt_bin" "$pt/with space/" 2>/dev/null; cp "$pt_bin.exe" "$pt/with space/" 2>/dev/null
"$pt/with space/sleep" 300 > /dev/null 2>&1 &
pt_sp=$!
sleep 0.5
check "proc_named: a program in a folder with a space is found by its name" "pt_run named 'yes sleep' | grep -qx '$pt_sp'"
kill -KILL "$pt_sp" 2>/dev/null; wait "$pt_sp" 2>/dev/null

# A child of a child: the child leads a process group of its own (as the delegate's worker
# does), the grandchild is in it. Both must be gone after a tree kill (spec 061 acceptance).
( set -m; bash -c 'sleep 300 & echo "$!" > "$1/grandchild"; sleep 301' pt-tree "$pt" > /dev/null 2>&1 & echo "$!" > "$pt/child" )
i=0; while [ ! -s "$pt/grandchild" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
pt_c=$(cat "$pt/child"); pt_g=$(cat "$pt/grandchild")
check "proc_tree: a child of a child is in its tree" "pt_run tree $pt_c | grep -qx '$pt_g'"
pt_run kill_tree "$pt_c"
check "proc_kill_tree: the child and the child's child are both gone" "pt_gone $pt_c $pt_g"
kill -KILL "$pt_c" "$pt_g" 2>/dev/null

check "sys_load: a load average and a CPU count" "pt_run load > '$pt/load' && grep -qE '^load5=[0-9]+(\\.[0-9]+)?\$' '$pt/load' && grep -qE '^cpus=[1-9][0-9]*\$' '$pt/load'"
check "sys_mem: the free share of memory and its megabytes" "pt_run mem > '$pt/mem' && awk -F= '\$1 == \"mem_free_pct\" && \$2 ~ /^[0-9]+\$/ && \$2 <= 100 { p = 1 } \$1 == \"mem_free_mb\" && \$2 ~ /^[0-9]+\$/ { m = 1 } END { exit !(p && m) }' '$pt/mem'"

# proc_spawn (spec 061, task 2): a lane starts detached and its PID is the one the run record keeps.
printf 'sleep 300\n' > "$pt/spawn.sh"
if [ "$(uname -o 2>/dev/null)" = Msys ]; then
  check "proc_spawn: Windows start is a hidden Start-Process of bash, not nohup" "FLEET_SPAWN_DRY=1 pt_run spawn '$pt/spawn.sh' lane 'a b' | grep -q \"Start-Process -FilePath '.*bash.exe' -ArgumentList '\\\"[^']*spawn.sh\\\" \\\"lane\\\" \\\"a b\\\"' -WindowStyle Hidden -PassThru\""
fi
pt_sp=$(pt_run spawn "$pt/spawn.sh")
check "proc_spawn: it prints the PID of a live process running the script" "[ -n '$pt_sp' ] && kill -0 '$pt_sp' && pt_run cmd '$pt_sp' | grep -q spawn.sh"
check "proc_spawn: it is found by proc_list, as fleet status finds a lane" "pt_run list > '$pt/list' 2>/dev/null; awk -v p='$pt_sp' '\$1 == p { f = 1 } END { exit !f }' '$pt/list'"
pt_run kill_tree "$pt_sp"
check "proc_spawn: it stops with the tree kill" "pt_gone $pt_sp"
