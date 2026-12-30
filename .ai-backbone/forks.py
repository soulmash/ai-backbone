#!/usr/bin/env python3
"""Local state and safety checks for the shared forks shell (spec 047)."""

import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

# LF on Windows too: native python writes CRLF, and `names` read by bash then gave
# "example\r", a fork name publish refused.
for _stream in (sys.stdout, sys.stderr):
    if hasattr(_stream, "reconfigure"):
        _stream.reconfigure(newline="\n")


class ForkError(Exception):
    pass


def shell_root():
    return Path.cwd().resolve()


def valid_name(name):
    if not re.fullmatch(r"[A-Za-z0-9._-]+", name or "") or name in (".", ".."):
        raise ForkError("a fork name may contain only letters, digits, dot, dash and underscore")
    return name


def repo_for(name):
    valid_name(name)
    root = shell_root()
    repos = (root / "repos").resolve()
    repo = (repos / name).resolve()
    # A fleet lane's repos/<name> links to the lane's own worktree at
    # .wt/<name>--<job> in the shell worktree (fleet.sh); every worker but a
    # sandboxed one gets that link, so agy found no fork there (2026-11-30).
    lane = (repos / name).is_symlink() and repo.parent == (root / ".wt").resolve() \
        and repo.name.startswith(name + "--")
    if (repo.parent != repos and not lane) or not repo.is_dir():
        raise ForkError(f"unknown fork '{name}'; add it with just fork <our-fork-url> <upstream-url>")
    return repo


def state_dir(name):
    valid_name(name)
    config = shell_root() / ".ai-backbone" / "project.toml"
    text = config.read_text(encoding="utf-8") if config.exists() else ""
    if re.search(r'^\s*layout\s*=\s*"group"\s*$', text, re.MULTILINE):
        return shell_root() / "brain" / name
    return shell_root() / "brain" / "forks" / name


def read_json(path, default=None):
    if not path.exists():
        return {} if default is None else default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ForkError(f"could not read private fork state {path.name}: {exc}") from exc


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    os.replace(str(temporary), str(path))


