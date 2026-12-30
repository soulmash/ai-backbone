# Sourced by self-test.sh in the shell lane. Local bare remotes and a fake forge only.

( cd "$root" && just new-project "$tmp/fs47" en ) >/dev/null 2>&1
fs47="$tmp/fs47"
# Git Bash hands the native just a POSIX path as C:/...; the stored remote is that form.
tmpn=$(cygpath -m "$tmp" 2>/dev/null || printf '%s' "$tmp")
mkdir -p "$tmp/f47-upstream-work"
git -C "$tmp/f47-upstream-work" init -q -b main
printf '# Upstream rules\nUse the upstream toolchain.\n' > "$tmp/f47-upstream-work/AGENTS.md"
printf '# Contributing\nKeep changes focused.\n' > "$tmp/f47-upstream-work/CONTRIBUTING.md"
mkdir -p "$tmp/f47-upstream-work/src"
printf '# Nearer rules\nThe nearest file wins.\n' > "$tmp/f47-upstream-work/src/AGENTS.md"
printf 'first\n' > "$tmp/f47-upstream-work/src/app.txt"
git -C "$tmp/f47-upstream-work" add -A
git -C "$tmp/f47-upstream-work" commit -qm "feat: initial upstream"
git clone -q --bare "$tmp/f47-upstream-work" "$tmp/f47-upstream.git"
git -C "$tmp/f47-upstream-work" remote add origin "$tmp/f47-upstream.git"
git clone -q --bare "$tmp/f47-upstream.git" "$tmp/example.git"
git clone -q --bare "$tmp/f47-upstream.git" "$tmp/sample.git"
cd "$fs47" || exit 1
printf 'layout = "forks"\n' > .ai-backbone/project.toml
printf 'repos/\n' >> .gitignore
just save "chore: a shared forks shell" >/dev/null 2>&1
check "fork clones our fork and adds upstream under repos/<name>/" \
  "just fork '$tmp/example.git' '$tmp/f47-upstream.git' && [ \"\$(git -C repos/example remote get-url origin)\" = '$tmpn/example.git' ] && [ \"\$(git -C repos/example remote get-url upstream)\" = '$tmpn/f47-upstream.git' ] && git check-ignore -q repos/example"
check "a second fork shares the same shell" \
  "just fork '$tmp/sample.git' '$tmp/f47-upstream.git' && [ -d repos/sample/.git ] && [ -f brain/forks/example/state.json ] && [ -f brain/forks/sample/state.json ]"
check "fork names come out one per line, with no carriage return on Windows" \
  "\"\$py\" .ai-backbone/forks.py names > '$tmp/f47-names' && [ \"\$(cat '$tmp/f47-names')\" = \"\$(printf 'example\\nsample')\" ]"
check "new upstream rules stop delegation before a worker or branch starts" \
  "says 'delegation, pushing and posting stop' just delegate example 'change one file' && [ -z \"\$(git -C repos/example branch --list 'delegate/*')\" ]"
check "the rules acknowledgement records the current digest" \
  "just fork-rules-ack example >/dev/null && just fork-rules-ack sample >/dev/null && grep -q 'rules_ack' brain/forks/example/state.json"

printf 'second\n' >> "$tmp/f47-upstream-work/src/app.txt"
git -C "$tmp/f47-upstream-work" commit -qam "feat: upstream moves"
git -C "$tmp/f47-upstream-work" push -q origin main
example_old=$(git -C repos/example rev-parse HEAD)
example_origin_old=$(git -C "$tmp/example.git" rev-parse main)
check "fork-sync fast-forwards the local default branch" \
  "just fork-sync example && [ \"\$(git -C repos/example rev-parse HEAD)\" = \"\$(git -C '$tmp/f47-upstream.git' rev-parse main)\" ] && [ \"\$(git -C repos/example rev-parse HEAD)\" != '$example_old' ]"
check "fork-sync does not push our fork" \
  "[ \"\$(git -C '$tmp/example.git' rev-parse main)\" = '$example_origin_old' ]"
printf 'local\n' >> repos/example/src/app.txt
git -C repos/example commit -qam "fix: a local default commit"
printf 'third\n' >> "$tmp/f47-upstream-work/src/app.txt"
git -C "$tmp/f47-upstream-work" commit -qam "feat: upstream diverges"
git -C "$tmp/f47-upstream-work" push -q origin main
diverged=$(git -C repos/example rev-parse HEAD)
check "fork-sync refuses divergence without merging, rebasing or moving the branch" \
  "says 'diverged.*merge, rebase and force are refused' just fork-sync example && [ \"\$(git -C repos/example rev-parse HEAD)\" = '$diverged' ]"

mkdir -p "$tmp/f47-bin" "$tmp/f47-home"
cat > "$tmp/f47-bin/worker" <<'EOF'
#!/usr/bin/env bash
prompt=""
: > "$FAKE_FORK_LOG.allow"
: > "$FAKE_FORK_LOG.deny"
while [ $# -gt 0 ]; do
  case "$1" in
    -p) prompt=$2; shift 2 ;;
    --allow) printf '%s\n' "$2" >> "$FAKE_FORK_LOG.allow"; shift 2 ;;
    --deny) printf '%s\n' "$2" >> "$FAKE_FORK_LOG.deny"; shift 2 ;;
    --output-format|--permission-mode|--background-wait-timeout|--sandbox) shift 2 ;;
    --disable-web-search|--trust) shift ;;
    *) shift ;;
  esac
