# Sourced by self-test.sh in the panel lane: just panel, the maintainer's one screen
# (the owner, 2026-11-28). A fake fleet (a config, queued jobs, a lane record whose PID
# is a sleeping stand-in named "fleet.sh lane", a quota state, a monitor state and a
# fleet.log) and throwaway projects. Nothing here reads this machine's own fleet.

pn="$tmp/panel"; pp="$pn/proj"; ph="$pn/home"; panel_sh="$root/.ai-backbone/fleet.sh"
mkdir -p "$pp/docs/specs" "$pp/brain/02-research" "$ph/jobs/alpha" "$ph/jobs/beta" "$ph/run" "$ph/quota" \
  "$ph/jobs/started/2026-11-28" "$pn/logs" "$pn/bin"
printf '| Key | Value |\n|---|---|\n| brain_lang | tr |\n' > "$pp/AGENTS.md"
printf -- '---\nstatus: draft\n---\n\n# 001 — Bir taslak\n' > "$pp/docs/specs/001-taslak.md"
printf -- '---\nstatus: approved\n---\n\n# 002 — Onaylı\n' > "$pp/docs/specs/002-onayli.md"
printf -- '---\nstatus: karar-bekliyor\n---\n\n# Hangi sunucu\n' > "$pp/brain/02-research/karar.md"
printf -- '---\nstatus: active\n---\n\n# Sıradan not\n' > "$pp/brain/02-research/sade.md"
printf '# Seni bekleyenler\n\n- [ ] App Store hesabını aç\n- [x] Alan adını yenile\n- Faturayı onayla\n' > "$pp/brain/owner-tasks.md"
cat > "$pn/fleet.conf" <<EOF
POOLS="alpha beta"
WORKER_alpha=claude
MAX_alpha=2
PROVIDER_alpha="codexbar claude"
WORKER_beta=kimi
MAX_beta=1
MAX_PER_REPO=2
DISK_MIN_GB=60
LOG_DIR="$pn/logs"
EOF
# Six queued alpha jobs on one repository, the last one with a priority; one beta job.
for i in 1 2 3 4 5 6; do
  { echo "repo=/x/web"; echo "gate=true"; [ "$i" = 6 ] && echo "prio=5"; echo "---"; echo "Title: İş $i"; echo "do it"; } > "$ph/jobs/alpha/0$i-job$i.job"
  touch -t "20261127010$i" "$ph/jobs/alpha/0$i-job$i.job"
done
printf 'repo=/x/api\ngate=true\n---\nTitle: Beta işi\n' > "$ph/jobs/beta/01-b.job"
# The running lane: a stand-in whose command line names fleet.sh lane, stopped by its PID below.
printf 'sleep 120\nexit 0\n' > "$pn/bin/fleet.sh"
bash "$pn/bin/fleet.sh" lane alpha--lane-one > /dev/null 2>&1 &
pn_pid=$!
printf 'pid=%s\npool=alpha\nrepo=/x/web\nstarted=%s\n' "$pn_pid" "$(( $(date +%s) - 750 ))" > "$ph/run/alpha--lane-one"
printf 'Title: Panel tarifi\nbody\n' > "$ph/jobs/started/2026-11-28/alpha--lane-one.task"
printf 'state=OK\nallow=2\ncap=3\nshort_used=62\nshort_min=80\nlong_used=45\nlong_min=5000\nat=%s\n' "$(date +%s)" > "$ph/quota/alpha.state"
printf 'hot=no\nreason=\nload5=1.5\ncpus=8\nmem_free_pct=40\nmem_free_mb=6000\ndisk_free_gb=120\nat=%s\n' "$(date +%s)" > "$ph/monitor.state"
pn_now=$(date '+%Y-%m-%d %H:%M')
{ echo "2020-01-01 10:00 alpha--old ACCEPTED -> main 0000000"
  for i in 1 2 3 4 5 6 7 8 9; do echo "$pn_now alpha--k$i START (claude, merge): Kabul $i"; echo "$pn_now alpha--k$i ACCEPTED -> main 111111$i"; done
  echo "$pn_now alpha--j2 START (claude, merge, effort high): İkinci iş"
  echo "$pn_now alpha--j2 STOP: gate red on fleet/j2 (see alpha--j2.gate)"
} > "$pn/logs/fleet.log"
# bash starts the stand-in before it reads its script: wait until its command line shows.
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  case "$(ps -p "$pn_pid" -o command= 2>/dev/null)" in *"fleet.sh lane"*) break ;; esac; sleep 0.1
done
pnl() { env FLEET_HOME="$ph" FLEET_CONF="$1" PANEL_ROOT="$2" PANEL_PY="$py" PANEL_EXTRA="" bash "$panel_sh" panel "${@:3}"; }
pnl "$pn/fleet.conf" "$pp" > "$pn/tr.out" 2>&1
pnl "$pn/fleet.conf" "$pp" --json > "$pn/tr.json" 2>&1
po="$pn/tr.out"
check "the panel's sections have Turkish headings when brain_lang is tr" \
  "grep -qx '### Hatlar: 1 iş çalışıyor' '$po' && grep -qx '### Sıradakiler' '$po' && grep -qx '### Limitler' '$po' && grep -qx '### Onayını bekleyenler' '$po' && grep -qx '### Seni bekleyenler' '$po' && grep -qx '### Son 24 saat: 9 kabul, 1 durdu' '$po' && grep -q '^\*\*Öneri:\*\* ' '$po' && grep -q '^## Admin tablosu · ' '$po'"