def run(args, cwd=None, timeout=120):
    try:
        result = subprocess.run(
            args,
            cwd=str(cwd) if cwd is not None else None,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ForkError(f"{args[0]} could not finish: {exc}") from exc
    if result.returncode:
        detail = result.stderr.strip().splitlines()
        suffix = f": {detail[-1]}" if detail else ""
        raise ForkError(f"{args[0]} refused the operation{suffix}")
    return result.stdout


def try_git(repo, *args):
    output = git_bytes(list(args), repo, optional=True)
    return output.decode("utf-8", "replace").strip()


def current_branch(repo, *, required=False):
    branch = try_git(repo, "symbolic-ref", "-q", "--short", "HEAD")
    if required and not branch:
        raise ForkError("the fork is on a detached HEAD; check out its default branch")
    return branch


def default_branch(repo):
    """Recover a missing state entry without mistaking a resumed topic for the default."""
    for remote in ("origin", "upstream"):
        prefix = f"refs/remotes/{remote}/"
        head = try_git(repo, "symbolic-ref", "-q", prefix + "HEAD")
        if head.startswith(prefix):
            return head[len(prefix):]
    for branch in ("main", "master"):
        if try_git(repo, "show-ref", "--verify", f"refs/heads/{branch}"):
            return branch
    return current_branch(repo, required=True)


def state_for(name):
    state = read_json(state_dir(name) / "state.json")
    if not state.get("default_branch"):
        state["default_branch"] = default_branch(repo_for(name))
    return state


def require_layout():
    config = shell_root() / ".ai-backbone" / "project.toml"
    text = config.read_text(encoding="utf-8") if config.exists() else ""
    if not re.search(r'^\s*layout\s*=\s*"forks"\s*$', text, re.MULTILINE):
        raise ForkError('this command needs layout = "forks" in .ai-backbone/project.toml')


def url_name(url):
    if not url or url.startswith("-"):
        raise ForkError("name both repository URLs")
    tail = url.rstrip("/").replace(":", "/").rsplit("/", 1)[-1]
    if tail.endswith(".git"):
        tail = tail[:-4]
    return valid_name(tail)


def add_fork(our_url, upstream_url):
    require_layout()
    if not upstream_url or upstream_url.startswith("-"):
        raise ForkError("name both repository URLs")
    name = url_name(our_url)
    repo = shell_root() / "repos" / name
    if repo.exists():
        raise ForkError(f"repos/{name} already exists")
    repo.parent.mkdir(parents=True, exist_ok=True)
    run(["git", "clone", "--origin", "origin", "--", our_url, str(repo)])
    try:
        run(["git", "remote", "add", "upstream", upstream_url], repo)
        state = {
            "name": name,
            "origin": our_url,
            "upstream": upstream_url,
            "default_branch": current_branch(repo, required=True),
        }
        state["rules_digest"] = digest_blobs(rule_blobs(repo))
        write_json(state_dir(name) / "state.json", state)
        ignore = shell_root() / ".gitignore"
        old = ignore.read_text(encoding="utf-8") if ignore.exists() else ""
        if "repos/" not in old.splitlines():
            with ignore.open("a", encoding="utf-8", newline="\n") as handle:
                if old and not old.endswith("\n"):
                    handle.write("\n")
                handle.write("repos/\n")
    except Exception:
        # A refused clone is left for inspection; no remote write or cleanup is attempted.
        raise
    print(f"Added {name} in repos/{name}/ with origin and upstream.")
    print(f"Read its rules, then acknowledge them: just fork-rules-ack {name}")


def sync_fork(name):
    require_layout()
    repo = repo_for(name)
    state = state_for(name)
    branch = state["default_branch"]
    if current_branch(repo) != branch:
        raise ForkError(f"check out the default branch {branch}; topic branches are left alone")
    if run(["git", "status", "--porcelain"], repo).strip():
        raise ForkError("the fork has unsaved work; nothing was synchronized")
    run(["git", "fetch", "--no-tags", "upstream"], repo)
    upstream = f"refs/remotes/upstream/{branch}"
    run(["git", "rev-parse", "--verify", upstream], repo)
    result = subprocess.run(
        ["git", "merge-base", "--is-ancestor", "HEAD", upstream],
        cwd=str(repo), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL, timeout=30,
    )
    if result.returncode != 0:
        raise ForkError("the default branch has diverged from upstream; merge, rebase and force are refused")
    before = run(["git", "rev-parse", "HEAD"], repo).strip()
    after = run(["git", "rev-parse", upstream], repo).strip()
    if before != after:
        run(["git", "merge", "--ff-only", upstream], repo)
    print(f"Fast-forwarded {name}/{branch} to upstream/{branch}. Nothing was pushed.")
    print(f"Push is a separate approved step: just fork-push {name}")


def git_bytes(args, repo, *, data=b"", optional=False):
    try:
        result = subprocess.run(
            ["git"] + args, cwd=str(repo), input=data,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ForkError(f"git could not finish: {exc}") from exc
    if result.returncode:
        if optional:
            return b""
        raise ForkError(f"git {args[0]} failed: {result.stderr.decode('utf-8', 'replace').strip()}")
    return result.stdout


def tree_rule(repo, rev, path):
    # One request per file: a link error's payload cannot become the next header.
    # Not -z: git learned it in 2.38, and Ubuntu 22.04 has 2.34.
    if b"\n" in path:
        raise ForkError(f"a rule file's path holds a line break: {path!r}")
    query = rev.encode() + b":" + path
    answer = git_bytes(["cat-file", "--batch", "--follow-symlinks"], repo, data=query + b"\n")
    header, _, body = answer.partition(b"\n")
    if answer == query + b" missing\n":
        return None
    if header.startswith((b"symlink ", b"dangling ", b"loop ", b"notdir ")):
        return None
    _, kind, size = header.split()
    if len(body) != int(size) + 1 or not body.endswith(b"\n"):
        raise ForkError("incomplete git cat-file response")
    return body[:-1] if kind == b"blob" else None


def rule_blobs(repo, rev=""):
    """Read tracked rules from a tree, or include local edits in the checkout."""
    args = ["ls-tree", "-r", "-z", rev] if rev else ["ls-files", "-s", "-z"]
    rules = {}
    for entry in git_bytes(args, repo).split(b"\0"):
        meta, _, path = entry.partition(b"\t")
        if path.rsplit(b"/", 1)[-1] in (b"AGENTS.md", b"CONTRIBUTING.md"):
            rules[path] = meta.startswith(b"120000 ")
    root = Path(repo).resolve()
    found = []
    for path, link in sorted(rules.items()):
        name = path.decode("utf-8", "replace")
        file = root / name
        if rev:
            data = tree_rule(repo, rev, path)
        else:
            try:
                real = file.resolve(strict=True)
                real.relative_to(root)
            except (OSError, ValueError, RuntimeError):
                continue
            if not real.is_file():
                continue
            # With core.symlinks=false the checkout contains only the link text.
            data = tree_rule(repo, "HEAD", path) if link and not file.is_symlink() else real.read_bytes()
        if data is not None:
            found.append((name, data))
    return found


def digest_blobs(blobs):
    digest = hashlib.sha256()
    for name, data in blobs:
        data = data.replace(b"\r\n", b"\n")  # a checkout with autocrlf and the stored blob must agree
        digest.update(name.encode("utf-8") + b"\0" + data + b"\0")
    return digest.hexdigest()


def default_rules(repo, state):
    branch = state["default_branch"]
    if current_branch(repo) == branch:
        return rule_blobs(repo)
    ref = f"refs/heads/{branch}"
    if not try_git(repo, "show-ref", "--verify", ref):
        raise ForkError(f"default branch '{branch}' is missing locally; fetch or restore it before checking rules")
    return rule_blobs(repo, ref)


def rules_check(name, branch=""):
    repo = repo_for(name)
    state = state_for(name)
    ack = state.get("rules_ack")
    default = state["default_branch"]
    blobs = default_rules(repo, state)
    if not ack or ack != digest_blobs(blobs):
        raise ForkError(
            f"upstream rules for {name} are new or changed; delegation, pushing and posting stop until "
            f"you read them and run just fork-rules-ack {name}"
        )
    if branch and branch != default:
        ref = f"refs/heads/{branch}"
        if not try_git(repo, "show-ref", "--verify", ref):
            raise ForkError(f"local branch '{branch}' does not exist in {name}")
        topic = digest_blobs(rule_blobs(repo, ref))
        if topic not in (ack, state.get("rules_ack_topic")):
            base = try_git(repo, "merge-base", f"refs/heads/{default}", ref)
            if not base or topic != digest_blobs(rule_blobs(repo, base)):
                raise ForkError(
                    f"upstream rules for {name} are new or changed on branch {branch}; "
                    f"check that branch out, read them and run just fork-rules-ack {name}"
                )
    return blobs


def rules_ack(name):
    repo = repo_for(name)
    state = state_for(name)
    blobs = default_rules(repo, state)
    if not blobs:
        print(f"{name}: no AGENTS.md or CONTRIBUTING.md; use the smallest relevant upstream checks.")
    else:
        print(f"Rules acknowledged for {name}:")
        for relative, _ in blobs:
            print(f"  {relative}")
    state["rules_digest"] = digest_blobs(blobs)
    state["rules_ack"] = state["rules_digest"]
    topic = current_branch(repo)
    if topic and topic != state["default_branch"]:
        # A pull request may change a rule file on purpose: its own rules are read here too.
        state["rules_ack_topic"] = digest_blobs(rule_blobs(repo, f"refs/heads/{topic}"))
        print(f"  and those of the checked-out branch {topic}")
    write_json(state_dir(name) / "state.json", state)


def rules_task(name):
    blobs = rules_check(name)
    parts = [
        f"Fork: {name}. Work only inside this repository; the other forks are outside the task.",
        "The following upstream instructions are restrictions for this task, in path order; a nearer file wins:",
    ]
    texts = []
    for relative, data in blobs:
        text = data.replace(b"\r\n", b"\n").decode("utf-8", "replace")
        texts.append(text)
        parts.append(f"--- {relative} ---\n{text}")
    combined = "\n".join(texts)
    if not re.search(r"(?i)\b(build|test|check|lint|ci)\b", combined):
        parts.append(
            "The upstream rules are silent about verification: run the smallest relevant checks with the "
            "upstream's own toolchain, and report any check you could not run."
        )
    return "\n\n".join(parts)


def fork_names():
    repos = shell_root() / "repos"
    if not repos.is_dir():
        return []
    names = []
    for path in sorted(repos.iterdir()):
        if path.is_dir() and (state_dir(path.name) / "state.json").exists():
            names.append(valid_name(path.name))
    return names


def repository_slug(url):
    tail = url.rstrip("/")
    if ":" in tail and "://" not in tail:
        tail = tail.split(":", 1)[1]
    else:
        tail = re.sub(r"^[a-z]+://[^/]+/", "", tail)
    if tail.endswith(".git"):
        tail = tail[:-4]
    return tail


def forge_command():
    fake = os.environ.get("AI_BACKBONE_FORK_FORGE")
    if fake:
        if fake.endswith(".py"):
            return [sys.executable, fake]
        return [fake]
    if os.environ.get("AI_BACKBONE_OFFLINE"):
        raise ForkError("offline mode is on; no refresh was attempted")
    return ["gh", "api"]


def forge_api(state, endpoint):
    command = forge_command()
    if len(command) == 1:
        command += ["api"]
    env = dict(os.environ, GH_PAGER="cat")
    try:
        result = subprocess.run(
            command + [endpoint], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace",
            timeout=30, env=env,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ForkError(f"the forge could not be read: {exc}") from exc
    if result.returncode:
        raise ForkError("the forge refused the refresh; the previous cache was left unchanged")
    try:
        return json.loads(result.stdout)
    except ValueError as exc:
        raise ForkError("the forge returned invalid JSON; the previous cache was left unchanged") from exc


# Our share of the upstream CI queue above which a new pull request only adds to the jam.
QUEUE_HOLD_OURS = 50
QUEUE_HOLD_SHARE = 0.2
# The most queued runs read to count ours: 100 a page, so the cost of a refresh stays bounded.
QUEUE_PAGES = 7
CHECK_FAILED = ("failure", "cancelled", "timed_out", "action_required")


def forge_api_soft(state, endpoint):
    """A forge answer where a refusal only leaves the answer out; the pull-request list stays strict."""
    try:
        return forge_api(state, endpoint)
    except ForkError:
        return None


def pull_checks(state, upstream_slug, number, sha):
    """Merge state and check-run counts of one pull request; None where the forge would not say."""
    detail = forge_api_soft(state, f"repos/{upstream_slug}/pulls/{number}")
    merge_state = detail.get("mergeable_state") if isinstance(detail, dict) else None
    sha = sha or (((detail or {}).get("head") or {}).get("sha") if isinstance(detail, dict) else None)
    queued = 0
    failed = []
    if sha:
        runs = forge_api_soft(state, f"repos/{upstream_slug}/commits/{sha}/check-runs?per_page=100")
        for run_ in (runs.get("check_runs") or []) if isinstance(runs, dict) else []:
            status, conclusion = run_.get("status"), run_.get("conclusion")
            if status in ("queued", "in_progress", "waiting", "pending"):
                queued += 1
            elif conclusion in CHECK_FAILED:
                failed.append(run_.get("name") or "a check")
    return {"merge_state": merge_state, "checks_waiting": queued, "checks_failed": failed}


def queue_state(state, upstream_slug, owner):
    """The upstream queue: runs waiting, and how many of them are ours; None where it cannot be read."""
    first = forge_api_soft(state, f"repos/{upstream_slug}/actions/runs?status=queued&per_page=100&page=1")
    if not isinstance(first, dict) or "total_count" not in first:
        return None
    total = int(first.get("total_count") or 0)
    ours = 0
    seen = 0
    page, answer = 1, first
    while True:
        runs = answer.get("workflow_runs") or [] if isinstance(answer, dict) else []
        seen += len(runs)
        ours += sum(1 for item in runs if owner and ((item.get("actor") or {}).get("login") or "").lower() == owner.lower())
        if len(runs) < 100 or seen >= total or page >= QUEUE_PAGES:
            break
        page += 1
        answer = forge_api_soft(state, f"repos/{upstream_slug}/actions/runs?status=queued&per_page=100&page={page}")
        if not isinstance(answer, dict):
            break
    return {"queued": total, "ours": ours, "ours_is_lower_bound": seen < total}


def refresh_one(name):
    repo = repo_for(name)
    state = state_for(name)
    branch = state["default_branch"]
    if not os.environ.get("AI_BACKBONE_FORK_FORGE") and os.environ.get("AI_BACKBONE_OFFLINE"):
        raise ForkError("offline mode is on; no refresh was attempted")
    run(["git", "fetch", "--no-tags", "upstream"], repo)
    upstream = f"refs/remotes/upstream/{branch}"
    counts = run(["git", "rev-list", "--left-right", "--count", f"{branch}...{upstream}"], repo).split()
    if len(counts) != 2:
        raise ForkError("could not measure upstream lag")
    upstream_slug = repository_slug(state["upstream"])
    fork_slug = repository_slug(state["origin"])
    pulls = forge_api(state, f"repos/{upstream_slug}/pulls?state=open")
    if not isinstance(pulls, list):
        raise ForkError("the forge's pull-request answer was not a list")
    open_prs = []
    comments = 0
    for pull in pulls:
        head = pull.get("head") or {}
        head_repo = head.get("repo") or {}
        owner = head_repo.get("full_name")
        if owner and owner != fork_slug:
            continue
        number = pull.get("number")
        entry = {"number": number, "title": pull.get("title", "")}
        open_prs.append(entry)
        if number is None:
            continue
        entry.update(pull_checks(state, upstream_slug, number, head.get("sha")))
        issue_comments = forge_api(state, f"repos/{upstream_slug}/issues/{number}/comments")
        review_comments = forge_api(state, f"repos/{upstream_slug}/pulls/{number}/comments")
        comments += len(issue_comments) if isinstance(issue_comments, list) else 0
        comments += len(review_comments) if isinstance(review_comments, list) else 0
    queue = queue_state(state, upstream_slug, fork_owner(repo)) if any("merge_state" in p for p in open_prs) else None
    now = dt.datetime.now(dt.timezone.utc)
    cache = {
        "refreshed_at": now.isoformat(),
        "refreshed_epoch": int(now.timestamp()),
        "local_ahead": int(counts[0]),
        "upstream_ahead": int(counts[1]),
        "open_prs": open_prs,
        "review_comments": comments,
        "upstream_queue": queue,
    }
    write_json(state_dir(name) / "cache.json", cache)
    print(f"{name}: upstream {cache['upstream_ahead']} ahead; {len(open_prs)} open PR(s); {comments} review comment(s); cached now.")


def refresh(names):
    require_layout()
    selected = names or fork_names()
    if not selected:
        raise ForkError("there are no forks to refresh")
    for name in selected:
        refresh_one(name)


def cache_age(cache, now=None):
    if not cache:
        return "cache never refreshed"
    try:
        then = int(cache["refreshed_epoch"])
    except (KeyError, TypeError, ValueError):
        return "cache age unknown"
    current = int(time.time()) if now is None else now
    seconds = max(0, current - then)
    if seconds < 60:
        age = "just now"
    elif seconds < 3600:
        age = f"{seconds // 60}m old"
    elif seconds < 86400:
        age = f"{seconds // 3600}h old"
    else:
        age = f"{seconds // 86400}d old"
    return f"cache {age}" + ("; stale" if seconds >= 86400 else "")


def summary_one(name, now=None):
    repo = repo_for(name)
    branch = current_branch(repo) or "detached HEAD"
    unsaved = len([line for line in run(["git", "status", "--porcelain"], repo).splitlines() if line])
    try:
        cache = read_json(state_dir(name) / "cache.json")
    except ForkError:
        cache = {}
    if cache:
        lag = f"upstream ahead {cache.get('upstream_ahead', '?')}, local ahead {cache.get('local_ahead', '?')}"
        prs = len(cache.get("open_prs", []))
        comments = cache.get("review_comments", "?")
    else:
        lag = "upstream lag unknown"
        prs = "?"
        comments = "?"
    state = state_for(name)
    rule_state = (
        "rules acknowledged"
        if state.get("rules_ack") == digest_blobs(default_rules(repo, state))
        else "RULES CHANGED; acknowledge before delegate or push"
    )
    line = (
        f"{name}: branch {branch}; unsaved {unsaved}; {lag}; open PRs {prs}; "
        f"review comments {comments}; {cache_age(cache, now)}; {rule_state}"
    )
    return chr(10).join([line] + merge_problems(name, cache))


def numbers(items, limit=8):
    shown = ", ".join(f"#{n}" for n in items[:limit])
    return shown + (f" and {len(items) - limit} more" if len(items) > limit else "")


def merge_problems(name, cache):
    """Plain lines for what keeps our pull requests from merging, read from the cache; nothing when clean."""
    prs = [p for p in cache.get("open_prs", []) if p.get("merge_state") is not None or p.get("checks_failed")]
    lines = []
    conflict = [p["number"] for p in prs if p.get("merge_state") == "dirty"]
    failed = [p for p in prs if p.get("checks_failed")]
    waiting = [p["number"] for p in prs if p.get("checks_waiting") and not p.get("checks_failed")
               and p.get("merge_state") != "dirty"]
    blocked = [p["number"] for p in prs if p.get("merge_state") == "blocked"]
    if waiting:
        lines.append(f"{name}: {len(waiting)} of our PRs wait: checks wait for upstream runners ({numbers(waiting)})")
    for p in failed:
        lines.append(f"{name}: #{p['number']} failed check {', '.join(sorted(set(p['checks_failed'])))}")
    if conflict:
        lines.append(f"{name}: {numbers(conflict)} {'has' if len(conflict) == 1 else 'have'} a conflict with the base branch")
    review = [n for n in blocked if n not in waiting and n not in [p["number"] for p in failed]]
    if review:
        lines.append(f"{name}: {len(review)} of our PRs blocked by upstream rules, not by checks ({numbers(review)})")
    queue = cache.get("upstream_queue") or {}
    ours, total = queue.get("ours", 0) or 0, queue.get("queued", 0) or 0
    if total and (ours >= QUEUE_HOLD_OURS or ours >= QUEUE_HOLD_SHARE * total):
        more = "at least " if queue.get("ours_is_lower_bound") else ""
        lines.append(f"{name}: upstream CI queue {total} runs, {more}{ours} ours: hold new PRs until it drains")
    return lines


def summary():
    require_layout()
    names = fork_names()
    if not names:
        print("no forks registered")
        return
    now = int(time.time())
    for name in names:
        try:
            print(summary_one(name, now))
        except ForkError as exc:
            print(f"{name}: summary unavailable: {exc}")


def branch_slug(branch):
    slug = re.sub(r"[^A-Za-z0-9._-]+", "-", branch).strip("-.")
    if not slug:
        raise ForkError("a pull-request draft needs a branch name")
    return slug


def comment_number(value):
    """The issue or pull-request number a comment draft targets; anything else is refused."""
    if not re.fullmatch(r"[1-9][0-9]{0,8}", value or ""):
        raise ForkError("a comment draft targets an issue or pull-request number, such as 12")
    return value


def draft_path(name, kind, branch=""):
    if kind not in ("issue", "pr", "comment"):
        raise ForkError("the draft kind is issue, pr or comment")
    if kind == "comment":
        return state_dir(name) / "drafts" / f"comment-{comment_number(branch)}.json"
    if kind == "pr":
        return state_dir(name) / "drafts" / f"pr-{branch_slug(branch)}.json"
    return state_dir(name) / "drafts" / "issue.json"


def remote_slug(url):
    """owner/repo for an https, ssh:// or scp-style remote; None for a local path."""
    url = (url or "").strip()
    if re.match(r"^[a-z][a-z0-9+.-]*://[^/]+/", url):
        tail = re.sub(r"^[a-z][a-z0-9+.-]*://[^/]+/", "", url)
    elif re.match(r"^[^/:]+:[^/]", url):
        tail = url.split(":", 1)[1]
    else:
        return None
    tail = tail.rstrip("/")
    if tail.endswith(".git"):
        tail = tail[:-4]
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", tail):
        return None
    return tail


def fork_owner(repo):
    try:
        url = run(["git", "remote", "get-url", "origin"], repo).strip()
    except ForkError:
        return None
    slug = remote_slug(url)
    return slug.split("/", 1)[0] if slug else None


def pr_head(repo, target, branch):
    """The head a pull request into target needs: owner:branch unless target is the fork itself."""
    if ":" in branch:
        return branch
    try:
        url = run(["git", "remote", "get-url", "origin"], repo).strip()
    except ForkError:
        url = ""
    slug = remote_slug(url)
    if slug and slug.lower() == target.lower():
        return branch
    if not slug:
        raise ForkError(
            f"the fork owner could not be read from the origin remote ({url or 'none'}); a pull request "
            f"into {target} needs head '<fork-owner>:{branch}', and a bare branch is refused"
        )
    return f"{slug.split('/', 1)[0]}:{branch}"


def draft_digest(draft):
    keys = ["kind", "target", "title", "body", "base", "branch"]
    if "head" in draft:
        keys.append("head")
    if "repo" in draft:
        keys.append("repo")
    fields = {key: draft.get(key, "") for key in keys}
    encoded = json.dumps(fields, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def create_draft(name, kind, target, title, body_file, base="", branch=""):
    require_layout()
    repo = repo_for(name)
    rules_check(name)
    if os.environ.get("AI_BACKBONE_FORK_WORKER"):
        raise ForkError("a worker can never create an approved forge draft")
    if kind == "pr" and (not base or not branch):
        raise ForkError("a pull-request draft records both base and branch")
    if kind == "issue" and (base or branch):
        raise ForkError("an issue draft has no base or branch")
    if kind == "comment":
        if base or branch:
            raise ForkError("a comment draft has no base or branch")
        if title:
            raise ForkError("a comment has no title; pass an empty title \"\"")
        comment_number(target)
    elif not target or not title:
        raise ForkError("a draft records a target and a title")
    try:
        body = Path(body_file).read_text(encoding="utf-8")
    except OSError as exc:
        raise ForkError(f"could not read the exact draft body: {exc}") from exc
    draft = {
        "kind": kind,
        "target": target,
        "title": title,
        "body": body,
        "base": base,
        "branch": branch,
        "approved_digest": "",
    }
    if kind == "comment":
        draft["repo"] = comment_repo(name)
        write_json(draft_path(name, kind, target), draft)
        print(f"Drafted a comment on {draft['repo']}#{target}. Read the exact text, then run just fork-approve {name} comment {target}.")
        return
    if kind == "pr":
        draft["head"] = pr_head(repo, target, branch)
        migrate_legacy_pr(name)
        path = draft_path(name, kind, branch)
        old = read_json(path, default={})
        if old and old.get("branch") != branch:
            raise ForkError(f"{path.name} already holds the draft for branch {old.get('branch')}; pick another branch name")
        write_json(path, draft)
        print(f"Drafted pr {draft['head']} into {target}. Read the exact text, then run just fork-approve {name} pr {branch}.")
        return
    write_json(draft_path(name, kind), draft)
    print(f"Drafted {kind} for {target}. Read the exact text, then run just fork-approve {name} {kind}.")


def comment_repo(name):
    """owner/repo of the fork's recorded upstream; a comment goes only there."""
    slug = remote_slug(state_for(name).get("upstream", ""))
    if not slug:
        raise ForkError("the upstream of this fork is not an owner/repo address, so a comment has no place to go")
    return slug


def require_comment_place(name, draft, number):
    """A comment draft is sent only to the number asked for, in the fork's current upstream."""
    if draft.get("kind") != "comment":
        return
    if draft.get("target") != number:
        raise ForkError(f"this draft targets #{draft.get('target')}, not #{number}; draft it again under its own number")
    if draft.get("repo") != comment_repo(name):
        raise ForkError(f"this draft is for {draft.get('repo')}, not the fork's upstream {comment_repo(name)}; draft it again")


def migrate_legacy_pr(name):
    """Move the old single drafts/pr.json to its per-branch name once; a moved unposted draft needs approval again."""
    legacy = state_dir(name) / "drafts" / "pr.json"
    if not legacy.exists():
        return
    draft = read_json(legacy, default={})
    branch = draft.get("branch", "")
    if not branch:
        raise ForkError("drafts/pr.json records no branch; draft that pull request again")
    path = draft_path(name, "pr", branch)
    if path.exists():
        raise ForkError(f"both drafts/pr.json and drafts/{path.name} exist; keep one of them")
    if not draft.get("posted") and "head" not in draft:
        try:
            draft["head"] = pr_head(repo_for(name), draft.get("target", ""), branch)
        except ForkError:
            pass
        draft["approved_digest"] = ""
    write_json(path, draft)
    legacy.unlink()


def load_draft(name, kind, branch=""):
    """The draft and the file it came from; with no branch, the single pending pr draft."""
    if kind == "pr":
        migrate_legacy_pr(name)
        if not branch:
            pending = []
            for path in sorted((state_dir(name) / "drafts").glob("pr-*.json")):
                candidate = read_json(path, default={})
                if candidate and not candidate.get("posted"):
                    pending.append((candidate.get("branch", path.stem[3:]), candidate, path))
            if not pending:
                raise ForkError("no pending pr draft; create one with just fork-draft")
            if len(pending) > 1:
                raise ForkError("several pending pr drafts; name the branch: " + ", ".join(p[0] for p in pending))
            return pending[0][1], pending[0][2]
    path = draft_path(name, kind, branch)
    draft = read_json(path, default={})
    if not draft:
        what = {"pr": f"pr draft for branch {branch}", "comment": f"comment draft for #{branch}"}.get(kind, f"{kind} draft")
        raise ForkError(f"no {what}; create one with just fork-draft")
    return draft, path


def show_approval(draft):
    print(f"Approve exact {draft['kind']} text:")
    if draft["kind"] == "comment":
        print(f"target: {draft['repo']}#{draft['target']}")
    else:
        print(f"target: {draft['target']}")
        print(f"title: {draft['title']}")
    if draft["kind"] == "pr":
        print(f"base: {draft['base']}")
        print(f"branch: {draft['branch']}")
        print(f"head: {draft.get('head', '(unknown)')}")
    print("body begins (the markers are not part of it):")
    print(draft["body"], end="" if draft["body"].endswith("\n") else "\n")
    print("body ends")


def require_head(draft):
    if draft["kind"] == "pr" and not draft.get("head"):
        raise ForkError(
            f"the fork owner for branch {draft.get('branch')} is unknown, and a bare branch into "
            f"{draft.get('target')} is refused; set origin to the fork's https or ssh URL and draft it again"
        )


def approve_draft(name, kind, branch=""):
    require_layout()
    if os.environ.get("AI_BACKBONE_FORK_WORKER"):
        raise ForkError("a worker can never approve a forge post")
    draft, path = load_draft(name, kind, branch)
    require_comment_place(name, draft, branch)
    if draft.get("posted"):
        raise ForkError("this draft was already posted")
    require_head(draft)
    show_approval(draft)
    draft["approved_digest"] = draft_digest(draft)
    write_json(path, draft)
    which = {"pr": f"pr {draft['branch']}", "comment": f"comment {draft['target']}"}.get(kind, kind)
    print(f"Approved the exact {kind}; only just fork-post {name} {which} may send it.")


def forge_post(endpoint, payload):
    command = forge_command()
    if len(command) == 1:
        command += ["api"]
    command += ["--method", "POST", endpoint, "--input", "-"]
    env = dict(os.environ, GH_PAGER="cat")
    try:
        result = subprocess.run(
            command, input=json.dumps(payload, ensure_ascii=False), stdin=None,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf-8", errors="replace", timeout=30, env=env,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ForkError(f"the forge post could not finish: {exc}") from exc
    if result.returncode:
        raise ForkError("the forge refused the post")
    try:
        answer = json.loads(result.stdout)
    except ValueError as exc:
        raise ForkError("the forge returned invalid JSON after the post") from exc
    return answer


def post_draft(name, kind, branch=""):
    require_layout()
    if os.environ.get("AI_BACKBONE_FORK_WORKER"):
        raise ForkError("a worker can never post an issue or pull request")
    rules_check(name)
    draft, path = load_draft(name, kind, branch)
    require_comment_place(name, draft, branch)
    if draft.get("posted"):
        raise ForkError("this draft was already posted")
    require_head(draft)
    if not draft.get("approved_digest") or draft["approved_digest"] != draft_digest(draft):
        raise ForkError("the target, title, body, base, branch, head or repository differs from the approved exact text; nothing was posted")
    payload = {"title": draft["title"], "body": draft["body"]}
    if kind == "comment":
        payload = {"body": draft["body"]}
        endpoint = f"repos/{draft['repo']}/issues/{draft['target']}/comments"
    elif kind == "pr":
        payload.update({"base": draft["base"], "head": draft["head"]})
        endpoint = f"repos/{draft['target']}/pulls"
    else:
        endpoint = f"repos/{draft['target']}/issues"
    answer = forge_post(endpoint, payload)
    draft["posted"] = {
        "number": answer.get("number", answer.get("id")),
        "url": answer.get("html_url", ""),
        "at": dt.datetime.now(dt.timezone.utc).isoformat(),
    }
    write_json(path, draft)
    print(f"Posted {kind} {draft['posted']['number'] or '(no number returned)'} with the approved exact text.")


def main(argv):
    if not argv:
        raise ForkError("name a fork operation")
    command, args = argv[0], argv[1:]
    if command == "add" and len(args) == 2:
        add_fork(args[0], args[1])
    elif command == "sync" and len(args) == 1:
        sync_fork(args[0])
    elif command == "refresh" and len(args) <= 1:
        refresh(args)
    elif command == "rules-check" and len(args) in (1, 2):
        rules_check(*args)
    elif command == "rules-ack" and len(args) == 1:
        rules_ack(args[0])
    elif command == "rules-task" and len(args) == 1:
        print(rules_task(args[0]))
    elif command == "names" and not args:
        for name in fork_names():
            print(name)
    elif command == "summary" and not args:
        summary()
    elif command == "draft" and len(args) in (5, 7):
        create_draft(*args)
    elif command == "approve" and len(args) in (2, 3):
        approve_draft(*args)
    elif command == "post" and len(args) in (2, 3):
        post_draft(*args)
    else:
        raise ForkError("unknown fork operation or arguments")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except ForkError as exc:
        print(f"refuses: {exc}", file=sys.stderr)
        sys.exit(1)