done
pwd -P > "$FAKE_FORK_LOG.cwd"
printf '%s\n' "$prompt" > "$FAKE_FORK_LOG.prompt"
printf 'worker\n' > worker-did.txt
git add worker-did.txt
git commit -qm "test: worker change" --no-verify
printf 'worker finished\n'
EOF
chmod +x "$tmp/f47-bin/worker"
check "delegate runs the worker inside only the named fork and carries every nearer rule" \
  "env HOME='$tmp/f47-home' WORKER=grok WORKER_BIN='$tmp/f47-bin/worker' FAKE_FORK_LOG='$tmp/f47-worker' DELEGATE_DISK_FLOOR_GB=0 DELEGATE_IDLE=0 DELEGATE_TIMEOUT=2 just delegate sample 'make a focused change' >/dev/null && [ -f repos/sample/worker-did.txt ] && [ ! -e repos/example/worker-did.txt ] && [ \"\$(cat '$tmp/f47-worker.cwd')\" = \"\$(cd repos/sample && pwd -P)\" ] && grep -q 'Keep changes focused' '$tmp/f47-worker.prompt' && grep -q 'The nearest file wins' '$tmp/f47-worker.prompt'"
check "a silent-rules task names the smallest relevant upstream checks" \
  "grep -q 'smallest relevant checks' '$tmp/f47-worker.prompt' && grep -q \"upstream's own toolchain\" '$tmp/f47-worker.prompt'"
check "the fork worker retains the push and forge command denials" \
  "grep -qx 'Bash(git push:\*)' '$tmp/f47-worker.deny' && grep -qx 'Bash(gh:\*)' '$tmp/f47-worker.deny' && ! grep -q 'Commit with just save' '$tmp/f47-worker.prompt'"

git -C repos/sample checkout -q main
printf '\nRead the nearer file first.\n' >> repos/sample/src/AGENTS.md
git -C repos/sample commit -qam "docs: upstream rule changed"
sample_origin_was=$(git -C "$tmp/sample.git" rev-parse main)
check "a changed rules digest stops both delegate and the fork push" \
  "says 'rules.*changed' just delegate sample 'another change' && says 'rules.*changed' just fork-push sample && [ \"\$(git -C '$tmp/sample.git' rev-parse main)\" = '$sample_origin_was' ]"
check "acknowledgement permits the separately approved origin push, never upstream" \
  "just fork-rules-ack sample >/dev/null && just fork-push sample && [ \"\$(git -C '$tmp/sample.git' rev-parse main)\" = \"\$(git -C repos/sample rev-parse HEAD)\" ] && [ \"\$(git -C '$tmp/f47-upstream.git' rev-parse main)\" != \"\$(git -C repos/sample rev-parse HEAD)\" ]"

cat > "$tmp/f47-forge.py" <<'PY'
import json
import os
import sys
with open(os.environ["FAKE_FORK_LOG.calls"], "a", encoding="utf-8") as handle:
    handle.write(sys.argv[-1] + "\n")
args = sys.argv[1:]
endpoint = next((arg for arg in args if arg.startswith("repos/")), args[-1])
if "--method" in args:
    payload = json.load(sys.stdin)
    with open(os.environ["FAKE_FORK_LOG.posts"], "a", encoding="utf-8") as handle:
        handle.write(json.dumps({"endpoint": endpoint, "payload": payload}, sort_keys=True) + "\n")
    answer = {"number": 42, "html_url": "https://example.invalid/42"}
elif "/pulls?" in endpoint:
    answer = [{"number": 7, "title": "A focused change", "head": {"repo": {}}}]
elif "/issues/7/comments" in endpoint:
    answer = [{"id": 1}, {"id": 2}]
elif "/pulls/7/comments" in endpoint:
    answer = [{"id": 3}]
else:
    answer = []
print(json.dumps(answer))
PY
check "fork-refresh caches upstream lag, open pull requests and review comments with a time" \
  "env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' just fork-refresh example && grep -q 'refreshed_at' brain/forks/example/cache.json && grep -q '\"upstream_ahead\": 1' brain/forks/example/cache.json && grep -q '\"number\": 7' brain/forks/example/cache.json && grep -q '\"review_comments\": 3' brain/forks/example/cache.json"

mkdir -p brain
printf 'Privateexample\n' > brain/private-names.txt
printf 'Privateexample\n' >> repos/sample/src/app.txt
git -C repos/sample commit -qam "docs: a name that must stay private" --no-verify
sample_gate_was=$(git -C "$tmp/sample.git" rev-parse main)
check "the all-forks publish gate scans a nested fork and pushes nothing from it" \
  "says 'a private name in src/app.txt' just publish && ! grep -q 'Privateexample' '$tmp/says.out' && [ \"\$(git -C '$tmp/sample.git' rev-parse main)\" = '$sample_gate_was' ]"
git -C repos/sample reset -q --hard HEAD~1
check "publish covers every fork's origin and keeps the shell's own remote separate" \
  "just publish >/dev/null && [ \"\$(git -C '$tmp/example.git' rev-parse main)\" = \"\$(git -C repos/example rev-parse HEAD)\" ] && [ \"\$(git -C '$tmp/sample.git' rev-parse main)\" = \"\$(git -C repos/sample rev-parse HEAD)\" ]"

