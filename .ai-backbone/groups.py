#!/usr/bin/env python3
"""Configuration and per-project shell folders for a group layout."""

from pathlib import Path
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tomllib
import urllib.parse

sys.path.insert(0, str(Path(__file__).resolve().parent))
import profile_check  # noqa: E402  (spec 052: the public profile and the leak lists, shared with just publish)

# LF on Windows too: native python writes CRLF, and bash then read every path
# and project name with a trailing \r (`names`, `read-deny`, `kind`).
for _stream in (sys.stdout, sys.stderr):
    if hasattr(_stream, "reconfigure"):
        _stream.reconfigure(newline="\n")


class GroupError(Exception):
    pass


def valid_name(name):
    if not re.fullmatch(r"[A-Za-z0-9._-]+", name or "") or name in (".", ".."):
        raise GroupError("a project name may contain only letters, digits, dot, dash and underscore")
    return name


def read_config(root):
    path = root / ".ai-backbone" / "project.toml"
    try:
        with path.open("rb") as handle:
            config = tomllib.load(handle)
    except FileNotFoundError as exc:
        raise GroupError("a group needs .ai-backbone/project.toml") from exc
    except (OSError, tomllib.TOMLDecodeError) as exc:
        raise GroupError(f"could not read the group configuration: {exc}") from exc
    if "public_check" in config and not isinstance(config["public_check"], bool):
        raise GroupError("public_check must be true or false")
    return config


# A repository that is the backbone itself (its own core and self-test at the
# root) sits in a group's repos/ as a project of kind "backbone": registered
# with kind = "backbone", or found there unregistered. It is namable by
# delegate, test, lint, save and repo-check; `just test <name>` runs its
# self-test; it is never public-checked, stripped or repaired (a strip would
# take its own core away), never part of the one-project default, and keeps
# its own hooks. The table kind is the only part a person writes.
BACKBONE_FILES = (".ai-backbone/core.just", ".ai-backbone/self-test.sh")


def is_backbone_repo(repo):
    return all((repo / relative).is_file() for relative in BACKBONE_FILES)


def projects(root, allow_empty=False):
    config = read_config(root)
    if config.get("layout") != "group":
        raise GroupError('this command needs layout = "group" in .ai-backbone/project.toml')
    tables = config.get("repos", {})
    if not isinstance(tables, dict):
        raise GroupError("a group needs at least one [repos.<name>] table")
    checked = {}
    for name, table in tables.items():
        valid_name(name)
        if not isinstance(table, dict):
            raise GroupError(f"repos.{name} must be a table")
        kind = table.get("kind")
        visibility = table.get("visibility")
        remote = table.get("remote")
        upstream = table.get("upstream")
        if kind not in ("own", "fork", "backbone"):
            raise GroupError(f"repos.{name}.kind must be own, fork or backbone")
        if kind == "backbone":
            if visibility is not None and visibility not in ("public", "private"):
                raise GroupError(f"repos.{name}.visibility must be public or private")
            if remote is not None and not isinstance(remote, str):
                raise GroupError(f"repos.{name}.remote must be a string")
        else:
            if visibility not in ("public", "private"):
                raise GroupError(f"repos.{name}.visibility must be public or private")
            if not isinstance(remote, str) or (kind == "fork" and not remote.strip()):
                raise GroupError(f"repos.{name}.remote must be a string; a fork's remote must not be empty")
            if kind == "fork" and (not isinstance(upstream, str) or not upstream.strip()):
                raise GroupError(f"repos.{name}.upstream is required for a fork")
        if "public_check" in table and not isinstance(table["public_check"], bool):
            raise GroupError(f"repos.{name}.public_check must be true or false")
        checked[name] = dict(table)
    folder = root / "repos"
    for repo in sorted(folder.iterdir()) if folder.is_dir() else []:
        if repo.is_dir() and is_backbone_repo(repo):
            entry = checked.setdefault(repo.name, {"kind": "backbone", "detected": True})
            # A registered "own" table naming the backbone must not let a
            # strip or a public check reach its files either.
            entry["kind"] = "backbone"
    for entry in checked.values():
        if entry["kind"] == "backbone":
            entry["public_check"] = False
    # Spec 048: setup and group-add may start with no projects; resolution may not.
    if not checked and not allow_empty:
        raise GroupError("a group needs at least one [repos.<name>] table")
    return checked


def default_name(configured):
    # The one-project default counts only the group's own projects: the
    # backbone beside one of them never makes the name required.
    plain = [name for name, table in configured.items() if table["kind"] != "backbone"]
    if len(plain) != 1:
        raise GroupError("name the project: " + ", ".join(configured))
    return plain[0]


def resolve(root, name=""):
    configured = projects(root)
    if not name:
        name = default_name(configured)
    if name not in configured:
        raise GroupError(f"unknown project '{name}'")
    repo = root / "repos" / name
    if not repo.is_dir():
        raise GroupError(f"repos/{name} is missing")
    return name