check "a running lane is a row: its title, pool, repository and time" "grep -qxF '| Panel tarifi | alpha | web | 12 dk |' '$po'"
check "the queue shows a pool's first five in the dispatcher's order, the priority one marked" \
  "grep -qxF '| alpha | 1/2 | 6 | ★ İş 6 · İş 1 · İş 2 · İş 3 · İş 4 · +1 daha |' '$po' && ! grep -q 'İş 5' '$po' && grep -qxF '| beta | 0/1 | 1 | Beta işi |' '$po'"
check "the limits show the 5-hour and weekly quota left, the resets, the starts allowed, the disk and the machine" \
  "grep -qF '| Kota alpha | OK · 5 saat: %38 kalan, 1 sa 20 dk sonra yenilenir · hafta: %55 kalan, 3 gün 11 sa sonra yenilenir · şimdi 1 iş başlayabilir |' '$po' && grep -qxF '| Kota beta | kota kuralı yok |' '$po' && grep -qxF '| Disk | 120 GB boş (alt sınır 60 GB) |' '$po' && grep -qxF '| Makine | COOL: yük 1.5, 8 CPU, bellek %40 boş |' '$po'"
check "a draft spec and a note whose decision waits are listed; an approved spec and an active note are not" \
  "grep -qxF '| taslak spec | 001 — Bir taslak |' '$po' && grep -qxF '| karar bekliyor | Hangi sunucu |' '$po' && ! grep -q 'Onaylı' '$po' && ! grep -q 'Sıradan not' '$po'"
check "brain/owner-tasks.md's open lines are listed, a ticked one is not" \
  "grep -qxF '| 1 | App Store hesabını aç |' '$po' && grep -qxF '| 2 | Faturayı onayla |' '$po' && ! grep -q 'Alan adını' '$po'"
check "the last 24 hours: at most 8 rows, newest first, a stopped job by its title, an older line left out" \
  "[ \"\$(grep -cE '^\| (kabul|durdu) \|' '$po')\" = 8 ] && [ \"\$(awk '/^\| (kabul|durdu) \|/ { print; exit }' '$po')\" = '| durdu | İkinci iş | ${pn_now#* } |' ] && ! grep -qE '0000000|old' '$po'"
check "the suggestion names jobs piling up on one repository" "grep -qx '\*\*Öneri:\*\* web reposunda 6 iş sırada, orada aynı anda en çok 2 çalışır. Bir kısmını başka repoya ya da sonraya al.' '$po'"
check "the panel fits in 40 lines and each table's rows have its header's columns" \
  "[ \"\$(wc -l < '$po')\" -le 40 ] && awk '/^\|/ { n = gsub(/\|/, \"|\"); if (p && n != p) bad = 1; p = n; next } { p = 0 } END { exit bad }' '$po'"
check "just panel --json is one JSON object with the same counts" \
  "'$py' -m json.tool '$pn/tr.json' > /dev/null && grep -q '\"lang\": \"tr\"' '$pn/tr.json' && grep -q '\"accepted\": 9' '$pn/tr.json' && grep -q '\"stopped\": 1' '$pn/tr.json' && grep -q '\"short_left_pct\": 38' '$pn/tr.json' && grep -q '\"fleet\": true' '$pn/tr.json'"
# brain_lang en: the same state in English.
cp -R "$pp" "$pn/proj-en"; printf '| brain_lang | en |\n' > "$pn/proj-en/AGENTS.md"
pnl "$pn/fleet.conf" "$pn/proj-en" > "$pn/en.out" 2>&1
check "the panel speaks English when brain_lang is en" \
  "grep -qx '### Lanes: 1 running' '$pn/en.out' && grep -qx '### Up next' '$pn/en.out' && grep -qx '### Last 24 hours: 9 accepted, 1 stopped' '$pn/en.out' && grep -qF '| Quota alpha | OK · 5-hour: 38% left' '$pn/en.out' && grep -q '^\*\*Suggestion:\*\* 6 jobs wait on web' '$pn/en.out' && ! grep -qE 'Hatlar|Öneri' '$pn/en.out'"
# A hot machine comes first in the suggestion.
printf 'hot=yes\nreason=load 30 on 8 CPUs\nat=%s\n' "$(date +%s)" > "$ph/monitor.state"
pnl "$pn/fleet.conf" "$pp" > "$pn/hot.out" 2>&1
check "a hot machine is the suggestion, and the machine row says HOT" \
  "grep -qxF '| Makine | HOT, yeni iş başlamaz: load 30 on 8 CPUs |' '$pn/hot.out' && grep -q '^\*\*Öneri:\*\* Makine sıcak' '$pn/hot.out'"