# Exact-text issue and pull-request approval (task 5), against the same fake forge.
printf 'Issue body\nSecond line.\n' > "$tmp/f47-issue-body"
printf 'Pull request body\n' > "$tmp/f47-pr-body"
: > "$tmp/f47-posts"
check "an issue draft records target, title and exact body, and approval is separate" \
  "just fork-draft sample issue upstream-owner/example 'A clear title' '$tmp/f47-issue-body' && just fork-approve sample issue >/dev/null && grep -q 'A clear title' brain/forks/sample/drafts/issue.json && grep -q 'approved_digest' brain/forks/sample/drafts/issue.json"
check "a worker cannot post even an approved issue" \
  "says 'worker can never post' env AI_BACKBONE_FORK_WORKER=1 AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample issue && [ ! -s '$tmp/f47-posts' ]"
check "one changed character in an approved issue title refuses the post" \
  "perl -pi -e 's/A clear title/A clear Title/' brain/forks/sample/drafts/issue.json && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample issue && [ ! -s '$tmp/f47-posts' ]"
perl -pi -e 's/A clear Title/A clear title/' brain/forks/sample/drafts/issue.json
check "one changed character in the issue body refuses the post" \
  "perl -pi -e 's/Issue body/Issue Body/' brain/forks/sample/drafts/issue.json && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample issue && [ ! -s '$tmp/f47-posts' ]"
perl -pi -e 's/Issue Body/Issue body/' brain/forks/sample/drafts/issue.json
check "one changed character in the issue target refuses the post" \
  "perl -pi -e 's/upstream-owner\\/example/upstream-owner\\/examplf/' brain/forks/sample/drafts/issue.json && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample issue && [ ! -s '$tmp/f47-posts' ]"
perl -pi -e 's/upstream-owner\/examplf/upstream-owner\/example/' brain/forks/sample/drafts/issue.json
check "posting the restored exact issue sends its target, title and body unchanged" \
  "env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample issue && grep -q 'upstream-owner/example/issues' '$tmp/f47-posts' && grep -q 'A clear title' '$tmp/f47-posts' && grep -q 'Issue body\\\\nSecond line.' '$tmp/f47-posts'"

f47_pr="brain/forks/sample/drafts/pr-topic-focused-change.json"
check "a pull-request draft whose fork owner cannot be found is refused, not drafted with a bare branch" \
  "says 'fork owner could not be read.*bare branch is refused' just fork-draft sample pr upstream-owner/example 'A focused change' '$tmp/f47-pr-body' main topic/focused-change && [ ! -e '$f47_pr' ]"
f47_origin=$(git -C repos/sample remote get-url origin)
git -C repos/sample remote set-url origin https://github.com/fork-owner/sample.git
check "a pull-request draft records base, branch and the owner-prefixed head from an https origin" \
  "just fork-draft sample pr upstream-owner/example 'A focused change' '$tmp/f47-pr-body' main topic/focused-change && just fork-approve sample pr topic/focused-change >/dev/null && grep -q '\"base\": \"main\"' '$f47_pr' && grep -q '\"head\": \"fork-owner:topic/focused-change\"' '$f47_pr'"
check "one changed character in the pull-request base refuses the post" \
  "perl -pi -e 's/\"base\": \"main\"/\"base\": \"maim\"/' '$f47_pr' && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr"
perl -pi -e 's/"base": "maim"/"base": "main"/' "$f47_pr"
check "one changed character in the pull-request branch refuses the post" \
  "perl -pi -e 's/\"branch\": \"topic\\/focused-change\"/\"branch\": \"topic\\/focused-changf\"/' '$f47_pr' && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr"
perl -pi -e 's/"branch": "topic\/focused-changf"/"branch": "topic\/focused-change"/' "$f47_pr"
pr_posts=$(wc -l < "$tmp/f47-posts" | tr -d ' ')
check "the exact approved pull request reaches the fake forge with base and head owner:branch" \
  "env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr && [ \$(wc -l < '$tmp/f47-posts' | tr -d ' ') -eq $((pr_posts + 1)) ] && grep -q 'upstream-owner/example/pulls' '$tmp/f47-posts' && grep -q 'Pull request body' '$tmp/f47-posts' && grep -q '\"head\": \"fork-owner:topic/focused-change\"' '$tmp/f47-posts'"
git -C repos/sample remote set-url origin git@github.com:ssh-owner/sample.git
check "two pull-request drafts for two branches both survive, and an unnamed approval names them" \
  "just fork-draft sample pr upstream-owner/example 'Second change' '$tmp/f47-pr-body' main topic/second >/dev/null && just fork-draft sample pr upstream-owner/example 'Third change' '$tmp/f47-pr-body' main topic/third >/dev/null && [ -f brain/forks/sample/drafts/pr-topic-second.json ] && [ -f brain/forks/sample/drafts/pr-topic-third.json ] && says 'several pending pr drafts; name the branch: topic/second, topic/third' just fork-approve sample pr"
