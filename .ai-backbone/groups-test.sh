# Sourced by self-test.sh in the shell lane. Fixture repositories only.

( cd "$root" && just new-project "$tmp/g48" en ) >/dev/null 2>&1
g48="$tmp/g48"
cd "$g48" || exit 1
g48_real=$(pwd -P)
cp "$root/.ai-backbone/examples/stack-rust.just" stack.just
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"

[repos.alpha]
kind = "own"
visibility = "private"
remote = "../alpha.git"

[repos.beta]
kind = "own"
visibility = "public"
remote = "../beta.git"

[repos.upstreamed]
kind = "fork"
visibility = "public"
remote = "../upstreamed.git"
upstream = "../upstream.git"
EOF
for name in alpha beta upstreamed; do git init -q -b main "repos/$name"; done
check "group init reads own and fork tables and creates each project's shell folders" \
  "just _group-init && [ -d docs/specs/alpha ] && [ -d docs/adr/alpha ] && [ -d brain/alpha/01-journal ] && [ -d brain/alpha/02-research ] && [ -f docs/rules/alpha.md ] && [ -d docs/specs/beta ] && grep -q 'None written yet' docs/rules/beta.md && [ -d docs/adr/upstreamed ] && [ -d brain/upstreamed ] && [ -f docs/rules/upstreamed.md ]"
check "group init keeps repositories and worktree lanes out of the shell's history" \
  "[ -d lanes ] && git check-ignore -q repos/alpha && git check-ignore -q repos/beta && git check-ignore -q repos/upstreamed && git check-ignore -q lanes/alpha-1"
check "group project names come only from the validated repository tables" \
  "[ \"\$(just _group-names)\" = \"\$(printf 'alpha\\nbeta\\nupstreamed')\" ]"
# Compared byte for byte: Git Bash's $(...) drops a \r before the last newline.
check "group project names end their lines with LF alone, on Windows too" \
  "just _group-names > '$tmp/g48-names' && tr -d '\\r' < '$tmp/g48-names' | cmp -s - '$tmp/g48-names'"
printf 'text_view: Let the fork keep its upstream style\n' > "$tmp/g48-upstream-msg"
check "a fork's commit message follows its upstream's style, an own repository's the conventional one" \
  "just _group-repo-hook commit-msg \"\$PWD/repos/upstreamed\" '$tmp/g48-upstream-msg' && ! just _group-repo-hook commit-msg \"\$PWD/repos/alpha\" '$tmp/g48-upstream-msg' >/dev/null 2>&1"
printf 'Use the project toolchain.\n' > docs/rules/alpha.md
check "group initialization is repeatable and never overwrites project rules" \
  "just _group-init && grep -q 'Use the project toolchain' docs/rules/alpha.md"

for name in alpha beta upstreamed; do
  printf 'initial\n' > "repos/$name/app.txt"
  cat > "repos/$name/Justfile" <<EOF
test:
	@printf '$name test\n' >> '$tmp/g48-actions'
lint:
	@printf '$name lint\n' >> '$tmp/g48-actions'
EOF
  git -C "repos/$name" add -A
  git -C "repos/$name" commit -qm "feat: initial $name"
  git clone -q --bare "repos/$name" "$tmp/g48-$name.git"
  git -C "repos/$name" remote add origin "$tmp/g48-$name.git"
done
check "group test and lint run only the named project's own recipes" \
  "just test alpha && just lint beta && [ \"\$(cat '$tmp/g48-actions')\" = \"\$(printf 'alpha test\\nbeta lint')\" ]"

# The shell's own commit and push hooks (n-90192f): with no project named they
# lint and test the shell itself, never the route that refuses with "name the
# project"; a named save keeps running that repository's own recipe.
printf '# hook check\n' >> AGENTS.md
git add AGENTS.md
: > "$tmp/g48-actions"
check "a group shell's commit and push hooks with no project named run no repository's lint or test" \
  "env -u AI_BACKBONE_GROUP_NAME just _lint-if-any && env -u AI_BACKBONE_GROUP_NAME just _test-if-any && [ ! -s '$tmp/g48-actions' ]"
check "a group shell's commit hook with a project named runs that project's lint only" \
  "env AI_BACKBONE_GROUP_NAME=alpha just _lint-if-any && [ \"\$(cat '$tmp/g48-actions')\" = 'alpha lint' ]"
mv stack.just "$tmp/g48-stack.just"
cp Justfile "$tmp/g48-Justfile"
just _group-init >/dev/null 2>&1
: > "$tmp/g48-actions"
check "without a stack, the shell's lint and test routes are skipped by its hooks and still run a named project" \
  "grep -q 'groups.py run' Justfile && env -u AI_BACKBONE_GROUP_NAME just _lint-if-any && env -u AI_BACKBONE_GROUP_NAME just _test-if-any && [ ! -s '$tmp/g48-actions' ] && env AI_BACKBONE_GROUP_NAME=beta just _test-if-any && [ \"\$(cat '$tmp/g48-actions')\" = 'beta test' ]"
mv "$tmp/g48-stack.just" stack.just
cp "$tmp/g48-Justfile" Justfile
git reset -q -- AGENTS.md
git checkout -q -- AGENTS.md
# The shell's own commit through the hook prek installed, not the recipe
# alone (n-7625bc): project.toml and a docs/rules file, no project named, and
# the shell's lint only the route to a repository, all saved as in a real shell.
# It passes without SKIP and lints no repository; a named commit lints that
# repository, and a red lint there still refuses it.
[ -x .git/hooks/pre-commit ] || just hooks-install >/dev/null 2>&1
mv stack.just "$tmp/g48-stack.just"
cp Justfile "$tmp/g48-Justfile"
just _group-init >/dev/null 2>&1
git add Justfile .gitignore .ai-backbone/project.toml
env -u AI_BACKBONE_GROUP_NAME -u SKIP git commit -qm 'chore: the group shell' >/dev/null 2>&1
printf '# shell-only hooked commit\n' >> .ai-backbone/project.toml
printf 'Hooked rule.\n' >> docs/rules/alpha.md
git add .ai-backbone/project.toml docs/rules/alpha.md
: > "$tmp/g48-actions"
check "a group shell's own commit of project.toml and docs/rules passes its installed lint hook without SKIP" \
  "git show --format= --name-only HEAD | grep -qxF Justfile && git show HEAD:Justfile | grep -q 'groups.py run' && env -u AI_BACKBONE_GROUP_NAME -u SKIP git commit -qm 'chore: shell-only hooked' && [ \"\$(git log -1 --format=%s)\" = 'chore: shell-only hooked' ] && [ ! -s '$tmp/g48-actions' ]"
printf '# named hooked commit\n' >> .ai-backbone/project.toml
git add .ai-backbone/project.toml
: > "$tmp/g48-actions"
check "a hooked shell commit with a project named lints that project" \
  "env -u SKIP AI_BACKBONE_GROUP_NAME=alpha git commit -qm 'chore: named hooked' && [ \"\$(cat '$tmp/g48-actions')\" = 'alpha lint' ]"
cp repos/alpha/Justfile "$tmp/g48-alpha-Justfile"
printf 'lint:\n\t@echo alpha lint is red; exit 1\n' > repos/alpha/Justfile
printf '# red hooked commit\n' >> .ai-backbone/project.toml
git add .ai-backbone/project.toml
g48_head=$(git rev-parse HEAD)
check "and a red lint in the named project still refuses the commit" \
  "! env -u SKIP AI_BACKBONE_GROUP_NAME=alpha git commit -qm 'chore: red hooked' && [ \"\$(git rev-parse HEAD)\" = '$g48_head' ]"
cp "$tmp/g48-alpha-Justfile" repos/alpha/Justfile
git reset -q -- .ai-backbone/project.toml
git checkout -q -- .ai-backbone/project.toml
# The cause on 2026-11-25: the guard was only on disk, an update not saved. prek
# sets unstaged changes aside, so the hook ran the saved core.just, which had no
# guard. template-check (session-start, doctor) says the update is not saved.
cp -R "$g48" "$tmp/g48-unsaved"
( cd "$tmp/g48-unsaved" || exit 1
  grep -v '_shell-hook-skip lint' .ai-backbone/core.just > "$tmp/g48-old-core.just"
  sha=$(git hash-object -w "$tmp/g48-old-core.just")
  git update-index --cacheinfo "100644,$sha,.ai-backbone/core.just"
  git update-ref HEAD "$(git commit-tree "$(git write-tree)" -p HEAD -m 'chore: an older core')"
  printf '# unsaved-guard commit\n' >> .ai-backbone/project.toml
  git add .ai-backbone/project.toml
  check "a guard only in an unsaved core.just does not hold in the hook, and template-check says the update is not saved" \
    "! env -u AI_BACKBONE_GROUP_NAME -u SKIP git commit -qm 'chore: unsaved guard' && says 'update on disk is not saved' just template-check && git checkout -q HEAD -- .ai-backbone/core.just && ! says 'not saved' just template-check"
)
mv "$tmp/g48-stack.just" stack.just
cp "$tmp/g48-Justfile" Justfile
: > "$tmp/g48-actions"
check "group spec numbers are independent per project" \
  "just spec alpha first-idea >/dev/null && just spec alpha second-idea >/dev/null && just spec beta first-idea >/dev/null && [ -f docs/specs/alpha/001-first-idea.md ] && [ -f docs/specs/alpha/002-second-idea.md ] && [ -f docs/specs/beta/001-first-idea.md ]"
printf 'alpha change\n' >> repos/alpha/app.txt
printf 'beta change\n' >> repos/beta/app.txt
beta_before=$(git -C repos/beta rev-parse HEAD)
check "group save commits only the selected repository and its shell material" \
  "just save alpha 'feat: alpha group change' && grep -q 'alpha change' repos/alpha/app.txt && [ \"\$(git -C repos/beta rev-parse HEAD)\" = '$beta_before' ] && grep -q 'beta change' repos/beta/app.txt && [ -z \"\$(git ls-files docs/specs/beta)\" ] && [ -n \"\$(git ls-files docs/specs/alpha/001-first-idea.md)\" ]"
check "group publish sends only the selected project to its bare remote" \
  "just publish alpha && [ \"\$(git -C '$tmp/g48-alpha.git' rev-parse main)\" = \"\$(git -C repos/alpha rev-parse HEAD)\" ] && [ \"\$(git -C '$tmp/g48-beta.git' rev-parse main)\" = '$beta_before' ]"
just save beta "feat: beta group change" >/dev/null

# The shell's own files (n-4ef4ae, n-b4eb0f): a group save takes the shell's
# changed Justfile with it, `just save shell` saves the shell alone, and
# `just publish shell` sends the shell to its own remote, no repository's.
printf '# shell change\n' >> Justfile
printf 'alpha shell-file change\n' >> repos/alpha/app.txt
check "a group save also commits the shell's own changed files" \
  "just save alpha 'feat: alpha with shell file' && git show --name-only --format= HEAD | grep -qxF Justfile && [ -z \"\$(git status --porcelain -- Justfile)\" ]"
printf '# shell ignore change\n' >> .gitignore
g48_alpha_head=$(git -C repos/alpha rev-parse HEAD)
g48_beta_head=$(git -C repos/beta rev-parse HEAD)
check "just save shell commits the shell's own files and no repository" \
  "just save shell 'chore: shell' && [ \"\$(git log -1 --format=%s)\" = 'chore: shell' ] && git show --name-only --format= HEAD | grep -qxF .gitignore && [ \"\$(git -C repos/alpha rev-parse HEAD)\" = '$g48_alpha_head' ] && [ \"\$(git -C repos/beta rev-parse HEAD)\" = '$g48_beta_head' ]"
# n-c1dac2: a tracked file at the shell's root outside every project's own
# paths (src/) was never taken by `just save <project>`, which then said
# "Nothing new to save" as if all were saved. It now names the file and the
# recipe that takes it.
mkdir -p src; printf 'one\n' > src/tool.py
just save shell 'chore: a tool at the shell root' >/dev/null 2>&1
printf 'two\n' >> src/tool.py
check "a project save with nothing new for it names the shell's other changes, not 'nothing new' alone" \
  "says 'src/tool.py' just save alpha 'feat: nothing for alpha' && says 'just save shell' just save alpha 'feat: nothing for alpha'"
check "and that save left the file unsaved, for just save shell to take" \
  "[ -n \"\$(git status --porcelain -- src/tool.py)\" ] && just save shell 'chore: tool change' && [ -z \"\$(git status --porcelain -- src/tool.py)\" ]"
# A project named shell takes that name (the routing gives it priority), so the
# hint must not send the person to `just save shell` for the shell's files.
printf 'three\n' >> src/tool.py
git init -q -b main repos/shell
git -C repos/shell commit -q --allow-empty -m 'feat: shell project fixture'
check "with a project named shell, the hint explains the name conflict and does not recommend just save shell" \
  "says 'named shell' just save alpha 'feat: nothing for alpha' && ! says 'Save them with: just save shell' just save alpha 'feat: nothing for alpha'"
check "and just save shell then saves that project, leaving the shell's file unsaved, as the hint says" \
  "just save shell 'chore: shell project' >/dev/null 2>&1; [ -n \"\$(git status --porcelain -- src/tool.py)\" ]"
mv repos/shell "$tmp/g68-shell-project"
just save shell 'chore: tool change 2' >/dev/null 2>&1
git init -q --bare "$tmp/g48-shell.git"
git remote add origin "$tmp/g48-shell.git"
# n-b48df4: publishing a project leaves the shell's commits on this machine.
g48_branch=$(git symbolic-ref --short HEAD)
git push -q origin "HEAD~2:refs/heads/$g48_branch"
out=$(just publish alpha 2>&1); rc=$?
check "group publish ends with the shell count and command and leaves its remote alone" \
  '[ "$rc" = 0 ] && [ "$(tail -1 <<<"$out")" = "2 shell commits were not published. Run just publish shell to send them." ] && [ "$(git -C "$tmp/g48-shell.git" rev-parse "$g48_branch")" = "$(git rev-parse HEAD~2)" ]'
mv "$tmp/g68-shell-project" repos/shell
out=$(just publish alpha 2>&1); rc=$?
check "group publish explains a project named shell instead of recommending the wrong command" \
  '[ "$rc" = 0 ] && [[ "$out" = *"2 shell commits were not published."*"project named shell"* ]] && [[ "$out" != *"just publish shell"* ]]'
mv repos/shell "$tmp/g68-shell-project"
git config ai-backbone.local-only true
out=$(just publish alpha 2>&1); rc=$?
check "group publish does not count the commits of a local-only shell" \
  '[ "$rc" = 0 ] && [[ "$out" != *"not published"* ]]'
git config --unset ai-backbone.local-only
git update-ref -d "refs/remotes/origin/$g48_branch"
out=$(just publish alpha 2>&1); rc=$?
check "group publish counts the commits of a shell branch never sent" \
  '[ "$rc" = 0 ] && [ "$(tail -1 <<<"$out")" = "$(git rev-list --count HEAD) shell commits were not published. Run just publish shell to send them." ]'
git fetch -q origin
g48_alpha_remote=$(git -C "$tmp/g48-alpha.git" rev-parse main)
g48_beta_remote=$(git -C "$tmp/g48-beta.git" rev-parse main)
# Git Bash hands git that remote as C:/...; on Windows it is a folder of this
# machine, so private, and elsewhere git reads it as host C, which nobody vouches for.
check "a remote written C:/... is a folder of this machine on Windows only" \
  "'$py' -c \"import os, sys; sys.path.insert(0, sys.argv[1]); import profile_check as p; sys.exit(p.url_visibility('C:/x/s.git') != ('private' if os.name == 'nt' else ''))\" '$root/.ai-backbone'"
check "just publish shell sends the shell to its own remote and no repository" \
  "just publish shell && [ \"\$(git -C '$tmp/g48-shell.git' rev-parse \"\$(git symbolic-ref --short HEAD)\")\" = \"\$(git rev-parse HEAD)\" ] && [ \"\$(git -C '$tmp/g48-alpha.git' rev-parse main)\" = '$g48_alpha_remote' ] && [ \"\$(git -C '$tmp/g48-beta.git' rev-parse main)\" = '$g48_beta_remote' ]"
git remote remove origin

# A repository under repos/ that the tables do not list — the backbone's own
# lives there unregistered, so a repair never strips it — is still a project
# the shell's commands can name (2026-11-23: the desk saved it by hand after
# `just save <name>` read its name as the message of the one-project default).
git init -q -b main repos/omf
printf 'omf app\n' > repos/omf/app.txt
git -C repos/omf add -A
git -C repos/omf commit -qm 'feat: omf fixture'
printf 'omf change\n' >> repos/omf/app.txt
g48_alpha_head=$(git -C repos/alpha rev-parse HEAD)
check "a group save names a repository the tables do not list and commits only there" \
  "just save omf 'feat: omf group change' && grep -q 'omf change' repos/omf/app.txt && [ \"\$(git -C repos/omf log -1 --format=%s)\" = 'feat: omf group change' ] && [ \"\$(git -C repos/alpha rev-parse HEAD)\" = '$g48_alpha_head' ]"
check "a group save with two or more repositories refuses to guess the project" \
  "says 'name the project' just save 'feat: nowhere in particular'"