def resolve_run(root, name=""):
    # The test and lint route: a configured project, or any repository directly
    # under repos/ — the backbone's own is found there by its files (above),
    # and `just save <name>` reaches any of them (2026-11-23). Running
    # a recipe reads nothing of the shell, so the table's entry is not needed
    # for this; publish and workers keep the strict resolve.
    configured = projects(root)
    if not name:
        name = default_name(configured)
    if name in configured:
        if not (root / "repos" / name).is_dir():
            raise GroupError(f"repos/{name} is missing")
        return name
    plain = name not in (".", "..") and "/" not in name and \
        all(c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-" for c in name)
    if plain and (root / "repos" / name).is_dir():
        return name
    raise GroupError(f"unknown project '{name}'")


def kind_of(root, name):
    return projects(root).get(name, {}).get("kind", "own")


def test_recipe(root, name):
    # The backbone's tests are its self-test; every other repository's are `test`.
    return "self-test" if kind_of(root, name) == "backbone" else "test"


def refuse_backbone(root, name, action):
    if kind_of(root, name) == "backbone":
        raise GroupError(
            f"repos/{name} is the backbone itself; it keeps its own core and hooks, "
            f"so there is nothing to {action}. Nothing changed."
        )


def limit_paths(root, name):
    resolve(root, name)
    configured = projects(root)
    read_allow = [
        root / "AGENTS.md",
        root / "docs" / "specs" / name / "**",
        root / "docs" / "adr" / name / "**",
        root / "docs" / "rules" / f"{name}.md",
        root / "brain" / name / "**",
        root / ".agents" / "skills" / "**",
        root / ".claude" / "skills" / "**",
    ]
    read_deny = [root / "brain" / "secrets" / "**", root / "brain" / "03-stack" / "**"]
    write_deny = [root / "*"]
    for other in configured:
        if other == name:
            continue
        read_deny.extend([
            root / "repos" / other / "**",
            root / "docs" / "specs" / other / "**",
            root / "docs" / "adr" / other / "**",
            root / "docs" / "rules" / f"{other}.md",
            root / "brain" / other / "**",
        ])
        write_deny.append(root / "repos" / other / "**")
    # A fleet lane reaches repos/<name> through a link to its own worktree in
    # the shell worktree's .wt/; a worker that writes by the real path (agy
    # refused every write, 2026-11-30) must find that worktree outside the
    # deny. The folders on the way to it are opened one level at a time and
    # everything beside it stays denied, siblings' links included.
    real = (root / "repos" / name).resolve()

    def deny_beside(folder):
        for child in sorted(folder.iterdir()):
            if folder == root and child.name == "repos":
                continue
            if child == real:
                continue
            if child.is_dir() and not child.is_symlink() and child in real.parents:
                deny_beside(child)
                continue
            write_deny.append(child / "**" if child.is_dir() else child)

    deny_beside(root)
    return {
        "read_allow": [str(path) for path in read_allow],
        "read_deny": [str(path) for path in read_deny],
        "write_deny": [str(path) for path in write_deny],
        "repo_write": str(root / "repos" / name / "**"),
    }


def configure_opencode(root, name, path):
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise GroupError(f"could not prepare the worker configuration: {exc}") from exc
    limits = limit_paths(root, name)
    permission = config["permission"]
    for pattern in limits["read_allow"]:
        permission["read"][pattern] = "allow"
    for pattern in limits["read_deny"]:
        permission["read"][pattern] = "deny"
    permission["external_directory"] = {"*": "deny", **{pattern: "allow" for pattern in limits["read_allow"]}}
    # n-a2a03b: the delegate's own write denies (.env.backbone) stay, after the
    # repository's allow, since the last match wins.
    own = permission.get("edit")
    kept = {k: v for k, v in own.items() if k != "*" and v == "deny"} if isinstance(own, dict) else {}
    permission["edit"] = {
        "*": "deny", **{pattern: "deny" for pattern in limits["write_deny"]}, limits["repo_write"]: "allow", **kept
    }
    permission["write"] = dict(permission["edit"])
    path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8", newline="\n")


def ensure(root):
    configured = projects(root, allow_empty=True)
    for name in configured:
        for relative in (f"docs/specs/{name}", f"docs/adr/{name}", f"brain/{name}/01-journal", f"brain/{name}/02-research"):
            (root / relative).mkdir(parents=True, exist_ok=True)
        rules = root / "docs" / "rules" / f"{name}.md"
        rules.parent.mkdir(parents=True, exist_ok=True)
        if not rules.exists():
            rules.write_text("# Project rules\n\nNone written yet. Follow the repository's own AGENTS.md and the brief.\n", encoding="utf-8", newline="\n")
    (root / "lanes").mkdir(exist_ok=True)
    ignore = root / ".gitignore"
    old = ignore.read_text(encoding="utf-8") if ignore.exists() else ""
    lines = old.splitlines()
    with ignore.open("a", encoding="utf-8", newline="\n") as handle:
        if old and not old.endswith("\n"):
            handle.write("\n")
        for entry in ("repos/", "lanes/"):
            if entry not in lines:
                handle.write(entry + "\n")
    ensure_project_routes(root)
    return configured


def git(repo, *args):
    result = subprocess.run(
        ["git", "-C", str(repo), *args], stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        encoding="utf-8", errors="replace", timeout=10,
    )
    if result.returncode:
        raise GroupError(f"could not read {repo.name}'s local git state")
    return result.stdout


def open_specs(root, name):
    folder = root / "docs" / "specs" / name
    count = 0
    for path in folder.glob("*.md") if folder.is_dir() else []:
        text = path.read_text(encoding="utf-8", errors="replace")
        if re.search(r"^status:\s*(draft|approved)\s*$", text, re.MULTILINE):
            count += 1
    return count


def last_journal(root, name):
    folder = root / "brain" / name / "01-journal"
    files = sorted(folder.glob("*.md")) if folder.is_dir() else []
    if not files:
        return "none"
    lines = [line.strip() for line in files[-1].read_text(encoding="utf-8", errors="replace").splitlines()]
    lines = [line for line in lines if line and not line.startswith("#")]
    return lines[-1][:120] if lines else "none"


def summary(root):
    configured = projects(root, allow_empty=True)
    if not configured:
        print("  no projects yet; add one with: just group-add <path-to-project>")
    for name in configured:
        repo = root / "repos" / name
        try:
            branch = git(repo, "symbolic-ref", "-q", "--short", "HEAD").strip() or "detached HEAD"
            unsaved = len([line for line in git(repo, "status", "--porcelain").splitlines() if line])
            print(f"{name}: branch {branch}; unsaved {unsaved}; open specs {open_specs(root, name)}; last journal: {last_journal(root, name)}")
        except (GroupError, OSError, subprocess.TimeoutExpired) as exc:
            print(f"{name}: local summary unavailable: {exc}")


def relative_text(path, root):
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return path.as_posix()


STANDARD_FILES = ("README.md", "CONTRIBUTING.md", "SECURITY.md", "CHANGELOG.md", ".gitignore")
RULE_FILES = ("AGENTS.md", "CLAUDE.md", "GEMINI.md")
BACKBONE_MARKERS = ("just session-start", "just backbone-note", "brain/", ".ai-backbone")
GENERATED_MARKERS = ("GENERATED FILE", "just sync-rules")
BUILD_TEST_HEADING = re.compile(r"(?im)^#{1,6}\s+.*\b(?:build|tests?|testing)\b")


def tracked_files(repo):
    result = subprocess.run(
        ["git", "-C", str(repo), "ls-files", "-z"], stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        encoding="utf-8", errors="replace", timeout=10,
    )
    if result.returncode:
        return None
    return [name for name in result.stdout.split("\0") if name]


def file_text(path):
    try:
        if not path.is_file() or path.stat().st_size > 5_000_000:
            return ""
        data = path.read_bytes()
    except OSError:
        return ""
    if b"\0" in data:
        return ""
    return data.decode("utf-8", errors="replace")


def public_check_repo(root, repo):
    """Print one repository's PASS/FAIL lines and return its number of failures."""
    failures = 0

    def result(ok, label, detail=""):
        nonlocal failures
        if not ok:
            failures += 1
        print(f"  {'PASS' if ok else 'FAIL'} {label}{': ' + detail if detail else ''}")

    def warning(label):
        print(f"  WARN {label}")

    print(f"{repo.name} ({repo.as_posix()})")

    missing = [name for name in STANDARD_FILES if not (repo / name).is_file()]
    if not ((repo / "LICENSE").is_file() or any(repo.glob("LICENSE-*"))):
        missing.append("LICENSE or LICENSE-*")
    result(not missing, "standard files", ", ".join(f"missing {name}" for name in missing))

    # The lists are profile_check.py's, the ones just publish and the hooks refuse on
    # (spec 052): backbone entries and recipes, machine paths, private names.
    files = tracked_files(repo)
    traces, home_hits, named = [], [], []
    if files is None:
        traces.append("git (not a tracked working tree)")
    else:
        tracked = profile_check.worktree_files(repo)
        scanner = profile_check.Scanner(root, repo)
        scanner.files(tracked)
        for kind, place in scanner.hits:
            if kind == "backbone-entry":
                traces.append(f"{place.split('/', 1)[0]}/" if "/" in place else place)
            elif kind == "backbone-recipe":
                traces.append(f"{place} (backbone recipe)")
            elif kind == "machine-path":
                home_hits.append(place)
            elif kind == "private-name":
                named.append(place)
        for relative, data in tracked:
            header = "\n".join(profile_check.text_of(data).splitlines()[:20])
            if all(marker in header for marker in GENERATED_MARKERS):
                traces.append(f"{relative} (generated agent rules)")
    for name in RULE_FILES:
        path = repo / name
        if not path.is_file():
            continue
        text = file_text(path)
        if any(marker in text for marker in BACKBONE_MARKERS):
            traces.append(name)
        if name == "CLAUDE.md" and text.strip() != "@AGENTS.md":
            traces.append("CLAUDE.md (not only @AGENTS.md)")
    traces = list(dict.fromkeys(traces))
    result(not traces, "no backbone trace", ", ".join(traces))

    detail = ""
    if home_hits:
        detail = ", ".join(home_hits[:5])
        if len(home_hits) > 5:
            detail += f" and {len(home_hits) - 5} more"
    result(files is not None and not home_hits, "no absolute home paths in tracked files", detail)
    result(files is not None and not named, "no private names in tracked files",
           f"{len(named)} file(s): " + ", ".join(named[:5]) if named else "")

    gitleaks = shutil.which("gitleaks")
    if not gitleaks:
        print("  SKIP gitleaks (not installed)")
    else:
        try:
            scan = subprocess.run(
                [gitleaks, "dir"], cwd=repo, stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                encoding="utf-8", errors="replace", timeout=300,
            )
            result(scan.returncode == 0, "gitleaks finds nothing in the working tree")
        except (OSError, subprocess.TimeoutExpired) as exc:
            result(False, "gitleaks finds nothing in the working tree", str(exc))

    if not (repo / "CODE_OF_CONDUCT.md").is_file():
        warning("CODE_OF_CONDUCT.md is missing")
    readme = file_text(repo / "README.md")
    if not BUILD_TEST_HEADING.search(readme):
        warning("README has no build or test section")

    profile_check.check(repo, result, warning)

    print(f"  RESULT {'FAIL' if failures else 'PASS'}")
    return failures


def repo_check(root, name=""):
    """Check that a shell's repo/ or a group's repositories look ready to be public."""
    config = read_config(root)
    if config.get("layout") == "forks":
        print('SKIP: layout = "forks" repositories are exempt from the public repository check.')
        return 0
    if config.get("layout") not in ("group", "shell"):
        raise GroupError('this command needs layout = "group" or layout = "shell" in .ai-backbone/project.toml')
    if config.get("public_check") is False:
        print("SKIP: public_check = false exempts this shell.")
        return 0
    if config.get("layout") == "shell":
        if name:
            raise GroupError("a shell has one public repository, repo/; say just repo-check with no name")
        if not (root / "repo").is_dir():
            print("repo: FAIL (repo/ is missing)")
            return 1
        failed = public_check_repo(root, root / "repo")
        print(f"Summary: 1 checked, {0 if failed else 1} passed, {1 if failed else 0} failed.")
        return 1 if failed else 0
    configured = projects(root, allow_empty=True)
    if name:
        candidates = [resolve(root, name)]
    else:
        folder = root / "repos"
        found = {path.name for path in folder.iterdir() if path.is_dir()} if folder.is_dir() else set()
        candidates = sorted(found | set(configured))
    if not candidates:
        print("No repositories to check.")
        return 0
    passed = failed = skipped = 0
    for candidate in candidates:
        if configured.get(candidate, {}).get("public_check") is False:
            print(f"{candidate}: SKIP (public_check = false)")
            skipped += 1
            continue
        repo = root / "repos" / candidate
        if not repo.is_dir():
            print(f"{candidate}: FAIL (repos/{candidate} is missing)")
            failed += 1
            continue
        if public_check_repo(root, repo):
            failed += 1
        else:
            passed += 1
    summary = f"Summary: {passed + failed} checked, {passed} passed, {failed} failed"
    if skipped:
        summary += f", {skipped} skipped"
    print(summary + ".")
    return 1 if failed else 0


def recipe_names(path):
    if not path.is_file():
        return set()
    found = set()
    pattern = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*)(?:\s+[^:]*)?:(?!=)")
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        match = pattern.match(line)
        if match and match.group(1) != "default":
            found.add(match.group(1))
    return found