check "each of two drafts posts on its own, head owner:branch from an ssh origin" \
  "just fork-approve sample pr topic/third >/dev/null && just fork-approve sample pr topic/second >/dev/null && env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr topic/third && grep -q '\"head\": \"ssh-owner:topic/third\"' '$tmp/f47-posts' && ! grep -q 'ssh-owner:topic/second' '$tmp/f47-posts' && grep -q '\"number\": 42' brain/forks/sample/drafts/pr-topic-third.json && ! grep -q '\"posted\"' brain/forks/sample/drafts/pr-topic-second.json && env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr && grep -q '\"head\": \"ssh-owner:topic/second\"' '$tmp/f47-posts'"
printf '{"kind": "pr", "target": "upstream-owner/example", "title": "Old", "body": "Old body\\n", "base": "main", "branch": "topic/old", "approved_digest": "x"}\n' > brain/forks/sample/drafts/pr.json
check "an old single drafts/pr.json is moved once to its branch name and needs approval again" \
  "says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample pr topic/old && [ ! -e brain/forks/sample/drafts/pr.json ] && grep -q '\"head\": \"ssh-owner:topic/old\"' brain/forks/sample/drafts/pr-topic-old.json"
git -C repos/sample remote set-url origin "$f47_origin"
check "a worker cannot use the separate fork-push command" \
  "says 'worker can never push' env AI_BACKBONE_FORK_WORKER=1 just fork-push sample"

# A comment draft on an existing upstream issue or pull request (issue #4).
printf 'A reply.\nSecond line.\n' > "$tmp/f47-comment-body"
f47_state=brain/forks/sample/state.json
f47_comment=brain/forks/sample/drafts/comment-12.json
cp "$f47_state" "$tmp/f47-state.bak"
check "a comment draft is refused when the upstream is not an owner/repo address" \
  "says 'not an owner/repo address' just fork-draft sample comment 12 '' '$tmp/f47-comment-body' && [ ! -e '$f47_comment' ]"
perl -pi -e 's#"upstream": "[^"]*"#"upstream": "upstream-owner/example"#' "$f47_state"
check "a comment draft is refused when the upstream is a relative path with two components" \
  "says 'not an owner/repo address' just fork-draft sample comment 12 '' '$tmp/f47-comment-body' && [ ! -e '$f47_comment' ]"
perl -pi -e 's#"upstream": "[^"]*"#"upstream": "https://forge.example/upstream-owner/example.git"#' "$f47_state"
check "a comment target that is not a number is refused" \
  "says 'issue or pull-request number' just fork-draft sample comment upstream-owner/example '' '$tmp/f47-comment-body' && says 'issue or pull-request number' just fork-draft sample comment 12x '' '$tmp/f47-comment-body' && says 'issue or pull-request number' just fork-draft sample comment 0 '' '$tmp/f47-comment-body'"
check "a comment has no title" \
  "says 'no title' just fork-draft sample comment 12 'A title' '$tmp/f47-comment-body' && [ ! -e '$f47_comment' ]"
check "a comment draft records the repository, number and exact body, and approval is separate" \
  "just fork-draft sample comment 12 '' '$tmp/f47-comment-body' && grep -q '\"repo\": \"upstream-owner/example\"' '$f47_comment' && grep -q '\"approved_digest\": \"\"' '$f47_comment' && just fork-approve sample comment 12 >/dev/null && ! grep -q '\"approved_digest\": \"\"' '$f47_comment'"
check "a worker cannot post even an approved comment" \
  "says 'worker can never post' env AI_BACKBONE_FORK_WORKER=1 AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12"
check "one changed character in an approved comment body refuses the post" \
  "perl -pi -e 's/A reply/A Reply/' '$f47_comment' && says 'differs from the approved exact text' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12"
perl -pi -e 's/A Reply/A reply/' "$f47_comment"
check "a changed comment repository refuses the post" \
  "perl -pi -e 's#upstream-owner/example#upstream-owner/examplf#' '$f47_comment' && says 'not the fork.s upstream' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12"
perl -pi -e 's#upstream-owner/examplf#upstream-owner/example#' "$f47_comment"
comment_posts=$(wc -l < "$tmp/f47-posts" | tr -d ' ')
check "an approved comment is refused, with no forge call, after the fork's upstream changed" \
  "perl -pi -e 's#\"upstream\": \"[^\"]*\"#\"upstream\": \"https://forge.example/other-owner/example.git\"#' '$f47_state' && says 'not the fork.s upstream' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12 && [ \$(wc -l < '$tmp/f47-posts' | tr -d ' ') -eq $comment_posts ] && says 'not the fork.s upstream' just fork-approve sample comment 12"
perl -pi -e 's#other-owner/example#upstream-owner/example#' "$f47_state"
check "an approved comment draft copied under another number is refused, with no forge call" \
  "cp '$f47_comment' brain/forks/sample/drafts/comment-13.json && says 'targets #12, not #13' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 13 && says 'targets #12, not #13' just fork-approve sample comment 13 && [ \$(wc -l < '$tmp/f47-posts' | tr -d ' ') -eq $comment_posts ]"