printf 'pid=99999999\n' > "$ph/run/stale"
pnl "$pn/missing.conf" "$pp" > "$pn/live.out"
pnl "$pn/missing.conf" "$pp" --json > "$pn/live.json"
check "without config the live lane still appears, without invented queues or cleanup" \
  "grep -qxF '| Panel tarifi | alpha | web | 12 dk |' '$pn/live.out' && ! grep -q 'Filo yok' '$pn/live.out' && test -f '$ph/run/stale' && grep -q '\"fleet\": true' '$pn/live.json' && grep -q '\"queues\": null' '$pn/live.json' && grep -q '\"last_24h\": null' '$pn/live.json'"
printf 'exit 1\n' > "$pn/broken.conf"
pnl "$pn/broken.conf" "$pp" > "$pn/broken.out"
check "a config that does not load still leaves the live lane on the panel" \
  "grep -qxF '| Panel tarifi | alpha | web | 12 dk |' '$pn/broken.out' && ! grep -q 'Filo yok' '$pn/broken.out'"
kill "$pn_pid" 2>/dev/null; wait "$pn_pid" 2>/dev/null
pnl "$pn/missing.conf" "$pp" > "$pn/gone.out"
check "dead lanes do not count and the Turkish panel names both paths" \
  "grep -F '$pn/missing.conf' '$pn/gone.out' | grep -Fq '$ph/run' && ! grep -q '^### Hatlar' '$pn/gone.out'"
# The empty state: a fleet with a pool and nothing in it, a project with nothing waiting.
pe="$pn/empty"; mkdir -p "$pe/proj" "$pe/home"
printf '| brain_lang | tr |\n' > "$pe/proj/AGENTS.md"
printf 'POOLS="alpha"\nWORKER_alpha=claude\nMAX_alpha=2\nPROVIDER_alpha="codexbar claude"\nDISK_MIN_GB=0\nLOG_DIR="%s"\n' "$pe/logs" > "$pe/fleet.conf"
env FLEET_HOME="$pe/home" FLEET_CONF="$pe/fleet.conf" PANEL_ROOT="$pe/proj" PANEL_PY="$py" bash "$panel_sh" panel > "$pe/out" 2>&1
check "an empty fleet and project: each section says it is empty, and the suggestion names the empty pool" \
  "grep -qx '_Çalışan iş yok._' '$pe/out' && grep -qxF '| alpha | 0/2 | 0 | — |' '$pe/out' && grep -qxF '| Kota alpha | henüz okunmadı (just fleet govern) |' '$pe/out' && grep -qxF '| Makine | okuma yok (just fleet monitor) |' '$pe/out' && grep -qx '_Onayını bekleyen bir şey yok._' '$pe/out' && grep -qx '_brain/owner-tasks.md boş ya da yok._' '$pe/out' && grep -qx '_Son 24 saatte biten iş yok._' '$pe/out' && grep -qx '\*\*Öneri:\*\* alpha havuzunun sırası boş: yeni iş yaz ya da REFILL=on aç.' '$pe/out'"
# No fleet: the recipe in a throwaway project that imports the core, with a panel-extra of its own.
px="$pn/extra"; mkdir -p "$px"
printf '| brain_lang | en |\n' > "$px/AGENTS.md"
printf "import '%s/.ai-backbone/core.just'\n\npanel-extra:\n    @echo 'EXTRA: the project says hello'\n" "$root" > "$px/Justfile"
env HOME="$px" FLEET_HOME="" FLEET_CONF="$px/none.conf" just -f "$px/Justfile" panel > "$px/out" 2>&1; px_rc=$?
env HOME="$px" FLEET_HOME="" FLEET_CONF="$px/none.conf" just -f "$px/Justfile" panel --json > "$px/json" 2>&1
check "no fleet names the selected config and default run directory together" \
  "grep -F '$px/none.conf' '$px/out' | grep -Fq '$px/.cache/ai-backbone/fleet/run'"
check "with no fleet, just panel leaves the fleet's sections out and still shows the rest" \
  "[ $px_rc = 0 ] && grep -q '^_No fleet here' '$px/out' && ! grep -qE '^### (Lanes|Up next|Last 24)' '$px/out' && grep -qx '### Limits' '$px/out' && grep -qE '^\| Disk \| (LOW: )?[0-9]+ GB free \|$' '$px/out' && grep -qx '### Waiting for you' '$px/out' && grep -q '^\*\*Suggestion:\*\* ' '$px/out'"
check "a project's panel-extra recipe is printed at the end, and is the extra in --json" \
  "[ \"\$(tail -1 '$px/out')\" = 'EXTRA: the project says hello' ] && grep -q '\"extra\": \"EXTRA: the project says hello\"' '$px/json' && grep -q '\"fleet\": false' '$px/json'"
check "just panel refuses an option it does not know" "! env FLEET_HOME='$px/state' FLEET_CONF='$px/none.conf' just -f '$px/Justfile' panel --nope > '$px/nope' 2>&1 && grep -q 'only option' '$px/nope'"