def ensure_project_routes(root):
    # Spec 048: a shell without a stack still routes test and lint. Adding the
    # routes here avoids duplicate imported recipe names in just 1.59.0.
    path = root / "Justfile"
    if not path.is_file():
        return
    defined = recipe_names(path) | recipe_names(root / "stack.just")
    additions = []
    for recipe in ("test", "lint"):
        if recipe in defined:
            continue
        additions.append(
            "\n# Added by the group shell (spec 048): run the named repository's recipe.\n"
            "[positional-arguments]\n"
            f"{recipe} name=\"\":\n"
            f"    @\"$(just _py)\" .ai-backbone/groups.py run \"${{1:-${{AI_BACKBONE_GROUP_NAME:-}}}}\" {recipe}\n"
        )
    if additions:
        with path.open("a", encoding="utf-8", newline="\n") as handle:
            handle.write("".join(additions))


def shell_moves(root, project, name):
    moves = []
    for source_folder, destination_folder in (
        ("docs/specs", f"docs/specs/{name}"),
        ("brain", f"brain/{name}"),
    ):
        source_root = project / source_folder
        if not source_root.is_dir():
            continue
        for source in sorted(path for path in source_root.rglob("*") if path.is_file()):
            relative = source.relative_to(source_root)
            moves.append((source, root / destination_folder / relative))
    rules = project / "AGENTS.md"
    if rules.is_file():
        moves.append((rules, root / "docs" / "rules" / f"{name}.md"))
    return moves


BUILD_OUTPUT_NAMES = frozenset({
    ".dart_tool", ".mypy_cache", ".next", ".pytest_cache", ".ruff_cache",
    ".venv", "__pycache__", "build", "dist", "graphify-out", "node_modules",
    "target", "venv",
})


def ignored_build_file(relative):
    return bool(set(relative.parts).intersection(BUILD_OUTPUT_NAMES))


def untracked_files(project):
    paths = set()
    for arguments in (
        ("ls-files", "--others", "--exclude-standard", "-z"),
        ("ls-files", "--others", "--ignored", "--exclude-standard", "-z"),
    ):
        for value in git(project, *arguments).split("\0"):
            if value:
                relative = Path(value)
                if (project / relative).is_file():
                    paths.add(relative)
    kept, skipped = [], []
    for relative in sorted(paths):
        entry = (relative, (project / relative).stat().st_size)
        (skipped if ignored_build_file(relative) else kept).append(entry)
    return kept, skipped


def untracked_destination(root, name, relative):
    if Path("docs/adr") in relative.parents:
        return root / "repos" / name / relative
    for source, destination in (
        ("docs/specs", f"docs/specs/{name}"),
        ("brain", f"brain/{name}"),
    ):
        source_path = Path(source)
        if relative == source_path or source_path in relative.parents:
            return root / destination / relative.relative_to(source_path)
    return root / "brain" / name / "local" / relative


def memory_key(path):
    return re.sub(r"[^A-Za-z0-9]", "-", path.as_posix())


def agent_memory_paths(project, destination):
    projects = Path.home() / ".claude" / "projects"
    source = projects / memory_key(project) / "memory"
    return (source, projects / memory_key(destination) / "memory") if source.is_dir() else None


def local_vault_setting(project):
    result = subprocess.run(
        ["git", "-C", str(project), "config", "--local", "--get", "ai-backbone.vault-copy"],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, encoding="utf-8", errors="replace", timeout=10,
    )
    return result.stdout.strip() if result.returncode == 0 else ""


def origin_remote(project):
    try:
        return git(project, "remote", "get-url", "origin").strip()
    except GroupError:
        return ""


def git_hooks_path(repo):
    return Path(git(repo, "rev-parse", "--path-format=absolute", "--git-path", "hooks").strip())


def push_hook_locks(path):
    try:
        text = path.read_text(encoding="utf-8")
    except (FileNotFoundError, IsADirectoryError, OSError, UnicodeError):
        return False
    commands = [line.strip() for line in text.splitlines() if line.strip() and not line.strip().startswith("#")]
    if not commands or not re.fullmatch(r"(?:exit\s+[1-9][0-9]*|false)", commands[-1]):
        return False
    conditional = re.compile(r"(?:if|case|for|while|until)\b|\&\&|\|\||\bexit\b")
    return not any(conditional.search(line) for line in commands[:-1])


def never_push_reason(project):
    try:
        local_only = git(project, "config", "--get", "--bool", "ai-backbone.local-only").strip()
    except GroupError:
        local_only = ""
    if local_only == "true":
        return "local-only setting"
    try:
        rules = (project / "AGENTS.md").read_text(encoding="utf-8")
    except (FileNotFoundError, IsADirectoryError, OSError, UnicodeError):
        rules = ""
    for line in rules.splitlines():
        lower = line.lower()
        repository_rule = re.search(r"\b(?:repositories|repository|repos|repo)\b", lower)
        push_refusal = re.search(r"\bnever\s+(?:be\s+)?pushed\b|\bnever\s+push\b|\bnot\s+be\s+pushed\b", lower)
        if "no remote" in lower or (repository_rule and push_refusal):
            return "project rules"
    hooks = git_hooks_path(project)
    for name in ("pre-push", "pre-push.before-shell"):
        if push_hook_locks(hooks / name):
            return "pre-push hook"
    return ""


def preserve_push_lock(repo):
    hooks = git_hooks_path(repo)
    previous = hooks / "pre-push.before-shell"
    locked = push_hook_locks(previous)
    if not locked:
        try:
            locked = "ai-backbone.local-only" in previous.read_text(encoding="utf-8")
        except (FileNotFoundError, IsADirectoryError, OSError, UnicodeError):
            locked = False
    if not locked:
        return
    try:
        shutil.move(str(previous), str(hooks / "pre-push"))
    except OSError as exc:
        raise GroupError(f"could not keep the never-push pre-push hook in {repo.name}") from exc