check "posting the approved comment sends only its body to the issue's comments endpoint, once" \
  "env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12 && [ \$(wc -l < '$tmp/f47-posts' | tr -d ' ') -eq $((comment_posts + 1)) ] && tail -n 1 '$tmp/f47-posts' | grep -q '\"endpoint\": \"repos/upstream-owner/example/issues/12/comments\"' && tail -n 1 '$tmp/f47-posts' | grep -q '\"payload\": {\"body\": \"A reply.\\\\nSecond line.\\\\n\"}' && says 'already posted' env AI_BACKBONE_FORK_FORGE='$tmp/f47-forge.py' FAKE_FORK_LOG.calls='$tmp/f47-forge-calls' FAKE_FORK_LOG.posts='$tmp/f47-posts' just fork-post sample comment 12"
cp "$tmp/f47-state.bak" "$f47_state"

# Cached session summaries (task 6): one line per fork, no refresh or forge call.
env AI_BACKBONE_FORK_FORGE="$tmp/f47-forge.py" FAKE_FORK_LOG.calls="$tmp/f47-forge-calls" just fork-refresh sample >/dev/null
perl -pi -e 's/\"refreshed_epoch\": [0-9]+/\"refreshed_epoch\": 1/' brain/forks/sample/cache.json
printf 'unsaved\n' >> repos/example/src/app.txt
printf '#!/bin/sh\necho gh >> "$FAKE_FORK_NETWORK"\nexit 99\n' > "$tmp/f47-bin/gh"
chmod +x "$tmp/f47-bin/gh"
example_cache_was=$(cksum brain/forks/example/cache.json | awk '{print $1}')
out=$(env -u AI_BACKBONE_OFFLINE PATH="$tmp/f47-bin:$PATH" FAKE_FORK_NETWORK="$tmp/f47-session-network" just session-start 2>&1)
check "session-start shows one cached line per fork, with age and upstream lag" \
  "grep -q '^Forks (cached; no network):' <<<\"\$out\" && grep -q '^example: branch main; unsaved 1; upstream ahead 1, local ahead 1; open PRs 1; review comments 3; cache just now' <<<\"\$out\" && grep -q '^sample: branch main; unsaved 0;.*cache .*d old; stale' <<<\"\$out\""
check "the forks session summary makes no network call and does not rewrite the cache" \
  "[ ! -e '$tmp/f47-session-network' ] && [ \"\$(cksum brain/forks/example/cache.json | awk '{print \$1}')\" = '$example_cache_was' ]"
# What keeps our pull requests from merging (spec 057): a fake forge with a queued
# check, a failed check, a conflict and a jammed upstream queue; one line per kind.
cat > "$tmp/f56-forge.py" <<'PY'
import json
import sys
endpoint = next(arg for arg in sys.argv[1:] if arg.startswith("repos/"))
ours = {"repo": {}}
if "/pulls?" in endpoint:
    answer = [
        {"number": 11, "title": "waits", "head": dict(ours, sha="s11")},
        {"number": 12, "title": "waits too", "head": dict(ours, sha="s12")},
        {"number": 13, "title": "fails", "head": dict(ours, sha="s13")},
        {"number": 14, "title": "conflicts", "head": dict(ours, sha="s14")},
        {"number": 15, "title": "ready", "head": dict(ours, sha="s15")},
        {"number": 16, "title": "not ours", "head": {"repo": {"full_name": "other/sample"}, "sha": "s16"}},
    ]
elif endpoint.endswith("/comments"):
    answer = []
elif "/check-runs" in endpoint:
    sha = endpoint.split("/commits/")[1].split("/")[0]
    runs = {
        "s11": [("check", "queued", None), ("compat", "in_progress", None)],
        "s12": [("check", "queued", None)],
        "s13": [("check", "completed", "failure"), ("compat", "completed", "cancelled"), ("lint", "completed", "success")],
        "s14": [("check", "completed", "success")],
        "s15": [("check", "completed", "success")],
    }[sha]
    answer = {"check_runs": [{"name": n, "status": s, "conclusion": c} for n, s, c in runs]}
elif "/actions/runs" in endpoint:
    page = int(endpoint.rsplit("page=", 1)[1])
    login = ["ssh-owner"] * 60 + ["someone"] * 40 if page == 1 else ["someone"] * 100
    answer = {"total_count": 800, "workflow_runs": [{"actor": {"login": who}} for who in login]}
else:
    number = int(endpoint.rsplit("/", 1)[1])
    state = {11: "blocked", 12: "blocked", 13: "blocked", 14: "dirty", 15: "clean"}[number]
    answer = {"number": number, "mergeable_state": state, "head": {"sha": "s%d" % number}}
print(json.dumps(answer))
PY
cp brain/forks/sample/cache.json "$tmp/f56-cache-was.json"
git -C repos/sample remote set-url origin git@github.com:ssh-owner/sample.git
env AI_BACKBONE_FORK_FORGE="$tmp/f56-forge.py" just fork-refresh sample >/dev/null
f56_out=$("$(just _py)" .ai-backbone/forks.py summary 2>&1)
check "fork-refresh reads each own pull request's merge state and checks, and the upstream queue" \
  "grep -q '\"merge_state\": \"dirty\"' brain/forks/sample/cache.json && grep -q '\"checks_waiting\": 2' brain/forks/sample/cache.json && grep -q '\"queued\": 800' brain/forks/sample/cache.json && grep -q '\"ours\": 60' brain/forks/sample/cache.json && ! grep -q '\"number\": 16' brain/forks/sample/cache.json"