cp .ai-backbone/project.toml "$tmp/g48-omf-all-projects"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"
[repos.alpha]
kind = "own"
visibility = "private"
remote = "../alpha.git"
EOF
printf 'omf second\n' >> repos/omf/app.txt
check "beside one registered project, an unregistered repository name is not read as the message" \
  "just save omf 'feat: omf beside one' && [ \"\$(git -C repos/omf log -1 --format=%s)\" = 'feat: omf beside one' ]"
cp "$tmp/g48-omf-all-projects" .ai-backbone/project.toml

# The accept takes the repository too: `just delegate-accept <name>` reads that
# repository's own delegate branch, fast-forwards its base and deletes it —
# the same checks a single-project accept runs, on the repo the job ran in.
git -C repos/alpha checkout -q -b delegate/2026-11-23-fixture
printf 'delegated alpha work\n' >> repos/alpha/app.txt
git -C repos/alpha commit -qam 'feat: delegated alpha work'
git -C repos/alpha checkout -q main
check "delegate-accept with a repository name accepts that repository's delegate branch" \
  "just delegate-accept alpha && [ \"\$(git -C repos/alpha log -1 --format=%s)\" = 'feat: delegated alpha work' ] && [ -z \"\$(git -C repos/alpha branch --list 'delegate/*')\" ]"
git -C repos/alpha checkout -q -b delegate/2026-11-23-one
git -C repos/alpha checkout -q -b delegate/2026-11-23-two
check "delegate-accept with a repository name refuses two delegate branches and names them" \
  "says 'name the branch' just delegate-accept alpha"
git -C repos/alpha checkout -q main
git -C repos/alpha branch -q -D delegate/2026-11-23-one delegate/2026-11-23-two
check "delegate-accept with a repository name accepts the repos/ spelling too" \
  "git -C repos/alpha checkout -q -b delegate/2026-11-23-alt && printf 'alt work\n' >> repos/alpha/app.txt && git -C repos/alpha commit -qam 'feat: alt alpha work' && git -C repos/alpha checkout -q main && just delegate-accept repos/alpha && [ \"\$(git -C repos/alpha log -1 --format=%s)\" = 'feat: alt alpha work' ]"

# The publish-on-save setting of a group save lives in the saved repository:
# the shell's own setting must not send a repository that never asked for it,
# and the repository's own setting sends it through `just publish <name>`.
beta_remote_before=$(git -C "$tmp/g48-beta.git" rev-parse main)
printf 'beta publish change\n' >> repos/beta/app.txt
just save beta 'feat: beta stays local' >/dev/null
check "a group save does not publish a repository whose own publish-on-save is off" \
  "[ \"\$(git -C '$tmp/g48-beta.git' rev-parse main)\" = '$beta_remote_before' ] && [ \"\$(git -C repos/beta log -1 --format=%s)\" = 'feat: beta stays local' ]"
git -C repos/beta config ai-backbone.publish-on-save true
printf 'beta pushed change\n' >> repos/beta/app.txt
just save beta 'feat: beta publish on save' >/dev/null
git -C repos/beta config --unset ai-backbone.publish-on-save
check "a group save publishes a repository whose own publish-on-save is on" \
  "[ \"\$(git -C '$tmp/g48-beta.git' rev-parse main)\" = \"\$(git -C repos/beta rev-parse HEAD)\" ] && [ \"\$(git -C repos/beta log -1 --format=%s)\" = 'feat: beta publish on save' ]"

# Task 7: the selected repository meets the same publish boundary as a shell.
group_fake="gh""p_$(printf 'Ab3%.0s' 1 2 3 4 5 6 7 8 9 10 11 12)"
alpha_gate_was=$(git -C "$tmp/g48-alpha.git" rev-parse main)
printf 'key = %s\n' "$group_fake" >> repos/alpha/app.txt
git -C repos/alpha add app.txt
git -C repos/alpha commit -qm 'feat: a fixture key' --no-verify
check "the group publish gate refuses a fake secret without printing it or pushing" \
  "says 'a GitHub token in app.txt' just publish alpha && ! grep -qF '$group_fake' '$tmp/says.out' && [ \"\$(git -C '$tmp/g48-alpha.git' rev-parse main)\" = '$alpha_gate_was' ]"
git -C repos/alpha reset -q --hard HEAD~1
mkdir -p brain/alpha
printf 'Neverleavealpha\n' > brain/alpha/private-names.txt
printf 'Neverleavealpha\n' >> repos/alpha/app.txt
git -C repos/alpha commit -qam 'docs: a project-private fixture name' --no-verify
check "one group's project-private name is refused while another project publishes" \
  "says 'a private name in app.txt' just publish alpha && ! grep -qF 'Neverleavealpha' '$tmp/says.out' && [ \"\$(git -C '$tmp/g48-alpha.git' rev-parse main)\" = '$alpha_gate_was' ] && just publish beta >/dev/null && [ \"\$(git -C '$tmp/g48-beta.git' rev-parse main)\" = \"\$(git -C repos/beta rev-parse HEAD)\" ]"
git -C repos/alpha reset -q --hard HEAD~1
printf 'Shellwidename\n' > brain/private-names.txt
printf 'Shellwidename\n' >> repos/alpha/app.txt
git -C repos/alpha commit -qam 'docs: a shell-private fixture name' --no-verify
check "the shell-wide private-name list also covers a group repository" \
  "says 'a private name in app.txt' just publish alpha && [ \"\$(git -C '$tmp/g48-alpha.git' rev-parse main)\" = '$alpha_gate_was' ]"
git -C repos/alpha reset -q --hard HEAD~1

mkdir -p brain/alpha/01-journal
printf '# 2026-11-22\n\n- Alpha journal line\n' > brain/alpha/01-journal/2026-11-22.md
printf '#!/bin/sh\necho network >> \"$FAKE_GROUP_NETWORK\"\nexit 99\n' > "$tmp/f47-bin/gh"
chmod +x "$tmp/f47-bin/gh"
group_session=$(env -u AI_BACKBONE_OFFLINE PATH="$tmp/f47-bin:$PATH" FAKE_GROUP_NETWORK="$tmp/g48-network" just session-start 2>&1)
check "session start shows one local block per group project" \
  "grep -q '^Projects (local; no network):' <<<\"\$group_session\" && grep -q '^alpha: branch main; unsaved 0; open specs 2; last journal: - Alpha journal line' <<<\"\$group_session\" && grep -q '^beta: branch main; unsaved 0; open specs 1;' <<<\"\$group_session\" && grep -q '^upstreamed: branch main; unsaved 0; open specs 0;' <<<\"\$group_session\""
check "group session blocks make no network call" "[ ! -e '$tmp/g48-network' ]"

cp .ai-backbone/project.toml "$tmp/g48-all-projects"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"
[repos.alpha]
kind = "own"
visibility = "private"
remote = "../alpha.git"
EOF
check "a one-project group may leave the name out of test and spec" \
  "just test >/dev/null && just spec optional-name >/dev/null && [ -f docs/specs/alpha/003-optional-name.md ]"
cp "$tmp/g48-all-projects" .ai-backbone/project.toml

cat > "$tmp/f47-bin/group-worker" <<'EOF'
#!/usr/bin/env bash
prompt=""
while [ $# -gt 0 ]; do
  case "$1" in
    -p) prompt=$2; shift 2 ;;
    --allow) printf '%s\n' "$2" >> "$FAKE_GROUP_LOG.allow"; shift 2 ;;
    --deny) printf '%s\n' "$2" >> "$FAKE_GROUP_LOG.deny"; shift 2 ;;
    --output-format|--permission-mode|--background-wait-timeout|--sandbox) shift 2 ;;
    --disable-web-search|--trust) shift ;;
    *) shift ;;
  esac
done
pwd -P >> "$FAKE_GROUP_LOG.cwd"
printf '%s\n' "$prompt" > "$FAKE_GROUP_LOG.$(basename "$PWD").prompt"
# Held until the test has seen both locks: a fixed sleep let a job end before a
# loaded machine had started the other one.
for _ in $(seq 600); do [ -e "$FAKE_GROUP_LOG.go" ] && break; sleep 0.1; done
printf 'worker\n' > worker-did.txt
git add worker-did.txt
git commit -qm "test: group worker change" --no-verify
printf 'worker finished\n'
EOF
chmod +x "$tmp/f47-bin/group-worker"
mkdir -p "$tmp/g48-home"
# A shell worktree carries the member table but no ignored repos/ directory.
desk="$tmp/g48-desk"
mkdir -p "$desk"
cp -R Justfile .ai-backbone "$desk/"
sed '/^\[repos.beta\]/,$d' .ai-backbone/project.toml > "$desk/.ai-backbone/project.toml"
refuses_shell_job() {
  env WORKER=grok WORKER_BIN="$tmp/f47-bin/group-worker" FAKE_GROUP_LOG="$tmp/g48-self" \
    just --justfile "$desk/Justfile" --working-directory "$desk" delegate "$@" 'edit the desk' > "$tmp/says.out" 2>&1 && return 1
  grep -qF "delegate only runs on group members. Edit the shell directly" "$tmp/says.out" &&
    [ ! -e "$tmp/g48-self.cwd" ]
}
check "delegate explains an unnamed job in a shell worktree without repos" "refuses_shell_job"
check "delegate refuses an explicit dot target in a group" "refuses_shell_job ."
check "delegate says the same for the target shell when no project has that name" "refuses_shell_job shell"
# beta keeps the stub an older _group-init wrote; the worker must not read it
# as a rule that sends it back to the shell.
cp docs/rules/beta.md "$tmp/g48-beta-rules"
printf "# Project rules\n\nThe shell's AGENTS.md holds the shared group rules.\n" > docs/rules/beta.md
env HOME="$tmp/g48-home" WORKER=grok WORKER_BIN="$tmp/f47-bin/group-worker" FAKE_GROUP_LOG="$tmp/g48-worker" DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate alpha "alpha task" > "$tmp/g48-alpha-delegate.log" 2>&1 &
alpha_job=$!
env HOME="$tmp/g48-home" WORKER=grok WORKER_BIN="$tmp/f47-bin/group-worker" FAKE_GROUP_LOG="$tmp/g48-worker" DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate beta "beta task" > "$tmp/g48-beta-delegate.log" 2>&1 &
beta_job=$!
# Each job reads the group's rules before it takes its lock, which took over
# 2 s under a loaded gate; the workers wait for the go file, so this waits long.
for _ in $(seq 300); do
  [ -f "$tmp/g48-home/.cache/ai-backbone/delegate/alpha/running/pid" ] && [ -f "$tmp/g48-home/.cache/ai-backbone/delegate/beta/running/pid" ] && break
  sleep 0.1
done
# A failure here shows the jobs' own words, not an earlier check's $out.
out=$(tail -n 5 "$tmp/g48-alpha-delegate.log" "$tmp/g48-beta-delegate.log" 2>&1)
check "delegate jobs in two group projects hold different locks at once" \
  "kill -0 '$alpha_job' && kill -0 '$beta_job' && [ -f '$tmp/g48-home/.cache/ai-backbone/delegate/alpha/running/pid' ] && [ -f '$tmp/g48-home/.cache/ai-backbone/delegate/beta/running/pid' ]"
check "a second delegate job in the same group project is refused" \
  "says 'a job is already running' env HOME='$tmp/g48-home' WORKER=grok WORKER_BIN='$tmp/f47-bin/group-worker' FAKE_GROUP_LOG='$tmp/g48-worker' DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate alpha 'another alpha task'"
: > "$tmp/g48-worker.go"
wait "$alpha_job"
wait "$beta_job"
check "both project workers finish inside their own repositories" \
  "[ -f repos/alpha/worker-did.txt ] && [ -f repos/beta/worker-did.txt ] && [ \"\$(wc -l < '$tmp/g48-worker.cwd' | tr -d ' ')\" -eq 2 ] && grep -q 'alpha task' '$tmp/g48-worker.alpha.prompt' && grep -q 'beta task' '$tmp/g48-worker.beta.prompt'"
check "a group job's branch is named after the task, not the project rules put before it" \
  "git -C repos/alpha show-ref --verify --quiet refs/heads/delegate/\$(date +%Y-%m-%d)-alpha-task && [ -z \"\$(git -C repos/alpha branch --list 'delegate/*project-rules*')\" ]"
check "a group worker is told the shell's AGENTS.md is the desk's, and an old rules stub reads as no rules" \
  "grep -q 'Use the project toolchain' '$tmp/g48-worker.alpha.prompt' && grep -q 'written for the desk session' '$tmp/g48-worker.alpha.prompt' && grep -q \"repository's own AGENTS.md when it has one\" '$tmp/g48-worker.alpha.prompt' && grep -q 'None written yet' '$tmp/g48-worker.beta.prompt' && ! grep -q 'holds the shared group rules' '$tmp/g48-worker.beta.prompt'"
check "the group brief names the narrow test, no polling, the refused commands' alternatives, and the job's minutes" \
  "grep -q 'run the narrowest test that covers what you changed' '$tmp/g48-worker.alpha.prompt' && grep -q 'never poll its log or process in a loop' '$tmp/g48-worker.alpha.prompt' && grep -qF 'git show HEAD:<path> > <path>' '$tmp/g48-worker.alpha.prompt' && grep -qF 'git commit --no-verify (fix what the hook reports' '$tmp/g48-worker.alpha.prompt' && ! grep -q 'Commit with just save' '$tmp/g48-worker.alpha.prompt' && grep -Eqx 'Time: started [0-9]{2}:[0-9]{2}, 2 minutes for this job; it is stopped then, so commit as you go\.' '$tmp/g48-worker.alpha.prompt'"
cp "$tmp/g48-beta-rules" docs/rules/beta.md
cp .ai-backbone/project.toml "$tmp/g48-all-projects"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"
[repos.alpha]
kind = "own"
visibility = "private"
remote = "../alpha.git"
EOF
# Each run below is a new task: start it from main, not from the last job's
# unaccepted branch, which just delegate refuses (n-58df00).
git -C repos/alpha checkout -q main
check "a one-project group may leave the name out of delegate" \
  "env HOME='$tmp/g48-home' WORKER=grok WORKER_BIN='$tmp/f47-bin/group-worker' FAKE_GROUP_LOG='$tmp/g48-worker' DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate 'optional delegate task' >/dev/null && grep -q 'optional delegate task' '$tmp/g48-worker.alpha.prompt'"
cp "$tmp/g48-all-projects" .ai-backbone/project.toml

cat > "$tmp/f47-bin/adapter-worker" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = models ]; then printf 'fixture model\n'; exit 0; fi
prompt=""
: > "$FAKE_ADAPTER.allow"
: > "$FAKE_ADAPTER.deny"
while [ $# -gt 0 ]; do
  case "$1" in
    -p) prompt=$2; shift 2 ;;
    --allow) printf '%s\n' "$2" >> "$FAKE_ADAPTER.allow"; shift 2 ;;
    --deny) printf '%s\n' "$2" >> "$FAKE_ADAPTER.deny"; shift 2 ;;
    --allowedTools) printf '%s\n' "$2" >> "$FAKE_ADAPTER.allow"; shift 2 ;;
    --disallowedTools) printf '%s\n' "$2" >> "$FAKE_ADAPTER.deny"; shift 2 ;;
    --settings) cp "$2" "$FAKE_ADAPTER.settings"; shift 2 ;;
    --output-format|--permission-mode|--background-wait-timeout|--sandbox|--model|-m|--format) shift 2 ;;
    --disable-web-search|--trust|--standalone|--auto|--dangerously-skip-permissions) shift ;;
    *) prompt=$1; shift ;;
  esac
done
printf '%s\n' "$prompt" > "$FAKE_ADAPTER.prompt"
if [ -n "${OPENCODE_CONFIG:-}" ]; then cp "$OPENCODE_CONFIG" "$FAKE_ADAPTER.config"; fi
if [ -n "${KIMI_CODE_HOME:-}" ] && [ -f "$KIMI_CODE_HOME/config.toml" ]; then cp "$KIMI_CODE_HOME/config.toml" "$FAKE_ADAPTER.config"; fi
printf '%s\n' "$WORKER" > "worker-$WORKER.txt"
git add "worker-$WORKER.txt"
git commit -qm "test: $WORKER group worker" --no-verify
printf 'worker finished\n'
EOF
chmod +x "$tmp/f47-bin/adapter-worker"
mkdir -p "$tmp/g48-home/.kimi-code/credentials"
printf 'fixture\n' > "$tmp/g48-home/.kimi-code/credentials/oauth.json"
run_group_adapter() {
  git -C repos/alpha checkout -q main
  env HOME="$tmp/g48-home" KIMI_CODE_HOME="$tmp/g48-home/.kimi-code" WORKER="$1" WORKER_BIN="$tmp/f47-bin/adapter-worker" \
    FAKE_ADAPTER="$tmp/g48-$1" DELEGATE_SANDBOX=off DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 \
    just delegate alpha "adapter task for $1" > "$tmp/g48-$1.log" 2>&1
}
for adapter in grok claude opencode kimi agy; do
  run_group_adapter "$adapter"
  check "the $adapter group worker receives its own project rules" \
    "grep -q 'Project rules for alpha' '$tmp/g48-$adapter.prompt' && grep -q 'Use the project toolchain' '$tmp/g48-$adapter.prompt' && grep -q 'adapter task for $adapter' '$tmp/g48-$adapter.prompt'"