def remote_branches(project):
    remote = origin_remote(project)
    if not remote:
        return "", []
    try:
        result = subprocess.run(
            ["git", "-C", str(project), "ls-remote", "--heads", "origin"],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, encoding="utf-8", errors="replace", timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise GroupError("could not read origin's branches; no files were changed") from exc
    if result.returncode:
        raise GroupError("could not read origin's branches; no files were changed")
    heads = {line.split()[1].removeprefix("refs/heads/"): line.split()[0]
             for line in result.stdout.splitlines() if line.strip()}
    missing = []
    local_names = git(project, "for-each-ref", "--format=%(refname:short)", "refs/heads").splitlines()
    for branch in local_names:
        if branch not in heads:
            missing.append((branch, "not on origin"))
            continue
        try:
            ahead = git(project, "rev-list", "--count", f"{heads[branch]}..{branch}").strip()
        except GroupError:
            missing.append((branch, "origin's commit is not fetched locally"))
            continue
        if ahead != "0":
            missing.append((branch, f"{ahead} commit(s) not on origin"))
    return remote, missing


def job_files(project):
    home = Path.home()
    folders = (home / "Library" / "LaunchAgents", home / ".config" / "systemd" / "user")
    found = []
    for folder in folders:
        if not folder.is_dir():
            continue
        for path in sorted(folder.rglob("*")):
            if not path.is_file():
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except (OSError, UnicodeError):
                continue
            if project.as_posix() in text:
                found.append(path)
    return found


def upstream_names(path):
    if not path.is_file():
        return set()
    try:
        with path.open("rb") as handle:
            config = tomllib.load(handle)
    except (OSError, tomllib.TOMLDecodeError) as exc:
        raise GroupError(f"could not read {path.as_posix()}: {exc}") from exc
    names = set()
    for section in ("watch", "unwatched"):
        rows = config.get(section, [])
        if isinstance(rows, list):
            names.update(row["name"] for row in rows if isinstance(row, dict) and isinstance(row.get("name"), str))
    return names


def add_plan(root, project, group_argument=""):
    if group_argument:
        root = Path(group_argument).expanduser().resolve()
    project = Path(project).expanduser().resolve()
    configured = projects(root, allow_empty=True)
    if not project.is_dir():
        raise GroupError(f"project folder does not exist: {project.as_posix()}")
    try:
        top = Path(git(project, "rev-parse", "--show-toplevel").strip()).resolve()
    except GroupError as exc:
        raise GroupError("group-add needs the project's own git repository") from exc
    if top != project or not (project / ".git").is_dir():
        raise GroupError("group-add needs the project repository's own folder, not a subdirectory or linked worktree")
    name = valid_name(project.name)
    never_push = never_push_reason(project)
    origin = origin_remote(project)
    remote, branches = ("", []) if never_push else remote_branches(project)
    moves = shell_moves(root, project, name)
    clashes = []
    in_place = project == root / "repos" / name
    if name in configured or ((root / "repos" / name).exists() and not in_place):
        clashes.append(f"project: '{name}' is already in this group")
    for _, destination in moves:
        if destination.exists():
            clashes.append(f"file: {relative_text(destination, root)} already exists in the group")
    project_recipes = recipe_names(project / "Justfile")
    group_recipes = recipe_names(root / "Justfile")
    for recipe in sorted(project_recipes.intersection(group_recipes)):
        clashes.append(f"recipe: '{recipe}' is defined by both Justfiles")
    old_upstream = upstream_names(project / "docs" / "upstream.toml")
    group_upstream = upstream_names(root / "docs" / "upstream.toml")
    for upstream in sorted(old_upstream.intersection(group_upstream)):
        clashes.append(f"upstream entry: '{upstream}' is already in the group")
    jobs = job_files(project)
    for path in jobs:
        text = path.read_text(encoding="utf-8", errors="replace")
        for other in configured:
            if (root / "repos" / other).as_posix() in text:
                clashes.append(f"job path: {path.as_posix()} also serves project '{other}'")
    untracked, skipped = untracked_files(project)
    for relative, _ in untracked:
        destination = untracked_destination(root, name, relative)
        if destination.exists():
            clashes.append(f"file: {relative_text(destination, root)} already exists in the group")
    destination_project = root / "repos" / name
    memory = agent_memory_paths(project, destination_project)
    if memory and memory[1].exists():
        clashes.append(f"agent memory: {memory[1].as_posix()} already exists")
    stack = project / "stack.just"
    return {
        "root": root, "project": project, "name": name, "remote": remote,
        "origin": origin, "never_push": never_push,
        "branches": branches, "moves": moves, "jobs": jobs,
        "untracked": untracked, "skipped": skipped, "memory": memory,
        "vault_copy": local_vault_setting(project), "clashes": sorted(set(clashes)),
        "stack": stack if stack.is_file() else None,
        "adrs": (project / "docs" / "adr").is_dir(),
        "upstream": project / "docs" / "upstream.toml" if old_upstream else None,
    }


def print_add_plan(plan, dry_run=True):
    root = plan["root"]
    project = plan["project"]
    name = plan["name"]
    print(f"Group-add {'dry run' if dry_run else 'plan'}: {project.as_posix()} -> {root.as_posix()}")
    print(f"Project: {name}")
    action = "clone from origin" if plan["remote"] else "move (no origin remote)"
    if plan["never_push"]:
        action = f"move (no origin remote; never-push: {plan['never_push']})"
    print(f"  repository -> repos/{name}/ ({action})")
    if plan["adrs"]:
        print(f"  docs/adr/ -> repos/{name}/docs/adr/ (ADRs stay in the repository)")
    for source, destination in plan["moves"]:
        print(f"  {relative_text(source, project)} -> {relative_text(destination, root)}")
    if plan["stack"]:
        print(f"  stack.just -> repos/{name}/stack.just")
    if plan["upstream"]:
        print("  docs/upstream.toml entries -> docs/upstream.toml")
    for path in plan["jobs"]:
        print(f"  job path: {path.as_posix()} (rewrite {project.as_posix()} -> {(root / 'repos' / name).as_posix()})")
    files = plan["untracked"]
    total = sum(size for _, size in files)
    print(f"Untracked and ignored files: {len(files)}, {total} bytes")
    for relative, size in files:
        destination = untracked_destination(root, name, relative)
        print(f"  {relative.as_posix()} ({size} bytes) -> {relative_text(destination, root)}")
    if plan["skipped"]:
        print("Build output and dependency caches skipped:")
        for relative, size in plan["skipped"]:
            print(f"  {relative.as_posix()} ({size} bytes)")
    if plan["memory"]:
        source, destination = plan["memory"]
        print(f"Agent memory: {source.as_posix()} -> {destination.as_posix()} (old copy kept)")
    print(f"Local branches not fully on origin: {len(plan['branches'])}")
    for branch, reason in plan["branches"]:
        print(f"  {branch}: {reason}")
    if plan["clashes"]:
        print("Clashes:")
        for clash in plan["clashes"]:
            print(f"  {clash}")
    if dry_run:
        print("Dry run only: nothing changed.")


def parse_add_arguments(root, arguments):
    apply = False
    fresh = False
    paths = []
    for argument in arguments:
        if argument == "--apply":
            apply = True
        elif argument == "--fresh-history":
            fresh = True
        elif argument.startswith("-"):
            raise GroupError(f"unknown group-add option: {argument}")
        else:
            paths.append(argument)
    if len(paths) not in (1, 2):
        raise GroupError("use just group-add <path-to-project> [--apply] [--fresh-history], or name the group path first")
    if fresh and not apply:
        raise GroupError("--fresh-history needs --apply")
    return add_plan(root, paths[-1], paths[0] if len(paths) == 2 else ""), apply, fresh


def running_job(name):
    pid_path = Path.home() / ".cache" / "ai-backbone" / "delegate" / name / "running" / "pid"
    try:
        pid = int(pid_path.read_text(encoding="utf-8").strip())
        if pid <= 0:
            return False
        os.kill(pid, 0)
    except (FileNotFoundError, ValueError, ProcessLookupError):
        return False
    except PermissionError:
        return True
    return True


def run_project_recipe(project, recipe):
    justfile = project / "Justfile"
    label = "Tests" if recipe in ("test", "self-test") else "Lint"
    if not justfile.is_file():
        print(f"{label}: no Justfile in {project.as_posix()}; nothing to run")
        return
    command = ["just", "--justfile", str(justfile), "--working-directory", str(project)]
    summary = subprocess.run(
        command + ["--summary"], stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        encoding="utf-8", errors="replace",
    )
    if summary.returncode:
        raise GroupError(f"could not read the {recipe} recipe in {project.as_posix()}")
    if recipe not in summary.stdout.split():
        print(f"{label}: no {recipe} recipe in {project.as_posix()}; nothing to run")
        return
    print(f"{label}: {project.as_posix()}")
    result = subprocess.run(command + [recipe], stdin=subprocess.DEVNULL)
    if result.returncode:
        failure = "tests failed" if recipe in ("test", "self-test") else f"{recipe} recipe failed"
        raise GroupError(f"the project's {failure} in {project.as_posix()}")


def run_project_tests(project):
    run_project_recipe(project, "test")


STRIP_COMMIT_MESSAGE = "chore: move the backbone and private notes to the workspace shell"


def manifest_project_paths(root):
    paths = set()
    section = ""
    for line in (root / ".ai-backbone" / "manifest.txt").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line
        elif line and not line.startswith("#") and section == "[project]":
            paths.add(line.split(" -> ")[-1])
    return paths


def move_replacements(old_project, new_project, name):
    return (
        (old_project.as_posix(), new_project.as_posix()),
        ("docs/specs/", f"docs/specs/{name}/"),
        ("docs/adr/", f"repos/{name}/docs/adr/"),
        ("brain/", f"brain/{name}/"),
    )


def stored_move_replacements(root, name, repo):
    path = root / "brain" / name / "group-add-inventory.json"
    try:
        inventory = json.loads(path.read_text(encoding="utf-8"))
        old_project = Path(inventory["old_project"])
        new_project = Path(inventory["new_project"])
    except (FileNotFoundError, OSError, ValueError, KeyError, TypeError):
        return ()
    if new_project != repo:
        return ()
    return move_replacements(old_project, new_project, name)


def strip_file_paths(repo, paths):
    files = set()
    for relative in paths:
        path = repo / relative
        if path.is_symlink() or path.is_file():
            files.add(Path(relative))
        elif path.is_dir():
            for child in path.rglob("*"):
                if child.is_symlink() or child.is_file():
                    files.add(child.relative_to(repo))
    return sorted(files)


def shell_copy_destination(root, name, relative, copied):
    if relative == Path("AGENTS.md"):
        return root / "docs" / "rules" / f"{name}.md"
    for source, destination in (
        ("docs/specs", f"docs/specs/{name}"),
        ("brain", f"brain/{name}"),
    ):
        source_path = Path(source)
        if source_path in relative.parents:
            return root / destination / relative.relative_to(source_path)
    if relative in copied:
        return untracked_destination(root, name, relative)
    return None


def shell_copy_matches(source, destination, replacements):
    try:
        original = source.read_bytes()
        copied = destination.read_bytes()
    except OSError:
        return False
    if original == copied:
        return True
    try:
        rewritten = original.decode("utf-8")
        expected = copied.decode("utf-8")
    except UnicodeError:
        return False
    for old, new in replacements:
        rewritten = rewritten.replace(old, new)
    return rewritten == expected


def guard_strip_files(root, name, repo, files, owned, copied, replacements):
    counts = {"backbone": 0, "shell": 0, "copied": 0}
    failed = []
    for relative in files:
        if relative.as_posix() in owned:
            counts["backbone"] += 1
            continue
        source = repo / relative
        destination = shell_copy_destination(root, name, relative, copied)
        if destination and destination.is_file() and shell_copy_matches(source, destination, replacements):
            counts["shell"] += 1
            continue
        preservation = root / "brain" / name / "from-repo" / relative
        try:
            if preservation.exists() or preservation.is_symlink():
                if not preservation.is_file() or preservation.read_bytes() != source.read_bytes():
                    raise OSError("a different preservation copy already exists")
            else:
                preservation.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, preservation)
            if fingerprint(source, relative.as_posix()) != fingerprint(preservation, relative.as_posix()):
                raise OSError("the preservation copy has different content")
        except (OSError, GroupError):
            failed.append(relative.as_posix())
            continue
        counts["copied"] += 1
    if failed:
        raise GroupError("strip would lose project-owned files; preservation failed for: " + ", ".join(failed))
    return counts