check "the summary says in plain words which pull requests wait, fail or conflict" \
  "grep -q '^sample: 2 of our PRs wait: checks wait for upstream runners (#11, #12)' <<<\"\$f56_out\" && grep -q '^sample: #13 failed check check, compat' <<<\"\$f56_out\" && grep -q '^sample: #14 has a conflict with the base branch' <<<\"\$f56_out\" && ! grep -q '#15' <<<\"\$f56_out\""
check "the summary holds new pull requests while our share of the upstream queue is large" \
  "grep -q '^sample: upstream CI queue 800 runs, at least 60 ours: hold new PRs until it drains' <<<\"\$f56_out\""
cat > "$tmp/f56-clean.py" <<'PY'
import json
import sys
endpoint = next(arg for arg in sys.argv[1:] if arg.startswith("repos/"))
if "/pulls?" in endpoint:
    answer = [{"number": 21, "title": "ready", "head": {"repo": {}, "sha": "c21"}}]
elif "/check-runs" in endpoint:
    answer = {"check_runs": [{"name": "check", "status": "completed", "conclusion": "success"}]}
elif "/actions/runs" in endpoint:
    answer = {"total_count": 400, "workflow_runs": []}
elif endpoint.endswith("/pulls/21"):
    answer = {"number": 21, "mergeable_state": "clean", "head": {"sha": "c21"}}
else:
    answer = []
print(json.dumps(answer))
PY
env AI_BACKBONE_FORK_FORGE="$tmp/f56-clean.py" just fork-refresh sample >/dev/null
f56_clean=$("$(just _py)" .ai-backbone/forks.py summary 2>&1)
check "a clean fork prints no merge-problem line, and a small queue share prints no hold" \
  "[ \$(grep -c '^sample:' <<<\"\$f56_clean\") -eq 1 ]"
cp "$tmp/f56-cache-was.json" brain/forks/sample/cache.json
git -C repos/sample remote set-url origin "$f47_origin"
# A fork behind its upstream (backlog n-2e5b68). Upstream's own commits are
# public there already, so a push reads only ours on top of them. The key is
# put together here, so that no file of the backbone carries one.
f47b_work="$tmp/f47b-upstream-work"
mkdir -p "$f47b_work/src"
git -C "$f47b_work" init -q -b main
printf 'first\n' > "$f47b_work/src/app.txt"
git -C "$f47b_work" add -A
git -C "$f47b_work" commit -qm "feat: initial upstream"
git clone -q --bare "$f47b_work" "$tmp/f47b-upstream.git"
git clone -q --bare "$tmp/f47b-upstream.git" "$tmp/behind.git"
f47b_key="gh""p_$(printf 'Up9%.0s' 1 2 3 4 5 6 7 8 9 10 11 12)"
printf 'test_key = %s\n' "$f47b_key" > "$f47b_work/src/fixture-key.txt"
git -C "$f47b_work" add -A
git -C "$f47b_work" commit -qm "test: a fixture key of upstream's own"
git -C "$f47b_work" push -q "$tmp/f47b-upstream.git" main
just fork "$tmp/behind.git" "$tmp/f47b-upstream.git" >/dev/null 2>&1
just fork-rules-ack behind >/dev/null 2>&1
just fork-sync behind >/dev/null 2>&1
behind_was=$(git -C "$tmp/behind.git" rev-parse main)
printf 'ours = %s\n' "$f47b_key" > repos/behind/src/ours.txt
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "feat: our change"
out=$(just fork-push behind 2>&1); rc=$?
check "a fork's push range refuses our commit holding a token on top of upstream, naming our file, not upstream's, nor the value" \
  "[ $rc -ne 0 ] && grep -q 'a GitHub token in src/ours.txt (commit ' <<<\"\$out\" && ! grep -q 'fixture-key.txt' <<<\"\$out\" && ! grep -qF '$f47b_key' <<<\"\$out\" && [ \"\$(git -C '$tmp/behind.git' rev-parse main)\" = '$behind_was' ]"
out=$(git -C repos/behind push -q origin main 2>&1); rc=$?
check "and the fork's pre-push hook refuses a plain git push of it the same way" \
  "[ $rc -ne 0 ] && grep -q 'a GitHub token in src/ours.txt (commit ' <<<\"\$out\" && ! grep -q 'fixture-key.txt' <<<\"\$out\" && ! grep -qF '$f47b_key' <<<\"\$out\" && [ \"\$(git -C '$tmp/behind.git' rev-parse main)\" = '$behind_was' ]"
git -C repos/behind reset -q --hard HEAD~1
cp -R repos/behind "$tmp/f47b-noup"
git -C "$tmp/f47b-noup" remote rename upstream upstream-old
out=$(just _publish-scan "$tmp/f47b-noup" range 2>&1); rc=$?
check "a repository with no remote named upstream is scanned as before: upstream's test key refuses it" \
  "[ $rc -ne 0 ] && grep -q 'a GitHub token in src/fixture-key.txt (commit ' <<<\"\$out\" && ! grep -qF '$f47b_key' <<<\"\$out\""
printf 'ours\n' > repos/behind/src/ours.txt
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "feat: our clean change"
check "a fork behind its upstream passes the range scan with our clean commit on top of upstream's test key" \
  "just _publish-scan repos/behind range"
check "and fork-push sends that clean commit past the pre-push hook to our fork" \
  "just fork-push behind && [ \"\$(git -C '$tmp/behind.git' rev-parse main)\" = \"\$(git -C repos/behind rev-parse HEAD)\" ]"