done
for adapter in grok claude; do
  check "$adapter allows own shell reads and denies other projects and shell writes" \
    "grep -qF 'Read($g48_real/docs/specs/alpha/**)' '$tmp/g48-$adapter.allow' && grep -qF 'Read($g48_real/.agents/skills/**)' '$tmp/g48-$adapter.allow' && grep -qF 'Read($g48_real/repos/beta/**)' '$tmp/g48-$adapter.deny' && grep -qF 'Read($g48_real/brain/secrets/**)' '$tmp/g48-$adapter.deny' && grep -qF 'Write($g48_real/docs/**)' '$tmp/g48-$adapter.deny'"
done
check "opencode allows selected reads and repository writes but denies other projects" \
  "grep -qF '\"$g48_real/docs/specs/alpha/**\": \"allow\"' '$tmp/g48-opencode.config' && grep -qF '\"$g48_real/.agents/skills/**\": \"allow\"' '$tmp/g48-opencode.config' && grep -qF '\"$g48_real/repos/alpha/**\": \"allow\"' '$tmp/g48-opencode.config' && grep -qF '\"$g48_real/repos/beta/**\": \"deny\"' '$tmp/g48-opencode.config' && grep -qF '\"$g48_real/brain/03-stack/**\": \"deny\"' '$tmp/g48-opencode.config'"