def repository_file_count(repo):
    return sum(
        1 for path in repo.rglob("*")
        if (path.is_symlink() or path.is_file()) and ".git" not in path.relative_to(repo).parts
    )


def print_strip_report(report):
    print(
        f"Strip report: removed {report['removed']}, backbone-owned {report['backbone']}, "
        f"in the shell {report['shell']}, copied to from-repo {report['copied']}, "
        f"left in the repo {report['left']}"
    )


def plain_project_justfile(repo):
    path = repo / "Justfile"
    if not path.is_file():
        return
    lines = path.read_text(encoding="utf-8").splitlines()
    core_import = re.compile(r"^\s*import\??\s*['\"](?:\./)?\.ai-backbone/core\.just['\"]")
    if not any(core_import.match(line) for line in lines):
        return
    kept = []
    skip_default = False
    for line in lines:
        if re.match(r"^default\s*:", line):
            skip_default = True
            continue
        if skip_default and (not line.strip() or line[:1].isspace()):
            continue
        skip_default = False
        if core_import.match(line) or ".ai-backbone/core.just" in line:
            continue
        if "`just template-update`" in line or "Language recipes live in `stack.just`" in line:
            continue
        if line.startswith("# Plain `just` shows") or line.startswith("# Rename these to") or line.startswith("# Aliases in your own language"):
            continue
        if re.match(r"^\s*alias\s+\S+\s*:=\s*(save|publish|undo)\s*$", line):
            continue
        kept.append(line)
    text = "\n".join(kept).strip()
    path.write_text(text + "\n" if text else "", encoding="utf-8", newline="\n")


def rewrite_core_helpers(root, repo):
    # Spec 048: the shell keeps the helpers; a direct `just` in a moved repository
    # reaches them through its parent Justfile without restoring backbone files.
    core_helpers = {
        name for name in recipe_names(root / ".ai-backbone" / "core.just")
        if name.startswith("_")
    }
    changed = []
    command = "just --justfile ../../Justfile --working-directory ../.."
    local_helpers = {
        name
        for relative in ("Justfile", "stack.just")
        for name in recipe_names(repo / relative) if name.startswith("_")
    }
    helpers = core_helpers - local_helpers
    for relative in ("Justfile", "stack.just"):
        path = repo / relative
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")
        if not helpers:
            continue
        pattern = re.compile(r"\bjust\s+(" + "|".join(sorted(helpers, key=len, reverse=True)) + r")\b")
        lines = []
        for line in text.splitlines(keepends=True):
            if line.lstrip().startswith("#"):
                lines.append(line)
            else:
                lines.append(pattern.sub(command + r" \1", line))
        rewritten = "".join(lines)
        if rewritten != text:
            path.write_text(rewritten, encoding="utf-8", newline="\n")
            changed.append(relative)
    return changed


def install_shell_hooks(root, name):
    hooks = subprocess.run(
        ["just", "--justfile", str(root / "Justfile"), "--working-directory", str(root),
         "_shell-hooks", f"repos/{name}"],
        stdin=subprocess.DEVNULL,
    )
    if hooks.returncode:
        raise GroupError(f"could not install the shell hooks for repos/{name}")


def strip_repository(root, name, commit=True, copied=(), replacements=None):
    repo = root / "repos" / name
    never_push = never_push_reason(repo)
    install_shell_hooks(root, name)
    if never_push:
        preserve_push_lock(repo)
    # Spec 048: seed files become the project's own; only [project] is backbone-owned.
    owned = manifest_project_paths(root)
    paths = set(owned)
    paths.update({
        ".ai-backbone", ".agents", ".claude", ".junie", ".vscode", ".github/copilot-instructions.md",
        "AGENTS.md", "CLAUDE.md", "GEMINI.md", ".pre-commit-config.yaml",
        "docs/backlog.md", "docs/routine-log.md", "docs/audit-lenses.md",
        "docs/upstream.toml", "docs/radar.toml", ".graphifyignore", "graphify-out",
        ".references", ".archive", "brain",
    })
    copied = {Path(relative) for relative in copied}
    paths.update(relative.as_posix() for relative in copied if Path("docs/adr") not in relative.parents)
    moved = root / "docs" / "specs" / name
    if moved.is_dir() and any(path.is_file() for path in moved.rglob("*")):
        paths.add("docs/specs")
    files = strip_file_paths(repo, paths)
    if replacements is None:
        replacements = stored_move_replacements(root, name, repo)
    report = guard_strip_files(root, name, repo, files, owned, copied, replacements)
    report["removed"] = len(files)
    for relative in sorted(paths):
        path = repo / relative
        try:
            if path.is_symlink() or path.is_file():
                path.unlink()
            elif path.is_dir():
                shutil.rmtree(path)
        except OSError as exc:
            raise GroupError(f"could not remove {relative} from repos/{name}") from exc
    plain_project_justfile(repo)
    rewrite_core_helpers(root, repo)
    report["left"] = repository_file_count(repo)
    git(repo, "add", "-u")
    if (repo / "docs" / "adr").is_dir():
        git(repo, "add", "--", "docs/adr")
    if not commit:
        return report
    staged = subprocess.run(
        ["git", "-C", str(repo), "diff", "--cached", "--quiet"],
        stdin=subprocess.DEVNULL,
    )
    if staged.returncode == 0:
        return report
    if staged.returncode != 1:
        raise GroupError(f"could not inspect the strip commit for repos/{name}")
    result = subprocess.run(
        ["git", "-C", str(repo), "commit", "-q", "-m", STRIP_COMMIT_MESSAGE],
        stdin=subprocess.DEVNULL,
    )
    if result.returncode:
        raise GroupError(f"the strip commit was refused in repos/{name}")
    return report


def group_strip(root, name):
    name = resolve(root, name)
    refuse_backbone(root, name, "strip")
    repo = root / "repos" / name
    if git(repo, "status", "--porcelain", "--untracked-files=all"):
        raise GroupError(f"repos/{name} has work not saved yet; nothing changed")
    ensure(root)
    print("1/3: tests before stripping")
    run_project_tests(repo)
    print("2/3: remove backbone and shell material in one local commit")
    report = strip_repository(root, name)
    print("3/3: tests after stripping")
    run_project_tests(repo)
    print(f"Stripped repos/{name}; nothing was pushed.")
    print_strip_report(report)


REPAIR_COMMIT_MESSAGE = "fix: restore backbone helper calls after the group move"


def group_repair(root, name):
    name = resolve(root, name)
    refuse_backbone(root, name, "repair")
    repo = root / "repos" / name
    if git(repo, "status", "--porcelain", "--untracked-files=all"):
        raise GroupError(f"repos/{name} has work not saved yet; nothing changed")
    ensure(root)
    # Spec 048: a repaired repository also gets the shell's hooks, so an
    # earlier move that predates them ends with gitleaks and the message check
    # in place even when no helper call needed rewriting.
    install_shell_hooks(root, name)
    originals = {
        relative: (repo / relative).read_bytes()
        for relative in ("Justfile", "stack.just") if (repo / relative).is_file()
    }
    changed = rewrite_core_helpers(root, repo)
    try:
        run_project_tests(repo)
    except (GroupError, OSError):
        for relative, content in originals.items():
            (repo / relative).write_bytes(content)
        raise
    if not changed:
        print(f"repos/{name} already uses the shell's helpers; no commit was needed.")
        return
    git(repo, "add", "--", *changed)
    result = subprocess.run(
        ["git", "-C", str(repo), "commit", "-q", "-m", REPAIR_COMMIT_MESSAGE],
        stdin=subprocess.DEVNULL,
    )
    if result.returncode:
        raise GroupError(f"the repair commit was refused in repos/{name}")
    print(f"Repaired repos/{name} in one local commit; nothing was pushed.")


def rewrite_file(path, replacements):
    try:
        text = path.read_text(encoding="utf-8")
    except (FileNotFoundError, IsADirectoryError, UnicodeError):
        return
    changed = text
    for old, new in replacements:
        changed = changed.replace(old, new)
    if changed != text:
        path.write_text(changed, encoding="utf-8", newline="\n")