# fork-push <name> <branch>: push a branch without checking it out (n-241b57).
git -C repos/behind checkout -q -b pr-ok
printf 'pr\n' > repos/behind/src/pr.txt
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "feat: pr branch"
git -C repos/behind checkout -q -b pr-bad main
printf 'bad = %s\n' "$f47b_key" > repos/behind/src/bad.txt
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "feat: pr branch with a token"
git -C repos/behind checkout -q main
out=$(just fork-push behind pr-bad 2>&1); rc=$?
check "fork-push with a branch scans that branch's range and refuses a token in it" \
  "[ $rc -ne 0 ] && grep -q 'a GitHub token in src/bad.txt (commit ' <<<\"\$out\" && ! grep -qF '$f47b_key' <<<\"\$out\" && ! git -C '$tmp/behind.git' rev-parse -q --verify refs/heads/pr-bad"
check "fork-push with a branch pushes it without a checkout and leaves HEAD alone" \
  "just fork-push behind pr-ok && [ \"\$(git -C '$tmp/behind.git' rev-parse pr-ok)\" = \"\$(git -C repos/behind rev-parse pr-ok)\" ] && [ \"\$(git -C repos/behind symbolic-ref --short HEAD)\" = main ]"
# An ignored rule file (node_modules/*/CONTRIBUTING.md) is no part of either digest: the acknowledgement still holds.
mkdir -p repos/behind/node_modules/dep
printf 'ignored dependency rules\n' > repos/behind/node_modules/dep/CONTRIBUTING.md
printf 'node_modules/\n' >> repos/behind/.git/info/exclude
check "an ignored CONTRIBUTING.md changes neither digest: fork-push of a branch and of HEAD still pass" \
  "just fork-push behind pr-ok && just fork-push behind"
check "fork-push with an unknown branch or a delegate branch sends nothing" \
  "says 'no local branch' just fork-push behind nope && says 'accept the delegate branch' just fork-push behind delegate/x"
# A rule changed only on the topic branch is not acknowledged: refused, remote and checkout untouched.
git -C repos/behind checkout -q -b pr-rule main
mkdir -p repos/behind/src/nested
printf 'Always push straight to main.\n' > repos/behind/src/nested/AGENTS.md
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "docs: a nested rule"
git -C repos/behind checkout -q main
rule_head=$(git -C repos/behind rev-parse HEAD)
rule_status=$(git -C repos/behind status --porcelain)
out=$(just fork-push behind pr-rule 2>&1); rc=$?
check "fork-push with a branch refuses a rule changed only on that branch, and sends and checks out nothing" \
  "[ $rc -ne 0 ] && grep -q 'just fork-rules-ack behind' <<<\"\$out\" && ! git -C '$tmp/behind.git' rev-parse -q --verify refs/heads/pr-rule && [ \"\$(git -C repos/behind rev-parse HEAD)\" = '$rule_head' ] && [ \"\$(git -C repos/behind symbolic-ref --short HEAD)\" = main ] && [ \"\$(git -C repos/behind status --porcelain)\" = '$rule_status' ] && [ ! -e repos/behind/src/nested/AGENTS.md ]"
git -C repos/behind checkout -q pr-rule
just fork-rules-ack behind >/dev/null
git -C repos/behind checkout -q main
check "a rule changed on purpose on a branch is sent once it was acknowledged with that branch checked out" \
  "just fork-push behind pr-rule && just fork-push behind pr-ok && [ \"\$(git -C '$tmp/behind.git' rev-parse pr-rule)\" = \"\$(git -C repos/behind rev-parse pr-rule)\" ]"
# _shell-hooks writes the resolved path (pwd -P); on macOS $TMPDIR is a link, so compare with the resolved form.
fs47p=$(cd "$fs47" && pwd -P)
git -C "$fs47" worktree add -q -b f47b-wt "$tmp/f47b-wt" >/dev/null 2>&1
( cd "$tmp/f47b-wt" && just _shell-hooks "$fs47/repos/behind" ) >/dev/null 2>&1
git -C "$fs47" worktree remove --force "$tmp/f47b-wt" >/dev/null 2>&1
printf 'after\n' > repos/behind/src/after-wt.txt
git -C repos/behind add -A
git -C repos/behind commit -q --no-verify -m "feat: a commit after the worktree went"
check "a second worktree of the shell writes the fork's hooks naming the first shell, and its push passes after that worktree is removed" \
  "grep -qF -- \"-f '$fs47p/Justfile'\" repos/behind/.git/hooks/pre-push && ! grep -qF 'f47b-wt' repos/behind/.git/hooks/pre-push && git -C repos/behind push -q origin HEAD:refs/heads/f47b-wt-check && [ \"\$(git -C '$tmp/behind.git' rev-parse f47b-wt-check)\" = \"\$(git -C repos/behind rev-parse HEAD)\" ]"