# n-a2a03b: the group rewrites edit and write; the .env.backbone denies stay, last.
oc_group_env_denied() {
  perl -MJSON::PP -0777 -e 'my $p = decode_json(scalar <STDIN>)->{permission};
    for my $t ("edit", "write") { for my $f (".env.backbone", "**/.env.backbone") { ($p->{$t}{$f} // "") eq "deny" or die "$t $f is not denied\n" } }' < "$1" || return 1
  perl -0777 -ne '/\/repos\/alpha\/\*\*": "allow",\s*"\.env\.backbone": "deny"/ or exit 1' "$1"
}
check "opencode in a group still refuses a write of .env.backbone, after the repository's allow (n-a2a03b)" \
  "oc_group_env_denied '$tmp/g48-opencode.config'"
check "kimi allows selected reads and repository writes before its group denials" \
  "grep -qF 'pattern = \"Read($g48_real/docs/specs/alpha/**)\"' '$tmp/g48-kimi.config' && grep -qF 'pattern = \"Write($g48_real/repos/alpha/**)\"' '$tmp/g48-kimi.config' && grep -qF 'pattern = \"Read($g48_real/repos/beta/**)\"' '$tmp/g48-kimi.config' && grep -qF 'pattern = \"Write($g48_real/docs/**)\"' '$tmp/g48-kimi.config' && grep -qF 'pattern = \"Read($g48_real/brain/secrets/**)\"' '$tmp/g48-kimi.config'"
check "antigravity denies other projects, secrets and shell writes for the group run" \
  "grep -qF 'read_file($g48_real/repos/beta)' '$tmp/g48-agy.settings' && grep -qF 'read_file($g48_real/brain/secrets)' '$tmp/g48-agy.settings' && grep -qF 'write_file($g48_real/docs)' '$tmp/g48-agy.settings' && grep -qF 'edit_file($g48_real/brain/03-stack)' '$tmp/g48-agy.settings' && ! grep -qF '*' '$tmp/g48-agy.settings'"

printf 'Upstream group rules\nUse upstream checks.\n' > repos/upstreamed/AGENTS.md
git -C repos/upstreamed add AGENTS.md
git -C repos/upstreamed commit -qm 'docs: upstream rules'
check "a group fork acknowledges upstream rules in its own project state" \
  "just fork-rules-ack upstreamed >/dev/null && [ -f brain/upstreamed/state.json ] && [ ! -e brain/forks/upstreamed/state.json ]"
check "a group fork worker receives both project and upstream rules" \
  "env HOME='$tmp/g48-home' WORKER=grok WORKER_BIN='$tmp/f47-bin/adapter-worker' FAKE_ADAPTER='$tmp/g48-fork' DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate upstreamed 'fork group task' >/dev/null && grep -q 'Project rules for upstreamed' '$tmp/g48-fork.prompt' && grep -q 'Upstream group rules' '$tmp/g48-fork.prompt' && grep -q 'fork group task' '$tmp/g48-fork.prompt'"
# A fleet lane (fleet.sh): repos/<name> is a link to the lane's own worktree at
# .wt/<name>--<job> for every worker but a sandboxed one (2026-11-30). agy
# found no fork there, and its deny list refused every write in .wt/.
mv repos/upstreamed "$tmp/g48-upstreamed-main"
mkdir -p .wt "$tmp/g48-elsewhere"
git -C "$tmp/g48-upstreamed-main" worktree add -q -b fleet/lane "$g48_real/.wt/upstreamed--lane" HEAD
ln -s "$g48_real/.wt/upstreamed--lane" repos/upstreamed
ln -s "$tmp/g48-elsewhere" .wt/elsewhere
g48_elsewhere=$(cd "$tmp/g48-elsewhere" && pwd -P)
env HOME="$tmp/g48-home" WORKER=agy WORKER_BIN="$tmp/f47-bin/adapter-worker" FAKE_ADAPTER="$tmp/g48-lane" DELEGATE_BASE=fleet/lane \
  DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate upstreamed 'lane fork task' > "$tmp/g48-lane.log" 2>&1 && g48_lane_rc=0 || g48_lane_rc=$?
out=$(tail -n 5 "$tmp/g48-lane.log")
check "agy in a lane finds its fork through the link to the lane's worktree and commits there" \
  "[ \$g48_lane_rc -eq 0 ] && grep -q 'Upstream group rules' '$tmp/g48-lane.prompt' && [ -f '$g48_real/.wt/upstreamed--lane/worker-agy.txt' ] && git -C '$g48_real/.wt/upstreamed--lane' show-ref --verify --quiet refs/heads/delegate/\$(date +%Y-%m-%d)-lane-fork-task"
check "agy's deny list leaves its own resolved worktree writable and denies everything else in .wt/, a link by its real path too" \
  "! grep -qF '_file($g48_real/.wt)' '$tmp/g48-lane.settings' && ! grep -qF '_file($g48_real/.wt/upstreamed--lane)' '$tmp/g48-lane.settings' && grep -qF 'write_file($g48_real/.wt/upstreamed--lane/.env)' '$tmp/g48-lane.settings' && grep -qF 'write_file($g48_real/.wt/elsewhere)' '$tmp/g48-lane.settings' && grep -qF 'write_file($g48_elsewhere)' '$tmp/g48-lane.settings' && grep -qF 'write_file($g48_real/docs)' '$tmp/g48-lane.settings' && grep -qF 'read_file($g48_real/repos/beta)' '$tmp/g48-lane.settings' && ! grep -qF '*' '$tmp/g48-lane.settings'"
rm -f repos/upstreamed .wt/elsewhere
git -C "$tmp/g48-upstreamed-main" worktree remove --force "$g48_real/.wt/upstreamed--lane"
rmdir .wt
mv "$tmp/g48-upstreamed-main" repos/upstreamed
git -C repos/upstreamed checkout -q main
printf 'Changed upstream rule.\n' >> repos/upstreamed/AGENTS.md
check "changed upstream rules still stop a group fork before delegation" \
  "says 'rules.*changed' just delegate upstreamed 'must not start'"

grep -v '^upstream = ' .ai-backbone/project.toml > "$tmp/g48-no-upstream"
cp "$tmp/g48-no-upstream" .ai-backbone/project.toml
check "a fork table without upstream is refused before folders are changed" \
  "says 'repos.upstreamed.upstream is required for a fork' just _group-init"
cp "$tmp/g48-all-projects" .ai-backbone/project.toml

# Task 4: the addition plan is read-only, including its remote and job reads.
g48add="$tmp/g48-add"
( cd "$root" && just new-project "$g48add" en ) >/dev/null 2>&1
g48add_real=$(cd "$g48add" && pwd -P)
mkdir -p "$g48add/docs/specs" "$g48add/docs/adr" "$g48add/brain/01-journal" "$g48add/.github/workflows" "$tmp/g48-add-home/Library/LaunchAgents"
# The stand-in home keeps this machine's prek store, as a person's home does. A
# fresh runner has no gitleaks on the PATH, only the one prek built under
# ~/.cache/prek, and the group hook looks there by $HOME: with an empty home it
# found none and refused every strip commit, so each group-add --apply went back
# (issue #15). A Mac with gitleaks from Homebrew never saw it.
mkdir -p "$tmp/g48-add-home/.cache"
ln -s "${PREK_HOME:-$HOME/.cache/prek}" "$tmp/g48-add-home/.cache/prek"
cat >> "$g48add/Justfile" <<'EOF'
test:
	@printf 'project tests\n'
shared:
	@printf 'project recipe\n'
EOF
printf 'name: project checks\n' > "$g48add/.github/workflows/checks.yml"
printf '# Project fixture\n' > "$g48add/README.md"
printf '# Changelog\n' > "$g48add/CHANGELOG.md"
printf 'graphify-out/\n' > "$g48add/.graphifyignore"
mkdir -p "$g48add/graphify-out"
printf 'project map\n' > "$g48add/graphify-out/GRAPH_REPORT.md"
printf 'first spec at %s\n' "$g48add_real" > "$g48add/docs/specs/001-first.md"
printf 'first decision\n' > "$g48add/docs/adr/0001-first.md"
printf 'journal\n' > "$g48add/brain/01-journal/today.md"
printf 'app\n' > "$g48add/app.txt"
printf '*.ignored\n' > "$g48add/.gitignore"
git -C "$g48add" add -A
git -C "$g48add" commit -qm 'feat: addition fixture' --no-verify
git clone -q --bare "$g48add" "$tmp/g48-add.git"
git -C "$g48add" remote add origin "$tmp/g48-add.git"
git -C "$g48add" fetch -q origin
printf '#!/bin/sh\n# ai-backbone.local-only conditional hook\n[ "$(git config --get --bool ai-backbone.local-only)" = true ] || exit 0\nexit 1\n' > "$g48add/.git/hooks/pre-push"
chmod +x "$g48add/.git/hooks/pre-push"
git -C "$g48add" branch local-only
printf 'scratch' > "$g48add/scratch.txt"
printf 'ignored' > "$g48add/local.ignored"
printf 'WorkingDirectory %s\n' "$g48add_real" > "$tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist"
add_before=$(git status --porcelain=v1)
add_project_before=$(git -C "$g48add" status --porcelain=v1)
add_plan=$(HOME="$tmp/g48-add-home" just group-add "$g48add" 2>&1)
check "group-add dry run lists the repository, specs, ADRs, brain, rules and job rewrites" \
  "grep -qF 'repository -> repos/g48-add/ (clone from origin)' <<<\"\$add_plan\" && grep -qF 'docs/specs/001-first.md -> docs/specs/g48-add/001-first.md' <<<\"\$add_plan\" && grep -qF 'docs/adr/ -> repos/g48-add/docs/adr/ (ADRs stay in the repository)' <<<\"\$add_plan\" && grep -qF 'brain/01-journal/today.md -> brain/g48-add/01-journal/today.md' <<<\"\$add_plan\" && grep -qF 'AGENTS.md -> docs/rules/g48-add.md' <<<\"\$add_plan\" && grep -qF 'fixture.project.plist (rewrite $g48add_real -> $g48_real/repos/g48-add)' <<<\"\$add_plan\""
check "group-add dry run reports untracked files and local-only branches" \
  "grep -qF 'Untracked and ignored files: 2, 14 bytes' <<<\"\$add_plan\" && grep -qF 'scratch.txt (7 bytes)' <<<\"\$add_plan\" && grep -qF 'local.ignored (7 bytes)' <<<\"\$add_plan\" && grep -qF 'local-only: not on origin' <<<\"\$add_plan\""
check "group-add dry run changes neither the group nor the old project" \
  "[ \"\$(git status --porcelain=v1)\" = \"\$add_before\" ] && [ \"\$(git -C '$g48add' status --porcelain=v1)\" = \"\$add_project_before\" ] && [ ! -e repos/g48-add ] && [ ! -e docs/specs/g48-add ]"
check "group-add also accepts an explicit group path" \
  "says 'Dry run only: nothing changed' just group-add '$g48' '$g48add'"

cp Justfile "$tmp/g48-add-Justfile"
printf '\nshared:\n\t@printf group\n' >> Justfile
mkdir -p docs/specs/g48-add
printf 'clashing spec\n' > docs/specs/g48-add/001-first.md
printf 'WorkingDirectory %s\nOther %s\n' "$g48add_real" "$g48_real/repos/alpha" > "$tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist"
add_clash_rc=0
HOME="$tmp/g48-add-home" just group-add "$g48add" > "$tmp/g48-add-clash.out" 2>&1 || add_clash_rc=$?
check "group-add dry run names every spec, recipe and job clash before refusing" \
  "[ \$add_clash_rc -ne 0 ] && grep -qF 'file: docs/specs/g48-add/001-first.md already exists in the group' '$tmp/g48-add-clash.out' && grep -qF \"recipe: 'shared' is defined by both Justfiles\" '$tmp/g48-add-clash.out' && grep -qF \"job path: $tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist also serves project 'alpha'\" '$tmp/g48-add-clash.out' && grep -qF 'Dry run only: nothing changed.' '$tmp/g48-add-clash.out'"
cp "$tmp/g48-add-Justfile" Justfile
rm -f docs/specs/g48-add/001-first.md
rmdir docs/specs/g48-add
mkdir "$tmp/alpha"
git init -q -b main "$tmp/alpha"
check "group-add dry run refuses a second project with the same name" \
  "says \"project: 'alpha' is already in this group\" just group-add '$tmp/alpha'"
# n-ecf0a4: a fresh repo already under repos/ with no [repos.<name>] table is not a clash with itself.
git init -q -b main repos/inplace
git -C repos/inplace commit -q --allow-empty -m 'feat: fixture' --no-verify
inplace_out=$(just group-add "$PWD/repos/inplace" 2>&1 || true)
check "group-add dry run does not count a project's own folder under repos/ as a clash" \
  "! grep -qF 'is already in this group' <<<\"\$inplace_out\" && grep -qF 'Dry run only: nothing changed' <<<\"\$inplace_out\""
rm -rf repos/inplace

# Task 5: all refusals precede the clone; the old remote-backed folder stays put.
group_add_test_recipe() {
  cat > "$1/Justfile" <<'EOF'
import? '.ai-backbone/core.just'
test:
	@test ! -e .group-add-fail-tests
	@pwd >> "$GROUP_ADD_TEST_LOG"
EOF
}
group_add_test_recipe "$g48add"
cat >> "$g48add/Justfile" <<'EOF'
	@test -f docs/adr/0001-first.md
EOF
cat >> "$g48add/Justfile" <<'EOF'
default:
	@just help
alias yedekle := save
shared:
	@printf 'project recipe\n'
EOF
git -C "$g48add" add Justfile
git -C "$g48add" commit -qm 'test: record where the project tests run' --no-verify
git -C "$tmp/g48-add.git" fetch -q "$g48add" main:refs/heads/main
git -C "$g48add" fetch -q origin
printf 'WorkingDirectory %s\n' "$g48add_real" > "$tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist"
check "group-add fresh history is refused for a project that has a remote" \
  "says '--fresh-history is only for a project with no origin remote' env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply --fresh-history"
mkdir -p docs/specs/g48-add
printf 'apply clash\n' > docs/specs/g48-add/001-first.md
check "group-add apply refuses a clash before cloning" \
  "says 'file: docs/specs/g48-add/001-first.md already exists in the group' env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply && [ ! -e repos/g48-add ]"
rm -f docs/specs/g48-add/001-first.md
rmdir docs/specs/g48-add
check "group-add apply names local branches that are not on the remote" \
  "says 'local branches are not fully on origin: local-only \(not on origin\)' env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply && [ ! -e repos/g48-add ]"
git -C "$tmp/g48-add.git" update-ref refs/heads/local-only "$(git -C "$g48add" rev-parse local-only)"
git -C "$g48add" fetch -q origin
printf 'dirty\n' >> "$g48add/app.txt"
check "group-add apply refuses a dirty tracked tree before cloning" \
  "says 'uncommitted tracked changes' env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply && [ ! -e repos/g48-add ]"
git -C "$g48add" checkout -- app.txt
mkdir -p "$tmp/g48-add-home/.cache/ai-backbone/delegate/g48-add/running"
printf '%s\n' "$$" > "$tmp/g48-add-home/.cache/ai-backbone/delegate/g48-add/running/pid"
check "group-add apply refuses a running project job before cloning" \
  "says 'a job is already running' env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply && [ ! -e repos/g48-add ]"
rm -f "$tmp/g48-add-home/.cache/ai-backbone/delegate/g48-add/running/pid"
touch "$g48add/.group-add-fail-tests"
check "group-add apply refuses failing old-project tests before cloning" \
  "says \"tests failed in $g48add_real\" env HOME='$tmp/g48-add-home' GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just group-add '$g48add' --apply && [ ! -e repos/g48-add ]"
rm -f "$g48add/.group-add-fail-tests"
mkdir -p "$g48add/brain/02-research" "$g48add/brain/local" "$g48add/build" "$g48add/target" "$g48add/node_modules/fixture" "$g48add/.dart_tool"
printf 'local decision\n' > "$g48add/docs/adr/0002-local.md"
printf 'local research\n' > "$g48add/brain/02-research/local.md"
printf 'ignored handoff\n' > "$g48add/brain/local/notes.ignored"
printf 'fixture-only-value\n' > "$g48add/.env"
printf 'build output\n' > "$g48add/build/generated.txt"
printf 'build output\n' > "$g48add/target/generated.txt"
printf 'dependency cache\n' > "$g48add/node_modules/fixture/index.js"
printf 'build output\n' > "$g48add/.dart_tool/generated.txt"
old_memory_key=$(printf '%s' "$g48add_real" | sed 's|[^A-Za-z0-9]|-|g')
new_memory_key=$(printf '%s' "$g48_real/repos/g48-add" | sed 's|[^A-Za-z0-9]|-|g')
mkdir -p "$tmp/g48-add-home/.claude/projects/$old_memory_key/memory/nested"
printf 'remembered context\n' > "$tmp/g48-add-home/.claude/projects/$old_memory_key/memory/nested/context.md"
mkdir -p "$tmp/g48-vault"
git -C "$g48add" config --local ai-backbone.vault-copy "$tmp/g48-vault"
add_full_plan=$(HOME="$tmp/g48-add-home" just group-add "$g48add" 2>&1)
check "group-add dry run names local destinations, skipped build folders and path-keyed agent memory" \
  "grep -qF '.env (19 bytes) -> brain/g48-add/local/.env' <<<\"\$add_full_plan\" && grep -qF 'brain/02-research/local.md (15 bytes) -> brain/g48-add/02-research/local.md' <<<\"\$add_full_plan\" && grep -qF 'build/generated.txt' <<<\"\$add_full_plan\" && grep -qF 'target/generated.txt' <<<\"\$add_full_plan\" && grep -qF 'node_modules/fixture/index.js' <<<\"\$add_full_plan\" && grep -qF '.dart_tool/generated.txt' <<<\"\$add_full_plan\" && grep -qF '.claude/projects/$old_memory_key/memory -> $tmp/g48-add-home/.claude/projects/$new_memory_key/memory (old copy kept)' <<<\"\$add_full_plan\""
check "an untracked ADR is planned for the repository, not private shell storage" \
  "grep -qF 'docs/adr/0002-local.md (15 bytes) -> repos/g48-add/docs/adr/0002-local.md' <<<\"\$add_full_plan\""
check "group-add dry run does not write the vault pointer" \
  "! git config --local --get ai-backbone.vault-copy >/dev/null 2>&1"
add_remote_before=$(git --git-dir="$tmp/g48-add.git" rev-parse main)
add_apply_rc=0
HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-add-test.log" just group-add "$g48add" --apply > "$tmp/g48-add-apply.out" 2>&1 || add_apply_rc=$?
check "group-add apply clones, moves shell material and rewrites the launch-agent path" \
  "[ \$add_apply_rc -eq 0 ] && [ -f '$g48add/app.txt' ] && [ -f repos/g48-add/app.txt ] && [ -f docs/specs/g48-add/001-first.md ] && [ -f repos/g48-add/docs/adr/0001-first.md ] && [ ! -f docs/adr/g48-add/0001-first.md ] && [ -f brain/g48-add/01-journal/today.md ] && [ -f docs/rules/g48-add.md ] && grep -qF '$g48_real/repos/g48-add' '$tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist' && ! grep -qF '$g48add_real' '$tmp/g48-add-home/Library/LaunchAgents/fixture.project.plist'"
check "group-add apply runs tests in both places and shows other remote branches" \
  "[ \"\$(cat '$tmp/g48-add-test.log')\" = \"\$(printf '$g48add_real\\n$g48_real/repos/g48-add')\" ] && git -C repos/g48-add show-ref --verify --quiet refs/remotes/origin/local-only && grep -qxF 'g48-add' <<<\"\$(just _group-names)\""
check "group-add apply writes the public profile into the moved repository, not saved yet (spec 052)" \
  "grep -q '^Public profile of g48-add in repos/g48-add/' '$tmp/g48-add-apply.out' && [ -f repos/g48-add/AGENTS.md ] && [ -f repos/g48-add/CONTRIBUTING.md ] && ! git -C repos/g48-add ls-files --error-unmatch CONTRIBUTING.md >/dev/null 2>&1"
check "group-add apply leaves repository copies untouched and prints the way back" \
  "[ ! -e repos/g48-add/scratch.txt ] && [ ! -e repos/g48-add/local.ignored ] && [ -f '$g48add/scratch.txt' ] && grep -qF 'Way back: the old project was not moved or deleted: $g48add_real' '$tmp/g48-add-apply.out'"
check "group-add copies untracked research, ignored notes and env files byte for byte into private shell folders" \
  "cmp -s '$g48add/brain/02-research/local.md' brain/g48-add/02-research/local.md && cmp -s '$g48add/brain/local/notes.ignored' brain/g48-add/local/notes.ignored && cmp -s '$g48add/.env' brain/g48-add/local/.env && cmp -s '$g48add/scratch.txt' brain/g48-add/local/scratch.txt && cmp -s '$g48add/local.ignored' brain/g48-add/local/local.ignored"
check "group-add skips every named build and dependency folder" \
  "[ ! -e brain/g48-add/local/build ] && [ ! -e brain/g48-add/local/target ] && [ ! -e brain/g48-add/local/node_modules ] && [ ! -e brain/g48-add/local/.dart_tool ] && ! grep -q 'build/generated.txt' brain/g48-add/group-add-inventory.json"
check "group-add writes and verifies a SHA-256 inventory for repository and copied files" \
  "grep -q '\"sha256\"' brain/g48-add/group-add-inventory.json && grep -q '\"source\": \"app.txt\"' brain/g48-add/group-add-inventory.json && grep -q '\"source\": \"brain/02-research/local.md\"' brain/g48-add/group-add-inventory.json && grep -q 'Verified .* project files and 1 agent-memory files' '$tmp/g48-add-apply.out'"
check "group-add copies path-keyed agent memory and keeps the old folder" \
  "cmp -s '$tmp/g48-add-home/.claude/projects/$old_memory_key/memory/nested/context.md' '$tmp/g48-add-home/.claude/projects/$new_memory_key/memory/nested/context.md'"
check "group-add points the vault at the group and refreshes it once" \
  "[ \"\$(git config --local --get ai-backbone.vault-copy)\" = '$tmp/g48-vault' ] && { ! command -v rsync >/dev/null 2>&1 || cmp -s brain/g48-add/02-research/local.md '$tmp/g48-vault/g48/brain/g48-add/02-research/local.md'; }"
check "group-add strips the backbone and moved project material in one ordinary local commit" \
  "[ \"\$(git -C repos/g48-add log -1 --format=%s)\" = 'chore: move the backbone and private notes to the workspace shell' ] && [ ! -e repos/g48-add/.ai-backbone ] && [ ! -e repos/g48-add/.agents ] && [ ! -e repos/g48-add/.claude ] && [ ! -e repos/g48-add/.vscode ] && [ ! -e repos/g48-add/docs/specs ] && [ -f repos/g48-add/docs/adr/0001-first.md ] && [ -f repos/g48-add/docs/adr/0002-local.md ] && [ ! -e repos/g48-add/brain ] && ! git -C repos/g48-add ls-files --error-unmatch AGENTS.md >/dev/null 2>&1 && [ ! -e repos/g48-add/.pre-commit-config.yaml ] && [ ! -e repos/g48-add/.graphifyignore ] && [ ! -e repos/g48-add/graphify-out ] && ! grep -q '^default:' repos/g48-add/Justfile && ! grep -q '^alias ' repos/g48-add/Justfile"
check "group-add commits an untracked ADR with the strip and keeps every ADR in the repository" \
  "cmp -s '$g48add/docs/adr/0002-local.md' repos/g48-add/docs/adr/0002-local.md && git -C repos/g48-add ls-files --error-unmatch docs/adr/0001-first.md docs/adr/0002-local.md >/dev/null && [ ! -e brain/g48-add/from-repo/docs/adr ] && [ ! -e brain/g48-add/local/docs/adr ]"
check "a shell copy differing only by the move's path rewrites needs no from-repo copy" \
  "grep -qF 'first spec at $g48_real/repos/g48-add' docs/specs/g48-add/001-first.md && [ ! -e brain/g48-add/from-repo/docs/specs/001-first.md ] && tail -n 1 '$tmp/g48-add-apply.out' | grep -qE '^Strip report: removed [0-9]+, backbone-owned [0-9]+, in the shell [0-9]+, copied to from-repo [0-9]+, left in the repo [0-9]+\$'"
check "group-add keeps project files, CI and recipes but drops the backbone import" \
  "[ -f repos/g48-add/README.md ] && [ -f repos/g48-add/LICENSE ] && [ -f repos/g48-add/CHANGELOG.md ] && [ -f repos/g48-add/docs/README.md ] && [ -f repos/g48-add/src/README.md ] && [ -f repos/g48-add/.github/workflows/checks.yml ] && grep -q '^test:' repos/g48-add/Justfile && grep -q '^shared:' repos/g48-add/Justfile && ! grep -q '.ai-backbone/core.just' repos/g48-add/Justfile && GROUP_ADD_TEST_LOG='$tmp/g48-add-test.log' just test g48-add"
check "group-add never pushes its strip commit" \
  "[ \"\$(git --git-dir='$tmp/g48-add.git' rev-parse main)\" = '$add_remote_before' ] && [ \"\$(git -C repos/g48-add rev-parse HEAD)\" != '$add_remote_before' ]"
"$py" - "$g48" repos/g48-add <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
repo = root / sys.argv[2]
section = ""
owned = []
for line in (root / ".ai-backbone" / "manifest.txt").read_text(encoding="utf-8").splitlines():
    line = line.strip()
    if line.startswith("[") and line.endswith("]"):
        section = line
    elif line and not line.startswith("#") and section == "[project]":
        owned.append(line.split(" -> ")[-1])
left = [path for path in owned if (repo / path).exists()]
assert not left, f"manifest-owned files left in the repository: {left}"
PY
manifest_test_rc=$?
check "no file owned by the manifest's project section remains in the added repository" "[ '$manifest_test_rc' -eq 0 ]"
"$py" - "$g48" <<'PY'
import importlib.util
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("groups", root / ".ai-backbone" / "groups.py")
groups = importlib.util.module_from_spec(spec)
spec.loader.exec_module(groups)
inventory_path = root / "brain" / "g48-add" / "group-add-inventory.json"
inventory = json.loads(inventory_path.read_text(encoding="utf-8"))
entry = next(item for item in inventory["files"] if item["source"] == "scratch.txt")
inventory["files"] = [entry]
destination = root / entry["destination"]
original = destination.read_bytes()
try:
    destination.write_bytes(original + b"changed")
    try:
        groups.verify_inventory(root, inventory)
    except groups.GroupError as exc:
        assert "checksum differs" in str(exc), exc
    else:
        raise AssertionError("a changed copied file passed inventory verification")
finally:
    destination.write_bytes(original)
PY
checksum_test_rc=$?
check "a changed copied file refuses inventory verification" "[ '$checksum_test_rc' -eq 0 ]"

# A file that disappears after the plan is inventoried stops before the clone.
g48missing="$tmp/g48-missing"
git init -q -b main "$g48missing"
mkdir -p "$g48missing/brain/02-research"
printf 'missing fixture\n' > "$g48missing/brain/02-research/missing.md"
cat > "$g48missing/Justfile" <<'EOF'
test:
	@rm -f brain/02-research/missing.md
EOF
printf 'app\n' > "$g48missing/app.txt"
git -C "$g48missing" add Justfile app.txt
git -C "$g48missing" commit -qm 'feat: missing-file fixture'
git clone -q --bare "$g48missing" "$tmp/g48-missing.git"
git -C "$g48missing" remote add origin "$tmp/g48-missing.git"
git -C "$g48missing" fetch -q origin
check "a deliberately missing file stops group-add and names the file" \
  "says 'source file changed before the copy: brain/02-research/missing.md' env HOME='$tmp/g48-add-home' just group-add '$g48missing' --apply && [ ! -e repos/g48-missing ] && [ -d '$g48missing/.git' ]"

# A project without a remote moves; only that case may start a fresh history.
g48local="$tmp/g48-local"
git init -q -b main "$g48local"
g48local_real=$(cd "$g48local" && pwd -P)
group_add_test_recipe "$g48local"
mkdir -p "$g48local/docs/specs"
printf 'local app\n' > "$g48local/app.txt"
printf 'local spec\n' > "$g48local/docs/specs/001-local.md"
git -C "$g48local" add -A
git -C "$g48local" commit -qm 'feat: local project'
printf 'local scratch\n' > "$g48local/scratch.txt"
mkdir -p "$g48local/docs/adr"
printf 'local-only decision\n' > "$g48local/docs/adr/0001-local.md"
# A registration prek 0.6.1 left in git's config moves with .git into
# repos/<name>/, which keeps no prek config, and there it would refuse the strip
# commit (issue #15). This one refuses the way prek did.
git -C "$g48local" config hook.prek-managed-pre-commit.event pre-commit
git -C "$g48local" config hook.prek-managed-pre-commit.command 'echo "error: No prek configuration found"; exit 1'
git -C "$g48local" config --add prek.managedhook pre-commit
local_apply_rc=0
HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-local-test.log" just group-add "$g48local" --apply > "$tmp/g48-local-apply.out" 2>&1 || local_apply_rc=$?
check "group-add apply moves a project with no remote and tests its new location" \
  "[ \$local_apply_rc -eq 0 ] && [ ! -e '$g48local' ] && [ -f repos/g48-local/app.txt ] && [ -f docs/specs/g48-local/001-local.md ] && [ -f repos/g48-local/docs/adr/0001-local.md ] && git -C repos/g48-local ls-files --error-unmatch docs/adr/0001-local.md >/dev/null && [ \"\$(cat '$tmp/g48-local-test.log')\" = \"\$(printf '$g48local_real\\n$g48_real/repos/g48-local')\" ] && grep -qF 'Way back: move $g48_real/repos/g48-local back to $g48local_real' '$tmp/g48-local-apply.out'"
check "a prek registration in a moved project's git config is kept aside, not run in repos/<name>/ (issue #15)" \
  "[ -z \"\$(git -C repos/g48-local config --get-all prek.managedhook)\" ] && ! git -C repos/g48-local config --get-regexp '^hook\\.prek-managed-' >/dev/null"
check "a local move keeps copied scratch files only in the private shell" \
  "[ ! -e repos/g48-local/scratch.txt ] && grep -qx 'local scratch' brain/g48-local/local/scratch.txt && ! git -C repos/g48-local ls-files --error-unmatch scratch.txt >/dev/null 2>&1"

# PR #81: a project already under repos/<name>/ is applied in place: the folder
# stays, the shell files are copied out, nothing is cloned. With and without origin.
for g48in in in-place-local in-place-origin in-place-locked; do
  g48dir="repos/g48-$g48in"
  mkdir -p "$g48dir"
  git init -q -b main "$g48dir"
  group_add_test_recipe "$g48dir"
  mkdir -p "$g48dir/docs/specs"
  printf 'in place app\n' > "$g48dir/app.txt"
  printf 'in place spec\n' > "$g48dir/docs/specs/001-place.md"
  git -C "$g48dir" add -A
  git -C "$g48dir" commit -qm 'feat: in-place project' --no-verify
done
git clone -q --bare repos/g48-in-place-origin "$tmp/g48-in-place.git"
git -C repos/g48-in-place-origin remote add origin "$tmp/g48-in-place.git"
git -C repos/g48-in-place-origin fetch -q origin
git -C repos/g48-in-place-origin branch -q --set-upstream-to=origin/main main
git -C repos/g48-in-place-locked remote add origin "$tmp/g48-in-place-locked-missing.git"
printf '#!/bin/sh\necho "This repository is never pushed." >&2\nexit 1\n' > repos/g48-in-place-locked/.git/hooks/pre-push
chmod +x repos/g48-in-place-locked/.git/hooks/pre-push
for g48in in in-place-local in-place-origin in-place-locked; do
  g48real=$(cd "repos/g48-$g48in" && pwd -P)
  g48head=$(git -C "repos/g48-$g48in" rev-parse HEAD)
  g48rc=0
  HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-$g48in-test.log" just group-add "$g48real" --apply > "$tmp/g48-$g48in.out" 2>&1 || g48rc=$?
  eval "g48rc_${g48in//-/_}=\$g48rc; g48head_${g48in//-/_}=\$g48head"
done
check "group-add apply on a project already under repos/ keeps the folder, copies the shell files and clones nothing" \
  "[ \$g48rc_in_place_local -eq 0 ] && [ -f repos/g48-in-place-local/app.txt ] && [ -f docs/specs/g48-in-place-local/001-place.md ] && [ ! -e repos/g48-in-place-local/g48-in-place-local ] && [ \"\$(git -C repos/g48-in-place-local rev-list --count HEAD)\" = 2 ] && grep -qF 'Way back: the project stayed in' '$tmp/g48-in-place-local.out' && ! grep -qF 'Way back: move ' '$tmp/g48-in-place-local.out'"
check "group-add apply on an in-place project with origin clones nothing and prints a way back that fits" \
  "[ \$g48rc_in_place_origin -eq 0 ] && [ -f repos/g48-in-place-origin/app.txt ] && [ -f docs/specs/g48-in-place-origin/001-place.md ] && [ \"\$(git -C repos/g48-in-place-origin rev-parse HEAD~1)\" = \"\$g48head_in_place_origin\" ] && git -C repos/g48-in-place-origin remote get-url origin >/dev/null && ! grep -qE 'new clone|old project was not moved|back to' '$tmp/g48-in-place-origin.out' && grep -qF 'git -C' '$tmp/g48-in-place-origin.out' && grep -qF 'reset --hard HEAD~1' '$tmp/g48-in-place-origin.out'"
check "group-add apply in place on a never-push project drops its origin like the move does" \
  "[ \$g48rc_in_place_locked -eq 0 ] && [ -f repos/g48-in-place-locked/app.txt ] && ! git -C repos/g48-in-place-locked remote get-url origin >/dev/null 2>&1 && ! repos/g48-in-place-locked/.git/hooks/pre-push >/dev/null 2>&1"

g48fresh="$tmp/g48-fresh"
git init -q -b main "$g48fresh"
group_add_test_recipe "$g48fresh"
printf 'first\n' > "$g48fresh/app.txt"
git -C "$g48fresh" add -A
git -C "$g48fresh" commit -qm 'feat: first history'
printf 'second\n' >> "$g48fresh/app.txt"
git -C "$g48fresh" commit -qam 'feat: second history'
fresh_apply_rc=0
HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-fresh-test.log" just group-add "$g48fresh" --apply --fresh-history > "$tmp/g48-fresh-apply.out" 2>&1 || fresh_apply_rc=$?
check "group-add fresh history has one commit and archives the full earlier history" \
  "[ \$fresh_apply_rc -eq 0 ] && [ \"\$(git -C repos/g48-fresh rev-list --count HEAD)\" = 1 ] && [ \"\$(git --git-dir=brain/g48-fresh/archive/repository-history.git rev-list --count --all)\" = 2 ] && grep -qF 'The full earlier history is in $g48_real/brain/g48-fresh/archive/repository-history.git' '$tmp/g48-fresh-apply.out'"

# A never-push project moves locally even when origin names a remote. The
# nonexistent origins prove that neither the plan nor apply reads or clones them.
g48locked="$tmp/g48-locked"
git init -q -b main "$g48locked"
group_add_test_recipe "$g48locked"
printf 'locked app\n' > "$g48locked/app.txt"
git -C "$g48locked" add -A
git -C "$g48locked" commit -qm 'feat: locked project'
git -C "$g48locked" remote add origin "$tmp/g48-locked-missing.git"
printf '#!/bin/sh\necho "This repository is never pushed." >&2\nexit 1\n' > "$g48locked/.git/hooks/pre-push"
chmod +x "$g48locked/.git/hooks/pre-push"
locked_plan=$(HOME="$tmp/g48-add-home" just group-add "$g48locked" 2>&1)
check "group-add dry run names a pre-push never-push lock and plans no origin" \
  "grep -qF 'repository -> repos/g48-locked/ (move (no origin remote; never-push: pre-push hook))' <<<\"\$locked_plan\" && [ -d '$g48locked' ] && [ -f '$g48locked/.git/hooks/pre-push' ] && git -C '$g48locked' remote get-url origin >/dev/null"
locked_apply_rc=0
HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-locked-test.log" just group-add "$g48locked" --apply --fresh-history > "$tmp/g48-locked-apply.out" 2>&1 || locked_apply_rc=$?
check "group-add moves a hook-locked project without cloning or keeping origin" \
  "[ \$locked_apply_rc -eq 0 ] && [ ! -e '$g48locked' ] && [ -f repos/g48-locked/app.txt ] && [ \"\$(git -C repos/g48-locked rev-list --count HEAD)\" = 1 ] && ! git -C repos/g48-locked remote get-url origin >/dev/null 2>&1 && [ -x repos/g48-locked/.git/hooks/pre-push ] && [ ! -e repos/g48-locked/.git/hooks/pre-push.before-shell ] && ! repos/g48-locked/.git/hooks/pre-push >/dev/null 2>&1"
check "later shell hook installation leaves the never-push lock active" \
  "just _shell-hooks repos/g48-locked && grep -qF 'This repository is never pushed.' repos/g48-locked/.git/hooks/pre-push && [ ! -e repos/g48-locked/.git/hooks/pre-push.before-shell ] && ! repos/g48-locked/.git/hooks/pre-push >/dev/null 2>&1"

g48rules="$tmp/g48-rules"
git init -q -b main "$g48rules"
group_add_test_recipe "$g48rules"
printf 'rules app\n' > "$g48rules/app.txt"
printf '# Project rules\n\nThis repository is never pushed and has no remote.\n' > "$g48rules/AGENTS.md"
git -C "$g48rules" add -A
git -C "$g48rules" commit -qm 'feat: rule-locked project'
git -C "$g48rules" remote add origin "$tmp/g48-rules-missing.git"
rules_plan=$(HOME="$tmp/g48-add-home" just group-add "$g48rules" 2>&1)
check "group-add dry run names repository rules that forbid every push" \
  "grep -qF 'repository -> repos/g48-rules/ (move (no origin remote; never-push: project rules))' <<<\"\$rules_plan\" && [ -d '$g48rules' ]"
rules_apply_rc=0
HOME="$tmp/g48-add-home" GROUP_ADD_TEST_LOG="$tmp/g48-rules-test.log" just group-add "$g48rules" --apply > "$tmp/g48-rules-apply.out" 2>&1 || rules_apply_rc=$?
check "group-add honors a rules-only never-push project and moves its rules to the shell" \
  "[ \$rules_apply_rc -eq 0 ] && [ ! -e '$g48rules' ] && [ -f repos/g48-rules/app.txt ] && ! git -C repos/g48-rules remote get-url origin >/dev/null 2>&1 && grep -qF 'This repository is never pushed and has no remote.' docs/rules/g48-rules.md"

# Finish an older move whose repository still carries the backbone. Its only
# test recipe belongs to its own stack file, not to customized Justfile recipes.
g48repair="$tmp/g48-repair-source"
( cd "$root" && just new-project "$g48repair" en ) >/dev/null 2>&1
mkdir -p "$g48repair/docs/specs" "$g48repair/docs/adr"
printf 'repair app\n' > "$g48repair/app.txt"
printf 'repair spec\n' > "$g48repair/docs/specs/001-repair.md"
printf 'repair decision\n' > "$g48repair/docs/adr/0001-repair.md"
mkdir -p "$g48repair/.archive"
printf 'retired project material\n' > "$g48repair/.archive/retired.txt"
printf 'project audit lenses\n' > "$g48repair/docs/audit-lenses.md"
printf '[[unwatched]]\nname = "project-tool"\n' > "$g48repair/docs/upstream.toml"
printf 'project-map/\n' > "$g48repair/.graphifyignore"
cat > "$g48repair/stack.just" <<'EOF'
test:
	@test -f docs/adr/0001-repair.md
	@pwd >> "$GROUP_STRIP_TEST_LOG"
EOF
git -C "$g48repair" add -A
git -C "$g48repair" commit -qm 'feat: repair fixture'
git clone -q --bare "$g48repair" "$tmp/g48-repair.git"
git clone -q "$tmp/g48-repair.git" repos/g48-repair
mkdir -p docs/specs/g48-repair docs/adr/g48-repair docs/rules
cp repos/g48-repair/docs/specs/001-repair.md docs/specs/g48-repair/001-repair.md
cp repos/g48-repair/docs/adr/0001-repair.md docs/adr/g48-repair/0001-repair.md
cp repos/g48-repair/AGENTS.md docs/rules/g48-repair.md
cat >> .ai-backbone/project.toml <<EOF

[repos.g48-repair]
kind = "own"
visibility = "private"
remote = "$tmp/g48-repair.git"
EOF
just _group-init
repair_before=$(git -C repos/g48-repair rev-parse HEAD)
repair_remote_before=$(git --git-dir="$tmp/g48-repair.git" rev-parse main)
mkdir -p brain/g48-repair/from-repo/.archive
printf 'a different preserved file\n' > brain/g48-repair/from-repo/.archive/retired.txt
check "group-strip refuses to overwrite a different preservation copy and names the file" \
  "says 'preservation failed for: .archive/retired.txt' env GROUP_STRIP_TEST_LOG='$tmp/g48-repair-test.log' just group-strip g48-repair && [ -f repos/g48-repair/.archive/retired.txt ] && [ -f repos/g48-repair/docs/audit-lenses.md ] && [ \"\$(git -C repos/g48-repair rev-parse HEAD)\" = '$repair_before' ]"
rm -f brain/g48-repair/from-repo/.archive/retired.txt
printf 'dirty\n' >> repos/g48-repair/app.txt
check "group-strip refuses a tracked change before tests or deletion" \
  "says 'work not saved yet' just group-strip g48-repair && [ \"\$(git -C repos/g48-repair rev-parse HEAD)\" = '$repair_before' ] && [ -d repos/g48-repair/.ai-backbone ]"
git -C repos/g48-repair checkout -- app.txt
printf 'untracked\n' > repos/g48-repair/local.txt
check "group-strip refuses an untracked file before tests or deletion" \
  "says 'work not saved yet' just group-strip g48-repair && [ -f repos/g48-repair/local.txt ] && [ -d repos/g48-repair/.ai-backbone ]"
rm -f repos/g48-repair/local.txt
repair_rc=0
GROUP_STRIP_TEST_LOG="$tmp/g48-repair-test.log" just group-strip g48-repair > "$tmp/g48-repair.out" 2>&1 || repair_rc=$?
check "group-strip finishes an existing move with the same ordinary commit" \
  "[ \$repair_rc -eq 0 ] && [ \"\$(git -C repos/g48-repair log -1 --format=%s)\" = 'chore: move the backbone and private notes to the workspace shell' ] && [ ! -e repos/g48-repair/.ai-backbone ] && [ ! -e repos/g48-repair/docs/specs ] && [ -f repos/g48-repair/docs/adr/0001-repair.md ] && [ ! -e repos/g48-repair/AGENTS.md ] && [ -f repos/g48-repair/app.txt ] && [ -f repos/g48-repair/LICENSE ]"
check "group-strip preserves every project-owned removal byte for byte under from-repo" \
  "cmp -s '$g48repair/.archive/retired.txt' brain/g48-repair/from-repo/.archive/retired.txt && cmp -s '$g48repair/docs/audit-lenses.md' brain/g48-repair/from-repo/docs/audit-lenses.md && cmp -s '$g48repair/docs/upstream.toml' brain/g48-repair/from-repo/docs/upstream.toml && cmp -s '$g48repair/.graphifyignore' brain/g48-repair/from-repo/.graphifyignore && tail -n 1 '$tmp/g48-repair.out' | grep -qE '^Strip report: removed [0-9]+, backbone-owned [0-9]+, in the shell [0-9]+, copied to from-repo [0-9]+, left in the repo [0-9]+\$'"
check "group-strip keeps stack recipes and tests before and after" \
  "grep -q \"import? 'stack.just'\" repos/g48-repair/Justfile && ! grep -q '.ai-backbone/core.just' repos/g48-repair/Justfile && [ \"\$(cat '$tmp/g48-repair-test.log')\" = \"\$(printf '$g48_real/repos/g48-repair\\n$g48_real/repos/g48-repair\\n$g48_real/repos/g48-repair')\" ] || { cat repos/g48-repair/Justfile '$tmp/g48-repair.out' '$tmp/g48-repair-test.log'; false; }"
check "the shell runs a stripped repository's own stack tests" \
  "GROUP_STRIP_TEST_LOG='$tmp/g48-repair-test.log' just test g48-repair && [ \"\$(wc -l < '$tmp/g48-repair-test.log' | tr -d ' ')\" = 4 ]"
check "group-strip never pushes its local commit" \
  "[ \"\$(git --git-dir='$tmp/g48-repair.git' rev-parse main)\" = '$repair_remote_before' ] && [ \"\$(git -C repos/g48-repair rev-parse HEAD)\" != '$repair_remote_before' ]"
cd "$root" || exit 1

( cd "$root" && just new-project "$tmp/g48-empty" en ) >/dev/null 2>&1
g48empty="$tmp/g48-empty"
cd "$g48empty" || exit 1
cp "$root/.ai-backbone/examples/stack-rust.just" stack.just
printf 'layout = "group"\n' > .ai-backbone/project.toml
g48first="$tmp/g48-first"
( cd "$root" && just new-project "$g48first" en ) >/dev/null 2>&1
printf 'first project\n' > "$g48first/app.txt"
git -C "$g48first" add -A
git -C "$g48first" commit -qm 'feat: first project fixture'
empty_dry_run=$(just group-add "$g48first" 2>&1)
check "group-add dry run accepts a group with no repository tables" \
  "grep -qF 'repository -> repos/g48-first/ (move (no origin remote))' <<<\"\$empty_dry_run\" && [ ! -e repos/g48-first ] && ! grep -q '^\[repos\.' .ai-backbone/project.toml"
check "project commands still refuse clearly in an empty group" \
  "says 'a group needs at least one \[repos.<name>\] table' just test"
empty_session_rc=0
empty_session=$(just session-start 2>&1) || empty_session_rc=$?
check "session start explains how to add the first project without refusing" \
  "[ \$empty_session_rc -eq 0 ] && grep -qF 'no projects yet; add one with: just group-add <path-to-project>' <<<\"\$empty_session\""
empty_apply_rc=0
just group-add "$g48first" --apply > "$tmp/g48-empty-apply.out" 2>&1 || empty_apply_rc=$?
check "group-add applies a project with no recipes and the shell's test is a no-op" \
  "[ \$empty_apply_rc -eq 0 ] && [ -f repos/g48-first/app.txt ] && [ ! -e '$g48first' ] && grep -qF '[repos.g48-first]' .ai-backbone/project.toml && grep -qF 'Added g48-first to ' '$tmp/g48-empty-apply.out' && ! grep -q '^test:' repos/g48-first/Justfile && just test || { cat '$tmp/g48-empty-apply.out'; false; }"
cd "$root" || exit 1

( cd "$root" && just new-project "$tmp/g48-helpers" en ) >/dev/null 2>&1
g48helpers="$tmp/g48-helpers"
printf 'layout = "group"\n' > "$g48helpers/.ai-backbone/project.toml"
# The moved Rust fixture needs cargo: without it the fixture's own commit is
# refused by the lint hook, group-add then refuses the dirty project, and the
# five checks below fail on a missing [repos.<name>] table, not on what they test.
if ! command -v cargo >/dev/null 2>&1; then
  echo "  skipped: cargo is not on PATH, so the moved Rust project's group-add, test, mac-app and group-repair checks did not run"
else
g48moved="$tmp/g48-moved-rust"
( cd "$root" && just new-project "$g48moved" en ) >/dev/null 2>&1
cp "$root/.ai-backbone/examples/stack-rust.just" "$g48moved/stack.just"
mkdir -p "$g48moved/src"
cat > "$g48moved/Cargo.toml" <<'EOF'
[package]
name = "group-helper-fixture"
version = "0.1.0"
edition = "2021"
EOF
cat > "$g48moved/src/lib.rs" <<'EOF'
pub fn answer() -> u8 {
    42
}

#[test]
fn the_answer() {
    assert_eq!(answer(), 42);
}
EOF
cat >> "$g48moved/Justfile" <<'EOF'

mac-app open="yes":
    $(just _heavy) env $(just _build-wait) printf 'app built\n'
    @test "{{open}}" = no
    @test "$(just _version)" = 0.1.0

_version:
    @grep -m1 '^version' Cargo.toml | cut -d'"' -f2
EOF
printf '\ntarget/\n' >> "$g48moved/.gitignore"
(cd "$g48moved" && cargo generate-lockfile --offline)
git -C "$g48moved" add -A
git -C "$g48moved" commit -qm 'test: Rust project with core helper calls'
helper_apply_rc=0
(cd "$g48helpers" && just group-add "$g48moved" --apply) > "$tmp/g48-helper-apply.out" 2>&1 || helper_apply_rc=$?
check "group-add leaves a moved Rust repository's direct tests runnable without backbone files" \
  "[ \$helper_apply_rc -eq 0 ] && [ ! -e '$g48helpers/repos/g48-moved-rust/.ai-backbone' ] && grep -qF 'just --justfile ../../Justfile --working-directory ../.. _heavy' '$g48helpers/repos/g48-moved-rust/stack.just' && (cd '$g48helpers/repos/g48-moved-rust' && just test) || { cat '$tmp/g48-helper-apply.out' '$g48helpers/repos/g48-moved-rust/Justfile' '$g48helpers/repos/g48-moved-rust/stack.just'; false; }"
check "a group shell with no stack routes test to the named repository" \
  "(cd '$g48helpers' && just test g48-moved-rust)"
check "a moved project's own mac-app recipe keeps core helpers and its local version helper" \
  "(cd '$g48helpers/repos/g48-moved-rust' && just mac-app no)"
perl -pi -e 's/just --justfile \.\.\/\.\.\/Justfile --working-directory \.\.\/\.\. /just /g' \
  "$g48helpers/repos/g48-moved-rust/Justfile" "$g48helpers/repos/g48-moved-rust/stack.just"
git -C "$g48helpers/repos/g48-moved-rust" add Justfile stack.just
git -C "$g48helpers/repos/g48-moved-rust" commit -qm 'test: previously stripped helper calls'
# group-add left the public profile unsaved (spec 052); repair refuses unsaved work.
git -C "$g48helpers/repos/g48-moved-rust" clean -fdq
repair_before=$(git -C "$g48helpers/repos/g48-moved-rust" rev-parse HEAD)
repair_rc=0
(cd "$g48helpers" && just group-repair g48-moved-rust) > "$tmp/g48-helper-repair.out" 2>&1 || repair_rc=$?
check "group-repair rewrites an already moved repository and makes one local commit" \
  "[ \$repair_rc -eq 0 ] && [ \"\$(git -C '$g48helpers/repos/g48-moved-rust' log -1 --format=%s)\" = 'fix: restore backbone helper calls after the group move' ] && [ \"\$(git -C '$g48helpers/repos/g48-moved-rust' rev-parse HEAD^)\" = '$repair_before' ] && (cd '$g48helpers/repos/g48-moved-rust' && just test) || { cat '$tmp/g48-helper-repair.out'; false; }"
cp "$g48helpers/repos/g48-moved-rust/Justfile" "$tmp/g48-helper-Justfile"
cp "$g48helpers/repos/g48-moved-rust/stack.just" "$tmp/g48-helper-stack.just"
repair_before=$(git -C "$g48helpers/repos/g48-moved-rust" rev-parse HEAD)
check "group-repair is idempotent and leaves the commit and both files unchanged" \
  "(cd '$g48helpers' && just group-repair g48-moved-rust) && [ \"\$(git -C '$g48helpers/repos/g48-moved-rust' rev-parse HEAD)\" = '$repair_before' ] && cmp -s '$tmp/g48-helper-Justfile' '$g48helpers/repos/g48-moved-rust/Justfile' && cmp -s '$tmp/g48-helper-stack.just' '$g48helpers/repos/g48-moved-rust/stack.just'"
fi
cd "$root" || exit 1

# repo-check (spec 048): a group of fixture repositories, one ready to be public,
# one with every kind of backbone trace and a home path, and one with only
# warnings. A stand-in gitleaks keeps the check offline and deterministic.
( cd "$root" && just new-project "$tmp/rc48" en ) >/dev/null 2>&1
rc48="$tmp/rc48"; cd "$rc48" || exit 1
mkdir -p repos/ready repos/broken repos/warned repos/skipped "$tmp/rc48-bin"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"

[repos.ready]
kind = "own"
visibility = "public"
remote = "../ready.git"

[repos.broken]
kind = "own"
visibility = "public"
remote = "../broken.git"

[repos.warned]
kind = "own"
visibility = "public"
remote = "../warned.git"

[repos.skipped]
kind = "own"
visibility = "public"
remote = "../skipped.git"
public_check = false
EOF
std_files() {
  local dir=$1
  printf '# %s\n\n## Build and test\n\nRun the tests.\n' "$dir" > "$dir/README.md"
  printf 'MIT\n' > "$dir/LICENSE"
  printf '# Contributing\n\nSend a pull request.\n' > "$dir/CONTRIBUTING.md"
  printf '# Security\n\nReport quietly.\n' > "$dir/SECURITY.md"
  printf '# Changelog\n\n## 1.0.0\n' > "$dir/CHANGELOG.md"
  printf 'build/\n' > "$dir/.gitignore"
  printf 'Code of conduct\n' > "$dir/CODE_OF_CONDUCT.md"
  printf 'code\n' > "$dir/app.txt"
  profile_files "$dir"
}
# The public profile (spec 052): its own AGENTS.md naming the fast and the full
# command in the table the public template writes, CI running both, the pointer
# files, the AI-assisted section, the GitHub templates, one skill and the map.
profile_files() {
  local dir=$1
  mkdir -p "$dir/.github/ISSUE_TEMPLATE" "$dir/.github/workflows" "$dir/docs" "$dir/skills/add-component"
  cat > "$dir/AGENTS.md" <<'EOF'
# Fixture

Rules for every coding agent and every person who works here.

## Commands

| What | Command |
|---|---|
| Fast tests, while you work | `cargo test --lib` |
| The full gate, before every pull request | `cargo xtask check` |
EOF
  printf '@AGENTS.md\n' > "$dir/CLAUDE.md"
  printf '@AGENTS.md\n' > "$dir/GEMINI.md"
  printf '# Contributing\n\nRead AGENTS.md first.\n\n## AI-assisted contributions\n\n- The person who opens the pull request is responsible for every line in it.\n' > "$dir/CONTRIBUTING.md"
  printf '## What\n\n## AI disclosure\n' > "$dir/.github/pull_request_template.md"
  printf -- '---\nname: Bug\n---\n' > "$dir/.github/ISSUE_TEMPLATE/bug.md"
  printf -- '---\nname: Idea\n---\n' > "$dir/.github/ISSUE_TEMPLATE/idea.md"
  printf 'name: ci\non: [push, pull_request]\njobs:\n  check:\n    runs-on: ubuntu-latest\n    steps:\n      - run: cargo test --lib\n      - run: cargo xtask check\n' > "$dir/.github/workflows/ci.yml"
  printf '# Architecture\n' > "$dir/docs/ARCHITECTURE.md"
  printf -- '---\nname: add-component\ndescription: >\n  How to add a component.\n---\n\nSteps.\n' > "$dir/skills/add-component/SKILL.md"
}
std_files repos/ready
std_files repos/warned
rm -f repos/warned/CODE_OF_CONDUCT.md
printf '# Warned\n\nNothing to run yet.\n' > repos/warned/README.md
std_files repos/broken
rm -f repos/broken/SECURITY.md repos/broken/CHANGELOG.md repos/broken/.gitignore
printf '# Broken\n\nNothing to run yet.\n' > repos/broken/README.md
mkdir -p repos/broken/.ai-backbone repos/broken/.github
printf 'trace\n' > repos/broken/.ai-backbone/notes.txt
cat > repos/broken/.github/copilot-instructions.md <<'EOF'
# GENERATED FILE — never edit
# Run just sync-rules to refresh the copies.
EOF
printf '# Rules\n\nStart with just session-start.\n' > repos/broken/AGENTS.md
printf 'see AGENTS.md\n' > repos/broken/CLAUDE.md
printf 'a path: /Users/fixtureuser/project and ~/Desktop/notes\n' > repos/broken/where.txt
for name in ready broken warned; do
  git -C "repos/$name" init -q -b main
  git -C "repos/$name" add -A
  git -C "repos/$name" commit -qm "feat: $name fixture"
done
cat > "$tmp/rc48-bin/gitleaks" <<'EOF'
#!/bin/sh
[ "${1:-}" = dir ] || exit 0
exit "${FAKE_GITLEAKS_RC:-0}"
EOF
chmod +x "$tmp/rc48-bin/gitleaks"
rc48_path="$tmp/rc48-bin:$PATH"
env PATH="$rc48_path" just repo-check ready > "$tmp/rc48-ready.out" 2>&1; rc48_rc=$?
check "repo-check passes a public-ready repository with PASS lines and a summary" \
  "[ \$rc48_rc -eq 0 ] && grep -q 'PASS standard files' '$tmp/rc48-ready.out' && grep -q 'PASS no backbone trace' '$tmp/rc48-ready.out' && grep -q 'PASS no absolute home paths in tracked files' '$tmp/rc48-ready.out' && grep -q 'PASS gitleaks finds nothing in the working tree' '$tmp/rc48-ready.out' && grep -q 'RESULT PASS' '$tmp/rc48-ready.out' && grep -q '^Summary: 1 checked, 1 passed, 0 failed\\.' '$tmp/rc48-ready.out'"
check "repo-check accepts an own AGENTS.md and a CLAUDE.md that is only @AGENTS.md" \
  "! grep -qE 'FAIL no backbone trace.*AGENTS\\.md|FAIL no backbone trace.*CLAUDE\\.md' '$tmp/rc48-ready.out'"
env PATH="$rc48_path" just repo-check warned > "$tmp/rc48-warned.out" 2>&1; rc48_rc=$?
check "warnings do not fail a repository, and name the missing code of conduct and build/test section" \
  "[ \$rc48_rc -eq 0 ] && grep -q 'WARN CODE_OF_CONDUCT.md is missing' '$tmp/rc48-warned.out' && grep -q 'WARN README has no build or test section' '$tmp/rc48-warned.out' && grep -q 'RESULT PASS' '$tmp/rc48-warned.out'"
env PATH="$rc48_path" just repo-check broken > "$tmp/rc48-broken.out" 2>&1; rc48_rc=$?
check "repo-check fails a repository with missing standard files, backbone traces and a home path" \
  "[ \$rc48_rc -eq 1 ] && grep -q 'FAIL standard files: missing SECURITY.md' '$tmp/rc48-broken.out' && grep -q 'FAIL no backbone trace: .ai-backbone/' '$tmp/rc48-broken.out' && grep -q 'AGENTS.md' '$tmp/rc48-broken.out' && grep -q 'copilot-instructions.md (generated agent rules)' '$tmp/rc48-broken.out' && grep -q 'CLAUDE.md (not only @AGENTS.md)' '$tmp/rc48-broken.out' && grep -q 'FAIL no absolute home paths in tracked files: where.txt' '$tmp/rc48-broken.out' && grep -q 'RESULT FAIL' '$tmp/rc48-broken.out' && grep -q '^Summary: 1 checked, 0 passed, 1 failed\\.' '$tmp/rc48-broken.out'"
env PATH="$rc48_path" FAKE_GITLEAKS_RC=1 just repo-check ready > "$tmp/rc48-leak.out" 2>&1; rc48_rc=$?
check "a gitleaks finding fails the repository and the check exits 1" \
  "[ \$rc48_rc -eq 1 ] && grep -q 'FAIL gitleaks finds nothing in the working tree' '$tmp/rc48-leak.out' && grep -q 'RESULT FAIL' '$tmp/rc48-leak.out' && grep -q '^Summary: 1 checked, 0 passed, 1 failed\\.' '$tmp/rc48-leak.out'"
env PATH="$rc48_path" just repo-check skipped > "$tmp/rc48-skipped.out" 2>&1; rc48_rc=$?
check "a repository with public_check = false is skipped and exits 0" \
  "[ \$rc48_rc -eq 0 ] && grep -q '^skipped: SKIP (public_check = false)' '$tmp/rc48-skipped.out' && grep -q '^Summary: 0 checked, 0 passed, 0 failed, 1 skipped\\.' '$tmp/rc48-skipped.out'"
env PATH="$rc48_path" just repo-check > "$tmp/rc48-all.out" 2>&1; rc48_rc=$?
check "with no name repo-check checks every repos/* entry, skips the exempt one and fails on the broken one" \
  "[ \$rc48_rc -eq 1 ] && grep -q '^ready (' '$tmp/rc48-all.out' && grep -q '^broken (' '$tmp/rc48-all.out' && grep -q '^warned (' '$tmp/rc48-all.out' && grep -q '^skipped: SKIP' '$tmp/rc48-all.out' && grep -q '^Summary: 3 checked, 2 passed, 1 failed, 1 skipped\\.' '$tmp/rc48-all.out'"
cp .ai-backbone/project.toml "$tmp/rc48-project.toml"
printf 'layout = "forks"\n' > .ai-backbone/project.toml
env PATH="$rc48_path" just repo-check > "$tmp/rc48-forks.out" 2>&1; rc48_rc=$?
check "a forks shell is exempt from the public repository check" \
  "[ \$rc48_rc -eq 0 ] && grep -q 'SKIP: layout = \"forks\" repositories are exempt' '$tmp/rc48-forks.out'"
{ printf 'public_check = false\n'; cat "$tmp/rc48-project.toml"; } > .ai-backbone/project.toml
env PATH="$rc48_path" just repo-check ready > "$tmp/rc48-shell-skip.out" 2>&1; rc48_rc=$?
check "public_check = false in the shell's project.toml exempts every repository" \
  "[ \$rc48_rc -eq 0 ] && grep -q 'SKIP: public_check = false exempts this shell' '$tmp/rc48-shell-skip.out'"
cp "$tmp/rc48-project.toml" .ai-backbone/project.toml
check "a complete public profile passes in a group, one PASS line per rule (spec 052)" \
  "grep -q 'PASS profile files' '$tmp/rc48-ready.out' && grep -q 'PASS CLAUDE.md is the one line @AGENTS.md' '$tmp/rc48-ready.out' && grep -q 'PASS GEMINI.md is the one line @AGENTS.md' '$tmp/rc48-ready.out' && grep -q 'PASS AGENTS.md names a fast test command' '$tmp/rc48-ready.out' && grep -q 'PASS CI runs the full gate command cargo xtask check' '$tmp/rc48-ready.out' && grep -q 'PASS skills/add-component/SKILL.md has name add-component and a description' '$tmp/rc48-ready.out' && grep -q 'PASS CONTRIBUTING.md has the AI-assisted contributions section' '$tmp/rc48-ready.out' && ! grep -q 'WARN ARCHITECTURE' '$tmp/rc48-ready.out'"

# repo-check in a layout = "shell" project (spec 052, task 3): the same checks
# on repo/. Each rule of the acceptance box is broken alone and fails with its
# own line; the two warnings leave the result a pass.
cp -R repos/ready repo
printf 'layout = "shell"\n' > .ai-backbone/project.toml
rc52() { env PATH="$rc48_path" just repo-check > "$tmp/rc52.out" 2>&1; rc52_rc=$?; rc52_fails=$(grep -c '^  FAIL' "$tmp/rc52.out"); }
rc52_restore() { rm -rf repo; cp -R repos/ready repo; }
rc52
check "a complete public profile passes in a shell's repo/" \
  "[ \$rc52_rc -eq 0 ] && grep -q '^repo (' '$tmp/rc52.out' && grep -q 'PASS profile files' '$tmp/rc52.out' && grep -q 'PASS CI runs the fast test command cargo test --lib' '$tmp/rc52.out' && grep -q 'RESULT PASS' '$tmp/rc52.out' && grep -q '^Summary: 1 checked, 1 passed, 0 failed\\.' '$tmp/rc52.out'"
check "a shell has one public repository, so repo-check takes no name there" \
  "! env PATH='$rc48_path' just repo-check ready >/dev/null 2>&1 && says 'a shell has one public repository, repo/' env PATH='$rc48_path' just repo-check ready"
printf '# Contributing\n\nSend a pull request.\n' > repo/CONTRIBUTING.md; rc52
check "a CONTRIBUTING.md without the AI-assisted section fails with its own line" \
  "[ \$rc52_rc -eq 1 ] && [ \$rc52_fails -eq 1 ] && grep -q \"FAIL CONTRIBUTING.md has the AI-assisted contributions section: no '## AI-assisted contributions' heading\" '$tmp/rc52.out' && grep -q '^Summary: 1 checked, 0 passed, 1 failed\\.' '$tmp/rc52.out'"
rc52_restore; printf '@AGENTS.md\nAlso read the wiki.\n' > repo/CLAUDE.md; rc52
check "a CLAUDE.md with more than the pointer line fails with its own line" \
  "[ \$rc52_rc -eq 1 ] && grep -q 'FAIL CLAUDE.md is the one line @AGENTS.md: it holds more than the pointer line' '$tmp/rc52.out'"
rc52_restore; printf 'See AGENTS.md\n' > repo/GEMINI.md; rc52
check "and so does a GEMINI.md that is not the pointer line" \
  "[ \$rc52_rc -eq 1 ] && [ \$rc52_fails -eq 1 ] && grep -q 'FAIL GEMINI.md is the one line @AGENTS.md' '$tmp/rc52.out'"
rc52_restore; mkdir -p repo/skills/cut-release; printf -- '---\nname: release\ndescription: How to cut a release.\n---\n' > repo/skills/cut-release/SKILL.md; rc52
check "a skill whose name differs from its folder fails with its own line" \
  "[ \$rc52_rc -eq 1 ] && [ \$rc52_fails -eq 1 ] && grep -q \"FAIL skills/cut-release/SKILL.md has name cut-release and a description: name is 'release', not the folder name 'cut-release'\" '$tmp/rc52.out' && grep -q 'PASS skills/add-component/SKILL.md' '$tmp/rc52.out'"
rc52_restore; printf -- '---\nname: add-component\ndescription:\n---\n' > repo/skills/add-component/SKILL.md; rc52
check "a skill with an empty description fails" \
  "[ \$rc52_rc -eq 1 ] && grep -q 'FAIL skills/add-component/SKILL.md has name add-component and a description: description is empty' '$tmp/rc52.out'"
rc52_restore; printf 'name: ci\non: [push]\njobs:\n  check:\n    runs-on: ubuntu-latest\n    steps:\n      - run: cargo test --lib\n' > repo/.github/workflows/ci.yml; rc52
check "CI that does not run the gate command AGENTS.md names fails with its own line" \
  "[ \$rc52_rc -eq 1 ] && [ \$rc52_fails -eq 1 ] && grep -q 'FAIL CI runs the full gate command cargo xtask check: no workflow in .github/workflows/ runs it' '$tmp/rc52.out' && grep -q 'PASS CI runs the fast test command cargo test --lib' '$tmp/rc52.out'"
rc52_restore; printf '# Fixture\n\n| What | Command |\n|---|---|\n| Fast tests | `{{fast}}` |\n' > repo/AGENTS.md; rc52
check "an AGENTS.md with no gate row, or a command still a hole, fails" \
  "[ \$rc52_rc -eq 1 ] && grep -q 'FAIL AGENTS.md names a fast test command: {{fast}} is still a hole to fill' '$tmp/rc52.out' && grep -q \"FAIL AGENTS.md names a full gate command: no table row whose first cell says 'gate'\" '$tmp/rc52.out'"
rc52_restore; rm -f repo/GEMINI.md repo/.github/ISSUE_TEMPLATE/idea.md; rc52
check "a missing profile file fails and is named" \
  "[ \$rc52_rc -eq 1 ] && [ \$rc52_fails -eq 1 ] && grep -q 'FAIL profile files: missing GEMINI.md, missing .github/ISSUE_TEMPLATE/ (idea template)' '$tmp/rc52.out'"
rc52_restore; rm -f repo/docs/ARCHITECTURE.md; for i in $(seq 1 150); do printf -- '- line %s\n' "$i"; done >> repo/AGENTS.md; rc52
check "no ARCHITECTURE.md and an AGENTS.md over 150 lines warn and do not fail" \
  "[ \$rc52_rc -eq 0 ] && [ \$rc52_fails -eq 0 ] && grep -q 'WARN ARCHITECTURE.md is missing (neither at the root nor in docs/)' '$tmp/rc52.out' && grep -q 'WARN AGENTS.md is 160 lines, over 150' '$tmp/rc52.out' && grep -q 'RESULT PASS' '$tmp/rc52.out'"
printf 'layout = "forks"\n' > .ai-backbone/project.toml; printf 'See AGENTS.md\n' > repo/CLAUDE.md; rc52
check "a forks shell is not checked, whatever its repositories hold" \
  "[ \$rc52_rc -eq 0 ] && grep -q 'SKIP: layout = \"forks\" repositories are exempt' '$tmp/rc52.out' && ! grep -q 'profile files' '$tmp/rc52.out'"
rm -rf repo
cp "$tmp/rc48-project.toml" .ai-backbone/project.toml
cd "$root" || exit 1

# Group repositories get the shell's hooks (spec 048): every save meets the
# publish scan, gitleaks on the staged files and the commit-message check, and
# a repository that kept its own .pre-commit-config.yaml runs it too. The
# stubs live in the repository's .git, which is nobody's history; group-add,
# group-strip, group-repair, hooks-install and every group save keep them in
# place. A stand-in gitleaks keeps the tests offline and records its arguments.
cd "$fs47" || exit 1
check "a forks shell's repositories carry the group hooks too" \
  "grep -qF '_group-repo-hook pre-commit' repos/example/.git/hooks/pre-commit && grep -qF '_group-repo-hook pre-commit' repos/sample/.git/hooks/pre-commit"
cd "$g48" || exit 1
check "a group-add move leaves the shell's hooks in the new repository" \
  "grep -qF '_group-repo-hook pre-commit' repos/g48-add/.git/hooks/pre-commit && grep -qF '_group-repo-hook commit-msg' repos/g48-add/.git/hooks/commit-msg"
check "a group-strip move leaves the shell's hooks in an older repository too" \
  "[ -x repos/g48-repair/.git/hooks/pre-commit ] && grep -qF '_group-repo-hook' repos/g48-repair/.git/hooks/pre-commit"
check "a never-push repository keeps its push lock beside the new hooks" \
  "grep -qF 'This repository is never pushed.' repos/g48-locked/.git/hooks/pre-push && grep -qF '_group-repo-hook pre-commit' repos/g48-locked/.git/hooks/pre-commit && [ ! -e repos/g48-locked/.git/hooks/pre-push.before-shell ]"
gh48="$tmp/gh48"
( cd "$root" && just new-project "$gh48" en ) >/dev/null 2>&1
cd "$gh48" || exit 1
mkdir -p repos/plain repos/configured "$tmp/gh48-bin"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"

[repos.plain]
kind = "own"
visibility = "private"
remote = ""

[repos.configured]
kind = "own"
visibility = "private"
remote = ""
EOF
for name in plain configured; do
  printf '%s app\n' "$name" > "repos/$name/app.txt"
  git -C "repos/$name" init -q -b main
  git -C "repos/$name" add -A
  git -C "repos/$name" commit -qm "feat: $name fixture"
done
cat > "$tmp/gh48-bin/gitleaks" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_GITLEAKS_LOG"
if [ -e "$FAKE_GITLEAKS_REFUSE" ]; then
  echo "simulated leak"
  exit 1
fi
exit 0
EOF
chmod +x "$tmp/gh48-bin/gitleaks"
gh48_path="$tmp/gh48-bin:$PATH"
check "hooks-install with a name puts the shell's hook stubs in that repository" \
  "just hooks-install plain && [ -x repos/plain/.git/hooks/pre-commit ] && [ -x repos/plain/.git/hooks/commit-msg ] && grep -qF '_group-repo-hook pre-commit' repos/plain/.git/hooks/pre-commit && grep -qF '_group-repo-hook commit-msg' repos/plain/.git/hooks/commit-msg && [ ! -e repos/plain/.git/hooks/pre-commit.before-shell ]"
check "hooks-install with a name refuses a project the group does not hold" \
  "says 'unknown project' just hooks-install ghost"

# Spec 049: every repository's code map follows its commits. A fake graphify
# records its arguments and writes the graph; the post-commit stub, the
# foreground refresh and update-map in the shell all reach it.
mkdir -p "$tmp/m49-bin"
cat > "$tmp/m49-bin/graphify" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$M49_LOG"
mkdir -p graphify-out
printf '{}\n' > graphify-out/graph.json
EOF
chmod +x "$tmp/m49-bin/graphify"
m49_log="$tmp/m49.log"; : > "$m49_log"
check "a group repository gets a post-commit stub that refreshes its code map in the background" \
  "[ -x repos/plain/.git/hooks/post-commit ] && grep -qF '_map-refresh' repos/plain/.git/hooks/post-commit && grep -qF 'nohup' repos/plain/.git/hooks/post-commit && grep -qF 'ai-backbone spec 049' repos/plain/.git/hooks/post-commit"
check "a repository's map refresh draws code only, without clustering, and records the commit it was drawn at" \
  "env -u AI_BACKBONE_NO_MAP PATH='$tmp/m49-bin':\"\$PATH\" M49_LOG='$m49_log' just _map-refresh \"\$PWD/repos/plain\" wait && [ -f repos/plain/graphify-out/graph.json ] && [ \"\$(cat repos/plain/graphify-out/.head)\" = \"\$(git -C repos/plain rev-parse HEAD)\" ] && grep -qx 'extract . --code-only --no-cluster' '$m49_log' && [ ! -d repos/plain/graphify-out/.refresh.lock ]"
check "the map stays out of the repository's commits through .git/info/exclude, not its .gitignore" \
  "grep -qx '/graphify-out/' repos/plain/.git/info/exclude && [ -z \"\$(git -C repos/plain status --porcelain)\" ] && ! grep -qs 'graphify-out' repos/plain/.gitignore"
mkdir -p repos/plain/graphify-out/.refresh.lock
check "a refresh asked for while another runs leaves one more pass to it and starts no second one" \
  ": > '$m49_log' && env -u AI_BACKBONE_NO_MAP PATH='$tmp/m49-bin':\"\$PATH\" M49_LOG='$m49_log' just _map-refresh \"\$PWD/repos/plain\" && [ -f repos/plain/graphify-out/.refresh.again ] && [ ! -s '$m49_log' ]"
rmdir repos/plain/graphify-out/.refresh.lock; rm -f repos/plain/graphify-out/.refresh.again
check "update-map in a group shell maps every repository under repos/" \
  "env -u AI_BACKBONE_NO_MAP PATH='$tmp/m49-bin':\"\$PATH\" M49_LOG='$m49_log' just update-map > '$tmp/m49-map.out' 2>&1 && grep -q 'repository map(s) refreshed' '$tmp/m49-map.out' && grep -q 'mapped repos/plain' '$tmp/m49-map.out' && [ ! -e graphify-out ]"
check "AI_BACKBONE_NO_MAP=1 turns the refresh off" \
  ": > '$m49_log' && env AI_BACKBONE_NO_MAP=1 PATH='$tmp/m49-bin':\"\$PATH\" M49_LOG='$m49_log' just _map-refresh \"\$PWD/repos/plain\" wait && [ ! -s '$m49_log' ]"
check "a refresh never fails when graphify is missing" \
  "env -u AI_BACKBONE_NO_MAP PATH='/usr/bin:/bin:$(dirname "$(command -v just)")' just _map-refresh \"\$PWD/repos/plain\" wait"
: > "$tmp/gh48-gitleaks.log"
printf 'more\n' >> repos/plain/app.txt
git -C repos/plain add app.txt
check "a save in a group repository runs gitleaks protect --staged and commits" \
  "env FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' PATH='$gh48_path' git -C repos/plain commit -qm 'feat: more app' && grep -qF 'protect --staged' '$tmp/gh48-gitleaks.log' && [ \"\$(git -C repos/plain log -1 --format=%s)\" = 'feat: more app' ]"
printf 'again\n' >> repos/plain/app.txt
git -C repos/plain add app.txt
# On Windows prek builds gitleaks under %LOCALAPPDATA%\prek, not ~/.cache/prek.
mkdir -p "$tmp/gh48-lad/prek/hooks/golang-x/bin" "$tmp/gh48-nohome"; cp "$tmp/gh48-bin/gitleaks" "$tmp/gh48-lad/prek/hooks/golang-x/bin/"
if ! command -v gitleaks >/dev/null 2>&1; then
check "the group hook finds the gitleaks prek built under LOCALAPPDATA, as on Windows" \
  ": > '$tmp/gh48-gitleaks.log' && env -u PREK_HOME HOME='$tmp/gh48-nohome' LOCALAPPDATA='$tmp/gh48-lad' FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' just _group-repo-hook pre-commit \"\$PWD/repos/plain\" && grep -qF 'protect --staged' '$tmp/gh48-gitleaks.log'"
fi
check "a group repository refuses a commit message without its kind" \
  "out=\$(env FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' PATH='$gh48_path' git -C repos/plain commit -qm 'no kind here' 2>&1); rc=\$?; [ \$rc -ne 0 ] && grep -q 'Start the commit message with its kind' <<<\"\$out\" && [ \"\$(git -C repos/plain rev-list --count HEAD)\" = 2 ]"
# Git for Windows names the message file C:/... in a linked worktree.
check "a group repository's commit-msg hook takes a drive path for the absolute path it is" "hook_msg_paths repos/plain"
git -C repos/plain worktree add -q -b gh48-side "$tmp/gh48-wt" HEAD
printf 'side\n' >> "$tmp/gh48-wt/app.txt"
check "a commit in a linked worktree of a group repository passes its hooks" \
  "env FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' PATH='$gh48_path' git -C '$tmp/gh48-wt' commit -qam 'feat: from a linked worktree' && [ \"\$(git -C repos/plain log -1 --format=%s gh48-side)\" = 'feat: from a linked worktree' ]"
git -C repos/plain worktree remove --force "$tmp/gh48-wt"
check "the message scan refuses a message file it cannot read" \
  "says 'cannot be read, so it was not scanned' just _publish-scan repos/plain msg '$tmp/gh48-no-msg' && ! just _publish-scan repos/plain msg '$tmp/gh48-no-msg'"
printf 'leaky\n' >> repos/plain/app.txt
git -C repos/plain add app.txt
: > "$tmp/gh48-refuse"
check "a gitleaks finding refuses the commit and names the scanner" \
  "out=\$(env FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' FAKE_GITLEAKS_REFUSE='$tmp/gh48-refuse' PATH='$gh48_path' git -C repos/plain commit -qm 'feat: leak' 2>&1); rc=\$?; rm -f '$tmp/gh48-refuse'; [ \$rc -ne 0 ] && grep -q 'gitleaks found a secret' <<<\"\$out\" && [ \"\$(git -C repos/plain rev-list --count HEAD)\" = 2 ]"
git -C repos/plain reset -q --hard HEAD
cat > repos/configured/.pre-commit-config.yaml <<'EOF'
repos:
  - repo: local
    hooks:
      - id: fixture-mark
        name: fixture mark
        entry: bash -c 'printf own-hook-ran >> "$FIX_HOOK_MARK"'
        language: system
        pass_filenames: false
EOF
git -C repos/configured add .pre-commit-config.yaml
git -C repos/configured commit -qm 'feat: carry an own hook config' --no-verify
just hooks-install configured >/dev/null
rm -f "$tmp/gh48-mark"
printf 'cfg\n' >> repos/configured/app.txt
git -C repos/configured add app.txt
check "a repository with its own prek config runs it together with the shell's gitleaks" \
  "env FIX_HOOK_MARK='$tmp/gh48-mark' FAKE_GITLEAKS_LOG='$tmp/gh48-gitleaks.log' PATH='$gh48_path' git -C repos/configured commit -qm 'feat: configured change' && [ -f '$tmp/gh48-mark' ] && grep -qF 'protect --staged' '$tmp/gh48-gitleaks.log'"
rm -f repos/plain/.git/hooks/pre-commit repos/plain/.git/hooks/commit-msg
check "group-repair puts the shell's hooks back in the repository" \
  "just group-repair plain && [ -x repos/plain/.git/hooks/pre-commit ] && [ -x repos/plain/.git/hooks/commit-msg ] && grep -qF '_group-repo-hook pre-commit' repos/plain/.git/hooks/pre-commit"
rm -f repos/plain/.git/hooks/pre-commit
check "hooks-install with no name refreshes every repository's hooks" \
  "just hooks-install > '$tmp/gh48-install.out' 2>&1 && [ -x repos/plain/.git/hooks/pre-commit ] && [ -x repos/configured/.git/hooks/pre-commit ] && grep -q 'Every repository under repos/' '$tmp/gh48-install.out'"
# A temporary copy of the shell whose repos/<name> still reaches the real
# repository: its hooks-install wrote the copy's Justfile into that repository,
# and once the copy was deleted every commit there failed (n-930ea6). The copy
# leaves a repository it does not hold alone and says so; one it holds gets
# the hooks as before. doctor names a hook whose Justfile is gone.
gh48_copy="$tmp/gh48-copy"
cp -R "$gh48" "$gh48_copy" && rm -rf "$gh48_copy/repos/plain" && ln -s "$gh48/repos/plain" "$gh48_copy/repos/plain"
# The hooks name real paths: macOS hands out its temp folder through a link.
gh48_r=$(pwd -P); gh48_copy_r=$(cd "$gh48_copy" && pwd -P)
gh48_before=$(cksum < repos/plain/.git/hooks/pre-commit)
check "hooks-install from a temporary copy of the shell leaves a repository the copy does not hold alone, and says so" \
  "( cd '$gh48_copy' && just hooks-install > '$tmp/gh48-copy.out' 2>&1 ) && grep -q '^Hooks left alone in repos/plain: ' '$tmp/gh48-copy.out' && ! grep -q 'Every repository under repos/' '$tmp/gh48-copy.out' && [ \"\$(cksum < repos/plain/.git/hooks/pre-commit)\" = '$gh48_before' ] && ! grep -rqF '$gh48_copy_r' repos/plain/.git/hooks && grep -qF '$gh48_copy_r/Justfile' '$gh48_copy/repos/configured/.git/hooks/pre-commit'"
check "and with the repository's name it refuses, writing nothing" \
  "( cd '$gh48_copy' && ! just hooks-install plain > '$tmp/gh48-copy-one.out' 2>&1 ) && grep -q '^Hooks left alone in repos/plain: ' '$tmp/gh48-copy-one.out' && [ \"\$(cksum < repos/plain/.git/hooks/pre-commit)\" = '$gh48_before' ]"
rm -rf "$gh48_copy"
sed "s|$gh48_r/Justfile|$gh48_copy_r/Justfile|" repos/configured/.git/hooks/commit-msg > "$tmp/gh48-gone" && cat "$tmp/gh48-gone" > repos/configured/.git/hooks/commit-msg
check "doctor names a repository whose hook runs a Justfile that is gone" \
  "says '^  warn  repos/configured: its commit-msg hook runs $gh48_copy_r/Justfile, which is gone' just doctor && ! says 'repos/plain: its' just doctor"
just hooks-install configured >/dev/null 2>&1
check "and is quiet about it once hooks-install wrote it again" "! says 'which is gone' just doctor"
cd "$root" || exit 1

# The backbone's own repository in a group (2026-11-23): found under repos/ by
# its core and self-test, or registered with kind = "backbone". delegate, test
# and repo-check take its name; its tests are its self-test; it is never
# public-checked, stripped or repaired, never the one-project default, never
# published from the shell, and keeps its own hooks.
cd "$g48" || exit 1
mkdir -p repos/bbself/.ai-backbone
printf '# core\n' > repos/bbself/.ai-backbone/core.just
printf '#!/bin/sh\n' > repos/bbself/.ai-backbone/self-test.sh
cat > repos/bbself/Justfile <<EOF
self-test:
	@printf 'bbself self-test\n' >> '$tmp/g48bb-actions'
test:
	@printf 'bbself plain test\n' >> '$tmp/g48bb-actions'
EOF
git init -q -b main repos/bbself
git -C repos/bbself add -A
git -C repos/bbself commit -qm 'feat: backbone fixture' --no-verify
bb_head=$(git -C repos/bbself rev-parse HEAD)
check "a group finds the backbone's own repository by its files and keeps it out of the project defaults and hooks" \
  "[ \"\$(\"\$(just _py)\" .ai-backbone/groups.py kind bbself)\" = backbone ] && ! just _group-names | grep -qx bbself"
check "group test on the backbone's repository runs its self-test" \
  "just test bbself >/dev/null && [ \"\$(cat '$tmp/g48bb-actions')\" = 'bbself self-test' ]"
check "delegate takes the backbone's repository by name" \
  "says 'delegation is off' env -u WORKER just delegate bbself 'tidy the fixture' && ! grep -q 'unknown project' '$tmp/says.out' && [ -f docs/rules/bbself.md ]"
check "repo-check skips the backbone's repository as public_check = false" \
  "just repo-check bbself > '$tmp/g48bb-rc.out' 2>&1 && grep -qF 'bbself: SKIP (public_check = false)' '$tmp/g48bb-rc.out'"
cp .ai-backbone/project.toml "$tmp/g48bb-all-projects"
cat > .ai-backbone/project.toml <<'EOF'
layout = "group"
[repos.alpha]
kind = "own"
visibility = "private"
remote = "../alpha.git"

[repos.bbself]
kind = "backbone"
EOF
check "group-repair refuses the backbone's repository and changes nothing" \
  "says 'is the backbone itself' just group-repair bbself && [ \"\$(git -C repos/bbself rev-parse HEAD)\" = '$bb_head' ] && [ -f repos/bbself/.ai-backbone/core.just ] && grep -qxF '[repos.bbself]' .ai-backbone/project.toml"
check "group-strip refuses the backbone's repository too" \
  "says 'is the backbone itself' just group-strip bbself && [ -f repos/bbself/.ai-backbone/self-test.sh ]"
check "a registered kind = backbone table is valid and beside it one project stays the default" \
  "[ \"\$(\"\$(just _py)\" .ai-backbone/groups.py resolve)\" = alpha ] && [ \"\$(\"\$(just _py)\" .ai-backbone/groups.py kind bbself)\" = backbone ]"
check "publish refuses the backbone's repository and points at its own gates" \
  "says 'publishes through its own gates' just publish bbself"
cp "$tmp/g48bb-all-projects" .ai-backbone/project.toml
rm -rf repos/bbself
cd "$root" || exit 1

# docs-audit (2026-11-23): a report of stale-doc candidates per repository —
# paths the docs name that are not there, `just <recipe>` mentions no
# Justfile defines, and `status: active` notes old and untouched for 60 days.
# It prints file:line lines and a count, and exits 0 even when it finds some.
cd "$g48" || exit 1
mkdir -p repos/alpha/docs/notes repos/alpha/src docs/specs/alpha
printf 'fn main() {}\n' > repos/alpha/src/main.rs
cat > repos/alpha/README.md <<'EOF'
# alpha

Run `just test` and `just vanished-recipe` from here.
The entry point is `src/main.rs`; the old one was `src/gone.rs`.
See [the guide](docs/missing-guide.md) and `owner/repo` on the forge.
EOF
printf -- '---\nstatus: active\ndate: 2020-01-01\n---\n\n# An old plan\n' > repos/alpha/docs/notes/old-plan.md
printf -- '---\nstatus: active\ndate: 2020-01-01\n---\n\n# Touched today\n' > repos/alpha/docs/notes/fresh-plan.md
printf -- '---\nstatus: active\ndate: 2020-01-01\n---\n\n# A shell note\n' > docs/specs/alpha/090-shell-note.md
git -C repos/alpha add README.md docs src
GIT_AUTHOR_DATE='2020-01-02T00:00:00Z' GIT_COMMITTER_DATE='2020-01-02T00:00:00Z' git -C repos/alpha commit -qm 'docs: an old plan' --no-verify -- docs/notes/old-plan.md
git -C repos/alpha commit -qm 'docs: fixture docs' --no-verify
touch -t 202001020000 docs/specs/alpha/090-shell-note.md
da_rc=0
just docs-audit alpha > "$tmp/da-alpha.out" 2>&1 || da_rc=$?
check "docs-audit names a path the docs name that is not there, with file:line" \
  "grep -qE '^repos/alpha/README.md:4: src/gone.rs: path not found' '$tmp/da-alpha.out' && grep -qE '^repos/alpha/README.md:5: docs/missing-guide.md: path not found' '$tmp/da-alpha.out' && ! grep -q 'src/main.rs' '$tmp/da-alpha.out' && ! grep -q 'owner/repo' '$tmp/da-alpha.out' || { cat '$tmp/da-alpha.out'; false; }"
check "docs-audit names a just recipe that no Justfile defines and not one that is defined" \
  "grep -qE '^repos/alpha/README.md:3: just vanished-recipe: no Justfile' '$tmp/da-alpha.out' && ! grep -q 'just test:' '$tmp/da-alpha.out'"
check "docs-audit names an old untouched active note in the repository and in the shell, not a fresh one" \
  "grep -qE '^repos/alpha/docs/notes/old-plan.md:2: status: active, untouched for [0-9]+ days' '$tmp/da-alpha.out' && grep -qE '^docs/specs/alpha/090-shell-note.md:2: status: active' '$tmp/da-alpha.out' && ! grep -q 'fresh-plan' '$tmp/da-alpha.out'"
check "docs-audit ends with a count and exits 0 though it found candidates" \
  "[ \$da_rc -eq 0 ] && grep -qE '^docs-audit: 5 candidate\(s\) in 1 repositor' '$tmp/da-alpha.out' || { cat '$tmp/da-alpha.out'; false; }"
check "docs-audit with no name reads every repository of the group" \
  "just docs-audit > '$tmp/da-all.out' 2>&1 && grep -q '^repos/alpha/' '$tmp/da-all.out' && grep -qE '^docs-audit: [0-9]+ candidate\(s\) in [0-9]+ repositories' '$tmp/da-all.out' && ! grep -qE '^docs-audit: [0-9]+ candidate\(s\) in 1 repositor' '$tmp/da-all.out'"
cp .ai-backbone/project.toml "$tmp/da-project.toml"
printf 'layout = "forks"\n' > .ai-backbone/project.toml
check "docs-audit reads one named fork and finds it in the full shell too" \
  "just docs-audit alpha > '$tmp/da-fork.out' && cmp '$tmp/da-alpha.out' '$tmp/da-fork.out' && just docs-audit > '$tmp/da-forks.out' && grep -q '^repos/alpha/README.md:3:' '$tmp/da-forks.out'"
cp "$tmp/da-project.toml" .ai-backbone/project.toml
cd "$root" || exit 1
mkdir -p "$tmp/da-single/docs"
git init -q -b main "$tmp/da-single"
printf 'hello:\n\t@echo hi\n' > "$tmp/da-single/Justfile"
printf '# single\n\nRun `just hello`, then `just nowhere`. Read `docs/lost.md`.\n' > "$tmp/da-single/README.md"
da="$tmp/da-single"
mkdir -p "$da/.ai-backbone/examples" "$da/.ai-backbone/templates" "$da/docs/specs" "$da/docs/reviews" "$da/build" "$da/scripts"
printf 'example-test:\n\t@echo ok\n' > "$da/.ai-backbone/examples/stack-demo.just"
printf 'inbox *args:\n\t@python3 .ai-backbone/inbox.py --local {{args}}\n' >> "$da/Justfile"
printf 'alias ib := inbox\n' >> "$da/Justfile"
printf 'build *args:\n\t@"{{source_directory()}}/scripts/build.sh" {{args}}\n' >> "$da/Justfile"
printf 'core-inbox *args:\n\t@"{{source_directory()}}/inbox.py" {{args}}\n' >> "$da/Justfile"
printf 'print("--new")\n' > "$da/.ai-backbone/inbox.py"
printf 'echo --release\n' > "$da/scripts/build.sh"
printf 'template\n' > "$da/.ai-backbone/templates/spec.md"
printf 'template\n' > "$da/.ai-backbone/templates/audit-lenses.md"
printf 'guide\n' > "$da/docs/my guide.md"
printf 'real\n' > "$da/docs/real.md"
printf 'Run `just missing-spec-readme`.\n' > "$da/docs/specs/README.md"
cat > "$da/docs/use.md" <<'EOF'
Run `just inbox --newest` or `just inbox --new` or `just inbox --local`.
Read `.ai-backbone/flet.sh` and [guide](docs/use.md).
Run `just example-test`. See `docs/reviews/latest.md` and `build/latest.txt`.
We removed `just gone`.
We renamed `docs/earlier.md`.
It was once called `just ancient`.
The map is in `src/fleet/absent.py`, and [the guide](missing.md) says more. `just hello` was once called `just stash-all`. Run `just missing-now`.
See [My Guide](my%20guide.md), [Plain](real.md?plain=1), [us](tel:+123456), `[label](example-only.md)`, and [Missing](titled-missing.md "Title here"), and [open](real.md "unfinished [broken](lost-after.md).
Run `just build --release`, `just build --bogus-flag`, and `just core-inbox --new`.
Run `just ib --new` and `just ib --bogus-alias`.
Run `just hello "fix --dry-run handling"`, `just --working-directory repo hello`, and `just -d repo vanished-after-d`.
This was removed, e.g. `just old-abbrev`.
```bash
just missing-fenced  # replaced old-cmd
```
Read `docs/spec.md` and `docs/audit-lenses.md`.
EOF
mkdir -p "$da/src" "$da/.agents/skills/delegate" "$da/.claude/skills/delegate"
printf 'Use `just delagate` and `.ai-backbone/reviw.py`.\n' > "$da/.agents/skills/delegate/SKILL.md"
printf 'Write it as a recipe, `just custom-run <name>`. Run `just e2e`.\n' >> "$da/.agents/skills/delegate/SKILL.md"
printf 'Use `just generated-copy`.\n' > "$da/.claude/skills/delegate/SKILL.md"
printf 'Run `just missing-agent`.\n' > "$da/AGENTS.md"
printf 'Run `just missing-contrib`.\n' > "$da/CONTRIBUTING.md"
for file in CHANGELOG backlog routine-log reviews/week; do
  printf 'Run `just historical`.\n' > "$da/docs/$file.md"
done
for state in draft approved done; do
  cat > "$da/docs/specs/$state.md" <<EOF
---
status: $state
---
Run \`just historical\`.
## Usage
Run \`just missing-usage\`.
## Commands
\`\`\`bash
just missing-command
\`\`\`
## Design
Run \`just historical\`.
EOF
done
check "docs-audit reads a single repository too" \
  "( cd '$tmp/da-single' && '$py' '$root/.ai-backbone/groups.py' docs-audit ) > '$tmp/da-single.out' 2>&1 && grep -qE '^README.md:3: just nowhere: no Justfile.*checked' '$tmp/da-single.out' && grep -qE '^README.md:3: docs/lost.md: path not found.*suspected' '$tmp/da-single.out' && ! grep -q 'just hello' '$tmp/da-single.out' || { cat '$tmp/da-single.out'; false; }"
out48="$tmp/da-single.out"
check "docs-audit reads agent rules, contributor instructions and source skills only" \
  "grep -qF 'AGENTS.md:1: just missing-agent:' '$out48' && grep -qF 'CONTRIBUTING.md:1: just missing-contrib:' '$out48' && grep -qF '.agents/skills/delegate/SKILL.md:1: just delagate:' '$out48' && grep -qF '.agents/skills/delegate/SKILL.md:1: .ai-backbone/reviw.py:' '$out48' && ! grep -q 'generated-copy' '$out48'"
check "docs-audit keeps live sentences on both sides of history" \
  "grep -qF 'docs/use.md:7: src/fleet/absent.py:' '$out48' && grep -qF 'docs/use.md:7: missing.md:' '$out48' && grep -qF 'docs/use.md:7: just missing-now:' '$out48' && ! grep -q 'stash-all' '$out48'"
check "docs-audit reports only the flag unknown to both recipe and script" \
  "grep -qE '^docs/use.md:1: just inbox --newest: .*suspected' '$out48' && [ \$(grep -c 'just inbox' '$out48') -eq 1 ]"
check "docs-audit resolves source_directory() scripts from both the root and .ai-backbone and checks alias flags" \
  "grep -qE '^docs/use.md:9: just build --bogus-flag: .*suspected' '$out48' && ! grep -q 'just build --release' '$out48' && ! grep -q 'just core-inbox' '$out48' && grep -qE '^docs/use.md:10: just ib --bogus-alias: .*suspected' '$out48' && ! grep -q 'just ib --new' '$out48'"
check "docs-audit ignores quoted flags and value-taking just options before the recipe name" \
  "! grep -q 'just hello --dry-run' '$out48' && ! grep -q 'just repo:' '$out48' && grep -qE '^docs/use.md:11: just vanished-after-d: no Justfile.*checked' '$out48'"
check "docs-audit keeps fenced commands with history comments and abbreviations in historical sentences" \
  "grep -qE '^docs/use.md:14: just missing-fenced: no Justfile.*checked' '$out48' && ! grep -q 'just old-abbrev' '$out48'"
check "docs-audit checks backbone paths, relative links, titled links, queries, schemes, percent-encoding and backticked links" \
  "grep -qF 'docs/use.md:2: .ai-backbone/flet.sh: path not found' '$out48' && grep -qF 'docs/use.md:2: docs/use.md: path not found' '$out48' && grep -qF 'docs/use.md:8: titled-missing.md: path not found' '$out48' && grep -qF 'docs/use.md:8: lost-after.md: path not found' '$out48' && ! grep -E 'my guide|my%20guide|real\.md|tel:|example-only' '$out48'"
check "docs-audit checks docs/specs/README.md and only Usage and Commands in done specs" \
  "grep -qE '^docs/specs/README.md:1: just missing-spec-readme: no Justfile.*checked' '$out48' && grep -q 'done.md:6: just missing-usage' '$out48' && grep -q 'done.md:9: just missing-command' '$out48' && ! grep -E 'historical|draft.md|approved.md' '$out48'"
check "docs-audit only excuses optional root docs templates, not spec.md" \
  "grep -qE '^docs/use.md:16: docs/spec.md: path not found.*suspected' '$out48' && ! grep -q 'docs/audit-lenses.md' '$out48'"
check "stack examples, generated paths and retired names stay quiet" \
  "! grep -E 'example-test|latest|gone|earlier|ancient' '$out48' && grep -q '^docs-audit: 22 candidate' '$out48' || { cat '$out48'; false; }"
mkdir -p "$tmp/da-nojust/.ai-backbone/examples"
printf 'demo:\n\t@echo ok\n' > "$tmp/da-nojust/.ai-backbone/examples/stack-demo.just"
printf 'Run `just my-recipe`.\n' > "$tmp/da-nojust/README.md"
check "docs-audit does not flag recipes as checked missing when no Justfile exists" \
  "( cd '$tmp/da-nojust' && '$py' '$root/.ai-backbone/groups.py' docs-audit ) > '$tmp/da-nojust.out' 2>&1 && ! grep -q 'just my-recipe' '$tmp/da-nojust.out' && grep -q '^docs-audit: 0 candidate' '$tmp/da-nojust.out' || { cat '$tmp/da-nojust.out'; false; }"
mkdir -p "$tmp/da-sym-real/.ai-backbone" "$tmp/da-sym-shell/.ai-backbone" "$tmp/da-sym-shell/repos"
printf 'inbox *args:\n\t@python3 .ai-backbone/inbox.py {{args}}\n' > "$tmp/da-sym-real/Justfile"
printf 'print("--new")\n' > "$tmp/da-sym-real/.ai-backbone/inbox.py"
printf 'Run `just inbox --new` and `just inbox --bad`.\n' > "$tmp/da-sym-real/README.md"
printf 'layout = "forks"\n' > "$tmp/da-sym-shell/.ai-backbone/project.toml"
ln -s "$tmp/da-sym-real" "$tmp/da-sym-shell/repos/linked"
check "docs-audit scans script flags inside a symlinked repository" \
  "( cd '$tmp/da-sym-shell' && '$py' '$root/.ai-backbone/groups.py' docs-audit linked ) > '$tmp/da-sym.out' 2>&1 && ! grep -q 'just inbox --new' '$tmp/da-sym.out' && grep -qE '^repos/linked/README.md:1: just inbox --bad: .*suspected' '$tmp/da-sym.out' || { cat '$tmp/da-sym.out'; false; }"