def copy_shell_files(plan, source_project):
    destination_project = plan["root"] / "repos" / plan["name"]
    replacements = move_replacements(plan["project"], destination_project, plan["name"])
    for source, destination in plan["moves"]:
        relative = source.relative_to(plan["project"])
        actual_source = source_project / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(actual_source, destination)
        rewrite_file(destination, replacements)
    if plan["stack"]:
        stack_source = source_project / "stack.just"
        stack_destination = destination_project / "stack.just"
        if stack_source != stack_destination:
            shutil.copy2(stack_source, stack_destination)
        rewrite_file(stack_destination, replacements[:1])
    for path in (destination_project / "Justfile", destination_project / ".pre-commit-config.yaml"):
        rewrite_file(path, replacements[:1])
    editor = destination_project / ".vscode"
    if editor.is_dir():
        for path in editor.rglob("*"):
            if path.is_file():
                rewrite_file(path, replacements[:1])
    for path in plan["jobs"]:
        rewrite_file(path, replacements[:1])
    if plan["upstream"]:
        source = source_project / "docs" / "upstream.toml"
        destination = plan["root"] / "docs" / "upstream.toml"
        destination.parent.mkdir(parents=True, exist_ok=True)
        old = destination.read_text(encoding="utf-8") if destination.exists() else ""
        addition = source.read_text(encoding="utf-8")
        with destination.open("a", encoding="utf-8", newline="\n") as handle:
            if old and not old.endswith("\n"):
                handle.write("\n")
            handle.write("\n" + addition)
        rewrite_file(destination, replacements[:1])


def fingerprint(path, label):
    digest = hashlib.sha256()
    size = 0
    try:
        with path.open("rb") as handle:
            while chunk := handle.read(1024 * 1024):
                digest.update(chunk)
                size += len(chunk)
    except OSError as exc:
        raise GroupError(f"file is missing or cannot be read: {label}") from exc
    return size, digest.hexdigest()


def build_inventory(plan):
    project = plan["project"]
    destination_project = plan["root"] / "repos" / plan["name"]
    untracked = {relative for relative, _ in plan["untracked"]}
    tracked = {
        Path(value) for value in git(project, "ls-files", "-z").split("\0") if value
    }
    entries = []
    for relative in sorted(tracked | untracked):
        if ignored_build_file(relative):
            continue
        copied = relative in untracked
        destination = (untracked_destination(plan["root"], plan["name"], relative)
                       if copied else destination_project / relative)
        size, checksum = fingerprint(project / relative, relative.as_posix())
        entries.append({
            "source": relative.as_posix(),
            "destination": relative_text(destination, plan["root"]),
            "size": size,
            "sha256": checksum,
            "copied": copied,
        })
    return {
        "old_project": project.as_posix(),
        "new_project": destination_project.as_posix(),
        "files": entries,
        "agent_memory": [],
    }


def inventory_path(plan):
    return plan["root"] / "brain" / plan["name"] / "group-add-inventory.json"


def write_inventory(plan, inventory):
    path = inventory_path(plan)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(inventory, indent=2) + "\n", encoding="utf-8", newline="\n")


def verify_sources(inventory):
    project = Path(inventory["old_project"])
    for entry in inventory["files"]:
        label = entry["source"]
        try:
            size, checksum = fingerprint(project / label, label)
        except GroupError as exc:
            raise GroupError(f"source file changed before the copy: {label}") from exc
        if size != entry["size"] or checksum != entry["sha256"]:
            raise GroupError(f"source file changed before the copy: {label}")


def verify_inventory(root, inventory):
    for entry in inventory["files"] + inventory["agent_memory"]:
        destination = Path(entry["destination"])
        if not destination.is_absolute():
            destination = root / destination
        label = entry["source"]
        if not destination.is_file():
            raise GroupError(f"copy verification failed: {label} is missing at {destination.as_posix()}")
        size, checksum = fingerprint(destination, label)
        if size != entry["size"] or checksum != entry["sha256"]:
            raise GroupError(f"copy verification failed: checksum differs for {label} at {destination.as_posix()}")


def copy_untracked_files(plan, source_project, inventory):
    for entry in inventory["files"]:
        if not entry["copied"]:
            continue
        relative = Path(entry["source"])
        source = source_project / relative
        if not source.is_file():
            raise GroupError(f"copy verification failed: {relative.as_posix()} is missing")
        destination = plan["root"] / entry["destination"]
        destination.parent.mkdir(parents=True, exist_ok=True)
        try:
            if source != destination:
                shutil.copy2(source, destination)
        except OSError as exc:
            raise GroupError(f"could not copy {relative.as_posix()} to {destination.as_posix()}") from exc


def copy_agent_memory(plan):
    if not plan["memory"]:
        return []
    source, destination = plan["memory"]
    if destination.exists():
        raise GroupError(f"agent memory destination already exists: {destination.as_posix()}")
    try:
        shutil.copytree(source, destination)
    except OSError as exc:
        raise GroupError(f"could not copy agent memory to {destination.as_posix()}") from exc
    entries = []
    for old_file in sorted(path for path in source.rglob("*") if path.is_file()):
        relative = old_file.relative_to(source)
        size, checksum = fingerprint(old_file, old_file.as_posix())
        entries.append({
            "source": old_file.as_posix(),
            "destination": (destination / relative).as_posix(),
            "size": size,
            "sha256": checksum,
        })
    return entries


def refresh_vault(plan):
    root = plan["root"]
    configured = local_vault_setting(root)
    if plan["vault_copy"] and not configured:
        result = subprocess.run(
            ["git", "-C", str(root), "config", "--local", "ai-backbone.vault-copy", plan["vault_copy"]],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, encoding="utf-8", errors="replace", timeout=10,
        )
        if result.returncode:
            raise GroupError("could not point the group's vault copy at the new place")
    try:
        result = subprocess.run(
            ["just", "--justfile", str(root / "Justfile"), "--working-directory", str(root), "_vault-copy"],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=120,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise GroupError("could not refresh the vault copy; the local copies were verified") from exc
    if result.stdout:
        print(result.stdout, end="" if result.stdout.endswith("\n") else "\n")
    if result.returncode:
        raise GroupError("could not refresh the vault copy; the local copies were verified")


def update_group_config(plan):
    path = plan["root"] / ".ai-backbone" / "project.toml"
    with path.open("a", encoding="utf-8", newline="\n") as handle:
        handle.write(
            f"\n[repos.{plan['name']}]\n"
            'kind = "own"\n'
            'visibility = "private"\n'
            f"remote = {json.dumps(plan['remote'])}\n"
        )
    ensure(plan["root"])


def fresh_history(plan, destination):
    archive = plan["root"] / "brain" / plan["name"] / "archive" / "repository-history.git"
    archive.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(destination / ".git"), str(archive))
    commands = (
        ["git", "init", "-q", "-b", "main", str(destination)],
        ["git", "-C", str(destination), "add", "-A"],
        ["git", "-C", str(destination), "commit", "-q", "-m", "chore: initial project history"],
    )
    for command in commands:
        result = subprocess.run(
            command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace",
        )
        if result.returncode:
            raise GroupError("could not start the fresh history; the earlier history is in the shell archive")
    lock = archive / "hooks" / "pre-push"
    if plan["never_push"] and lock.is_file():
        try:
            destination_hook = destination / ".git" / "hooks" / "pre-push"
            destination_hook.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(lock, destination_hook)
        except OSError as exc:
            raise GroupError("could not keep the never-push hook in the fresh history") from exc
    return archive


def write_public_profile(root, name):
    # Spec 052: the moved project gets every missing public profile file. Its
    # own file holds the logic; a refusal there never undoes the move.
    import public_profile
    try:
        public_profile.write_profile(root, name)
    except public_profile.ProfileError as exc:
        print(f"The public profile was not written: {exc}")


def apply_add(plan, fresh):
    project = plan["project"]
    root = plan["root"]
    destination = root / "repos" / plan["name"]
    if fresh and plan["remote"]:
        raise GroupError("--fresh-history is only for a project with no origin remote")
    if git(project, "status", "--porcelain", "--untracked-files=no"):
        raise GroupError("the project has uncommitted tracked changes; nothing changed")
    if running_job(plan["name"]):
        raise GroupError("a job is already running for this project; nothing changed")
    if plan["branches"]:
        branches = "; ".join(f"{branch} ({reason})" for branch, reason in plan["branches"])
        raise GroupError(f"local branches are not fully on origin: {branches}; send them to the remote first")
    archive = root / "brain" / plan["name"] / "archive" / "repository-history.git"
    if fresh and archive.exists():
        raise GroupError(f"the history archive already exists: {archive.as_posix()}")
    print("1/4: tests in the old place")
    inventory = build_inventory(plan)
    run_project_tests(project)
    verify_sources(inventory)
    write_inventory(plan, inventory)
    if project == destination:
        source_project = project
    elif plan["remote"]:
        result = subprocess.run(
            ["git", "clone", "--", plan["remote"], str(destination)],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, encoding="utf-8", errors="replace", timeout=120,
        )
        if result.returncode:
            raise GroupError("could not clone origin; the old folder is unchanged")
        source_project = project
    else:
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(project), str(destination))
        source_project = destination
    if source_project == destination and plan["never_push"] and plan["origin"]:
        git(destination, "remote", "remove", "origin")
    print("2/4: repository, shell files and local memory in the new place")
    copy_shell_files(plan, source_project)
    copy_untracked_files(plan, source_project, inventory)
    inventory["agent_memory"] = copy_agent_memory(plan)
    write_inventory(plan, inventory)
    verify_inventory(root, inventory)
    print(f"Verified {len(inventory['files'])} project files and {len(inventory['agent_memory'])} agent-memory files against their SHA-256 inventory.")
    refresh_vault(plan)
    update_group_config(plan)
    print("3/4: remove the backbone and private notes from the repository")
    report = strip_repository(
        root, plan["name"], commit=not fresh,
        copied=(relative for relative, _ in plan["untracked"]),
        replacements=move_replacements(plan["project"], destination, plan["name"]),
    )
    if fresh:
        fresh_history(plan, destination)
    print("4/4: tests in the new place")
    run_project_tests(destination)
    write_public_profile(root, plan["name"])
    print(f"Added {plan['name']} to {root.as_posix()}.")
    if project == destination:
        print(f"Way back: the project stayed in {destination.as_posix()}; nothing was cloned or moved.")
        if fresh:
            print(f"  The full earlier history is in {archive.as_posix()}.")
        else:
            print(f"  The strip is the last local commit: git -C {destination.as_posix()} reset --hard HEAD~1 takes it back.")
    elif plan["remote"]:
        print(f"Way back: the old project was not moved or deleted: {project.as_posix()}")
        print(f"  The new clone is {destination.as_posix()}; use the old folder to return without losing anything.")
    else:
        print(f"Way back: move {destination.as_posix()} back to {project.as_posix()}.")
        if fresh:
            print(f"  The full earlier history is in {archive.as_posix()}.")
    print_strip_report(report)