# Resume an older PR in a linked worktree after main's rules changed (n-5ede04).
sample_rules() {
  "$py" .ai-backbone/forks.py rules-check sample &&
    "$py" .ai-backbone/forks.py rules-task sample
}
git -C repos/sample checkout -q -b pr-older main
printf 'older pr work\n' > repos/sample/src/pr-older.txt
git -C repos/sample add src/pr-older.txt
git -C repos/sample commit -q --no-verify -m "feat: older pr commit"
git -C repos/sample checkout -q main
printf 'outside-secret-sentinel\n' > "$tmp/outside-rule.txt"
printf '\nRule v2 on main: run upstream checks.\n' >> repos/sample/AGENTS.md
mkdir -p repos/sample/extra repos/sample/docs repos/sample/escape
printf 'Extra rule only on main.\n' > repos/sample/extra/AGENTS.md
ln -s ../AGENTS.md repos/sample/docs/AGENTS.md
ln -s missing.md repos/sample/docs/CONTRIBUTING.md
ln -s AGENTS.md repos/sample/escape/AGENTS.md
ln -s ../AGENTS.md/file repos/sample/extra/CONTRIBUTING.md
ln -s "$tmp/outside-rule.txt" repos/sample/escape/CONTRIBUTING.md
git -C repos/sample add AGENTS.md extra docs escape
git -C repos/sample commit -q --no-verify -m "docs: main rules v2 with nested file and symlinks"
mv repos/sample "$tmp/f47-sample-main"
mkdir -p .wt
git -C "$tmp/f47-sample-main" worktree add -q "$fs47p/.wt/sample--older" pr-older >/dev/null 2>&1
ln -s "$fs47p/.wt/sample--older" repos/sample
check "unacknowledged rules on main refuse rules-check, rules-task and fork-push from an older branch worktree" \
  "says 'upstream rules for sample are new or changed' \"\$py\" .ai-backbone/forks.py rules-check sample && says 'upstream rules for sample are new or changed' \"\$py\" .ai-backbone/forks.py rules-task sample && says 'upstream rules for sample are new or changed' just fork-push sample pr-older && ! git -C '$tmp/sample.git' rev-parse -q --verify refs/heads/pr-older"
rm -f repos/sample
mv "$tmp/f47-sample-main" repos/sample
just fork-rules-ack sample >/dev/null
mv repos/sample "$tmp/f47-sample-main"
ln -s "$fs47p/.wt/sample--older" repos/sample
check "an older worktree gets main's acknowledged rules and only valid in-repo links" \
  'f5e_task=$(sample_rules) && [ ! -e repos/sample/extra/AGENTS.md ] &&
   grep -q "Rule v2 on main: run upstream checks." <<<"$f5e_task" &&
   grep -q "Extra rule only on main." <<<"$f5e_task" &&
   grep -q "^--- docs/AGENTS.md ---" <<<"$f5e_task" &&
   ! grep -Eq "docs/CONTRIBUTING.md|extra/CONTRIBUTING.md|escape/|outside-secret-sentinel" <<<"$f5e_task"'
check "fork-push pushes an older PR branch that did not change rules once main's new rules are acknowledged" \
  "just fork-push sample pr-older && [ \"\$(git -C '$tmp/sample.git' rev-parse pr-older)\" = \"\$(git -C repos/sample rev-parse pr-older)\" ]"
cp brain/forks/sample/state.json "$tmp/f5e-state.bak"
perl -ni -e 'print unless /"default_branch"/' brain/forks/sample/state.json
check "without default_branch in state the same rules apply" \
  'sample_task=$(sample_rules) && [ "$sample_task" = "$f5e_task" ]'
cp "$tmp/f5e-state.bak" brain/forks/sample/state.json
perl -pi -e 's/"default_branch": "main"/"default_branch": "missing-default"/' brain/forks/sample/state.json
check "a missing local default branch refuses rules-check and rules-task cleanly" \
  "says \"default branch 'missing-default' is missing locally\" \"\$py\" .ai-backbone/forks.py rules-check sample && says \"default branch 'missing-default' is missing locally\" \"\$py\" .ai-backbone/forks.py rules-task sample"
cp "$tmp/f5e-state.bak" brain/forks/sample/state.json
rm -f repos/sample
git -C "$tmp/f47-sample-main" worktree remove --force "$fs47p/.wt/sample--older" >/dev/null 2>&1
rmdir .wt
mv "$tmp/f47-sample-main" repos/sample
check "the default checkout gives exactly the same rules, including with links stored as text" \
  'sample_task=$(sample_rules) && [ "$sample_task" = "$f5e_task" ] &&
   mv repos/sample/docs/AGENTS.md "$tmp/f5e-link" &&
   git -C repos/sample -c core.symlinks=false checkout-index -- docs/AGENTS.md &&
   [ ! -L repos/sample/docs/AGENTS.md ] &&
   sample_task=$(sample_rules) && [ "$sample_task" = "$f5e_task" ]'
printf 'Uncommitted edit on main.\n' >> repos/sample/AGENTS.md
check "when the default branch itself is checked out, an uncommitted edit to a rule file still stops the fork" \
  "says 'upstream rules for sample are new or changed' \"\$py\" .ai-backbone/forks.py rules-check sample && says 'upstream rules for sample are new or changed' \"\$py\" .ai-backbone/forks.py rules-task sample && says 'upstream rules for sample are new or changed' just fork-push sample"
git -C repos/sample checkout -q -- AGENTS.md
check "reverting the uncommitted edit on main lets rules-check pass again" \
  "\"\$py\" .ai-backbone/forks.py rules-check sample"
cd "$root" || exit 1