# docs-audit: a report of stale-doc candidates, never a failure. One
# repository at a time: paths named in its docs/ and README that are not
# there, `just <recipe>` mentions no Justfile it can reach defines, and notes
# marked `status: active` that are old and untouched. It prints file:line
# lines and a count and always exits 0; the person, or an agent, decides
# which candidates are real.
AUDIT_STALE_DAYS = 60
AUDIT_PATH = re.compile(r"`([^`\s]+)`")
AUDIT_LINK = re.compile(r"""\]\(([^)\s]+)(?:\s+(?:"[^"]*"\s*|'[^']*'\s*)?)?\)""")
AUDIT_SCHEME = re.compile(r"^[a-zA-Z][a-zA-Z0-9+-]*:")
AUDIT_JUST = re.compile(r"""^just\s+(?:(?:-[fd]|--justfile|--working-directory)\s+(?:"[^"]*"|'[^']*'|<[^>]*>|[^\s"'<]\S*)\s+|(?!(?:-[fd]|--justfile|--working-directory)\s)--?\S+\s+)*([a-z][a-z0-9_-]*)(?=\s|[)]|$)""")
AUDIT_SPLIT = re.compile(r"&&|\|\||;|\||\$\(|\(")
AUDIT_FLAG = re.compile(r"(?<![\w-])(?:--\w[\w-]*|-[a-zA-Z])\b")
AUDIT_HISTORY = re.compile(r"\b(removed|renamed|retired|formerly|used to|replaced|obsolete|was (?:once )?called|no longer)\b", re.I)
# Outputs of reviews, graphify and builds, and private or nested checkouts (#48).
AUDIT_GENERATED = ("docs/reviews/", "graphify-out/", "build/", "target/", "dist/",
                   "node_modules/", "brain/", "repos/", ".references/")
AUDIT_DATE = re.compile(r"^(?:date|updated|created):\s*['\"]?(\d{4}-\d{2}-\d{2})", re.MULTILINE)
AUDIT_ACTIVE = re.compile(r"^status:\s*['\"]?active['\"]?\s*$", re.IGNORECASE)


def audit_recipes(justfiles):
    """Every recipe and alias the given Justfiles define, imports included."""
    found = {}
    complete = True
    for path in justfiles:
        if not path.is_file():
            continue
        # The handbook documents the recipes a project gets from just stack.
        for example in (path.parent / ".ai-backbone/examples").glob("stack-*.just"):
            for name in recipe_names(example):
                found.setdefault(name, None)
        try:
            dump = subprocess.run(
                ["just", "--justfile", str(path), "--working-directory", str(path.parent),
                 "--dump", "--dump-format", "json"],
                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                text=True, encoding="utf-8", errors="replace", timeout=30,
            )
            data = json.loads(dump.stdout) if dump.returncode == 0 else None
        except (OSError, ValueError, subprocess.TimeoutExpired):
            data = None
        if data:
            for name, recipe in data.get("recipes", {}).items():
                if not found.get(name):
                    found[name] = (path.parent, recipe)
            for name, alias in data.get("aliases", {}).items():
                if not found.get(name):
                    target = data.get("recipes", {}).get(alias.get("target"))
                    found[name] = (path.parent, target) if target else None
        else:
            complete = False
            for name in recipe_names(path):
                found.setdefault(name, None)
    return found, complete


def audit_flags(folder, recipe):
    """Look for literal options without running the documented command."""
    # Recipes may locate sibling scripts with {{source_directory()}}.
    body = "\n".join("".join(part if isinstance(part, str) else
                             "." if part == [["call", "source_directory"]] else " "
                             for part in row)
                     for row in recipe["body"])
    flags = set(AUDIT_FLAG.findall(body))
    for param in recipe["parameters"]:
        for key, prefix in (("short", "-"), ("long", "--")):
            if param.get(key):
                flags.add(prefix + param[key])
    base = folder.resolve()
    for script in re.findall(r"[\w./-]+\.(?:py|sh|mjs|js|pl|rb)\b", body):
        if Path(script).is_absolute() or ".." in Path(script).parts:
            continue
        for origin in (base, base / ".ai-backbone"):
            path = origin / script
            if path.is_file() and base in path.resolve().parents:
                flags.update(AUDIT_FLAG.findall(file_text(path)))
                break
    return flags


def audit_example(repo, local, line):
    """Project layouts and files installed from templates in the handbook (#48)."""
    backbone = repo / ".ai-backbone"
    if local.startswith(".ai-backbone/"):
        name = local.split("/", 1)[1]
        # Projects install the backbone's root changelog under .ai-backbone.
        if name == "CHANGELOG.md" and is_backbone_repo(repo):
            return (repo / name).is_file()
        return any((backbone / source / name).is_file() for source in ("examples", "templates"))
    if local in ("docs/audit-lenses.md", "docs/upstream.toml") and (backbone / "templates" / local[5:]).is_file():
        return True
    if local.startswith("docs/") and f"Each product keeps `{local}`" in line:
        return True
    if (backbone / "templates/public" / (local + ".tmpl")).is_file():
        return True
    # Group initialisation creates docs/rules. Layout tables show optional
    # subdirectories of the folder in the first column, e.g. src/web.
    return local == "docs/rules/" or (
        line.startswith("| `" + local.split("/", 1)[0] + "/` |") and not Path(local).suffix)


def audit_path_word(word):
    """A backticked word that reads as a path inside the repository."""
    word = word.split("#", 1)[0].rstrip(".,;:")
    word = re.sub(r":\d+(?:-\d+)?$", "", word)
    if not word or "://" in word or word.startswith(("/", "-", "~", ".")) and not word.startswith(("./", ".ai-backbone/")):
        return ""
    if any(c in word for c in "*?[]{}<>$@=|\\'\"()"):
        return ""
    if re.search(r"NNN|YYYY|XXX", word):
        return ""
    if "/" not in word:
        return ""
    return word


def audit_doc_files(repo):
    files = []
    for name in ("README.md", "README", "AGENTS.md", "CONTRIBUTING.md"):
        if (repo / name).is_file():
            files.append(repo / name)
    files.extend(path for path in sorted(repo.glob(".agents/skills/*/SKILL.md")) if path.is_file())
    docs = repo / "docs"
    if docs.is_dir():
        for path in sorted(docs.rglob("*.md")):
            if {"reviews", "logs"}.intersection(path.relative_to(docs).parts) or re.fullmatch(
                    r"(changelog|backlog|(?:.*[-_])?log)\.md", path.name, re.I):
                continue
            if path.is_file():
                files.append(path)
    return files


def audit_git_time(path):
    """The last commit time of a file, or its modification time when git has none."""
    try:
        result = subprocess.run(
            ["git", "-C", str(path.parent), "log", "-1", "--format=%ct", "--", path.name],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, timeout=10,
        )
        if result.returncode == 0 and result.stdout.strip():
            return int(result.stdout.strip())
    except (OSError, ValueError, subprocess.TimeoutExpired):
        pass
    return int(path.stat().st_mtime)


def audit_history(repo):
    """Every path a commit of this repository ever deleted, and its folders."""
    try:
        result = subprocess.run(
            ["git", "-C", str(repo), "log", "--format=", "--name-only", "--diff-filter=D", "--no-renames", "HEAD"],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, encoding="utf-8", errors="replace", timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired):
        return set()
    gone = set()
    for line in result.stdout.splitlines():
        parts = line.strip().split("/")
        for end in range(1, len(parts) + 1):
            gone.add("/".join(parts[:end]))
    return gone


def audit_repository(root, repo, justfiles, note_dirs, now):
    """Print one repository's candidates as file:line lines from root; return their number."""
    found = 0
    recipes, complete = audit_recipes(justfiles)
    flags = {}
    gone = audit_history(repo)

    def say(path, line, text, confidence="suspected"):
        nonlocal found
        found += 1
        print(f"{relative_text(path, root)}:{line}: {text} [{confidence}]")

    for doc in audit_doc_files(repo):
        text = file_text(doc)
        relative = doc.relative_to(repo)
        spec = relative.parts[0] == "docs" and "specs" in relative.parts and doc.name.lower() != "readme.md"
        if spec and not re.search(r"""(?im)^status:\s*['"]?done['"]?\s*$""", "\n".join(text.splitlines()[:10])):
            continue
        section = 0
        fenced = False
        for number, line in enumerate(text.splitlines(), 1):
            if line.lstrip().startswith(("```", "~~~")):
                fenced = not fenced
                continue
            if spec and not fenced:
                heading = re.match(r"^(#+)\s+(.+)", line)
                if heading and (not section or len(heading[1]) <= section):
                    section = len(heading[1]) if heading[2].strip().lower() in (
                        "usage", "current usage", "commands") else 0
            if spec and not section:
                continue
            if not fenced and AUDIT_HISTORY.search(line):
                line = " ".join(sentence for sentence in re.split(r"(?<=[.!?])(?<!\b[a-zA-Z]\.)\s+", line)
                                if not AUDIT_HISTORY.search(sentence))
            # A command is `just` at the start of a backticked span or of a
            # fenced line's command, after && ; | or a $ prompt; prose such
            # as "install just prek" never counts.
            spans = [line] if fenced else re.findall(r"`([^`]+)`", line)
            recipes_named = {}
            for span in spans:
                for segment in AUDIT_SPLIT.split(span):
                    command = segment.strip().lstrip("$ ").split("#", 1)[0]
                    match = AUDIT_JUST.match(command)
                    if match:
                        options = recipes_named.setdefault(match[1], set())
                        rest = re.sub(r'"[^"]*"|\'[^\']*\'', "", command[match.end():])
                        options.update(AUDIT_FLAG.findall(rest))
            for recipe, options in recipes_named.items():
                if recipes and recipe not in recipes:
                    # A skill can ask the consuming project to write its own recipe.
                    if relative.parts[0] == ".agents" and f"as a recipe, `just {recipe} " in line:
                        continue
                    # The delegate preamble uses e2e as an example of a project's long tests.
                    if relative.as_posix() == ".agents/skills/delegate/SKILL.md" and recipe == "e2e":
                        continue
                    say(doc, number, f"just {recipe}: no Justfile here defines it",
                        "checked" if complete else "suspected")
                elif options and recipes.get(recipe):
                    if recipe not in flags:
                        flags[recipe] = audit_flags(*recipes[recipe])
                    for flag in sorted(options - flags[recipe]):
                        say(doc, number, f"just {recipe} {flag}: flag not found in recipe or script")
            if fenced:
                continue
            words = [audit_path_word(word) for word in AUDIT_PATH.findall(line)]
            links = [urllib.parse.unquote(re.split(r"[#?]", link, maxsplit=1)[0])
                     for link in AUDIT_LINK.findall(re.sub(r"(`+).*?\1", "", line))
                     if not link.startswith(("#", "/")) and not AUDIT_SCHEME.match(link)]
            words += links
            for word in dict.fromkeys(word for word in words if word):
                if (doc.parent / word).exists() or (word not in links and (repo / word).exists()):
                    continue
                # Only a path that reads as this repository's: its first folder
                # is here, or a commit once deleted it. `owner/repo` and a file
                # a project will have one day stay quiet.
                local = word[2:] if word.startswith("./") else word
                if word not in links and (local.startswith(AUDIT_GENERATED) or audit_example(repo, local, line)):
                    continue
                top = local.split("/", 1)[0]
                if word in links or top == ".ai-backbone" or (repo / top).exists() or local.rstrip("/") in gone:
                    say(doc, number, f"{word}: path not found")

    seen = set()
    for folder in note_dirs:
        if not folder.is_dir():
            continue
        for note in sorted(folder.rglob("*.md")):
            if note in seen or not note.is_file():
                continue
            seen.add(note)
            lines = file_text(note).splitlines()
            status_line = next((n for n, line in enumerate(lines[:40], 1) if AUDIT_ACTIVE.match(line)), 0)
            if not status_line:
                continue
            touched = audit_git_time(note)
            dated = AUDIT_DATE.search("\n".join(lines[:40]))
            if dated:
                try:
                    written = int(datetime.datetime.strptime(dated.group(1), "%Y-%m-%d")
                                  .replace(tzinfo=datetime.timezone.utc).timestamp())
                except ValueError:
                    written = touched
            else:
                written = touched
            limit = AUDIT_STALE_DAYS * 86400
            if now - written > limit and now - touched > limit:
                days = (now - touched) // 86400
                say(note, status_line, f"status: active, untouched for {days} days")
    return found


def docs_audit(root, name=""):
    """Report stale-doc candidates of every repository here, or the named one."""
    path = root / ".ai-backbone" / "project.toml"
    layout = "single"
    if path.is_file():
        layout = read_config(root).get("layout", "single")
    units = []
    if layout in ("group", "forks"):
        if name:
            if layout == "group":
                name = resolve_run(root, name)
            elif not (root / "repos" / name).is_dir():
                raise GroupError(f"unknown repository '{name}'")
            names = [name]
        else:
            folder = root / "repos"
            names = sorted(p.name for p in folder.iterdir() if p.is_dir()) if folder.is_dir() else []
        for each in names:
            repo = root / "repos" / each
            units.append((repo, [repo / "Justfile", root / "Justfile"],
                          [repo / "docs", root / "docs" / "specs" / each, root / "brain" / each]))
    elif name:
        raise GroupError("docs-audit takes a name only in a group or forks shell")
    elif layout == "shell":
        units.append((root / "repo", [root / "repo" / "Justfile", root / "Justfile"],
                      [root / "repo" / "docs", root / "docs", root / "brain"]))
    else:
        units.append((root, [root / "Justfile"], [root / "docs", root / "brain"]))
    now = int(datetime.datetime.now(datetime.timezone.utc).timestamp())
    total = 0
    for repo, justfiles, note_dirs in units:
        total += audit_repository(root, repo, justfiles, note_dirs, now)
    noun = "repository" if len(units) == 1 else "repositories"
    print(f"docs-audit: {total} candidate(s) in {len(units)} {noun}. A report: nothing failed; read each line and decide.")
    return 0


def main(argv):
    if not argv:
        raise GroupError("name a group operation")
    root = Path.cwd().resolve()
    if argv == ["init"]:
        ensure(root)
    elif argv == ["names"]:
        # The group's own projects: the one-project defaults and the shell's
        # hooks cover these. The backbone keeps its own hooks and stays out.
        for name, table in projects(root).items():
            if table["kind"] != "backbone":
                print(name)
    elif argv[0] == "resolve" and len(argv) <= 2:
        print(resolve(root, argv[1] if len(argv) == 2 else ""))
    elif argv[0] == "resolve-run" and len(argv) <= 2:
        print(resolve_run(root, argv[1] if len(argv) == 2 else ""))
    elif argv == ["summary"]:
        summary(root)
    elif argv[0] == "repo-check" and len(argv) <= 2:
        return repo_check(root, argv[1] if len(argv) == 2 else "")
    elif argv[0] == "add":
        plan, apply, fresh = parse_add_arguments(root, argv[1:])
        if not apply or plan["clashes"]:
            print_add_plan(plan, not apply)
        if plan["clashes"]:
            raise GroupError(f"group-add found {len(plan['clashes'])} clash(es); nothing changed")
        if apply:
            apply_add(plan, fresh)
    elif argv[0] == "strip" and len(argv) == 2:
        group_strip(root, argv[1])
    elif argv[0] == "repair" and len(argv) == 2:
        group_repair(root, argv[1])
    elif argv[0] == "run" and len(argv) == 3:
        name = resolve_run(root, argv[1])
        if argv[2] not in ("test", "lint"):
            raise GroupError("a group route runs only test or lint")
        recipe = test_recipe(root, name) if argv[2] == "test" else argv[2]
        run_project_recipe(root / "repos" / name, recipe)
    elif argv[0] == "test-recipe" and len(argv) == 2:
        print(test_recipe(root, resolve_run(root, argv[1])))
    elif argv[0] == "never-push" and len(argv) == 2:
        print(never_push_reason(Path(argv[1]).resolve()))
    elif argv[0] in ("read-allow", "read-deny", "write-deny") and len(argv) == 2:
        for pattern in limit_paths(root, argv[1])[argv[0].replace("-", "_")]:
            print(pattern)
    elif argv[0] == "kind" and len(argv) == 2:
        name = resolve(root, argv[1])
        print(projects(root)[name]["kind"])
    elif argv[0] == "docs-audit" and len(argv) <= 2:
        return docs_audit(root, argv[1] if len(argv) == 2 else "")
    elif argv[0] == "opencode" and len(argv) == 3:
        configure_opencode(root, argv[1], Path(argv[2]))
    else:
        raise GroupError("unknown group operation or arguments")


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]) or 0)
    except GroupError as exc:
        print(f"refuses: {exc}", file=sys.stderr)
        sys.exit(1)
