# .ai-backbone/core.just — the backbone's recipes, version 26.12.0
#
# THIS FILE IS OWNED BY THE BACKBONE. `just template-update` overwrites it.
# Put your own recipes in `Justfile` or in `stack.just` instead.
#
# A recipe that takes an argument reads it as `$1` under `[positional-arguments]`,
# the attribute on the line directly above its header. Never write `{{arg}}`
# inside a script: whatever the person typed would run as a command.
#
# Needs just 1.29.0 or newer (the [positional-arguments] attribute). setup.sh
# says so before an older just stops at "unknown attribute".
#
# Versions follow CalVer YY.M.PATCH (https://calver.org), which is also valid
# Semantic Versioning: two-digit year, month without a leading zero, patch from
# 0. A new month starts at .0; a second release in the month is the next patch.
# .ai-backbone/manifest.txt lists every file the backbone owns.

# UTF-8 mode makes every Python a recipe runs read and write UTF-8.
export PYTHONUTF8 := "1"

# In some locales [a-z] is not the 26 letters: on Linux, tr_TR leaves "i" out of
# it in grep, sed and bash's =~, so `just stack` never offered swift there. The
# collation decides that; messages, dates and the letters themselves keep the
# person's locale. An LC_ALL the person exports still wins over this.
export LC_COLLATE := "C"

# Per-machine settings (spec 060). Only this project's own `.env.backbone` is
# read, never a parent folder's and never a `.env`, and only the names below are
# exported, the shell's value first. The file is `KEY=value` lines: `#` starts a
# comment line, nothing is expanded, a value may hold `=`, the last line wins.
# A name in neither place is exported empty; every reader takes empty as unset.
# AI_BACKBONE_NO_SETTINGS=1 skips the file: the self-test runs throwaway
# projects with `just -f <backbone>/Justfile`, so without it the machine's own
# file reached every check (n-b9269a).
_settings := if env("AI_BACKBONE_NO_SETTINGS", "") != "" { "\n" } else { "\n" + replace(shell('cat -- "$1" 2>/dev/null || true', justfile_directory() / ".env.backbone"), "\r", "") + "\n" }
export WORKER := env("WORKER", replace_regex(_settings, '(?s)\A(?:.*\nWORKER=([^\n]*)\n.*|.*)\z', '${1}'))
export WORKER_BIN := env("WORKER_BIN", replace_regex(_settings, '(?s)\A(?:.*\nWORKER_BIN=([^\n]*)\n.*|.*)\z', '${1}'))
export WORKER_MODEL := env("WORKER_MODEL", replace_regex(_settings, '(?s)\A(?:.*\nWORKER_MODEL=([^\n]*)\n.*|.*)\z', '${1}'))
export DELEGATE_SANDBOX := env("DELEGATE_SANDBOX", replace_regex(_settings, '(?s)\A(?:.*\nDELEGATE_SANDBOX=([^\n]*)\n.*|.*)\z', '${1}'))
export FRESH_READER := env("FRESH_READER", replace_regex(_settings, '(?s)\A(?:.*\nFRESH_READER=([^\n]*)\n.*|.*)\z', '${1}'))

# ──────────────────────────── you ────────────────────────────

# The four commands you will ever type
[group('you')]
help:
    @echo
    @just _msg help-save
    @just _msg help-undo
    @just _msg help-publish
    @just _msg help-doctor
    @echo
    @just _msg help-rest

# Open one visible, signed-in console window for the agent to drive (spec 045).
[positional-arguments]
browser url="":
    @just _browser open ${1:+"$1"}

# Stop the console window by the PID in its state file, never by process name.
browser-close:
    @just _browser close

# One bounded lane for npx, Chromium and every browser command (spec 045).
[positional-arguments]
_browser command *args:
    #!/usr/bin/env bash
    set -uo pipefail
    out=$(mktemp 2>/dev/null) || exit 1
    if [ "$1" = close ]; then
      node .ai-backbone/browser.mjs "$@" >"$out" 2>&1 &
    elif [ "${AI_BACKBONE_OFFLINE:-}" = 1 ]; then
      npx --loglevel=warn --offline --yes --package playwright-core@1.66.1 node .ai-backbone/browser.mjs "$@" >"$out" 2>&1 &
    else
      npx --loglevel=warn --yes --package playwright-core@1.66.1 node .ai-backbone/browser.mjs "$@" >"$out" 2>&1 &
    fi
    job=$!
    ( sleep 120 & echo "$!" > "$out.sleep"; wait "$!"; [ -e "$out.done" ] || kill "$job" 2>/dev/null ) >/dev/null 2>&1 &
    watch=$!
    wait "$job" 2>/dev/null; rc=$?
    : > "$out.done"
    i=0; until [ -s "$out.sleep" ] || [ "$i" -ge 100 ]; do sleep 0.02; i=$((i + 1)); done
    kill "$(cat "$out.sleep" 2>/dev/null)" 2>/dev/null; wait "$watch" 2>/dev/null
    cat "$out"
    rm -f "$out" "$out.sleep" "$out.done"
    if [ "$rc" -gt 128 ]; then echo "The browser command exceeded 120 seconds."; exit 1; fi
    exit "$rc"

# ─────────────────────────── setup ───────────────────────────

# Do the checks still carry the lessons they were built on?
[group('setup')]
ci-check:
    #!/usr/bin/env bash
    set -uo pipefail
    shopt -s nullglob
    files=(.github/workflows/*.yml .github/workflows/*.yaml)
    if [ ${#files[@]} -eq 0 ]; then
      echo "No checks in this project yet. Add them: just ci-init"; exit 0
    fi
    # Four of the five lessons the starter carries are SETTINGS, and a setting
    # cannot fail on a runner: it silently stops being there the first time
    # somebody edits the file. So they are checked here instead, on the commit.
    # Only what this backbone has measured is asserted — which is why every rule
    # but the first asks about cargo, and why nothing here judges a language
    # nobody has run on a runner yet. fmt is the step `cargo fmt --check`
    # (n-af4b74), required where the project has a Cargo.toml.
    # Flutter was checked against these rules on 2026-09-23, with
    # examples/ci-flutter.yml: the concurrency rule is the one that applies to
    # it, and it holds; the others ask about cargo and stay silent. No Flutter
    # rule was added, because no Flutter run on a runner has been measured yet.
    bad=0
    say() { bad=$((bad+1)); printf '  FAIL  %s\n' "$1"; shift; for l in "$@"; do printf '        %s\n' "$l"; done; }
    for f in "${files[@]}"; do
      # A file's own comments are its reasons, not its answers: a line that says
      # --no-fail-fast in a comment must not pass the check for it. Backslash
      # continuations are joined first, so a flag on the next line still counts.
      body=$(sed -E 's/^[[:space:]]*#.*$//' "$f" | sed -e :a -e '/\\$/N;s/\\\n//;ta')
      skip=" $(grep -oE '#[[:space:]]*ci-check:[[:space:]]*skip[[:space:]]+[a-z-]+' "$f" | awk '{print $NF}' | tr '\n' ' ') "
      had=$bad
      has()     { printf '%s' "$body" | grep -qE "$1"; }
      skipped() { case "$skip" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

      # Only a workflow a push or a pull request starts can have a run to
      # supersede. A release or a scheduled job has nothing to cancel.
      if ! skipped concurrency && has '(pull_request|push)'; then
        if ! has '^[[:space:]]*concurrency:'; then
          say "$f: no concurrency group" \
            'A branch under review pushed to three times in a minute runs three' \
            'times over, and the two answers nobody wants finish last. Above jobs:' \
            '  concurrency:' \
            '    group: ${{{{ github.workflow }}-${{{{ github.event_name == '"'"'pull_request'"'"' && github.ref || github.sha }}' \
            '    cancel-in-progress: ${{{{ github.event_name == '"'"'pull_request'"'"' }}'
        else
          if printf '%s' "$body" | grep -qiE 'cancel-in-progress:[[:space:]]*(true|yes)[[:space:]]*(#.*)?$'; then
            say "$f: cancel-in-progress is a plain true" \
              'Then a push to the default branch cancels the push before it, and' \
              'the commit that broke something never gets an answer. Ask instead:' \
              '  cancel-in-progress: ${{{{ github.event_name == '"'"'pull_request'"'"' }}'
          fi
          if printf '%s' "$body" | grep -A6 '^[[:space:]]*concurrency:' | grep -q 'group:' && \
           ! printf '%s' "$body" | grep -A6 '^[[:space:]]*concurrency:' | grep -q 'github.sha'; then
            say "$f: every push shares one concurrency group" \
              'On the default branch each commit needs a group of its own, or' \
              'pushes cancel or queue behind one another and the history you read' \
              'later to find where something broke is one answer for many' \
              'commits. Key it on the sha when the event is not a pull request:' \
              '  group: ${{{{ github.workflow }}-${{{{ github.event_name == '"'"'pull_request'"'"' && github.ref || github.sha }}'
          fi
        fi
      fi

      # From here on, cargo only. The disk and the debug-info lessons were
      # measured once, on one Rust workspace on a Linux runner. Firing them at a
      # Go or a Gradle build would be asserting something nobody here has ever
      # seen, and blocking somebody's commit over it.
      if ! skipped room && has 'runs-on:.*ubuntu' && has 'cargo (build|test)' \
         && ! has '(df -h|/usr/share/dotnet|uses:[[:space:]]*\./\.github/actions/)'; then
        say "$f: nothing frees the runner's disk" \
          'A GitHub runner arrives with about 14 GB free, and a .NET SDK, an' \
          'Android SDK, a Haskell toolchain and a copy of Boost you will never' \
          'use. Deleting them gave 30 GB on the project this was measured on. A' \
          'linker that runs out of disk dies of a bus error and names no cause.' \
          'One step, first in the job:' \
          '  sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /usr/local/share/boost'
      fi

      if ! skipped debug-info && has 'cargo (build|test)' \
         && ! has 'CARGO_PROFILE_(TEST|DEV)_DEBUG' \
         && ! grep -qs 'line-tables-only' Cargo.toml; then
        say "$f: full debug info in CI" \
          'Debug info is a map for a debugger, and nobody attaches one to a' \
          'runner. It is gigabytes, and it is how the disk above fills. Keep the' \
          'line numbers a panic needs and drop the rest, under env:' \
          '  CARGO_PROFILE_DEV_DEBUG: line-tables-only' \
          '  CARGO_PROFILE_TEST_DEBUG: line-tables-only'
      fi

      # This waiver is the one that has to be smaller than a file. A workflow
      # can hold one cargo test line that means it — a single test binary has
      # nothing to fail fast past — and another that is a plain oversight. So a
      # `ci-check: skip no-fail-fast` comment ON a cargo test line, or on the
      # line directly above it, waives that line and no other. Anywhere else in
      # the file it waives the file, the way every other waiver does. Which is
      # why the joining above is repeated here: line numbers survive it.
      numbered=""; n=0; start=0; buf=""
      while IFS= read -r raw || [ -n "$raw" ]; do
        n=$((n+1))
        [ -n "$buf" ] || start=$n
        buf="$buf$raw"
        case "$buf" in *\\) buf="${buf%\\}"; continue ;; esac
        numbered="$numbered$start $buf"$'\n'; buf=""
      done < <(sed -E 's/^[[:space:]]*#.*$//' "$f")
      [ -z "$buf" ] || numbered="$numbered$start $buf"$'\n'

      # Every cargo test the file actually runs, and which of them are bare.
      cargo_at=" "; offenders=" "
      while IFS= read -r numline; do
        num="${numline%% *}"; line="${numline#* }"
        printf '%s' "$line" | grep -qE '(^|[^a-z-])cargo test' || continue
        # An ordinary trailing comment is not part of the command.
        line="${line%%#*}"
        [ -n "$line" ] || continue
        # A sentence about cargo test is not a cargo test.
        case "$(printf '%s' "$line" | sed -E 's/^[[:space:]]+//' | cut -d' ' -f1)" in echo|printf) continue ;; esac
        cargo_at="$cargo_at$num "
        case "$line" in *--no-run*|*--list*|*--no-fail-fast*) continue ;; esac
        offenders="$offenders$num "
      done <<< "$numbered"

      # A waiver touching a cargo test line speaks for that line alone: written
      # on the command it is that command's, written on a line of its own it
      # belongs to the command under it. Touching neither, it is the file's.
      at() { case "$cargo_at" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
      waived=" "; nff_whole_file=0
      while IFS= read -r w; do
        [ -n "$w" ] || continue
        if at "$w"; then waived="$waived$w "
        elif at "$((w+1))"; then waived="$waived$((w+1)) "
        else nff_whole_file=1; fi
      done < <(grep -nE '#[[:space:]]*ci-check:[[:space:]]*skip[[:space:]]+no-fail-fast' "$f" | cut -d: -f1)

      if [ "$nff_whole_file" -eq 0 ]; then
        for num in $offenders; do
          case "$waived" in *" $num "*) continue ;; esac
          say "$f line $num: cargo test without --no-fail-fast" \
            'Cargo stops at the first test BINARY that fails, so one red push' \
            'tells you about one defect and you find the next one tomorrow. Six' \
            'went unrun the first time a project here got this far. Write:' \
            '  cargo test --workspace --no-fail-fast' \
            'Deliberate on this one line? Say so on the line itself, and every' \
            'other cargo test in the file stays watched:' \
            '  cargo test -p one-binary   # ci-check: skip no-fail-fast - one binary'
          break
        done
      fi

      # n-af4b74: where this project has Rust, the checks run cargo fmt.
      if ! skipped fmt && [ -f Cargo.toml ] && has 'cargo (build|test|clippy)' \
         && ! has 'cargo fmt --check'; then
        say "$f: no cargo fmt --check" \
          'A one-line rustfmt miss passes these checks and fails first when' \
          'the image is built. Where the project has Rust, the checks run:' \
          '  cargo fmt --check'
      fi

      [ "$bad" -eq "$had" ] && printf '  ok    %s\n' "$f"
    done
    echo
    if [ "$bad" -eq 0 ]; then
      echo "Every lesson these checks were built on is still in force."
    else
      if [ "$bad" -eq 1 ]; then echo "One lesson is not in force. The lines above say what it costs."
      else echo "$bad lessons are not in force. The lines above say what each one costs."; fi
      echo "Meant on purpose? Say so in the workflow and this stops asking. One of:"
      echo "  # ci-check: skip concurrency | room | debug-info | no-fail-fast | fmt"
      echo "with the reason after it, on the same line. A no-fail-fast waiver"
      echo "written on a cargo test line, or the line above one, waives that"
      echo "line alone; anywhere else in the file it waives the whole file."
      exit 1
    fi

# Add the checks GitHub runs on every push: just ci-init | just ci-init rust | just ci-init image (a Docker image after them)
[group('setup')]
[positional-arguments]
ci-init lang="":
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    lang="$1"
    if [ -n "$(just _local-only)" ]; then
      echo "This project is local-only (git config ai-backbone.local-only true): there is no GitHub to run checks on."; exit 1
    fi
    root=$PWD
    code=$(just _code-dir)
    src=""
    if [ -n "$(just _is-backbone)" ]; then src="$root"; else src=$(just _backbone 2>/dev/null) || true; fi
    if [ "$code" != "." ]; then cd "$code"; fi
    export JUST_JUSTFILE="$(cygpath -m "$root/Justfile" 2>/dev/null || printf %s "$root/Justfile")" JUST_WORKING_DIRECTORY="$(cygpath -m "$root" 2>/dev/null || printf %s "$root")"
    # `just ci-init image`: not a language but the delivery after the checks
    # (spec 026). A recipe of its own would have been the 41st a new project
    # lists; it is a kind of check written once, like the others here.
    if [ "$lang" = image ]; then
      # CI/CD for a project that ships as a container (spec 026). The workflow is
      # the backbone's examples/image.yml, copied once; after a template-update the
      # same command says when the copy here differs from the backbone's, and
      # never overwrites it: the copy is the project's, and may be edited.
      if [ ! -f Dockerfile ]; then
        echo "No Dockerfile in this project's root, so there is no image to build. Write one first, then run this again."; exit 1
      fi
      f="${src:+$src/.ai-backbone/examples/image.yml}"
      if [ -z "$src" ] || [ ! -f "$f" ]; then
        echo "The backbone is not on this machine next to the project, so there is"
        echo "nothing to copy from. Put it beside this folder, or set AI_BACKBONE."
        exit 1
      fi
      mkdir -p .github/workflows
      if [ -f .github/workflows/image.yml ]; then
        if cmp -s "$f" .github/workflows/image.yml; then
          echo "  ok      .github/workflows/image.yml is the backbone's, as it is now"
        else
          echo "  differs .github/workflows/image.yml is not the backbone's examples/image.yml:"
          diff -u .github/workflows/image.yml "$f" | sed -n '3,40p' | sed 's/^/          /' || true
          echo "          Edited here on purpose? Keep it. Behind? Take the backbone's lines above into it."
        fi
      else
        cp "$f" .github/workflows/image.yml
        echo "  added   .github/workflows/image.yml (the image, built after the checks pass on main)"
        # The commit hook that keeps the workflow's lessons, as ci-init adds it.
        added=$(just _hook-ci || true)
        if [ -n "$added" ]; then echo "  $added"; just hooks-install >/dev/null 2>&1 || true; fi
      fi
      if [ ! -f .github/dependabot.yml ] && [ -f "$src/.ai-backbone/examples/dependabot-docker.yml" ]; then
        cp "$src/.ai-backbone/examples/dependabot-docker.yml" .github/dependabot.yml
        echo "  added   .github/dependabot.yml (the base images and the compose file too; delete the entries this project has not)"
      fi
      wf=(.github/workflows/*.yml .github/workflows/*.yaml)
      if ! grep -lqs '^name: *checks *$' "${wf[@]}"; then
        echo "  warn    image.yml waits for a workflow named checks, and there is none yet -> just ci-init"
      fi
      echo
      just --working-directory "$(pwd -W 2>/dev/null || pwd)" ci-check || true
      echo
      echo "The server pulls the image, tagged by commit; GitHub never holds a key to it:"
      echo "  docker pull ghcr.io/<owner>/<repo>:<commit>"
      echo "A service contract for the host, to start from: .ai-backbone/examples/compose-service.yml in the backbone."
      echo "Next: just publish. After the next green checks on main: just ci"
      exit 0
    fi
    # Nobody should have to say what this project is written in twice.
    if [ -z "$lang" ]; then
      # nullglob drops a pattern that matches nothing, but a plain name with no
      # wildcard in it survives whether or not the file is there, so the two are
      # asked about differently. A project with no marker at all gets the part
      # that is true anywhere rather than a guess about its language. The marker
      # is the one thing a file name in examples/ cannot say, so it is written
      # here; the name it leads to is the one the example files carry.
      rust=(*/Cargo.toml src/*/Cargo.toml)
      swift=(*/Package.swift *.xcodeproj)
      flutter=(*/pubspec.yaml src/*/pubspec.yaml)
      found=()
      if [ -f Cargo.toml ]    || [ ${#rust[@]}  -gt 0 ];   then found+=(rust); fi
      if [ -f Package.swift ] || [ ${#swift[@]} -gt 0 ];   then found+=(swift); fi
      if [ -f pubspec.yaml ]  || [ ${#flutter[@]} -gt 0 ]; then found+=(flutter); fi
      # Two languages is a real shape — Flutter apps with a Rust server beside
      # them — and the first one this found used to win in silence, so such a
      # project got the Rust checks and none for its apps. Asked instead.
      if [ ${#found[@]} -gt 1 ]; then
        echo "This project has more than one language: ${found[*]}. Name the one to check on every push:"
        for l in "${found[@]}"; do echo "  just ci-init $l"; done
        exit 1
      fi
      lang="${found[0]:-generic}"
    fi
    # Where a Flutter project keeps the pubspec.yaml that pins its SDK: the
    # workspace root. The two files copied below name it, and each is pointed
    # at the real one. Only what this run copies is touched.
    fdir=""
    if [ "$lang" = flutter ]; then
      apps=(src/*/pubspec.yaml)
      if   [ -f pubspec.yaml ];     then fdir=.
      elif [ -f src/pubspec.yaml ]; then fdir=src
      elif [ ${#apps[@]} -eq 1 ];   then fdir="${apps[0]%/pubspec.yaml}"
      fi
    fi
    if [ -z "$src" ]; then
      echo "The backbone is not on this machine next to the project, so there is"
      echo "nothing to copy from. Put it beside this folder, or set AI_BACKBONE."
      exit 1
    fi
    # The update bot first, and whether or not a workflow is ready for this
    # language. The two were one step, so dependabot-swift.yml could never be
    # reached (there is no ci-swift.yml to get past) and a Flutter project got
    # no update bot at all. A pull request that says a package is behind needs
    # no workflow to be worth reading.
    if [ ! -f .github/dependabot.yml ] && [ -f "$src/.ai-backbone/examples/dependabot-$lang.yml" ]; then
      mkdir -p .github
      cp "$src/.ai-backbone/examples/dependabot-$lang.yml" .github/dependabot.yml
      echo "  added   .github/dependabot.yml (GitHub opens a pull request when something is behind)"
      # pub's entry names the folder of the pubspec.yaml, and "/" had none in
      # the src/ shapes: its job failed on every schedule and no pub pull
      # request ever opened (spec 015 review). The github-actions entry stays
      # at "/". How Dependabot treats a pub workspace has not been measured.
      if [ -n "$fdir" ] && [ "$fdir" != . ]; then
        t=$(mktemp)
        awk -v d="/$fdir" '
          /package-ecosystem: *"pub"/ { pub = 1 }
          pub && /^[ \t]*directory:/ { sub(/"[^"]*"/, "\"" d "\""); pub = 0 }
          { print }' .github/dependabot.yml > "$t"
        cat "$t" > .github/dependabot.yml; rm -f "$t"
        echo "          its pub entry pointed at /$fdir, where the pubspec.yaml is"
      fi
    fi
    f="$src/.ai-backbone/examples/ci-$lang.yml"
    if [ ! -f "$f" ]; then
      echo "No ready checks for '$lang'. Ready: $(just _examples "$src" ci)"
      if [ "$lang" = swift ]; then
        echo "The Rust one would not do: its largest step frees disk on a Linux"
        echo "runner, and Swift needs a Mac, where the room is taken by Xcode and"
        echo "cannot be deleted. Nobody here has measured a macOS runner, and a"
        echo "guess written down as a starter becomes a fact nobody rechecks."
      fi
      echo "Starting from the part that is true anywhere: just ci-init generic"
      exit 1
    fi
    mkdir -p .github/workflows
    copied=0
    mine=(.github/workflows/*.yml .github/workflows/*.yaml)
    # The image workflow `ci-init image` wrote is not a check: it waits for one.
    for i in "${!mine[@]}"; do [ "${mine[$i]}" != .github/workflows/image.yml ] || unset 'mine[i]'; done
    mine=("${mine[@]+"${mine[@]}"}")
    if [ ${#mine[@]} -gt 0 ]; then
      # Never a second workflow beside somebody's own: both would run, and the
      # second one is silent about doubling the bill.
      echo "  kept    the checks this project already has:"
      printf '          %s\n' "${mine[@]}"
    else
      cp "$f" .github/workflows/checks.yml
      echo "  added   .github/workflows/checks.yml (from ci-$lang.yml)"
      copied=1
      # The Flutter one reads its version from the workspace root's pubspec.yaml
      # and names src/, where this backbone keeps code. With the pubspec at the
      # root instead, the first run would stop at a file that is not there, so
      # the copy is pointed at the root. Only this recipe's own copy is touched,
      # written a line above; cat keeps the file's permissions, where mv would
      # hand it mktemp's.
      if [ "$lang" = flutter ] && [ -n "$fdir" ] && [ "$fdir" != src ]; then
        if [ "$fdir" = . ]; then pin=pubspec.yaml; else pin="$fdir/pubspec.yaml"; fi
        t=$(mktemp)
        sed "s#flutter-version-file: src/pubspec.yaml#flutter-version-file: $pin#" .github/workflows/checks.yml > "$t"
        cat "$t" > .github/workflows/checks.yml; rm -f "$t"
        echo "          pointed at $pin, where this project keeps its Flutter pin"
      fi
    fi
    echo
    just --working-directory "$(pwd -W 2>/dev/null || pwd)" ci-check || true
    echo
    # What a run costs, said once, here, because nothing on GitHub says it until
    # the month's minutes are gone: a project on this backbone used 2,000 of them
    # in two days (2026-09-16 and 17), and its checks were then switched off. Only a
    # private repository pays, and `just publish` creates private ones, so the
    # sentence is left out only where GitHub itself says the repository is public.
    private=""
    if [ -z "${AI_BACKBONE_OFFLINE:-}" ] && command -v gh >/dev/null 2>&1 && git remote get-url origin >/dev/null 2>&1; then
      private=$(GH_PAGER=cat gh repo view --json isPrivate -q .isPrivate 2>/dev/null || true)
    fi
    case "$private" in
      false) : ;;
      true)  echo "This repository is private: every run of these checks uses up the GitHub account's free minutes, and a month of them can be gone in days (one project here used 2,000 in two days)."; echo ;;
      *)     echo "In a private repository (the kind just publish creates) every run of these checks uses up the GitHub account's free minutes, and a month of them can be gone in days (one project here used 2,000 in two days)."; echo ;;
    esac
    # The commit hook is only for a workflow this recipe wrote. Installing it
    # over somebody's own file would block their next commit with rules they
    # were never told about, which is not this recipe's to do.
    if [ "$copied" -eq 1 ]; then
      added=$(just _hook-ci || true)
      if [ -n "$added" ]; then echo "  $added"; just hooks-install >/dev/null 2>&1 || true; echo; fi
      echo "Next: edit .github/workflows/checks.yml — the names and the commands in"
      echo "it are not this project's yet. Then: just publish. A minute later: just ci"
    else
      echo "Those are this project's own checks and they stay as they are."
      echo "Next: just publish. A minute later: just ci"
    fi

# Check that every tool this repo needs is installed
[group('setup')]
doctor:
    #!/usr/bin/env bash
    missing=0
    check() {
      if command -v "$1" >/dev/null 2>&1; then
        printf "  ok    %-10s %s\n" "$1" "$("$1" --version 2>&1 </dev/null | head -1)"
      else
        printf "  MISS  %-10s -> %s\n" "$1" "$2"; return 1
      fi
    }
    # Git Bash on Windows (spec 055): the install lines are winget's, and the
    # shell's own find and sort must be Git's, not System32's, which a
    # PowerShell or cmd start can put first.
    echo "Tools:"
    win=""
    case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*) win=1 ;; esac
    if [ -n "$win" ]; then
      for t in find sort; do
        case "$(command -v "$t")" in
          /usr/bin/*|/bin/*) ;;
          *) echo "  warn  $t is not Git's: run this from Git Bash (Start menu > Git Bash), not from PowerShell or cmd"; break ;;
        esac
      done
      check git      "winget install --id Git.Git -e"                               || missing=1
      check gh       "winget install --id GitHub.cli -e"                            || missing=1
      check uv       "winget install --id astral-sh.uv -e"                          || missing=1
      # Python 3.11 (tomllib) is found the way upstream.py finds it: `_py` asks uv,
      # python3, python, py. The Microsoft Store's python3 stub does not count.
      pyx=$(just _py 2>/dev/null || true)
      if [ -n "$pyx" ] && "$pyx" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
        printf "  ok    %-10s %s\n" "python" "$("$pyx" --version 2>&1 </dev/null | head -1)"
      else
        echo "  warn  python 3.11 or newer not found (the Store's python3 stub does not count) -> winget install --id Python.Python.3.11 -e   or   uv python install 3.12"
      fi
    else
      check git      "xcode-select --install   (macOS)  |  apt install git"         || missing=1
      check gh       "brew install gh          |  see cli.github.com"               || missing=1
      check uv       "curl -LsSf https://astral.sh/uv/install.sh | sh"              || missing=1
    fi
    check graphify "uv tool install graphifyy"                                    || missing=1
    check prek     "uv tool install prek"                                         || missing=1
    # RustSec's own reader (n-2ed2cf). The pin is the cargo-audit row.
    check cargo-audit "cargo install cargo-audit --version 0.23.0 --locked"      || missing=1
    bwrap_problem=$(just _sandbox bwrap-problem)
    if [ -n "$bwrap_problem" ]; then echo "  warn  $bwrap_problem"; fi
    # Spec 045: the same pinned package says whether its Chromium is installed.
    if just _browser executable >/dev/null 2>&1; then
      echo "  ok    Chromium (Playwright)"
    else
      echo "  warn  Chromium (Playwright) missing -> npx --yes playwright-core@1.66.1 install chromium"
    fi
    # A pin ahead of what is installed: the row says the version in use, and
    # this machine runs an older one, so every check on it tests something the
    # pin does not name (uv 0.8.17 under a pin of 0.12.19, spec 026). Said, never
    # fixed here: tools-update moves the tools.
    while IFS=$'\t' read -r tool have at pin name; do
      [ -n "$tool" ] && [ "$have" != - ] || continue
      old="${pin#v}"
      grep -qE '^[0-9]+(\.[0-9]+)*$' <<< "$old" || continue
      if [ "$old" != "$have" ] && [ "$(printf '%s\n%s\n' "$old" "$have" | sort -V | tail -1)" = "$old" ]; then
        echo "  warn  $tool $have is older than its pin $pin in docs/upstream.toml -> just tools-update"
      fi
    done <<< "$(just _tool-pins)"
    # Git Bash: what the publish scan, the line endings and long paths need.
    # Said, never changed: the person's git settings are theirs.
    if [ -n "$win" ]; then
      perl -MEncode -e1 >/dev/null 2>&1 || echo "  warn  perl with the Encode module is missing: just publish refuses without it. Git for Windows ships it under /usr/bin; reinstall Git for Windows (winget install --id Git.Git -e)"
      [ "$(git config --get core.longpaths 2>/dev/null)" = true ] || echo "  warn  core.longpaths is off: a path past 260 characters (node_modules) fails -> git config --global core.longpaths true"
      if [ -f .gitattributes ] && grep -qE '^\*[[:space:]]+text=auto[[:space:]]+eol=lf' .gitattributes; then :
      else echo "  warn  .gitattributes has no '* text=auto eol=lf' line: Git for Windows checks files out with CRLF and bash reads the CR as part of a word -> add that line to .gitattributes (template-update never changes it), then check the files out again"; fi
      crlf=""
      for f in .ai-backbone/core.just .ai-backbone/*.sh; do
        # grep takes the CR off the line in Git Bash, so the bytes are counted.
        [ -f "$f" ] && [ "$(tr -d '\r' < "$f" | wc -c)" -ne "$(wc -c < "$f")" ] && crlf="${crlf:+$crlf, }$f"
      done
      if [ -n "$crlf" ]; then echo "  warn  CRLF line endings in $crlf: bash cannot read them -> git config --global core.autocrlf input, then check the files out again"; fi
    fi
    echo
    echo "  note  prek downloads the secret scanner itself. Nothing else to install."
    echo
    # A shell startup file a Dart tool wrote into: cli_completion appends a
    # `## [Completion]` block to ~/.zshrc or ~/.bash_profile on a tool's first
    # run (spec 022; the files named in cli_completion 0.5.1). Read, never
    # changed: the person's shell files are theirs. Said only when it is there.
    rcs=""
    for rc in .zshrc .bash_profile; do
      if [ -f "$HOME/$rc" ] && grep -q '^## \[Completion\]' "$HOME/$rc" 2>/dev/null; then rcs="${rcs:+$rcs, }$rc"; fi
    done
    # Show the names without spelling out the home folder.
    if [ -n "$rcs" ]; then echo "  warn  $(just _doctor-msg completion-block "$rcs")"; echo; fi
    # Docker's credsStore (spec 033): a helper that does not answer within a
    # few seconds is a keychain dialog nobody sees. buildx then fails a push
    # and does not say why. The helper's own words are never printed.
    dcfg="${DOCKER_CONFIG:-$HOME/.docker}/config.json"
    if [ -f "$dcfg" ]; then
      store=$(sed -n 's/.*"credsStore"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$dcfg" | head -1)
      if [ -n "$store" ]; then
        helper="docker-credential-$store"
        if ! command -v "$helper" >/dev/null 2>&1; then
          echo "  warn  Docker names credsStore $store and $helper is not on PATH. A push then waits and fails without saying the helper is missing."
        else
          dout=$(mktemp)
          printf '\n' | "$helper" list >"$dout" 2>/dev/null &
          dpid=$!
          di=0
          while [ "$di" -lt 3 ]; do
            kill -0 "$dpid" 2>/dev/null || break
            sleep 1
            di=$((di + 1))
          done
          if kill -0 "$dpid" 2>/dev/null; then
            kill -TERM "$dpid" 2>/dev/null || true
            wait "$dpid" 2>/dev/null || true
            echo "  warn  Docker's credential helper $helper did not answer within 3 seconds. The keychain may be waiting on a dialog nobody sees; a push then fails with DeadlineExceeded and does not say why."
          else
            wait "$dpid" 2>/dev/null || true
          fi
          rm -f "$dout"
        fi
      fi
    fi
    # What the project's own language needs on this machine. The backbone cannot
    # know it, and until it asked, a Mac with no Flutter on it read "Everything
    # needed is installed" and then failed every save that touched code, in the
    # lint hook, with "dart: command not found". So the language layer says it, the
    # way it says `_root-allow`: a `_stack-doctor` recipe in stack.just, one line
    # per tool, the command first and where to get it after.
    #     _stack-doctor:
    #         @echo "flutter  https://docs.flutter.dev/install"
    # Counted apart from the tools above, because the ending is different: nobody
    # is sent to setup.sh for a language, which setup.sh has never installed.
    sdk=0
    needs=$(just _stack-doctor 2>/dev/null || true)
    if [ -n "$needs" ]; then
      echo "Language:"
      while read -r tool how; do
        [ -n "$tool" ] || continue
        check "$tool" "${how:-stack.just names it and does not say where to get it}" || sdk=1
      done <<< "$needs"
      echo
    fi
    # spec 041: a secret file still on this machine, named with ~/, never read.
    if [ -f .ai-backbone/keystore.sh ]; then
      hpend=$(bash .ai-backbone/keystore.sh pending-home 2>/dev/null || true)
      if [ -n "$hpend" ]; then
        hone=$(printf '%s' "$hpend" | tr '\n' ' ' | sed 's/ *$//')
        echo "  warn  $(just _doctor-msg secret-file) $hone"
        echo "        $(just _doctor-msg secret-where)"
      fi
    fi
    echo "Repo:"
    # A warn and not a MISS, and it never sets `missing`. MISS means a tool
    # setup.sh installs, and the ending that `missing` chooses says to run
    # setup.sh; setup.sh has never made a vault and says so in its own header.
    # So a fresh clone — where git has carried no brain/, because it never
    # carries one — used to end on advice pointing at a script that ends by
    # printing this same line again. The fix is one recipe, named here, the way
    # every other row under Repo names its own.
    if [ -d brain ]; then echo "  ok    brain/"; else echo "  warn  no brain/ yet (git never carries it) -> just brain-init"; fi
    # brain/ is ignored by git on purpose, so GitHub is no second copy of it. Is
    # there one, and how old is it: the age is read off the file `_vault-copy`
    # writes into the copy each time, because only that says when a copy was
    # really written. Whether a cloud drive has uploaded it since, nothing here
    # can know, so nothing here says.
    if [ -d brain ] && [ -n "$(just _vault-off)" ]; then
      echo "  --    brain/ has no second copy: this project turned it off (git config ai-backbone.vault-copy off)"
    elif [ -d brain ]; then
      dest=$(just _vault-dest 2>/dev/null || true)
      if [ -z "$dest" ]; then echo "  --    $(just _doctor-msg copy-none)"
      elif [ ! -d "$(dirname "$dest")" ]; then echo "  warn  $(just _doctor-msg copy-unreachable "$(dirname "$dest")")"
      elif [ ! -f "$dest/about-this-copy.txt" ]; then echo "  --    $(just _doctor-msg copy-never "$dest")"
      else
        # Older than 24 hours is a warning that names this project and the age.
        # A fresh copy stays the ordinary line. The file's own timestamp is
        # not touched: reading it is not a copy (n-a931f8).
        stale=$(just _vault-stale-here 2>/dev/null || true)
        if [ -n "$stale" ]; then echo "  warn  $stale"
        else echo "  ok    $(just _doctor-msg copy-age 0 "$dest")"; fi
      fi
    fi
    # Sibling projects the same way. This project's own line is above.
    _vw=$(mktemp 2>/dev/null || true)
    if [ -n "$_vw" ]; then
      just _vault-warn-others >"$_vw" 2>/dev/null </dev/null || true
      while IFS= read -r line || [ -n "$line" ]; do
        [ -n "$line" ] || continue
        echo "  warn  $line"
      done < "$_vw"
      rm -f "$_vw"
    fi
    if [ -n "$(just _is-repo)" ]; then echo "  ok    git repo"; else echo "  warn  no git repo -> git init"; fi
    # n-67104d: same line as session-start, under Repo, when this folder's
    # core.just has no delegate recipe. A bare `just` would search this folder,
    # whose justfile is the one that does not have the recipe, so the call names
    # the file that is running.
    just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-fallback 2>/dev/null | while IFS= read -r line; do
      [ -n "$line" ] || continue
      echo "  warn  $line"
    done
    hooks=$(git rev-parse --git-path hooks 2>/dev/null || echo .git/hooks)
    if [ -f "$hooks/pre-commit" ] && [ -f "$hooks/commit-msg" ]; then echo "  ok    git hooks"; else echo "  warn  hooks missing -> just hooks-install"; fi
    if [ -n "$(just _push-stage)" ] && [ ! -f "$hooks/pre-push" ]; then echo "  warn  .pre-commit-config.yaml has a pre-push hook and git will not run it -> just hooks-install"; fi
    # A hook that runs a shell's Justfile which is gone refuses every commit in
    # its repository: a temporary copy of a shell once wrote its own (n-930ea6).
    # This repository's hooks, repo/'s in a shell, every repos/<name>/'s in a group.
    gone_dirs=(.)
    [ "$(just _code-dir)" != repo ] || gone_dirs+=(repo)
    case "$(just _layout)" in group|forks) for r in repos/*/; do [ -d "$r" ] && gone_dirs+=("${r%/}"); done ;; esac
    for r in "${gone_dirs[@]}"; do
      hd=$(git -C "$r" rev-parse --path-format=absolute --git-path hooks 2>/dev/null) || continue
      for h in pre-commit commit-msg pre-push post-commit; do
        [ -f "$hd/$h" ] || continue
        jf=$(perl -ne 'if (/just -f \x27((?:[^\x27]|\x27\\\x27\x27)*)\x27/) { ($p = $1) =~ s/\x27\\\x27\x27/\x27/g; print "$p\n"; exit }' "$hd/$h")
        [ -n "$jf" ] && [ ! -f "$jf" ] || continue
        if [ "$r" = . ]; then where="this repository: its $h hook"; fix="just hooks-install"
        else where="$r: its $h hook"; case "$r" in repos/*) fix="just hooks-install ${r#repos/}" ;; *) fix="just hooks-install" ;; esac; fi
        echo "  warn  $where runs $jf, which is gone, so every commit there fails -> $fix"
      done
    done
    # Whether Claude Code reads this project's settings at all: a broken file,
    # or "attribution" as a bare true or false, is skipped whole, and the
    # session hook and the subagent cap with it (spec 022).
    if [ -f .claude/settings.json ] && [ -f .ai-backbone/budget.py ]; then
      case "$("$(just _py)" .ai-backbone/budget.py hook health .claude/settings.json 2>/dev/null)" in
        not-json)         echo "  warn  $(just _doctor-msg settings-not-json)" ;;
        not-object)       echo "  warn  $(just _doctor-msg settings-not-object)" ;;
        attribution-bare) echo "  warn  $(just _doctor-msg settings-attribution)" ;;
      esac
    fi
    if [ -f graphify-out/GRAPH_REPORT.md ]; then echo "  ok    code map"
    elif [ -n "$(just _has-code 2>/dev/null)" ]; then echo "  warn  no code map -> just update-map"
    else echo "  ok    code map   (nothing to map yet)"; fi
    # The languages on offer are the stack-*.just files the backbone holds, read
    # from their names: "rust | swift" written out here would still say two on
    # the day a third file arrives. With no backbone nearby there is no list.
    if [ -f stack.just ]; then echo "  ok    language layer (stack.just)"; else
      src=""; if [ -n "$(just _is-backbone)" ]; then src="$PWD"; else src=$(just _backbone 2>/dev/null) || true; fi
      hint=""; for l in $(just _examples "$src" stack); do hint="$hint${hint:+  |  }just stack $l"; done
      echo "  --    no language yet. When you pick one: ${hint:-just stack}"
    fi
    # A project with a lint and no hook to run it. `just stack` installs the
    # hook, so a project that got its language layer that way has one — and a
    # project made before the hook existed, or one whose stack.just was written
    # by hand, does not, and nothing said so. What it costs is the thing this
    # whole file is for: work the language layer rejects is saved, pushed by
    # publish-on-save, and found by CI, which means found by an email to the
    # maintainer.
    if just --summary 2>/dev/null | tr ' ' '\n' | grep -qx lint; then
      if [ -f .pre-commit-config.yaml ] && grep -q '_lint-if-any' .pre-commit-config.yaml
      then echo "  ok    lint runs before a save"
      else echo "  warn  'just lint' exists and nothing runs it before a save -> just hooks-install"; fi
    fi
    if [ -d .github/workflows ]; then
      if just ci-check >/dev/null 2>&1; then echo "  ok    checks on every push (.github/workflows)"
      else echo "  warn  the checks have dropped a lesson -> just ci-check"; fi
    elif [ -n "$(just _is-repo)" ] && [ -z "$(just _local-only)" ]; then echo "  --    no checks on push yet. When you want them: just ci-init"; fi
    if [ -n "$(just _local-only)" ]; then
      if git remote get-url origin >/dev/null 2>&1; then echo "  warn  local-only, and it has a GitHub address (origin): git remote remove origin, or turn local-only off"
      else echo "  ok    local-only: nothing goes to GitHub (git config ai-backbone.local-only)"; fi
    fi
    if just --summary 2>/dev/null | tr ' ' '\n' | grep -qx outdated; then echo "  info  run 'just outdated' to see which dependencies are behind"; fi
    # Every Cargo.lock against the RustSec advisories, the crate, the advisory
    # and the fixed version, and the watch list's rows that read a crate from
    # GitHub (spec 029). Here in the core: a language layer is the project's own
    # file once copied, and no update reaches the Rust projects that exist.
    locks=(); while IFS= read -r l; do [ -n "$l" ] && [ -f "$l" ] && locks+=("$l"); done <<< "$(just _cargo-locks)"
    if [ ${#locks[@]} -gt 0 ]; then
      "$(just _py)" .ai-backbone/upstream.py --advisories doctor "${locks[@]}" 2>/dev/null \
        || echo "  warn  the RustSec check could not run -> $(just _py) .ai-backbone/upstream.py --advisories doctor ${locks[*]}"
      if [ -f docs/upstream.toml ]; then "$(just _py)" .ai-backbone/upstream.py --crate-sources "${locks[@]}" 2>/dev/null || true; fi
    fi
    # Whether Claude Code's SessionStart hook has ever run here (spec 028): its
    # line in .claude/settings.json ends in `2>/dev/null || true`, so a hook
    # that fails says nothing, and the agent starts without the session's
    # first page. Said only where the project uses Claude Code.
    if [ -f .claude/settings.json ] && grep -q 'just session-start' .claude/settings.json 2>/dev/null; then
      ran=$(cat "$(git rev-parse --git-path ai-backbone.hook-ran 2>/dev/null)" 2>/dev/null || true)
      if [ -n "$ran" ]; then echo "  ok    Claude Code's session-start hook ran here, last on $ran"
      else echo "  --    Claude Code's session-start hook has not run on this machine yet. If sessions here start without its page: claude --debug shows each hook's command, outcome and time"; fi
    fi
    m=$(just _manifest-unmoved 2>/dev/null || true)
    if [ -n "$m" ]; then echo "  warn  just release does not move the version in $m: stack.just has no _set-version -> copy it from the backbone's examples/stack-rust.just"; fi
    # A project with a language has a toolchain, a framework and a database
    # whose releases matter, and without a watch list nothing says when they
    # move or when this project's pins were released (spec 026).
    if [ -f stack.just ] && [ ! -f docs/upstream.toml ]; then
      echo "  warn  a language layer and no watch list: nothing says when what this project is built on moves -> just upstream-init"
    fi
    # The project's own version (spec 016, CalVer since spec 039), not the
    # backbone's: the highest vY.M.P tag, and how many saves have come since.
    if [ -z "$(just _is-backbone)" ] && git rev-parse -q --verify HEAD >/dev/null 2>&1; then
      pv=$(git tag --list 'v[0-9]*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -t. -k1.2,1n -k2,2n -k3,3n | tail -n 1 || true)
      if [ -n "$pv" ]; then
        since=$(git rev-list --count "$pv..HEAD" 2>/dev/null || echo 0)
        if [ "$since" -eq 0 ]; then echo "  ok    version $pv, at this save"
        elif [ "$(just _versions)" = semver ]; then echo "  ok    version $pv, $since save(s) since. The next is cut when a spec is done, and named, since the versions are SemVer: just release <X.Y.Z>"
        else echo "  ok    version $pv, $since save(s) since. The next is cut when a spec is done: just release"; fi
      elif [ "$(just _versions)" = semver ]; then
        echo "  --    no version of its own yet: the first is the one its spec names, just release <X.Y.Z>, since versions = \"semver\" in .ai-backbone/project.toml"
      else
        cal="$(date +%y).$((10#$(date +%m))).0"
        echo "  --    no version of its own yet: the first just release makes it $cal, when a spec is done, and the versions follow CalVer YY.M.PATCH (spec 039)"
      fi
    fi
    # Spec 031: comments short in code, the story in the spec; the share falls by attrition.
    if [ -n "$(just _is-backbone)" ] && [ -f .ai-backbone/core.just ]; then
      awk '{ n++ } /^[[:space:]]*#/ && !/^[[:space:]]*#!/ { c++ } END { if (n) printf "  ok    core.just: %d lines, %d of them comments (%d%%); new comments are one or two lines\n", n, c, c * 100 / n }' .ai-backbone/core.just
    fi
    if just _rules-check >/dev/null 2>&1; then echo "  ok    rule copies match AGENTS.md"; else echo "  warn  rule copies out of date -> just sync-rules"; fi
    while read -r sd sn; do
      if [ -n "$sd" ]; then echo "  warn  skill folder .agents/skills/$sd says name: $sn in its SKILL.md; make the two the same, or it may not be found by its name"; fi
    done <<< "$(just _skill-names)"
    stray=$(just _root-strays); if [ -z "$stray" ]; then echo "  ok    root holds only what belongs there"; else echo "  warn  root has things that do not belong:$stray"; echo "        code -> src/   private files -> brain/05-files/   logos, screenshots -> docs/brand/"; echo "        a root file your language needs: name it in a _root-allow recipe in stack.just"; fi
    # spec 036: a key that is a link into brain/secrets/ is in the right place;
    # a link whose file is missing is said. An .env is not named as outside.
    keys=""; dangling=""
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      if [ -L "$k" ]; then
        t=$(readlink "./$k"); t="${t#./}"
        case "$t" in
          brain/secrets/"$k"|*/brain/secrets/"$k")
            if [ ! -e "$k" ]; then dangling="$dangling $k"; fi
            continue
            ;;
        esac
      fi
      case "$k" in .env|*/.env|.env.*|*/.env.*|.envrc|*/.envrc) continue ;; esac
      keys="$keys $k"
    done < <(just _secret-files 2>/dev/null)
    if [ -n "$keys" ]; then
      echo "  warn  $(just _doctor-msg key-outside)$keys"
      echo "        $(just _doctor-msg key-where)"
    fi
    if [ -n "$dangling" ]; then
      echo "  warn  $(just _doctor-msg key-missing)$dangling"
    fi
    # spec 041: a token file still in the project. Home files are said above.
    if [ -f .ai-backbone/keystore.sh ]; then
      spend=$(bash .ai-backbone/keystore.sh pending 2>/dev/null || true)
      if [ -n "$spend" ]; then
        sone=$(printf '%s' "$spend" | tr '\n' ' ' | sed 's/ *$//')
        echo "  warn  $(just _doctor-msg secret-file) $sone"
        echo "        $(just _doctor-msg secret-where)"
      fi
    fi
    # The build folder, where the language layer names one in `_build-info`
    # (spec 015): how big it has grown, and whether other projects build into
    # it too. Measured here and never in session-start: du reads every file,
    # and a folder of hundreds of gigabytes takes it minutes, which a session's
    # first seconds cannot spend and doctor, asked on purpose, can spend up to a
    # minute of. A folder that cannot be measured in that time, or at all, is
    # not reported and never guessed at. Under BUILD_OUTPUT_WARN_GB (50) it is
    # not mentioned. The shared line is said here, once, and not on every build.
    bdir=""; bclean=""; bset=""; bfrom=""
    while read -r k v; do
      case "$k" in dir) bdir="$v" ;; clean) bclean="$v" ;; set) bset="$v" ;; from) bfrom="$v" ;; esac
    done <<< "$(just _build-info 2>/dev/null || true)"
    if [ -n "$bdir" ]; then
      bshared=$(just _build-shared "$bdir")
      warn_gb="${BUILD_OUTPUT_WARN_GB:-50}"; case "$warn_gb" in ""|*[!0-9]*) warn_gb=50 ;; esac
      kb=""; size=""
      secs="${BUILD_MEASURE_SECONDS:-60}"; case "$secs" in ""|*[!0-9]*) secs=60 ;; esac
      if [ -d "$bdir" ]; then read -r kb size <<< "$(just _build-size "$bdir" "$secs")"; fi
      if [ -n "$bshared" ]; then fix="outside this project, see below"; elif [ -n "$bclean" ]; then fix="just $bclean"; else fix="stack.just names no recipe that clears it"; fi
      if [ "$kb" = timeout ]; then
        # The case that started spec 015: a folder so big that a minute is not
        # enough to add it up. Said, not skipped.
        echo "  warn  build output is too big to measure in ${secs}s (BUILD_MEASURE_SECONDS): $bdir -> $fix"
      elif [ -n "$kb" ] && [ "$kb" -gt $((10#$warn_gb * 1048576)) ]; then
        echo "  warn  build output is $size, over $warn_gb GB (BUILD_OUTPUT_WARN_GB): $bdir -> $fix"
      fi
      # A build folder inside the project that git does not ignore is
      # gigabytes the next save stages. It was never a question while every
      # build went to one folder outside the project; the day that setting is
      # removed, builds land here, and a project whose .gitignore named only
      # /target missed its server's src/server/target/ (measured 2026-09-23).
      # Asked with a trailing slash: without one git cannot match a folder
      # pattern against a folder that has not been built yet.
      if [ -z "$bshared" ] && [ -n "$(just _is-repo)" ]; then
        here=$(pwd -P)
        bparent=$(cd "$(dirname "$bdir")" 2>/dev/null && pwd -P) || bparent=""
        if [ -n "$bparent" ]; then
          brel="$bparent/$(basename "$bdir")"; brel="${brel#"$here"/}"
          if ! git check-ignore -q "$brel/" 2>/dev/null; then
            echo "  warn  git does not ignore the build folder, so a save would commit it: $brel/"
            echo "        Add this line to .gitignore: $brel/"
          fi
        fi
      fi
      if [ -n "$bshared" ]; then
        echo "  warn  the build folder is outside this project: $bdir${bset:+ ($bset)}"
        echo "        Other projects can build into it too, and if they do, one project's clean clears"
        echo "        every project's builds, and two builds wait on one lock. The IDE reads the same"
        echo "        setting as these recipes, so they agree on where builds go, and that is why"
        echo "        the backbone never moves it."
        if [ -n "$bset" ]; then
          echo "        To end it: remove the line that sets $bset from your shell setup (.zshrc,"
          echo "        .bashrc, .profile, config.fish, an .envrc: wherever it is set), open a new"
          echo "        terminal and restart the IDE. Each project then builds into its own folder."
        elif [ -n "$bfrom" ]; then
          echo "        To end it: change $bfrom so the folder is inside this project."
        else
          echo "        To end it: point the build folder back inside this project."
        fi
      fi
      # One disk, many projects (spec 032): each cap holds its own folder, and
      # caps that add up past the disk let it fill while every folder is under
      # its own. Said when they pass half of it, with a cap that fits; changed
      # by nobody but the person. Only the caps are read, no folder is measured.
      dkb=$(df -Pk "${bdir:-.}" 2>/dev/null | awk 'NR == 2 { print $2 }') || dkb=""
      [ -d "$bdir" ] || dkb=$(df -Pk . 2>/dev/null | awk 'NR == 2 { print $2 }')
      case "$dkb" in ""|*[!0-9]*) ;; *)
        sum=0; count=0
        while read -r d; do
          [ -n "$d" ] || continue
          c=$(git -C "$d" config --get ai-backbone.build-cap 2>/dev/null || true)
          c=$(printf '%s' "${c:-60}" | tr '[:upper:]' '[:lower:]' | sed -E 's/[[:space:]]*gb?$//')
          case "$c" in off|false|no|none) continue ;; esac
          c=$(awk -v c="$c" 'BEGIN { if (c ~ /^[0-9]+(\.[0-9]+)?$/) print int(c + 0.5); else print 60 }')
          [ "$c" -gt 0 ] || continue
          sum=$((sum + c)); count=$((count + 1))
        done <<< "$(just _rust-projects)"
        dgb=$((dkb / 1048576))
        if [ "$count" -gt 0 ] && [ "$dgb" -gt 0 ] && [ $((sum * 2)) -gt "$dgb" ]; then
          fit=$((dgb / 2 / count)); [ "$fit" -ge 1 ] || fit=1
          echo "  warn  the build caps of this machine's $count Rust projects add up to $sum GB, more than half the $dgb GB disk:"
          echo "        every folder can stay under its own cap while the disk fills. Under 15% free, a build"
          echo "        trims the projects idle for a week first. A cap that fits: git config --global ai-backbone.build-cap $fit"
        fi
      ;; esac
    fi
    # What the language layer has to say about the project itself, printed as it
    # is: a `_stack-advice` recipe in stack.just, in doctor's own two columns.
    # The Rust layer says when dev builds carry full debug info.
    just _stack-advice 2>/dev/null || true
    echo
    printf "  "; just template-check 2>/dev/null || echo "Backbone: check skipped."
    echo
    # Three endings. Nothing is missing; one of the backbone's own tools is, and
    # setup.sh installs those; what the language needs is, and setup.sh has never
    # installed a language, so a project that lacks only its SDK is not sent there.
    if [ "$missing" -eq 0 ] && [ "$sdk" -eq 0 ]; then
      just _doctor-msg end-ok
    elif [ "$missing" -eq 0 ]; then
      just _doctor-msg end-language
    else
      just _doctor-msg end-missing
      if [ "$sdk" -ne 0 ]; then just _doctor-msg end-both; fi
    fi

# Create the private vault (never committed)
[group('setup')]
brain-init:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -d brain ]; then echo "brain/ already exists."; exit 0; fi
    mkdir -p brain/01-journal brain/02-research brain/03-stack brain/04-chat-archive brain/05-files brain/06-marketing brain/_templates
    if [ -d .ai-backbone/brain-template ]; then
      cp -R .ai-backbone/brain-template/. brain/
      just _stamp-brain-lang brain/_templates/journal.md
    fi
    echo "brain/ created. Write in your own language. It is never committed."
    # A project fetched again after a lost disk arrives without its vault, and
    # the empty one made above is the wrong one to go on with: the next
    # session-end would lay its blank README and journal template over the ones
    # in the copy. Said, not done: a copy is filed under the project's name, and
    # only whoever is here can say that a new project of the same name is not the
    # old one come back.
    dest=$(just _vault-dest 2>/dev/null || true)
    if [ -n "$dest" ] && [ -d "$dest/brain" ]; then
      echo "A second copy of a brain/ under this project's name is in $dest"
      echo "If it is this project's, put it back before the next just session-end; $dest/about-this-copy.txt says how."
    fi

# Move git-ignored secret files into brain/secrets/, leave a relative link (spec 036)
[group('setup')]
[no-exit-message]
secrets-to-brain: (_requires-wsl "secrets-to-brain")
    #!/usr/bin/env bash
    set -uo pipefail
    [ -d brain ] || { echo "No brain/ yet. Run: just brain-init"; exit 1; }
    # A copy left at the old path would be a second secret.
    probe="brain/.link-probe.$$"; rm -f "$probe" "$probe.t"; : > "$probe.t"
    if ! ln -s ".link-probe.$$.t" "$probe" 2>/dev/null || [ ! -L "$probe" ]; then
      rm -f "$probe" "$probe.t"
      echo "Not moved: this machine makes no symbolic links, so every secret stays where it is."
      exit 0
    fi
    rm -f "$probe" "$probe.t"
    rel_link() {
      local s="$1" d prefix="" x
      d=$(dirname -- "$s")
      if [ "$d" = "." ]; then printf 'brain/secrets/%s\n' "$s"; return; fi
      x="$d"
      while [ "$x" != "." ] && [ -n "$x" ]; do
        prefix="../$prefix"
        x=$(dirname -- "$x")
      done
      printf '%sbrain/secrets/%s\n' "$prefix" "$s"
    }
    is_ours() {
      local s="$1" t
      [ -L "$s" ] || return 1
      t=$(readlink "./$s")
      t="${t#./}"
      case "$t" in
        brain/secrets/"$s"|*/brain/secrets/"$s") return 0 ;;
      esac
      return 1
    }
    refused=0
    while IFS= read -r s; do
      [ -n "$s" ] || continue
      if git ls-files --error-unmatch -- "$s" >/dev/null 2>&1; then
        echo "Not moved: $s is tracked by git"
        refused=1
        continue
      fi
      if [ -L "$s" ]; then
        if is_ours "$s"; then continue; fi
        echo "Not moved: $s is already a link"
        refused=1
        continue
      fi
      git check-ignore -q -- "$s" 2>/dev/null || continue
      dest="brain/secrets/$s"
      if [ -e "$dest" ] || [ -L "$dest" ]; then
        echo "Not moved: $dest already exists"
        refused=1
        continue
      fi
      mkdir -p -- "brain/secrets/$(dirname -- "$s")"
      if ! mv -- "$s" "$dest"; then
        echo "Not moved: $s could not be moved"
        refused=1
        continue
      fi
      if ! ln -s -- "$(rel_link "$s")" "$s"; then
        mv -- "$dest" "$s"
        echo "Not moved: $s could not be linked"
        refused=1
        continue
      fi
      echo "moved $s"
    done < <(just _secret-files)
    # A copy of brain/ on a new disk has the files and no link at the old path.
    if [ -d brain/secrets ]; then
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        s="${f#brain/secrets/}"
        [ -n "$s" ] && [ "$s" != "$f" ] || continue
        [ -L "$s" ] && continue
        [ -e "$s" ] && continue
        mkdir -p -- "$(dirname -- "$s")"
        if ln -s -- "$(rel_link "$s")" "$s"; then echo "moved $s"; fi
      done < <(find brain/secrets \( -type f -o -type l \) -print 2>/dev/null | sed 's|^\./||' | sort)
    fi
    exit "$refused"

# Put each secret file back at its path and empty brain/secrets/ (spec 036)
[group('setup')]
secrets-back:
    #!/usr/bin/env bash
    set -uo pipefail
    is_ours() {
      local s="$1" t
      [ -L "$s" ] || return 1
      t=$(readlink "./$s")
      t="${t#./}"
      case "$t" in
        brain/secrets/"$s"|*/brain/secrets/"$s") return 0 ;;
      esac
      return 1
    }
    restore() {
      local s="$1" dest="brain/secrets/$s"
      if [ -L "$s" ]; then
        rm -f -- "$s"
      elif [ -e "$s" ]; then
        return 0
      fi
      if [ -e "$dest" ] || [ -L "$dest" ]; then
        mkdir -p -- "$(dirname -- "$s")"
        if mv -- "$dest" "$s"; then echo "restored $s"; fi
      fi
    }
    while IFS= read -r s; do
      [ -n "$s" ] || continue
      is_ours "$s" || continue
      restore "$s"
    done < <(just _secret-files)
    if [ -d brain/secrets ]; then
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        s="${f#brain/secrets/}"
        [ -n "$s" ] && [ "$s" != "$f" ] || continue
        restore "$s"
      done < <(find brain/secrets \( -type f -o -type l \) -print 2>/dev/null | sed 's|^\./||' | sort)
      find brain/secrets -depth -type d -empty -delete 2>/dev/null || true
    fi

# One account, on the command's standard input only (spec 041). The value is
# not an argument, not in the environment, and not left in a file.
# Run a command with one keystore account on its standard input: just with-secret <account> <command>
[group('setup')]
[no-exit-message]
[positional-arguments]
with-secret account *cmd:
    #!/usr/bin/env bash
    set -euo pipefail
    account=$1
    shift
    if [ "${1-}" = -- ]; then shift; fi
    if [ "$#" -eq 0 ]; then
      printf '%s\n' "$account: no command" >&2
      exit 1
    fi
    if [ ! -f .ai-backbone/keystore.sh ]; then
      printf '%s\n' "$account: absent" >&2
      exit 1
    fi
    secret=$(mktemp)
    chmod 0600 "$secret"
    trap 'rm -f "$secret"' EXIT
    if ! bash .ai-backbone/keystore.sh get "$account" >"$secret"; then
      exit 1
    fi
    set +e
    "$@" <"$secret"
    rc=$?
    set -e
    exit "$rc"

# An ssh private key stays a file; a key with no passphrase is only reported.
# Move token files into the operating system's keystore and leave no copy (spec 041)
[group('setup')]
[no-exit-message]
secrets-to-keystore: (_requires-wsl "secrets-to-keystore")
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f .ai-backbone/keystore.sh ]; then
      echo "keystore.sh is not in this project yet"
      exit 1
    fi
    bash .ai-backbone/keystore.sh migrate

# Add the command layer for a language: just stack <language>  (just stack alone lists the ready ones)
[group('setup')]
[positional-arguments]
stack lang="":
    #!/usr/bin/env bash
    set -euo pipefail
    lang="$1"
    src=""
    if [ -n "$(just _is-backbone)" ]; then src="$PWD"; else src=$(just _backbone 2>/dev/null) || true; fi
    # The languages on offer are read from the file names in examples/, here and
    # in doctor's hint. They were written out by hand in five places, and a list
    # kept by hand is a list that is one short the day a layer is added.
    known=$(just _examples "$src" stack)
    if [ -z "$lang" ]; then
      echo "Ready layers: ${known:-none found (is the backbone nearby?)}"
      echo "Pick one: just stack <language>. For any other language, write stack.just by hand; the Justfile imports it automatically."
      exit 0
    fi
    # A project that already has a layer still gets the lint hook if it predates
    # one, so the second run of this command is a repair, not an error.
    if [ -f stack.just ]; then
      echo "stack.just already exists. Edit it, or remove it first."
      added=$(just _hook-lint || true)
      if [ -n "$added" ]; then echo "$added"; just hooks-install >/dev/null 2>&1 || true; exit 0; fi
      exit 1
    fi
    f="${src:+$src/.ai-backbone/examples/stack-$lang.just}"
    if [ -z "$f" ] || [ ! -f "$f" ]; then
      echo "No ready layer for '$lang'. Known: ${known:-none found (is the backbone nearby?)}"
      echo "Write stack.just by hand; the Justfile imports it automatically."; exit 1
    fi
    cp "$f" stack.just
    echo "stack.just added from stack-$lang.just. Edit it to fit. 'just --list' shows the new recipes."
    # What the layer's build writes and git must never take, from its
    # `_gitignore` (spec 028): each line once, under one heading.
    ign=$(just _gitignore 2>/dev/null || true)
    if [ -n "$ign" ]; then
      new=""; while IFS= read -r l; do if [ -n "$l" ] && ! grep -qxF -- "$l" .gitignore 2>/dev/null; then new="$new$l"$'\n'; fi; done <<< "$ign"
      if [ -n "$new" ]; then
        { [ ! -s .gitignore ] || [ -z "$(tail -c1 .gitignore)" ] || echo; printf '\n# %s build output (just stack %s)\n%s' "$lang" "$lang" "$new"; } >> .gitignore
        echo ".gitignore: added $(printf '%s' "$new" | tr '\n' ' ')"
      fi
    fi
    # The layer brings a lint; the hook that runs it comes with it, so a save
    # can never commit code the layer rejects.
    added=$(just _hook-lint || true)
    if [ -n "$added" ]; then echo "$added"; just hooks-install >/dev/null 2>&1 || true; fi
    # The update bot needs no workflow, so the hint no longer waits for one.
    if [ -n "$(just _local-only)" ]; then :
    elif [ -f "$src/.ai-backbone/examples/ci-$lang.yml" ]; then
      echo "GitHub can run these checks on every push, and open update PRs: just ci-init $lang"
    elif [ -f "$src/.ai-backbone/examples/dependabot-$lang.yml" ]; then
      echo "GitHub can open a pull request when a package is behind: just ci-init $lang"
    fi

# Regenerate the rule copies and skill copies from AGENTS.md (tools row of section 0)
[group('setup')]
sync-rules:
    #!/usr/bin/env bash
    set -euo pipefail
    tools=$(just _tools)
    has() { case ",$tools," in *,all,*|*,"$1",*) return 0 ;; *) return 1 ;; esac; }
    gen() {
      if has "$1"; then
        mkdir -p "$(dirname "$2")"
        {
          printf '<!-- GENERATED FILE - do not edit.\n'
          printf '     Source of truth is AGENTS.md in the repo root.\n'
          printf '     Regenerate with: just sync-rules -->\n\n'
          cat AGENTS.md
        } > "$2"
        echo "  wrote $2"
      elif [ -f "$2" ]; then
        rm -f "$2"; rmdir "$(dirname "$2")" 2>/dev/null || true
        echo "  removed $2 ($1 is not in tools)"
      fi
    }
    gen copilot .github/copilot-instructions.md
    gen junie   .junie/guidelines.md
    # Skill copies: .agents/skills/ is the source. Claude Code reads
    # .claude/skills/, so each skill is copied there (spec 020, spec 033).
    just _sync-skill-copies apply
    echo "Rule copies regenerated from AGENTS.md (tools: $tools)."
    if [ -d .agents/skills/desk ] && [ "$(just _desk)" = on ]; then echo "  desk skill on (DESK=on in .ai-backbone/fleet.conf)"; fi
    while read -r sd sn; do
      if [ -n "$sd" ]; then echo "  warn  .agents/skills/$sd says name: $sn in its SKILL.md; make the folder and the name the same, or it may not be found by its name"; fi
    done <<< "$(just _skill-names)"

# Update the tools this repo relies on: prek, graphify, the hook versions, a just that uv installed, and their pins in docs/upstream.toml
[group('setup')]
tools-update:
    #!/usr/bin/env bash
    set -uo pipefail
    upgrade_uv_tool() {
      local package="$1" output
      output=$(uv tool upgrade "$package" ${pyarg[@]+"${pyarg[@]}"} 2>&1)
      # uv keeps exact install pins and tells us when to replace them.
      case "$output" in
        *"installed with an exact version pin"*) uv tool install "${package}@latest" ${pyarg[@]+"${pyarg[@]}"} 2>&1 | tail -1 ;;
        *) printf '%s\n' "$output" | tail -1 ;;
      esac
    }
    # On native Windows a tool built on uv's own CPython can fail with "os error
    # 448 ... untrusted mount point" (issue #60), so the tools are built on the
    # system Python `_py` finds, in the Windows form uv reads. None found: as before.
    pyarg=()
    case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*)
      py=$(UV_PYTHON_PREFERENCE=only-system just -f "{{justfile()}}" -d . _py 2>/dev/null || true)
      case "$py" in /*|[A-Za-z]:*) if command -v cygpath >/dev/null 2>&1; then py=$(cygpath -w "$py"); fi; pyarg=(--python "$py") ;; esac ;;
    esac
    if command -v uv >/dev/null 2>&1; then
      upgrade_uv_tool prek
      upgrade_uv_tool graphifyy
      # On Linux just came through uv (setup.sh: rust-just) and brew is not there
      # to move it.
      case "$(uv tool list 2>/dev/null)" in *rust-just*) upgrade_uv_tool rust-just ;; esac
    else
      echo "uv missing -> curl -LsSf https://astral.sh/uv/install.sh | sh"
    fi
    if command -v brew >/dev/null 2>&1; then
      for t in just gh uv; do brew list --versions "$t" >/dev/null 2>&1 && brew upgrade "$t" 2>&1 | grep -E 'Upgrad|already' | tail -1; done
    fi
    # uv that brew does not hold came from uv's own installer (setup.sh on
    # Linux), and only uv itself moves that one: a Linux machine ran 0.8.17 for
    # weeks under a pin of 0.12.19, and nothing here upgraded it (spec 026). A uv
    # installed some other way (pip, a package manager) says it cannot update
    # itself, and its own manager is the one to ask. Measured doing the job on
    # 2026-10-07, 2026-10-09, 2026-10-10 and 2026-10-16: a sandbox whose uv was
    # 0.11.32, older than the pin, came out at the newest release (0.12.23,
    # then 0.12.24, then 0.13.0, then 0.13.1; neither of the last two publishes
    # notes), and the pin moved with it on the same run. On 0.13.1, read in
    # that sandbox, `uv tool list`, `uv tool dir` (upstream.py reads that one),
    # `uv tool install` on a tool already there, `uv tool upgrade`, `uv tool
    # update-shell` and the `uv python find` of `_py` all still answer the way
    # setup.sh, upstream.py and _py read them.
    if command -v uv >/dev/null 2>&1 && ! { command -v brew >/dev/null 2>&1 && brew list --versions uv >/dev/null 2>&1; }; then
      uv self update 2>&1 | tail -1
    fi
    if command -v prek >/dev/null 2>&1 && [ -f .pre-commit-config.yaml ]; then
      prek update 2>&1 | tail -3
    fi
    # cargo-audit at the pin in docs/upstream.toml (n-2ed2cf). A machine with
    # no cargo has nothing to install it with; doctor names the command.
    if command -v cargo >/dev/null 2>&1; then
      cargo install cargo-audit --version 0.23.0 --locked 2>&1 | tail -1
    fi
    # A tool that lives as a binary and in no file has its pin in docs/upstream.toml
    # and nowhere else, so nothing held the two together: graphify was upgraded to
    # 0.9.64 here while its row still said 0.9.62, and `just upstream` went on
    # reporting as new what was already installed (2026-09-19). The pin means "the
    # version in use", so it follows what is installed, in the same run. Only
    # upwards: a machine whose upgrade did not go through must not pull the pin
    # back. Only a row that names no `pinned_in`: where a file holds the version,
    # that file is the truth and MOVED is how drift is said. And only that one
    # line of the file is rewritten; the list is the project's own.
    moved=""
    if [ -f docs/upstream.toml ]; then
      while IFS=$'\t' read -r tool have at pin name; do
        [ -n "$tool" ] && [ "$have" != - ] || continue
        old="${pin#v}"
        grep -qE '^[0-9]+(\.[0-9]+)*$' <<< "$old" || continue
        [ "$old" != "$have" ] && [ "$(printf '%s\n%s\n' "$old" "$have" | sort -V | tail -1)" = "$have" ] || continue
        AT="$at" OLD="$old" NEW="$have" perl -pi -e 's/^(\s*pin\s*=\s*"v?)\Q$ENV{OLD}\E(")/$1$ENV{NEW}$2/ if $. == $ENV{AT}' docs/upstream.toml
        echo "docs/upstream.toml: $name pin $pin -> ${pin%"$old"}$have, the version now installed here."
        moved=" and docs/upstream.toml"
      # This file named, as tools-update was run: `just -f <it> -d <folder>`
      # leaves no Justfile where the recipe runs.
      done <<< "$(just -f "{{justfile()}}" -d . _tool-pins)"
    fi
    echo "Done. Review .pre-commit-config.yaml$moved with 'git diff', then 'just save'."

# Claude Code allow rules for just delegate and its three companions (n-cdb28d).
# .claude/settings.json is a seed: copied once, then the project's own, so
# template-update never replaces it. When WORKER is grok, claude, opencode,
# kimi or agy the four rules are added to its allow list. A rule already there stays.
# Unset, off, or anything else: nothing is written. A broken file is named
# and left as found. Never a reason for the caller to fail.
_delegate-allow:
    #!/usr/bin/env bash
    set -euo pipefail
    # The same gate as the allow rules (n-cdb28d). Keystore denies are merged
    # then, and a rule already in the file stays (spec 041). WORKER unset
    # writes nothing: the seed's own denies are added by hand.
    case "${WORKER-}" in
      grok|claude|opencode|kimi|agy) ;;
      *) exit 0 ;;
    esac
    if [ -f .ai-backbone/budget.py ] && { [ -d .claude ] || [ -f .claude/settings.json ]; }; then
      "$(just _py)" .ai-backbone/budget.py secrets >/dev/null 2>&1 || true
      if said=$("$(just _py)" .ai-backbone/budget.py allow 2>/dev/null); then
        case "$said" in
          added) echo "Delegation: .claude/settings.json may run just delegate, delegate-status, delegate-accept and delegate-drop without asking. A rule already in the file was left there." ;;
        esac
      else
        echo "warn  the delegation allow rules could not be merged into .claude/settings.json (a comment or a trailing comma in it?). Nothing already there was removed."
      fi
    fi

# The hourly vault copy in Claude Code's settings (n-a931f8). Not the subagent
# cap: hook add and hook remove own that, and a round trip must leave every
# other hook as it was. Quiet when the commands are already there, and never
# a reason for the caller to fail. A broken settings file is left as found.
_vault-hooks:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -f .ai-backbone/budget.py ] && { [ -d .claude ] || [ -f .claude/settings.json ]; }; then
      if said=$("$(just _py)" .ai-backbone/budget.py vault add 2>/dev/null); then
        case "$said" in
          added) echo "Vault copy: Claude Code runs it at most once an hour (session start and after a shell command)." ;;
        esac
      fi
    fi

# prek's hooks as files in the hooks folder git reads (the main checkout's
# .git/hooks/, from a linked worktree too), never as a registration in git's
# config. prek 0.6.1 on git 2.54 or newer registers them in .git/config
# (hook.prek-managed-<type>.command, prek.managedhook naming each type;
# measured on prek 0.6.1 and git 2.56.1). There doctor, template-update and
# every check of .git/hooks/ find nothing, a delegate job's core.hooksPath
# cannot switch them off, and the registration travels with .git into a
# shell's repo/, where prek finds no config and refuses every commit. setup.sh
# installs the newest prek, so a fresh machine met this first: the self-test of
# a clean GitHub runner went red (issue #15). --git-dir names the folder; a
# registration an earlier install left is removed first, or git would run each
# hook twice. Removed with git itself, so a prek without "uninstall --scope"
# (0.6.0) still clears what a newer one wrote. Run in the repository.
[positional-arguments]
_prek-hooks *types:
    #!/usr/bin/env bash
    set -euo pipefail
    [ $# -gt 0 ] || set -- pre-commit commit-msg
    for t in $(git config --get-all prek.managedhook 2>/dev/null || true); do
      git config --remove-section "hook.prek-managed-$t" 2>/dev/null || true
    done
    git config --unset-all prek.managedhook 2>/dev/null || true
    args=()
    for t in "$@"; do args+=(-t "$t"); done
    gd=$(git rev-parse --path-format=absolute --git-common-dir)
    prek install --git-dir "$gd" "${args[@]}" 2>/dev/null || prek install "${args[@]}"

# In a group or forks shell this also puts the shell's hooks in every repository
# under repos/ — gitleaks on the staged files and the commit-message check, plus
# the repository's own prek hooks when it carries a .pre-commit-config.yaml —
# or in only the named one: just hooks-install <name>.
# Install the git hooks that check every save (leaked secrets, message style), and every push when the config has a pre-push hook.
[group('setup')]
[positional-arguments]
hooks-install name="":
    #!/usr/bin/env bash
    set -euo pipefail
    name="${1:-}"
    layout=$(just _layout)
    if [ -n "$name" ]; then
      case "$layout" in
        group)
          name=$("$(just _py)" .ai-backbone/groups.py resolve "$name")
          said=$(just _shell-hooks "repos/$name")
          ;;
        forks)
          [ -d "repos/$name/.git" ] || { echo "Not installed: repos/$name is not a repository in this shell."; exit 1; }
          said=$(just _shell-hooks "repos/$name")
          ;;
        *) echo "Not installed: hooks-install takes a name only in a group or forks shell."; exit 1 ;;
      esac
      case "$said" in "Hooks left alone in "*) echo "$said"; exit 1 ;; esac
      echo "Hooks installed in repos/$name: gitleaks on the staged files and the message check, with its own prek hooks when it carries a config."
      exit 0
    fi
    if ! command -v prek >/dev/null 2>&1; then
      echo "prek missing -> uv tool install prek"; exit 1
    fi
    # The lint hook too, if this project has a lint and is missing it. A
    # project made before this existed, or one whose `stack.just` was written by
    # hand rather than by `just stack`, has the recipe and not the hook — and
    # nothing told it so. `_hook-lint` is quiet when there is nothing to add.
    added=$(just _hook-lint 2>/dev/null || true)
    # And the push stage, when the config has a hook for it: a project whose
    # checks do not run on GitHub (Actions off, or no CI yet) runs `just test`
    # before every push (a Flutter project, 2026-09-23). The seed config carries that hook
    # commented out; git runs it only once its shim is in .git/hooks/.
    push=$(just _push-stage)
    if [ -n "$push" ]; then just _prek-hooks pre-commit commit-msg pre-push
    else just _prek-hooks pre-commit commit-msg; fi
    if [ -n "$added" ]; then echo "$added"; fi
    # Fetch now what the hooks run, rather than inside the first save. Where it is
    # already there this takes a hundredth of a second and says nothing (measured
    # on prek 0.5.3). It matters in a sandbox: prek builds the secret scanner with
    # Go and downloads the Go it wants from go.dev, which is closed there, so every
    # commit failed, and with it about ninety checks of the first `just self-test`
    # of every scheduled run, until the agent found the way round by hand
    # (2026-09-19). The way round, once: prek's own log names the Go it went for
    # ("Installing go version=1.27.1", then the go.dev address); a Go that is
    # already on the machine fetches that toolchain through the module proxy
    # instead (`GOTOOLCHAIN=go1.27.1 go env GOROOT` downloads it and prints where
    # it landed); with that first on the PATH prek finds a Go it accepts and
    # downloads none. Measured on prek 0.5.3 with go 1.23.0 on the PATH, go.dev
    # closed by a proxy and an empty prek cache: the scanner was built, and a
    # later save went through with go.dev still closed and only the old Go on the
    # PATH; and again on prek 0.5.4 in a sandbox with an empty cache
    # (2026-09-29) and on 0.5.5 in one (2026-10-07), where it still asked go.dev
    # for the same Go 1.27.1 and the way round still built the scanner. The log is this call's own file: the
    # shared ~/.cache/prek/prek.log is
    # rewritten by every prek that runs. Never a reason to fail: the hooks are in
    # place either way, and the first save tries again. Not in offline mode, which
    # promises that nothing is fetched.
    if [ -z "${AI_BACKBONE_OFFLINE:-}" ]; then
      log=$(mktemp)
      if ! said=$(prek prepare-hooks --log-file "$log" 2>&1); then
        want=$(grep -oE '(Installing go version=|go\.dev/dl/go)[0-9]+(\.[0-9]+)+' "$log" 2>/dev/null | head -1 | grep -oE '[0-9]+(\.[0-9]+)+$' || true)
        built=""
        if [ -n "$want" ] && command -v go >/dev/null 2>&1 \
           && goroot=$(GOTOOLCHAIN="go$want" go env GOROOT 2>/dev/null) \
           && [ -x "$goroot/bin/go" ]; then
          # The second answer replaces the first: if this fails too, it is the one worth reading.
          if said=$(PATH="$goroot/bin:$PATH" prek prepare-hooks 2>&1); then built=yes; fi
        fi
        if [ -n "$built" ]; then
          echo "prek could not download Go $want from go.dev, so the Go on this machine fetched it (GOTOOLCHAIN), and the hooks are built with that."
        else
          echo "What the hooks run could not be fetched yet; the first save tries again. prek said:"
          printf '%s\n' "$said" | sed -n '1,12s/^/  /p'
        fi
      fi
      rm -f "$log"
    fi
    # The subagent-cap hook too (spec 014): one PreToolUse group in the project's
    # own .claude/settings.json, merged beside its permissions and its other hooks
    # and never added twice. A project made before it existed gets it here, on the
    # next `just hooks-install` or `just template-update`. The delegate allow
    # rules go in first, the same file, and only when WORKER is set (n-cdb28d).
    # What those merges write is this machine's, not the project's. Where the
    # file is tracked and was clean, a change they make is hidden from git with
    # skip-worktree, as the maintainer's own checkout has it: in a fresh plain
    # clone the dirty file made just delegate refuse (n-a00b7a). A file with
    # the maintainer's own unsaved edits in it is left as it is.
    settings_before=""
    if [ -f .claude/settings.json ] && [ -n "$(just _is-repo)" ] \
       && git ls-files --error-unmatch .claude/settings.json >/dev/null 2>&1 \
       && git diff --quiet HEAD -- .claude/settings.json 2>/dev/null; then
      settings_before=$(cksum < .claude/settings.json)
    fi
    just _delegate-allow
    if [ -f .ai-backbone/budget.py ] && { [ -d .claude ] || [ -f .claude/settings.json ]; }; then
      if said=$("$(just _py)" .ai-backbone/budget.py hook add 2>/dev/null); then
        case "$said" in added|updated) echo "Subagent cap: in .claude/settings.json, $said. A session starts at most 8 on its own (git config --global ai-backbone.agent-cap <n> changes it)." ;; esac
      else
        echo "warn  the subagent cap hook could not be merged into .claude/settings.json (a comment or a trailing comma in it?): copy the PreToolUse group from the backbone's .claude/settings.json by hand."
      fi
    fi
    # After the cap, and not inside it (n-a931f8). hook add stays a round trip
    # of that one group; this merge is what puts the hourly copy in.
    just _vault-hooks
    if [ -n "$settings_before" ] && [ "$(cksum < .claude/settings.json)" != "$settings_before" ]; then
      git update-index --skip-worktree .claude/settings.json
    fi
    # A local-only project refuses every push, even a plain `git push` (spec 026).
    # The hook reads the setting when it runs, so turning it off needs nothing
    # more; it is written only where no pre-push hook is, and never over one.
    if [ -n "$(just _local-only)" ]; then
      pp="$(git rev-parse --git-path hooks)/pre-push"
      if [ ! -e "$pp" ]; then
        printf '%s\n' '#!/bin/sh' '# Written by just hooks-install for a local-only project (git config ai-backbone.local-only true).' \
          '[ "$(git config --get --bool ai-backbone.local-only 2>/dev/null)" = true ] || exit 0' \
          'echo "Not pushed: this project is local-only (git config ai-backbone.local-only true)." >&2' 'exit 1' > "$pp"
        chmod +x "$pp"; echo "Local-only: a pre-push hook now refuses every push."
      elif ! grep -q 'ai-backbone.local-only' "$pp" 2>/dev/null; then
        echo "Local-only: a pre-push hook is there already, so none was added; just publish refuses, a plain git push is not stopped."
      fi
    fi
    # A shell's repo/ gets the publish scan as its own hooks (spec 047).
    just _shell-hooks
    # A group or forks shell's repositories get the group hooks (spec 048), so a
    # save in any of them meets gitleaks and the message check. An empty group
    # has no names yet; the shell's own hooks above are still installed.
    if [ "$layout" = group ] || [ "$layout" = forks ]; then
      if [ "$layout" = group ]; then
        repo_names=$("$(just _py)" .ai-backbone/groups.py names 2>/dev/null || true)
      else
        repo_names=$("$(just _py)" .ai-backbone/forks.py names 2>/dev/null || true)
      fi
      left=""
      while IFS= read -r repo_name; do
        [ -n "$repo_name" ] || continue
        said=$(just _shell-hooks "repos/$repo_name")
        case "$said" in "Hooks left alone in "*) left=yes ;; esac
        [ -z "$said" ] || echo "$said"
      done <<< "$repo_names"
      if [ -z "$left" ]; then echo "Every repository under repos/ has the shell's hooks: gitleaks on the staged files and the message check, its own prek hooks alongside when it carries a config."
      else echo "The other repositories under repos/ have the shell's hooks: gitleaks on the staged files and the message check, their own prek hooks alongside when they carry a config."; fi
    fi
    if [ -n "$push" ]; then echo "Hooks installed. They run on every save, and the pre-push ones before every push."
    else echo "Hooks installed. They run on every save."; fi

# ────────────────────────── session ──────────────────────────

# Read this before you start working
[group('session')]
session-start:
    #!/usr/bin/env bash
    # What an agent is shown of this is not what this prints. Claude Code hands a
    # SessionStart hook's output to the model whole only up to 10,000 characters;
    # past that it keeps the text in a file and shows the first 2,000 (measured
    # on 2.1.273, and seen in every session here for weeks: the journal alone was
    # 17,000 in one project, so the agent began each session with the head of a
    # diary and nothing else — no open spec, no backlog, no GitHub line). So the
    # body puts what is short and acted on first, bounds every block, and this
    # cuts the whole at 9,500 whatever it grew to, saying so.
    # Claude Code runs this as the SessionStart hook and names a file in
    # CLAUDE_ENV_FILE (that variable is set for that hook): what is written there
    # reaches the agent's Bash tool, after a /resume or /branch too
    # (claude-code 2.1.295, its CHANGELOG read 2026-10-13). So the folders the
    # tools were installed in go there, and the agent's first `just` answers
    # without a PATH set by hand. The same variable marks that the hook ran, so
    # doctor can say when it never has (spec 028).
    if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
      # At the end of PATH, never in front: a just from /usr/bin put first would
      # put the system's python and cargo ahead of the person's own. Only the
      # folders missing from it, and the line once.
      dirs=""
      for t in just prek graphify uv; do
        p=$(command -v "$t" 2>/dev/null) || continue; d=$(dirname "$p")
        case ":$PATH:" in *":$d:"*) [ "$d" != "$HOME/.local/bin" ] && continue ;; esac
        case ":$dirs:" in *":$d:"*) ;; *) dirs="${dirs:+$dirs:}$d" ;; esac
      done
      line=$(printf 'export PATH="$PATH:%s"' "$dirs")
      if [ -n "$dirs" ] && ! grep -qxF -- "$line" "$CLAUDE_ENV_FILE" 2>/dev/null; then printf '%s\n' "$line" >> "$CLAUDE_ENV_FILE" 2>/dev/null || true; fi
      date +%Y-%m-%d > "$(git rev-parse --git-path ai-backbone.hook-ran 2>/dev/null || echo /dev/null)" 2>/dev/null || true
    fi
    # The folder we are in may have no justfile, or an older one. A bare `just`
    # would search there and never reach the body. The file that is running has
    # the recipes, so the call names it.
    # Where it was typed, for a group or forks shell's repository (spec 048).
    out=$(env AI_BACKBONE_SESSION_FROM="{{invocation_directory()}}" just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _session-start-body 2>&1 || true)
    if [ "${#out}" -gt 9500 ]; then
      printf '%s\n' "${out:0:9500}"
      echo; echo "(cut at 9,500 characters: an agent is shown at most 10,000 of this; what is missing is in the files named above)"
    else
      printf '%s\n' "$out"
    fi

_session-start-body:
    #!/usr/bin/env bash
    set -uo pipefail
    code=$(just _code-dir)
    layout=$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _layout)
    if [ "$layout" = group ]; then just _group-init; fi
    # First, because it is what an agent must know before it starts anything:
    # about how much of the week is used, and how many subagents it may start
    # without asking (spec 014). The script never fails; without Python or a
    # meter this is one quiet line and the cap still holds, in the hook.
    lang=$(grep -E '^\| *chat_lang *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `'); lang="${lang:-en}"
    if [ -f .ai-backbone/budget.py ]; then
      "$(just _py)" .ai-backbone/budget.py --line "$lang" 2>/dev/null \
        || echo "Backbone note: usage not measured (python3 is missing); the subagent cap holds."
    fi
    # What this project is behind on, once a day per machine (spec 035). Near
    # the top: an agent is shown the first 10,000 characters of this, and the
    # update is the session's first job. The script never fails the session.
    # Offline, rate-limited or past ten seconds, it prints the last result and
    # why that result is old.
    if [ "$layout" = single ] && [ -f docs/upstream.toml ] && [ -f .ai-backbone/upstream.py ]; then
      fresh=$("$(just _py)" .ai-backbone/upstream.py --freshness 2>&1) || fresh="${fresh:+$fresh$'\n'}upstream: could not run -> just upstream"
    fi
    # n-92059d: the project's own freshness lines. A Justfile recipe named
    # freshness-extra (a server's upgradable packages, a pending reboot, image
    # tags against their pins) prints inside the block, same rule: a line that
    # says Behind is the first job. No recipe: nothing runs, nothing prints.
    # Ten seconds at most (AI_BACKBONE_FRESHNESS_EXTRA_SECONDS lowers it for the
    # self-test). No GNU timeout on macOS, so a small python launcher runs the
    # recipe in its own process group (a job object tree on Windows) and, at the
    # deadline, kills the whole group and waits for it: nothing the recipe
    # started can go on working after session-start has moved on. A failing or
    # slow recipe is one line and the session goes on.
    fxout=""
    if [ "$layout" = single ] && just --summary 2>/dev/null | tr ' ' '\n' | grep -qx freshness-extra; then
      # mktemp makes the file private and fresh. If it cannot, the recipe is
      # skipped: a guessable fallback name could be a symlink to someone's file.
      if fx=$(mktemp 2>/dev/null) && [ -n "$fx" ]; then
        "$(just _py)" - "$fx" "${AI_BACKBONE_FRESHNESS_EXTRA_SECONDS:-10}" <<'PY' 2>/dev/null
    import os, subprocess, sys
    out, secs = sys.argv[1], float(sys.argv[2])
    win = os.name == "nt"
    with open(out, "wb") as f:
        kw = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if win else {"start_new_session": True}
        p = subprocess.Popen(["just", "freshness-extra"], stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, **kw)
        try:
            sys.exit(1 if p.wait(timeout=secs) else 0)
        except subprocess.TimeoutExpired:
            if win:
                subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
            else:
                import signal
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            p.wait()
            sys.exit(124)
    PY
        fxrc=$?
        case "$fxrc" in
          0) fxout=$(head -c 4000 "$fx") ;;
          124) fxout="freshness-extra: no answer in ${AI_BACKBONE_FRESHNESS_EXTRA_SECONDS:-10} seconds, stopped -> just freshness-extra" ;;
          *) fxout="freshness-extra: failed -> just freshness-extra" ;;
        esac
        rm -f "$fx"
      else
        fxout="freshness-extra: skipped, no temporary file could be made -> just freshness-extra"
      fi
    fi
    # The built-in block ends in "First job: ...". A project line that says
    # Behind (not "Behind: nothing") is a first job too, so the summary has to
    # agree: when the built-in one says none, the project's line replaces it.
    fxbehind=$(printf '%s\n' "$fxout" | grep -m1 -E '^Behind:' | grep -viE '^Behind: *nothing *$' || true)
    if [ -n "${fresh:-}" ]; then
      if [ -n "$fxbehind" ] && [ "$(printf '%s\n' "$fresh" | tail -n 1)" = "First job: none" ]; then
        fresh=$(printf '%s\n' "$fresh" | sed '$d')
      else
        fxbehind=""
      fi
      printf '\n%s\n' "$fresh"
    elif [ -n "$fxout" ]; then
      printf '\n=== FRESHNESS (project) ===\n'
    fi
    if [ -n "$fxout" ]; then printf '%s\n' "$fxout"; fi
    if [ -n "$fxbehind" ]; then echo "First job: the project's own line above (${fxbehind})"; fi
    # n-058e8b: only the desk prints the machine's list. Any other checkout
    # stays quiet. The mark is local git config, set by the installer.
    if [ "$(git config --local --get ai-backbone.desk 2>/dev/null || true)" = "true" ]; then
      echo
      echo "=== FRESHNESS SWEEP ==="
      sweep=$(just _freshness-file 2>/dev/null || true)
      if [ -n "$sweep" ] && [ -f "$sweep" ]; then
        cat "$sweep"
        if [ -n "$(find "$sweep" -mmin +1440 2>/dev/null || true)" ]; then
          echo "The list is older than 24 hours. Run: just freshness-sweep"
        fi
      else
        echo "No list yet. Run: just freshness-sweep"
      fi
    fi
    # n-67104d: an older copy of this file has no delegate recipe. Said from
    # the copy that has it, about the folder we are in. Nothing is written there.
    # A bare `just` would read the checkout's own justfile, which is the one
    # without the recipe.
    just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-fallback 2>/dev/null || true
    # In the backbone, local main and cloud follow GitHub (spec 017). A
    # fast-forward moves them. Ahead or still behind is said. Offline: quiet.
    if [ -n "$(just _is-backbone)" ] && [ -z "${AI_BACKBONE_OFFLINE:-}" ] \
       && [ "$(just _backbone-publish .)" = yes ] \
       && git remote get-url origin >/dev/null 2>&1; then
      # Each branch on its own: an older GitHub with no cloud still moves main
      # (spec 017). Both missing is the only "could not fetch".
      fetched=0
      if git fetch -q origin +refs/heads/main:refs/remotes/origin/main 2>/dev/null; then fetched=1; fi
      if git fetch -q origin +refs/heads/cloud:refs/remotes/origin/cloud 2>/dev/null; then fetched=1; fi
      if [ "$fetched" -eq 1 ]; then
        for b in main cloud; do
          git rev-parse -q --verify "refs/heads/$b" >/dev/null 2>&1 || continue
          git rev-parse -q --verify "refs/remotes/origin/$b" >/dev/null 2>&1 || continue
          ahead=$(git rev-list --count "refs/remotes/origin/$b..refs/heads/$b" 2>/dev/null || echo 0)
          behind=$(git rev-list --count "refs/heads/$b..refs/remotes/origin/$b" 2>/dev/null || echo 0)
          if [ "$behind" -gt 0 ] && [ "$ahead" -eq 0 ]; then
            if [ "$(git symbolic-ref -q --short HEAD 2>/dev/null)" = "$b" ]; then
              git merge -q --ff-only "refs/remotes/origin/$b" >/dev/null 2>&1 || true
            else
              git branch -q -f "$b" "refs/remotes/origin/$b"
            fi
            ahead=$(git rev-list --count "refs/remotes/origin/$b..refs/heads/$b" 2>/dev/null || echo 0)
            behind=$(git rev-list --count "refs/heads/$b..refs/remotes/origin/$b" 2>/dev/null || echo 0)
          fi
          if [ "$ahead" -gt 0 ] || [ "$behind" -gt 0 ]; then
            echo "GitHub: $b is $ahead ahead, $behind behind"
          fi
        done
      else
        echo "GitHub: could not fetch; local main and cloud were left as they are"
      fi
    fi
    echo
    echo "=== WORKING TREE ==="
    git status --short 2>/dev/null | head -15 || true
    if [ "$layout" = group ]; then
      echo "Projects (local; no network):"
      "$(just _py)" .ai-backbone/groups.py summary
    elif [ "$layout" = forks ]; then
      echo "Forks (cached; no network):"
      "$(just _py)" .ai-backbone/forks.py summary 2>/dev/null || echo "  fork summary unavailable; just fork-refresh refreshes the cache"
    elif [ "$code" != "." ]; then
      if git -C "$code" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        branch=$(git -C "$code" symbolic-ref -q --short HEAD 2>/dev/null || true)
        echo "$code/ branch: ${branch:-detached HEAD}"
        unsaved=$(git -C "$code" status --short 2>/dev/null | head -15 || true)
        if [ -n "$unsaved" ]; then printf '%s\n' "$unsaved" | sed "s/^/$code\/  /"
        else echo "$code/ unsaved work: none"; fi
      else
        echo "$code/ is not a git repository"
      fi
    fi
    echo
    # n-e45338: publish-on-save unset or false, while local main is many
    # commits ahead of origin/main. Days of commits then stay on one machine
    # and nothing says so. Ten is the line. No origin, or no main to count
    # against: quiet, and the session still starts.
    if git remote get-url origin >/dev/null 2>&1 \
       && git rev-parse -q --verify refs/heads/main >/dev/null \
       && git rev-parse -q --verify refs/remotes/origin/main >/dev/null; then
      pos=$(git config --get ai-backbone.publish-on-save 2>/dev/null || true)
      if [ -z "$pos" ] || [ "$pos" = "false" ]; then
        ahead=$(git rev-list --count refs/remotes/origin/main..refs/heads/main 2>/dev/null || echo 0)
        case "$ahead" in
          ''|*[!0-9]*) ;;
          *)
            if [ "$ahead" -ge 10 ]; then
              # n-842b0b: in a group shell a bare `just publish` sends one
              # project and the shell stays ahead; `just publish shell` sends it.
              # `just publish shell` sends the checked-out branch, and a project
              # named shell takes the name first, so it is named only when it
              # will send main of the shell itself.
              pubcmd="just publish"
              pubnote=""
              if [ "$(just _layout)" = group ]; then
                gnames=$(just _group-names 2>/dev/null || true)
                if grep -qxF shell <<<"$gnames" || git -C repos/shell rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                  pubnote=" (a project is named shell, so 'just publish shell' sends that project, not this shell)"
                elif [ "$(git symbolic-ref -q --short HEAD 2>/dev/null || true)" != main ]; then
                  pubnote=" (sends one project; to send this shell's main: git switch main, then just publish shell)"
                else
                  pubcmd="just publish shell"
                fi
              fi
              echo "Publish: main is $ahead commits ahead of origin/main, and publish-on-save is off. Fix: git config ai-backbone.publish-on-save true; $pubcmd$pubnote"
            fi
            ;;
        esac
      fi
    fi
    # The specs that are open, one line each. The journal says what was done and
    # the commits say what was saved; neither says what somebody is in the middle
    # of, and an agent that does not know a spec is open starts a second plan
    # beside it. A draft waits for the maintainer's word, an approved one for its
    # next task. Only the boxes under "## Tasks" are counted (the acceptance list
    # is walked at the end, not ticked on the way), and only [x] is ticked: a box
    # somebody marked [~] or [-] is work that is not finished. The first line of
    # the next task is quoted as written, with "…" when the task runs on. Quiet
    # when no spec is open, and in a project that has none. A done spec is named
    # too while a box of its Acceptance list is still "- [ ]": nothing else says
    # whether that list was walked before the status changed (spec 026). A line
    # walked and not yet true is "- [~]" with its reason. A done spec still
    # names those lines, as waiting for the owner (spec 033): quiet here hid
    # them from the next session.
    # A spec with "night: yes" in its front matter is a night spec (spec skill),
    # and its line says so: the session that opens it next knows it runs alone.
    if ls docs/specs/*.md >/dev/null 2>&1; then
      awk '
        function flush() {
          if (status == "done" && accopen > 0)
            print "Spec " name " (done): " accopen " acceptance line" (accopen == 1 ? "" : "s") " not ticked. Tick each one checked, or mark it - [~] and say why (spec skill)"
          if (status == "done" && accwait > 0)
            print "Spec " name " (done): " accwait " acceptance line" (accwait == 1 ? "" : "s") " waiting for the owner. Next: " accwhy
          if (status != "draft" && status != "approved") return
          line = "Spec " name " (" status (night ? ", night spec" : "") (status == "draft" ? ", no code until approved" : "") "): "
          if (total == 0)         line = line "no tasks written yet"
          else if (ticked == total) line = line "all " total " tasks ticked. Walk its acceptance list, then close it (spec skill)"
          else                    line = line ticked " of " total " tasks ticked. Next: " todo
          print line
        }
        FNR == 1 { flush(); name = FILENAME; sub(/.*\//, "", name); sub(/\.md$/, "", name)
                   status = ""; night = 0; fence = 0; tasks = 0; total = 0; ticked = 0; todo = ""; todo_at = 0; acc = 0; accopen = 0; accwait = 0; accwhy = "" }
        { sub(/\r$/, "") }
        /^---[ \t]*$/ { if (FNR == 1 || fence > 0) fence++; next }
        fence == 1 && /^status:/ { status = $2; next }
        fence == 1 && /^night:/ { night = ($2 == "yes" || $2 == "true"); next }
        /^## / { tasks = ($0 ~ /^## +Tasks/); acc = ($0 ~ /^## +Acceptance/); next }
        acc && /^- \[ \]/ { accopen++; next }
        acc && /^- \[~\]/ { accwait++; if (accwhy == "") accwhy = substr($0, 7); next }
        tasks && /^- \[.\]/ {
          total++
          if ($0 ~ /^- \[[xX]\]/) ticked++
          else if (todo == "") { todo = substr($0, 7); todo_at = FNR }
          next
        }
        tasks && todo_at && FNR == todo_at + 1 && /^[ \t]+[^ \t]/ { todo = todo " …" }
        END { flush() }
      ' docs/specs/*.md
    fi
    # Spec 042: a weekly review that is due is one line under the specs.
    if [ "$layout" = single ]; then just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _review-due 2>/dev/null || true; fi
    # n-fabf4b: a committed map many commits behind HEAD is refreshed here.
    # Fewer than 40 stays a date. The recipe prints nothing when it does not act.
    mapline=$(just _map-if-stale 2>/dev/null || true)
    maplayout=$(just _layout)
    if [ "$code" = "." ] && { [ "$maplayout" = group ] || [ "$maplayout" = forks ]; }; then
      # Spec 049: each repository's map, refreshed in the background when it
      # is not at that repository's HEAD. Nothing waits for it.
      mapped=0; total=0; started=0
      for r in repos/*/; do
        r=${r%/}
        rhead=$(git -C "$r" rev-parse HEAD 2>/dev/null) || continue
        total=$((total+1))
        if [ -f "$r/graphify-out/graph.json" ] && [ "$(cat "$r/graphify-out/.head" 2>/dev/null)" = "$rhead" ]; then
          mapped=$((mapped+1))
        elif command -v graphify >/dev/null 2>&1 && [ -z "${AI_BACKBONE_NO_MAP:-}" ]; then
          nh=""; command -v nohup >/dev/null 2>&1 && nh=nohup
          ($nh just _map-refresh "$PWD/$r" >/dev/null 2>&1 &)
          started=$((started+1))
        fi
      done
      if [ "$started" -gt 0 ]; then
        echo "Code map: $mapped of $total repositories at HEAD; $started refreshing in the background"
      elif [ "$total" -gt 0 ] && ! command -v graphify >/dev/null 2>&1; then
        echo "Code map: graphify missing -> uv tool install graphifyy"
      else
        echo "Code map: $mapped of $total repositories at HEAD"
      fi
    elif [ -n "$mapline" ]; then
      echo "$mapline"
    elif [ -f "$code/graphify-out/GRAPH_REPORT.md" ]; then
      echo "Code map: $(date -r "$code/graphify-out/GRAPH_REPORT.md" '+%Y-%m-%d %H:%M')"
    elif [ -n "$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)/$code" _has-code 2>/dev/null)" ]; then
      echo "Code map: none -> just update-map"
    else
      echo "Code map: nothing to map yet"
    fi
    # A disk nearly full stops every build and every save, and on the machines
    # this came from build output was what filled it (spec 027). `df -Pk` is
    # POSIX: the same columns on every system.
    disk=$(df -Pk . 2>/dev/null | awk 'NR == 2 && $2 > 0 { printf "%d %d", $4 * 100 / $2, $4 / 1048576 }' || true)
    if [ -n "$disk" ]; then
      read -r pct gbs <<< "$disk"
      if [ "$pct" -lt 10 ]; then echo "Disk: only $pct% free here ($gbs GB). Build output is the usual cause -> just trim-build; ask the person before deleting anything else"; fi
    fi
    just template-check 2>/dev/null || true
    # A project without a GitHub address has one copy of its code, on this disk.
    # `just publish` offers to create the address, but only to somebody who types
    # it, and `just projects` shows the gap only to somebody who opens the
    # backbone; after the first day nothing said so. Said here at every session
    # for as long as it is true, so that the agent brings it up with the person:
    # the agent does not run publish on its own, because that creates a repository
    # under the person's account. It asks git and nothing else, so it is said in
    # offline mode too.
    if git rev-parse --git-dir >/dev/null 2>&1 && ! git remote get-url origin >/dev/null 2>&1 && [ -z "$(just _local-only)" ]; then
      echo "GitHub: no address yet. This code has no second copy; it lives on this machine only. Ask the person, then -> just publish"
    fi
    # How the last push went, in one line and only when it is not good news.
    # Stamped on the commit rather than on a week, the way the two blocks at the
    # end of this recipe are: a red default branch is news today, and the answer
    # changes only when the commit does, so this is one question per push. Quiet
    # when it passed, offline, without gh, and without an address.
    # A red run names the jobs that failed, so the session starts from the job
    # and not from an e-mail (spec 026). A gh that is installed and not signed in
    # answers nothing, which looked the same as a green run: said, once per commit.
    cistamp=$(git rev-parse --git-path ai-backbone.last-ci 2>/dev/null || echo .git/ai-backbone.last-ci)
    if [ "$layout" = single ] && [ -n "$(just _is-repo)" ] && [ -d .github/workflows ] && [ -z "${AI_BACKBONE_OFFLINE:-}" ] \
       && command -v gh >/dev/null 2>&1 && git remote get-url origin >/dev/null 2>&1; then
      at=$(git rev-parse HEAD 2>/dev/null || echo "")
      if [ -n "$at" ] && [ "$at" != "$(cat "$cistamp" 2>/dev/null || true)" ] && ! gh auth token >/dev/null 2>&1; then
        printf '%s' "$at" > "$cistamp"
        echo "Checks: gh is not signed in here, so a red run is seen only in GitHub's e-mail -> gh auth login"
      elif [ -n "$at" ] && [ "$at" != "$(cat "$cistamp" 2>/dev/null || true)" ]; then
        # The run that matters among this commit's: one that failed or is still
        # going before a green one, and never one that was skipped (an image
        # workflow waiting on red checks is skipped, and is the newest).
        r=$(GH_PAGER=cat gh run list --commit "$at" --limit 10 --json workflowName,status,conclusion,databaseId \
              -q 'map(select(.conclusion != "skipped")) | ((map(select(.status != "completed" or .conclusion != "success")) | .[0]) // .[0]) | select(. != null) | [.workflowName, .status, .conclusion, .databaseId] | @tsv' 2>/dev/null || true)
        IFS=$'\t' read -r wf st cc id <<< "$r"
        case "${st:-}" in
          completed) printf '%s' "$at" > "$cistamp"
                     if [ "${cc:-}" != success ]; then
                       failed=""
                       [ -z "${id:-}" ] || failed=$(GH_PAGER=cat gh run view "$id" --json jobs \
                         -q '[.jobs[] | select(.conclusion == "failure" or .conclusion == "timed_out" or .conclusion == "cancelled") | .name] | join(", ")' 2>/dev/null || true)
                       echo "Checks: ${wf:-the checks} ${cc:-did not pass} on this commit${failed:+ (failed: $failed)} -> just ci${id:+ $id}"
                     fi ;;
          "")        : ;;
          *)         echo "Checks: ${wf:-the checks} still going -> just ci" ;;
        esac
      fi
    fi
    # Spec 054: how many GitHub threads wait on us, in every repository. Ten
    # seconds at most; offline, without gh, or with none waiting it is quiet.
    if [ -f .ai-backbone/inbox.py ] && [ -z "${AI_BACKBONE_NO_INBOX:-}" ]; then
      "$(just _py)" .ai-backbone/inbox.py session 2>/dev/null || true
    fi
    # The backbone itself: bring in what a scheduled agent (or another machine) pushed.
    if [ -n "$(just _is-backbone)" ] && [ "$(just _backbone-publish .)" = yes ] \
       && git remote get-url origin >/dev/null 2>&1; then
      just _backbone-level "$PWD" GitHub
      just _backbone-tag "$PWD"
      [ -n "${AI_BACKBONE_OFFLINE:-}" ] || just _gate-waits
    fi
    if [ -n "$(just _is-backbone)" ] && [ -f docs/backlog.md ]; then
      open=$(grep -c '^- \[ \]' docs/backlog.md || true)
      if [ "${open:-0}" -gt 0 ]; then
        echo; echo "=== BACKLOG ($open open; the newest are shown, the file has them all, oldest first) ==="
        grep '^- \[ \]' docs/backlog.md | tail -10 | cut -c1-150 | sed 's/$/ …/'
      fi
      wait=$(grep -c '^- \[?\]' docs/backlog.md || true)
      if [ "${wait:-0}" -gt 0 ]; then
        echo; echo "=== WAITING FOR THE MAINTAINER ($wait; not yours to build, only theirs to answer) ==="
        grep '^- \[?\]' docs/backlog.md | cut -c1-300
      fi
    fi
    # What the scheduled agent left for whoever comes next. Its sandbox keeps
    # nothing, so this file is the only memory a run has of the one before it.
    if [ -n "$(just _is-backbone)" ] && [ -f docs/routine-log.md ]; then
      echo; echo "=== LAST ROUTINE RUNS (docs/routine-log.md) ==="
      grep '^- ' docs/routine-log.md | tail -2 | cut -c1-300
    fi
    # In a project, not the backbone: show what this project reported and what
    # came of it. A maintainer who never opens the backbone folder still needs
    # to know that a note was taken, and that somebody answered it.
    if [ -z "$(just _is-backbone)" ] && src=$(just _backbone 2>/dev/null) && [ -f "$src/docs/backlog.md" ]; then
      # By id (spec 024): the backlog names no project, and the pairing is
      # this project's own, in brain/. A line is open on main, on its way (on
      # cloud, or kept in the clone's outbox), set aside by the backbone's
      # hooks, or built: ticked with its commit, or gone. The CHANGELOG says
      # what came of a built line.
      if [ -f brain/notes-to-backbone.md ]; then
        gd=$(git -C "$src" rev-parse --git-dir 2>/dev/null); case "$gd" in /*|[A-Za-z]:*) ;; *) gd="$src/$gd" ;; esac
        way=$(git -C "$src" show origin/cloud:docs/backlog.md 2>/dev/null; cat "$gd/ai-backbone-notes-outbox" "$gd"/ai-backbone-notes-outbox.sending.* 2>/dev/null)
        aside=$(cat "$gd/ai-backbone-notes-refused" 2>/dev/null)
        open=""; onway=0; setaside=0; gone=0
        while IFS= read -r id; do
          l=$(grep -m1 -F ", $id:" "$src/docs/backlog.md" 2>/dev/null || true)
          if [ -n "$l" ]; then
            case "$l" in
              "- [x]"*) gone=$((gone+1)) ;;
              *) open="$open$l"$'\n' ;;
            esac
          elif grep -qF ", $id:" <<<"$way"; then onway=$((onway+1))
          elif grep -qF ", $id:" <<<"$aside"; then setaside=$((setaside+1))
          else gone=$((gone+1)); fi
        done < <(grep -oE '^- n-[0-9a-f]{6}' brain/notes-to-backbone.md | cut -c3-)
        n=$(printf '%s' "$open" | grep -c '^- ' || true)
        if [ "$n" -gt 0 ] || [ "$onway" -gt 0 ] || [ "$setaside" -gt 0 ] || [ "$gone" -gt 0 ]; then
          echo; echo "=== NOTES TO THE BACKBONE ($n still open, $onway on their way, $setaside set aside by its hooks, $gone no longer listed: built; brain/notes-to-backbone.md) ==="
          # The newest three only: whoever opens backbone work reads the
          # file itself, so the rest is a count.
          [ "$n" -eq 0 ] || printf '%s' "$open" | tail -3 | cut -c1-160 | sed 's/^/  /'
          [ "$n" -le 3 ] || echo "  ... and $((n - 3)) older, in brain/notes-to-backbone.md"
          echo "  (leave one: just backbone-note \"which recipe or file, and what\")"
        fi
      fi
    fi
    # What another project on this machine left for this one (spec 022), oldest
    # first, five at most, each line cut, so the section stays small inside
    # the 10,000 characters an agent is shown.
    inbox_show() {
      local f="$1" for="$2" open
      open=$(grep -c '^- \[ \]' "$f" 2>/dev/null || true)
      if [ "${open:-0}" -gt 0 ]; then
        echo; echo "=== NOTES FROM OTHER PROJECTS${for:+ for $for} ($open open, oldest first) ==="
        # Cut by letters, not bytes: a byte cut split a Turkish letter in two.
        grep '^- \[ \]' "$f" | head -5 | perl -CS -pe 's/^(.{237}).+/$1.../'
        [ "$open" -gt 5 ] && echo "  ... and $((open - 5)) more in $f"
        echo "  (when one is done: change its - [ ] to - [x] in $f)"
      fi
    }
    if [ -f brain/notes-from-projects.md ]; then
      inbox_show brain/notes-from-projects.md ""
      # Shown whole here, so a save later in this session names only what comes after.
      just _notes-new --mark >/dev/null 2>&1 || true
    fi
    # In a group or forks shell a repository's notes are in the shell's
    # brain/<name>/ (spec 048): the one the session was started in, or, from
    # the shell itself, every repository's.
    if [ "$layout" = group ] || [ "$layout" = forks ]; then
      inrepo=$(just _note-sender "${AI_BACKBONE_SESSION_FROM:-$PWD}")
      if [ "$inrepo" != "$(pwd -P)" ]; then inboxes=("brain/$(basename "$inrepo")/notes-from-projects.md"); else inboxes=(brain/*/notes-from-projects.md); fi
      for f in "${inboxes[@]}"; do [ -f "$f" ] && inbox_show "$f" "$(basename "$(dirname "$f")")"; done
    fi
    # A published vulnerability in a crate Cargo.lock locks, said only when there
    # is one (spec 029) and docs/advisories.toml does not cover it (spec 030).
    # The database is fetched at most once a day, about a second; doctor says
    # the rest, what was read, what is triaged and what could not be read.
    if [ "$layout" = single ]; then
      locks=(); while IFS= read -r l; do [ -n "$l" ] && [ -f "$l" ] && locks+=("$l"); done <<< "$(just _cargo-locks)"
      if [ ${#locks[@]} -gt 0 ]; then
        adv=$("$(just _py)" .ai-backbone/upstream.py --advisories session "${locks[@]}" 2>/dev/null || true)
        if [ -n "$adv" ]; then echo; printf '%s\n' "$adv"; echo "  (update the crate: cargo update -p <name>, or the line in Cargo.toml when the fix is a new major; one that cannot be updated gets a row in docs/advisories.toml, session skill)"; fi
      fi
      # npm packages the same way: every package.json the project holds, node_modules
      # left out, read with npm outdated and npm audit. Quiet when there is none; a
      # slow or failing npm is a line, and the check stops at its own budget.
      npmout=$("$(just _py)" .ai-backbone/upstream.py --npm 2>/dev/null || true)
      if [ -n "$npmout" ]; then echo; printf '%s\n' "$npmout"; fi
    fi
    # The flaky-test ledger (n-c24de8): each test, how often, and when last.
    # Quiet when there is none; ten tests at most.
    if [ -f brain/flaky.md ] && grep -q '^- ' brain/flaky.md; then
      echo; echo "=== FLAKY (brain/flaky.md; the second failure of a test is a task) ==="
      awk '/^- / { c[$4]++; d[$4]=$2 } END { for (t in c) printf "  %s  %d failed, last %s\n", t, c[t], d[t] }' brain/flaky.md | sort | head -10
    fi
    echo; echo "=== LAST COMMITS ==="
    git log --oneline -3 2>/dev/null | cut -c1-120 || { [ -n "$(just _is-repo)" ] && echo "(nothing saved yet)" || echo "(no git repo)"; }
    # The journal last, and only its head: what was done is in the commits and the
    # specs above; a day with two sessions ran to 17,000 characters and pushed
    # everything else out of the agent's sight. The file is named for the rest.
    echo; echo "=== LAST JOURNAL (head) ==="
    if ls brain/01-journal/*.md >/dev/null 2>&1; then
      ls -1t brain/01-journal/*.md | head -2 | { read -r f; echo "-- $f"; head -c 2000 "$f"; echo
        [ "$(wc -c < "$f" | tr -d ' ')" -le 2000 ] || echo "(… the rest is in $f)"
        if read -r g; then echo "-- $g: $(grep -m1 '^# ' "$g" | cut -c1-100)"; fi; }
    else
      echo "(no journal entries yet)"
    fi
    # Once a week, say what the tools have released. The stamp lives in .git/
    # so it is per machine and never committed. Quiet when gh is missing, and in
    # offline mode, where neither weekly block runs or uses up its week.
    stamp=$(git rev-parse --git-path ai-backbone.last-check 2>/dev/null || echo .git/ai-backbone.last-check)
    if [ "$layout" = single ] && [ -n "$(just _is-repo)" ] && [ -z "${AI_BACKBONE_OFFLINE:-}" ] && command -v gh >/dev/null 2>&1 \
       && [ -z "$(find "$stamp" -mtime -7 2>/dev/null)" ]; then
      echo; echo "=== TOOL RELEASES (weekly check) ==="
      just _backbone-news 2>/dev/null || true
      touch "$stamp"
    fi
    # Every session, and without the network: what the project is built on and
    # which of those pins came out in the last twelve months, from what the daily
    # check cached. An agent's training ends on a day; a version released
    # after it is one the agent has never seen, and nothing else here says so.
    if [ -f docs/upstream.toml ]; then echo; "$(just _py)" .ai-backbone/upstream.py --recent 2>/dev/null || true; fi
    # n-a931f8: the second copy also runs here, or a session that never ends
    # leaves it days old. Older than 24 hours is said first, with this
    # project's name and the age, then the same for every sibling. One line
    # for the copy itself. Off stays off. A warning never rewrites the copy's
    # timestamp; the copy below does, and only when it succeeds.
    stale=$(just _vault-stale-here 2>/dev/null || true)
    if [ -n "$stale" ]; then echo "Vault copy: $stale"; fi
    just _vault-warn-others 2>/dev/null || true
    just _vault-copy quiet || true

# The flaky-test ledger (n-c24de8). A test that fails once in a parallel run
# and passes alone is written down, not ignored and not chased: one line in
# brain/flaky.md (private, never committed). The second line for the same test
# makes it a task, said as a line for the journal's next steps. With no name,
# the ledger is listed.
[positional-arguments]
_flaky name="" *note:
    #!/usr/bin/env bash
    set -euo pipefail
    f=brain/flaky.md
    if [ -z "${1:-}" ]; then
      if [ -f "$f" ] && grep -q '^- ' "$f"; then grep '^- ' "$f"; else echo "flaky ledger: empty ($f)"; fi
      exit 0
    fi
    name="$1"; shift
    note="$*"
    mkdir -p brain
    if [ ! -f "$f" ]; then
      printf '%s\n' "# Flaky tests" "" "One line per failure that passed alone: date, commit, test, note." "Added with just _flaky <test> \"note\"; listed by just session-start." "" > "$f"
    fi
    commit=$(git rev-parse --short HEAD 2>/dev/null || echo none)
    printf -- '- %s %s %s%s\n' "$(date +%Y-%m-%d)" "$commit" "$name" "${note:+ — $note}" >> "$f"
    n=$(awk -v t="$name" '/^- / && $4 == t { c++ } END { print c+0 }' "$f")
    echo "flaky: $name written to $f ($n so far)"
    if [ "$n" -eq 2 ]; then
      echo "second failure: $name — now a task"
      echo "Add to the journal's next steps: - [ ] flaky test $name failed twice (brain/flaky.md): find the cause"
    fi

# Open today's journal entry, copy brain/ to its second place, then save
[group('session')]
session-end:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p brain/01-journal
    f="brain/01-journal/$(date +%Y-%m-%d).md"
    if [ ! -f "$f" ]; then
      if [ -f brain/_templates/journal.md ]; then cp brain/_templates/journal.md "$f"; else touch "$f"; fi
      just _stamp-brain-lang "$f"
      echo "Created $f"
    else
      echo "Exists  $f"
    fi
    echo 'Fill in the entry. It is private: git never holds it and it is never part of a save.'
    echo 'If code changed something docs/ describes, update docs/. Then: just save "..."'
    just _notes-new || true
    just branches-clean || true
    # The second copy, last, and never in the way: a session that cannot copy
    # still ends. `_vault-copy` says what it did in its own words.
    just _vault-copy || true

# List merged delegate and lane branches, then delete only those that are free.
[group('session')]
[no-exit-message]
branches-clean:
    #!/usr/bin/env bash
    set -euo pipefail
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "refuses: not a git repository"; exit 1; }
    default_branch() {
      local d
      d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
      d=${d#origin/}
      if [ -n "$d" ] && git show-ref --verify --quiet "refs/heads/$d"; then printf '%s' "$d"; return; fi
      if git show-ref --verify --quiet refs/heads/main; then printf 'main'; return; fi
      if git show-ref --verify --quiet refs/heads/master; then printf 'master'; return; fi
      git symbolic-ref -q --short HEAD
    }
    default=$(default_branch)
    merged=$(git branch --merged "$default" --list 'delegate/*' 'lane/*' --format='%(refname:short)')
    if [ -z "$merged" ]; then echo "merged delegate/lane branches: none"; exit 0; fi
    printf 'merged delegate/lane branches:\n%s\n' "$merged"
    registry="$HOME/.cache/ai-backbone/delegate"
    common=$(git rev-parse --git-common-dir)
    common=$(cd "$common" && pwd -P)
    live_file=$(mktemp)
    trap 'rm -f "$live_file"' EXIT
    # n-62bba0: a fresh base looks merged too; every live job's branch and base stay.
    for job in "$registry"/*/running; do
      [ -f "$job/pid" ] || continue
      pid=$(cat "$job/pid" 2>/dev/null || true)
      if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then continue; fi
      repo=$(cat "$job/repository" 2>/dev/null || true)
      if [ -n "$repo" ] && [ "$repo" != "$common" ]; then continue; fi
      live_branch=$(cat "$job/branch" 2>/dev/null || true)
      if [ -n "$live_branch" ]; then
        printf '%s\n' "$live_branch" >> "$live_file"
        live_base=$(git config --get "branch.${live_branch}.delegateBase" 2>/dev/null || true)
        if [ -n "$live_base" ]; then printf '%s\n' "$live_base" >> "$live_file"; fi
      fi
    done
    checked=$(git worktree list --porcelain | awk '$1 == "branch" { sub("^refs/heads/", "", $2); print $2 }')
    default_wt=$(git worktree list --porcelain | awk -v want="refs/heads/$default" '$1 == "worktree" { wt = $2 } $1 == "branch" && $2 == want { print wt }')
    while IFS= read -r branch; do
      [ -n "$branch" ] || continue
      if grep -qxF "$branch" "$live_file"; then echo "kept $branch (a running job uses it)"; continue; fi
      if grep -qxF "$branch" <<< "$checked"; then echo "kept $branch (checked out)"; continue; fi
      # -d is the only delete here: a branch that is not merged is never forced away.
      if [ -n "$default_wt" ]; then
        if git -C "$default_wt" branch -d "$branch" >/dev/null 2>&1; then echo "deleted $branch"
        else echo "kept $branch (git branch -d refused)"; fi
      elif git branch -d "$branch" >/dev/null 2>&1; then echo "deleted $branch"
      else echo "kept $branch (git branch -d refused)"; fi
    done <<< "$merged"

# The folder of one working tree's delegate lock, log, hooks and job files.
# The lock protects a working tree: while a job runs, that tree is on the
# job's branch and dirty, and its core.hooksPath (a --worktree setting) is the
# job's. A main checkout keeps its folder name: one lock per real project
# folder. A linked worktree has its own HEAD, index and config, so it gets a
# key of its own, its folder name and a checksum of its real path: two fleet
# lanes' repos/<name> share a folder name, and two jobs in them collided on
# one lock (2026-11-30).
[positional-arguments]
_delegate-dir top:
    #!/usr/bin/env bash
    set -euo pipefail
    top=$(cd "$1" && pwd -P)
    key=$(basename "$top")
    gd=$(git -C "$top" rev-parse --path-format=absolute --git-dir)
    gc=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
    if [ "$(cd "$gd" && pwd -P)" != "$(cd "$gc" && pwd -P)" ]; then
      key="$key--$(printf '%s' "$top" | cksum | awk '{ print $1 }')"
    fi
    printf '%s\n' "$HOME/.cache/ai-backbone/delegate/$key"

# Hand one task to a worker on delegate/<date>-<slug> (spec 034). The session
# stays the manager: this recipe runs the worker and prints its report. No
# worktree, one job at a time in this folder — a second checkout would rebuild
# from nothing. The log is outside the repo, or the worker's own `just save`
# would commit it. WORKER is the machine's choice (unset or off: no delegation).
# Each adapter is one function, the headless call in this folder.
# n-67104d: the file in this folder is what `just delegate` runs. An older
# copy has no such recipe. This names the command; it does not write there.
_delegate-fallback:
    #!/usr/bin/env bash
    set -euo pipefail
    core=".ai-backbone/core.just"
    [ -f "$core" ] || exit 0
    grep -q '^delegate ' "$core" && exit 0
    here=$(pwd -P)
    # The justfile that is running has the recipe. Prefer its core.just, which
    # is the command an older checkout can copy. A direct -f core.just stays that file.
    jf="{{justfile()}}"
    if [ "$(basename "$jf")" = core.just ]; then
      cmd=$jf
    else
      cand=$(dirname "$jf")/.ai-backbone/core.just
      if [ -f "$cand" ] && grep -q '^delegate ' "$cand"; then cmd=$cand; else cmd=$jf; fi
    fi
    printf '%s\n' "delegate: this checkout has no delegate recipe. Until just template-update, run:"
    printf 'just --justfile %q --working-directory %q delegate\n' "$cmd" "$here"

# [no-exit-message]: a refusal is one line. Without it, just 1.59.0 adds
# "error: recipe failed" (measured); the attribute is documented since just 1.7.0,
# under the 1.29.0 floor this file names. The last line is what `just --list` shows.
# Hand one task to a worker on a branch of its own. DELEGATE_TIMEOUT is minutes for one job (180 if unset).
[group('session')]
[no-exit-message]
[positional-arguments]
delegate task="" fork-task="": (_requires-wsl "delegate")
    #!/usr/bin/env bash
    set -euo pipefail
    task="${1:-}"
    layout=$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _layout)
    if [ "$layout" = forks ]; then
      fork_name="$task"; task="${2:-}"
      if [ -z "$fork_name" ] || [ -z "$task" ]; then echo "refuses: in a forks shell, say just delegate <fork-name> \"<task>\""; exit 1; fi
      fork_rules=$("$(just _py)" .ai-backbone/forks.py rules-task "$fork_name")
      just _shell-hooks "repos/$fork_name"
      export AI_BACKBONE_FORK_NAME="$fork_name" AI_BACKBONE_FORK_WORKER=1
      cd "repos/$fork_name"
      name_task=$task
      task=$(printf '%s\n\n%s\n' "$fork_rules" "$task")
    elif [ "$layout" = group ]; then
      group_name="$task"
      if [ -n "${2:-}" ]; then task="$2"; else task="$1"; group_name=""; fi
      if [ -z "$task" ]; then echo "refuses: name the task"; exit 1; fi
      if [ "$group_name" = . ] || { [ "$group_name" = shell ] && ! just _group-names | grep -Fx shell >/dev/null; } || { [ -z "$group_name" ] && [ ! -d repos ]; }; then
        echo 'refuses: delegate only runs on group members. Edit the shell directly in this worktree. For a member, run just delegate <name> "<task>" from the shell containing repos/<name>.' >&2
        exit 1
      fi
      group_name=$("$(just _py)" .ai-backbone/groups.py resolve "$group_name")
      just _group-init
      group_py=$(just _py)
      group_root=$(pwd -P)
      export AI_BACKBONE_GROUP_NAME="$group_name" AI_BACKBONE_GROUP_ROOT="$group_root" AI_BACKBONE_GROUP_PY="$group_py" AI_BACKBONE_FORK_WORKER=1
      project_rules=$(cat "docs/rules/$group_name.md")
      # The stub _group-init writes is no rule: say so, or the worker reads
      # "rules below" and finds a pointer back to the shell.
      case "$project_rules" in
        "# Project rules"$'\n\n'"The shell's AGENTS.md holds the shared group rules."|"# Project rules"$'\n\n'"None written yet. Follow the repository's own AGENTS.md and the brief.")
          project_rules="None written yet. Follow the repository's own AGENTS.md and the brief." ;;
      esac
      if [ "$("$group_py" .ai-backbone/groups.py kind "$group_name")" = fork ]; then
        fork_rules=$("$group_py" .ai-backbone/forks.py rules-task "$group_name")
        project_rules=$(printf '%s\n\n%s\n' "$project_rules" "$fork_rules")
      fi
      name_task=$task
      task=$(printf 'Project rules for %s:\n%s\n\n%s\n' "$group_name" "$project_rules" "$task")
      cd "repos/$group_name"
    fi
    if [ -z "$task" ]; then echo "refuses: name the task"; exit 1; fi
    # Zero-width, bidi marks and HTML comments are stripped before the task is
    # named or shown, so they never reach the worker (n-5b9b58).
    task=$(printf '%s' "$task" | perl -CS -Mutf8 -0777 -pe 's/<!--.*?-->//sg; s/[\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2060}\x{2066}-\x{2069}\x{FEFF}]//g;')
    worker="${WORKER-}"
    case "$worker" in
      ""|off)
        if [ -z "$worker" ]; then echo "delegation is off (WORKER is unset). This session does the work itself."
        else echo "delegation is off (WORKER=off). This session does the work itself."; fi
        exit 1 ;;
      grok|claude|opencode|kimi|agy) ;;
      *) echo "refuses: unknown worker '$worker' (known: claude, grok, opencode, kimi, agy)"; exit 1 ;;
    esac
    # grok installs itself at ~/.grok/bin/grok and is often left off PATH, so
    # `command -v` alone said it was not installed. WORKER_BIN is a path and
    # wins; then the name on PATH; then the place that worker installs itself.
    # The adapters call that path, or the fallback is found and never used.
    worker_bin=""
    if [ -n "${WORKER_BIN:-}" ]; then
      if [ -x "$WORKER_BIN" ]; then worker_bin=$WORKER_BIN
      else echo "refuses: $worker is not installed"; exit 1; fi
    elif command -v "$worker" >/dev/null 2>&1; then
      worker_bin=$(command -v "$worker")
    else
      case "$worker" in
        grok)
          if [ -x "$HOME/.grok/bin/grok" ]; then worker_bin="$HOME/.grok/bin/grok"; fi
          ;;
        claude)
          if [ -x "$HOME/.claude/local/claude" ]; then worker_bin="$HOME/.claude/local/claude"
          elif [ -x "$HOME/.local/bin/claude" ]; then worker_bin="$HOME/.local/bin/claude"; fi
          ;;
        opencode)
          if [ -x "$HOME/.opencode/bin/opencode" ]; then worker_bin="$HOME/.opencode/bin/opencode"; fi
          ;;
        # kimi-code installs the binary as `kimi`. The executor path in the
        # docs is ~/.kimi-code/bin/kimi; Homebrew puts it on the cellar path
        # (kimi-code 2.4.0, 2026-10-30). command -v already finds a PATH hit.
        kimi)
          if [ -x "$HOME/.kimi-code/bin/kimi" ]; then worker_bin="$HOME/.kimi-code/bin/kimi"
          elif [ -x /opt/homebrew/bin/kimi ]; then worker_bin=/opt/homebrew/bin/kimi
          elif [ -x /usr/local/bin/kimi ]; then worker_bin=/usr/local/bin/kimi; fi
          ;;
        # Antigravity CLI's installer puts `agy` in ~/.local/bin (1.5.13,
        # measured 2026-11-20); that folder is often off PATH.
        agy)
          if [ -x "$HOME/.local/bin/agy" ]; then worker_bin="$HOME/.local/bin/agy"; fi
          ;;
      esac
      if [ -z "$worker_bin" ]; then echo "refuses: $worker is not installed"; exit 1; fi
    fi
    # kimi-code 2.4.0 (spec 040): `kimi login` polls a device code until it
    # finishes, so this recipe never calls it. The docs name no status
    # command. A non-empty credentials/*.json, or a non-empty api_key or
    # api_key_env in the user config, counts as logged in. Checked before
    # the branch exists, so a refusal leaves none and writes no config.
    if [ "$worker" = kimi ]; then
      kimi_home=${KIMI_CODE_HOME:-$HOME/.kimi-code}
      kimi_logged=0
      if [ -d "$kimi_home/credentials" ]; then
        for kimi_cred in "$kimi_home/credentials"/*.json; do
          if [ -f "$kimi_cred" ] && [ -s "$kimi_cred" ]; then kimi_logged=1; break; fi
        done
      fi
      if [ "$kimi_logged" -eq 0 ] && [ -f "$kimi_home/config.toml" ]; then
        if perl -e 'my $ok = 0; while (<>) { next if /^\s*#/; if (/^\s*api_key(?:_env)?\s*=\s*"([^"]*)"/ || /^\s*api_key(?:_env)?\s*=\s*\047([^\047]*)\047/) { $ok = 1 if length($1) } } exit($ok ? 0 : 1);' "$kimi_home/config.toml"; then
          kimi_logged=1
        fi
      fi
      if [ "$kimi_logged" -eq 0 ]; then
        echo "kimi is not logged in: run kimi login"
        exit 1
      fi
    fi
    # Antigravity CLI 1.5.13 (measured 2026-11-20): sign-in is a browser flow
    # that only `agy` with no arguments starts, so this recipe never starts it.
    # `agy models` lists models when signed in and says "Please sign in"
    # otherwise. Checked before the branch exists.
    if [ "$worker" = agy ]; then
      agy_models=$("$worker_bin" models 2>&1 || true)
      case "$agy_models" in
        *"Please sign in"*) echo "agy is not signed in: run agy once in a terminal and sign in"; exit 1 ;;
      esac
    fi
    # DELEGATE_SANDBOX: the operating system refuses the worker every read
    # and write outside its repository, the toolchains and its own CLI state
    # (the _sandbox recipe). On by default for opencode and kimi, whose
    # models are hosted where the owner wants nothing outside the repository
    # read (2026-11-23). The other workers keep their sign-in in folders the
    # profile refuses (~/.grok, ~/.claude, ~/.gemini, the keychain), so on is
    # refused for them rather than run broken. Checked before the branch.
    sandbox=${DELEGATE_SANDBOX:-}
    if [ -z "$sandbox" ]; then
      case "$worker" in opencode|kimi) sandbox=on ;; *) sandbox=off ;; esac
    fi
    case "$sandbox" in
      on|off) ;;
      *) echo "refuses: DELEGATE_SANDBOX must be on or off"; exit 1 ;;
    esac
    sandbox_just() { just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _sandbox "$@"; }
    sandbox_tool=""
    sandbox_profile=""
    sandbox_tmp=""
    sandbox_run=()
    if [ "$sandbox" = on ]; then
      case "$worker" in
        opencode|kimi) ;;
        *) echo "refuses: DELEGATE_SANDBOX=on has rules for opencode and kimi only; $worker keeps its sign-in where the sandbox refuses reads. Unset it or set DELEGATE_SANDBOX=off"; exit 1 ;;
      esac
      sandbox_tool=$(sandbox_just tool)
      if [ "$sandbox_tool" = none ]; then
        echo "refuses: DELEGATE_SANDBOX is on for $worker and this machine has no operating-system sandbox (macOS sandbox-exec, Linux bubblewrap). Install bubblewrap (bwrap), or set DELEGATE_SANDBOX=off to run $worker unsandboxed"
        exit 1
      fi
    fi
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "refuses: not a git repository"; exit 1; }
    # A live job uses this folder, so the tree is dirty or the branch is not
    # the default while it runs. Say the job is running before those checks,
    # or that refusal never fires (no worktree, spec 034).
    top=$(git rev-parse --show-toplevel)
    dir=$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-dir "$top")
    lock="$dir/running"
    if [ -f "$lock/pid" ]; then
      pid=$(cat "$lock/pid" 2>/dev/null || true)
      br=$(cat "$lock/branch" 2>/dev/null || true)
      if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        echo "refuses: a job is already running${br:+ on $br}"; exit 1
      fi
    fi
    # A leftover job hooksPath must not be saved as hooks_prev and put back
    # when this job ends. Accept of a multi-commit branch then stages files.
    stale_hooks=$(git config --worktree --get core.hooksPath 2>/dev/null || true)
    case "$stale_hooks" in
      "$HOME/.cache/ai-backbone/delegate/"*.hooks|*ai-backbone/delegate/*.hooks|*ai-backbone\\delegate\\*.hooks)
        git config --worktree --unset core.hooksPath || true
        ;;
    esac
    if [ -n "$(git status --porcelain)" ]; then echo "refuses: the working tree is not clean"; exit 1; fi
    default_branch() {
      local d
      d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
      d=${d#origin/}
      if [ -n "$d" ] && git show-ref --verify --quiet "refs/heads/$d"; then printf '%s' "$d"; return; fi
      if git show-ref --verify --quiet refs/heads/main; then printf 'main'; return; fi
      if git show-ref --verify --quiet refs/heads/master; then printf 'master'; return; fi
      git symbolic-ref -q --short HEAD
    }
    default=$(default_branch)
    here=$(git symbolic-ref -q --short HEAD || echo "no branch")
    # A fix is another delegate on the branch the first round left. A new
    # branch from the default would drop that round's commits. Any other
    # branch still refuses. The tree is already clean, or the check above
    # refused it.
    # A long-lived branch that is not the default yet (a migration, for
    # example). The job starts from it, and the branch records it so accept
    # and drop find it later without the variable.
    base="${DELEGATE_BASE:-}"
    if [ -n "$base" ] && ! git show-ref --verify --quiet "refs/heads/$base"; then
      echo "refuses: DELEGATE_BASE $base does not exist"; exit 1
    fi
    fix_round=0
    case "$here" in
      delegate/*)
        # n-8dbc9e: DELEGATE_BASE naming another branch used to start a fix
        # round here and ignore that base. Refuse before a worker starts.
        if [ -n "$base" ] && [ "$here" != "$base" ]; then
          echo "refuses: on $here but DELEGATE_BASE is $base; set DELEGATE_BASE=$here to fix this branch, or checkout $base to start from it"
          exit 1
        fi
        # n-58df00: a new job started here, before this branch was accepted,
        # piled its work onto this branch, and the default branch never
        # moved. A fix round names this branch in DELEGATE_BASE on purpose
        # (n-8dbc9e); anything else is refused before a worker starts.
        # Accepted means merged into the base the branch recorded, or the
        # default when it recorded none.
        here_base=$(git config --get "branch.${here}.delegateBase" 2>/dev/null || true)
        if [ -z "$here_base" ] || [ "$here_base" = "$here" ]; then here_base=$default; fi
        if [ "$base" != "$here" ] && [ "$here" != "$here_base" ] \
           && ! git merge-base --is-ancestor "refs/heads/$here" "refs/heads/$here_base" 2>/dev/null; then
          echo "refuses: on $here, which is not accepted yet; run just delegate-accept first, or checkout $here_base (a fix round of this branch sets DELEGATE_BASE=$here)"
          exit 1
        fi
        fix_round=1
        branch=$here
        ;;
      *)
        if [ -n "$base" ]; then
          if [ "$here" != "$base" ]; then echo "refuses: not on the base branch ($here; base is $base)"; exit 1; fi
        elif [ "$here" != "$default" ]; then
          echo "refuses: not on the default branch ($here; default is $default)"; exit 1
        fi
        ;;
    esac
    # Minutes. The default is three hours; a fraction is one job, or a test.
    # GNU timeout is not on macOS, so the stop below is a sleep and a signal.
    timeout_min=${DELEGATE_TIMEOUT:-180}
    if ! awk -v t="$timeout_min" 'BEGIN { exit !(t ~ /^[0-9]+(\.[0-9]+)?$/ && t+0 > 0) }'; then
      echo "refuses: DELEGATE_TIMEOUT must be a positive number of minutes"; exit 1
    fi
    idle_min=${DELEGATE_IDLE:-20}
    if ! awk -v t="$idle_min" 'BEGIN { exit !(t ~ /^[0-9]+(\.[0-9]+)?$/) }'; then
      echo "refuses: DELEGATE_IDLE must be a number of minutes (0 turns it off)"; exit 1
    fi
    # printf "%.3f" follows the decimal mark. tr_TR prints "10800,000", and
    # BSD sleep rejects that and the timer kills the worker at once. The
    # check above still accepts "0.05" there (t+0 is 0.05). Measured on
    # macOS awk 20200816.
    timeout_secs=$(LC_ALL=C awk -v t="$timeout_min" 'BEGIN { printf "%.3f", t * 60 }')
    # grok -p stops a background task it started 600 s after the turn ends
    # (n-8a7ff2, measured 2026-10-22). The job's own timeout is the ceiling,
    # so a long command started in the background is not lost first. The
    # flag is hidden from `grok --help` and takes whole seconds (grok 1.0.62,
    # measured 2026-10-22).
    background_wait=$(LC_ALL=C awk -v t="$timeout_min" 'BEGIN { printf "%d", t * 60 }')
    # The same fold as `_slug`, inlined so a run pointed at another directory
    # still has one. A Title: line names the branch; a same-day clash gets -2 (n-66b728).
    if [ "$fix_round" -eq 0 ]; then
      # The person's own task names the branch: in a group or forks shell the
      # rules put before it named every branch "project-rules-for-<name>…"
      # or "fork-<name>-work-only-inside…" (2026-11-23).
      name_task=${name_task:-$task}
      name_src=$(printf '%s\n' "$name_task" | awk '/^Title:[[:space:]]*/ { sub(/^Title:[[:space:]]*/, ""); print; exit }')
      if [ -z "$name_src" ]; then name_src=$name_task; fi
      slug=$(printf '%s' "$name_src" | perl -CS -Mutf8 -pe 'tr/çğıöşüÇĞİÖŞÜ/cgiosucgiosu/; $_=lc; s/[^a-z0-9]+/-/g; s/^-+|-+$//g')
      slug=$(printf '%s' "$slug" | cut -c1-40 | sed 's/-*$//')
      if [ -z "$slug" ]; then echo "refuses: the task has no name a branch can use"; exit 1; fi
      day=$(LC_ALL=C date +%Y-%m-%d)
      branch="delegate/${day}-${slug}"
      n=2
      while git show-ref --verify --quiet "refs/heads/$branch"; do
        if [ "$n" -gt 20 ]; then echo "refuses: too many branches for this task"; exit 1; fi
        branch="delegate/${day}-${slug}-${n}"
        n=$((n + 1))
      done
    fi
    top=$(git rev-parse --show-toplevel)
    dir=$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-dir "$top")
    lock="$dir/running"
    registry="$HOME/.cache/ai-backbone/delegate"
    disk_floor=${DELEGATE_DISK_FLOOR_GB:-60}
    if ! awk -v n="$disk_floor" 'BEGIN { exit !(n ~ /^[0-9]+(\.[0-9]+)?$/) }'; then
      echo "refuses: DELEGATE_DISK_FLOOR_GB must be a number of GB (0 turns the floor off)"; exit 1
    fi
    build_cap=${DELEGATE_BUILD_CAP:-3}
    case "$build_cap" in
      ''|*[!0-9]*|0) echo "refuses: DELEGATE_BUILD_CAP must be a positive whole number"; exit 1 ;;
    esac
    build_cap=$((10#$build_cap))
    delegate_wait=${DELEGATE_WAIT:-0}
    case "$delegate_wait" in
      0|1) ;;
      *) echo "refuses: DELEGATE_WAIT must be 0 or 1"; exit 1 ;;
    esac
    rust_job=0
    if [ -n "$(git ls-files -- 'Cargo.toml' '*/Cargo.toml')" ]; then rust_job=1; fi
    free_disk_kb() {
      df -Pk "$top" 2>/dev/null | awk 'END { print $4 }' || true
    }
    disk_below_floor() {
      LC_ALL=C awk -v kb="$1" -v floor="$disk_floor" 'BEGIN { exit !(kb + 0 < floor * 1024 * 1024) }'
    }
    free_gb() {
      LC_ALL=C awk -v kb="$1" 'BEGIN { printf "%.1f", kb / 1024 / 1024 }'
    }
    # n-1891bb: a Rust job takes a slot while its cargo runs (_build-slot), not
    # for its whole session. That needs the slots' cargo first in the worker's
    # shell. Claude Code's tool shell keeps the PATH it was started with
    # (measured on 2.1.336: a .zshrc prepend does not come before it). The other
    # workers' shells may read the person's startup files, so they are asked;
    # one that finds another cargo holds a slot from start to end instead.
    slot_bin=""
    slot_whole=0
    build_slot() { DELEGATE_BUILD_CAP="$build_cap" just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _build-slot "$@"; }
    if [ "$rust_job" -eq 1 ]; then
      slot_bin=$(build_slot)
      if [ "$worker" != claude ]; then
        slot_rc=""
        case "$(basename "${SHELL:-sh}")" in zsh) slot_rc="${ZDOTDIR:-$HOME}/.zshrc" ;; bash) slot_rc="$HOME/.bashrc" ;; esac
        slot_found=$(SLOT_RC="$slot_rc" PATH="$slot_bin:$PATH" perl -e 'alarm 10; exec @ARGV' "${SHELL:-/bin/sh}" -lc \
          'test -f "$SLOT_RC" && . "$SLOT_RC" >/dev/null 2>&1; command -v cargo' </dev/null 2>/dev/null | tail -n 1 || true)
        if [ "$slot_found" != "$slot_bin/cargo" ]; then slot_whole=1; fi
      fi
    fi
    cap_gate="$registry/build-cap.gate"
    cap_held=0
    release_build_gate() {
      if [ "$cap_held" -eq 1 ]; then rm -rf "$cap_gate"; cap_held=0; fi
    }
    take_build_gate() {
      local tries=0 gate_pid
      while ! mkdir "$cap_gate" 2>/dev/null; do
        gate_pid=$(cat "$cap_gate/pid" 2>/dev/null || true)
        if [ -n "$gate_pid" ] && ! kill -0 "$gate_pid" 2>/dev/null; then
          rm -rf "$cap_gate"
        elif [ -z "$gate_pid" ] && [ "$tries" -ge 100 ]; then
          rm -rf "$cap_gate"; tries=0
        fi
        tries=$((tries + 1))
        if [ "$tries" -ge 200 ]; then return 1; fi
        sleep 0.05
      done
      echo $$ > "$cap_gate/pid"
      cap_held=1
    }
    trap release_build_gate EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    mkdir -p "$registry"
    wait_reason=""
    wait_said=""
    while :; do
      free_kb=$(free_disk_kb)
      case "$free_kb" in
        ''|*[!0-9]*) echo "refuses: could not read free disk on the work-tree volume"; exit 1 ;;
      esac
      wait_reason=""
      if disk_below_floor "$free_kb"; then
        wait_reason="$(free_gb "$free_kb") GB free on the work-tree volume is below the $disk_floor GB floor (DELEGATE_DISK_FLOOR_GB)"
      fi
      # The gate makes taking over a dead job's lock and registering this one atomic.
      if [ -z "$wait_reason" ]; then
        if ! take_build_gate; then echo "refuses: another delegate is checking the build cap; try again"; exit 1; fi
        mkdir -p "$dir"
        if ! mkdir "$lock" 2>/dev/null; then
          pid=$(cat "$lock/pid" 2>/dev/null || true)
          br=$(cat "$lock/branch" 2>/dev/null || true)
          if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            release_build_gate
            echo "refuses: a job is already running${br:+ on $br}"; exit 1
          fi
          rm -rf "$lock"
          mkdir "$lock" 2>/dev/null || { release_build_gate; echo "refuses: a job is already running${br:+ on $br}"; exit 1; }
        fi
        if [ "$slot_whole" -eq 1 ] && ! build_slot hold $$; then
          wait_reason="$build_cap Rust delegate builds are already running (cap $build_cap, DELEGATE_BUILD_CAP)"
          rm -rf "$lock"
        fi
        if [ -z "$wait_reason" ]; then
          echo $$ > "$lock/pid"
          printf '%s\n' "$branch" > "$lock/branch"
          common=$(git rev-parse --git-common-dir)
          (cd "$common" && pwd -P) > "$lock/repository"
          release_build_gate
          break
        fi
        release_build_gate
      fi
      if [ "$delegate_wait" -ne 1 ]; then echo "refuses: $wait_reason; DELEGATE_WAIT=1 waits"; exit 1; fi
      if [ "$wait_said" != "$wait_reason" ]; then echo "waiting: $wait_reason"; wait_said=$wait_reason; fi
      sleep 2
    done
    # wpid and tpid are empty until the worker starts. The trap stops whichever
    # of them is still running, then drops the lock.
    wpid=""
    tpid=""
    hookdir=""
    # n-a5924b: one MCP server for this run. Empty until DELEGATE_MCP is read.
    mcp_name=""
    mcp_url=""
    mcp_cfg=""
    hooks_prev=""
    sign_wt_gpgsign=""
    sign_wt_gpgsign_set=0
    sign_wt_format=""
    sign_wt_format_set=0
    sign_wt_key=""
    sign_wt_key_set=0
    # The deny list is command text. A merge was run in another form anyway
    # (n-683f69). This ref hook is what actually refuses it.
    # n-154b76: the path is this worktree's. A sibling keeps its own hooks.
    # The extension stays on: turning it off would hide another worktree's config.
    # n-70dcaf: the job's hooksPath goes back however the shell stops. A
    # signal during the wait used to leave it on the job's hooks dir.
    restore_delegate_hook() {
      if [ -n "$hookdir" ]; then
        case "$hooks_prev" in
          "$dir/"*.hooks|*ai-backbone/delegate/*.hooks|*ai-backbone\\delegate\\*.hooks) hooks_prev="" ;;
        esac
        if [ -n "$hooks_prev" ]; then
          prev=$hooks_prev
          git config --worktree core.hooksPath "$prev" || true
        else git config --worktree --unset-all core.hooksPath >/dev/null 2>&1 || true
        fi
        rm -rf "$hookdir"
        hookdir=""
      fi
      if [ "$sign_wt_gpgsign_set" -eq 1 ]; then
        if [ -n "$sign_wt_gpgsign" ]; then git config --worktree commit.gpgsign "$sign_wt_gpgsign" || true
        else git config --worktree --unset commit.gpgsign || true
        fi
        sign_wt_gpgsign_set=0
      fi
      if [ "$sign_wt_format_set" -eq 1 ]; then
        if [ -n "$sign_wt_format" ]; then git config --worktree gpg.format "$sign_wt_format" || true
        else git config --worktree --unset gpg.format || true
        fi
        sign_wt_format_set=0
      fi
      if [ "$sign_wt_key_set" -eq 1 ]; then
        if [ -n "$sign_wt_key" ]; then git config --worktree user.signingkey "$sign_wt_key" || true
        else git config --worktree --unset user.signingkey || true
        fi
        sign_wt_key_set=0
      fi
    }
    # n-301ae6: a server started inside the sandbox keeps those file rights and
    # then fails later builds. Stop only the port this job gave the worker.
    sccache_port=""
    # n-31cb42: a sandboxed job builds through the machine's server, started
    # outside the sandbox. Checked again after the job's temp folder is gone,
    # in case the worker's builds started a server of their own inside it.
    sccache_shared=""
    sccache_note=""
    recheck_shared_sccache() {
      [ -n "${sccache_shared:-}" ] || return 0
      local port=$sccache_shared
      sccache_shared=""
      just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _sccache-stable "$port" >/dev/null 2>&1 || true
    }
    stop_delegate_sccache() {
      [ -n "${sccache_port:-}" ] || return 0
      local port out spid watch i
      port=$sccache_port
      sccache_port=""
      command -v sccache >/dev/null 2>&1 || return 0
      out=$(mktemp 2>/dev/null) || return 0
      # A connect that never answers is stopped after a few seconds, the same
      # watcher _build-size uses. sccache may ignore SIGALRM (a Rust binary).
      (
        unset SCCACHE_SERVER_UDS
        SCCACHE_SERVER_PORT=$port exec sccache --stop-server
      ) >"$out" 2>&1 &
      spid=$!
      ( sleep 5 & echo "$!" > "$out.sleep"; wait "$!"; [ -e "$out.done" ] || kill "$spid" 2>/dev/null || true ) >/dev/null 2>&1 &
      watch=$!
      wait "$spid" 2>/dev/null || true
      : > "$out.done" || true
      i=0
      until [ -s "$out.sleep" ] || [ "$i" -ge 100 ]; do sleep 0.02; i=$((i + 1)); done
      kill "$(cat "$out.sleep" 2>/dev/null)" 2>/dev/null || true
      wait "$watch" 2>/dev/null || true
      rm -f "$out" "$out.sleep" "$out.done" || true
      return 0
    }
    # n-a5924b: the server is this run's. A signal ends in this function too.
    clear_delegate_mcp() {
      [ -n "${mcp_cfg:-}" ] || return 0
      if [ -f "$mcp_cfg" ]; then
        local mcp_cleared
        mcp_cleared=$(mktemp)
        if perl -0pe 's/^# BEGIN ai-backbone delegate mcp\n.*?\n# END ai-backbone delegate mcp\n?//ms' "$mcp_cfg" > "$mcp_cleared"; then
          if grep -q '[^[:space:]]' "$mcp_cleared" 2>/dev/null; then mv "$mcp_cleared" "$mcp_cfg" || true
          else rm -f "$mcp_cfg" "$mcp_cleared" || true
          fi
        else
          rm -f "$mcp_cleared" || true
        fi
      fi
      mcp_cfg=""
    }
    # EXIT covers a normal end. INT, TERM and HUP cover a job that is stopped
    # from outside: bash does not promise to run EXIT for those (n-70dcaf).
    end_delegate_job() {
      trap - INT TERM HUP
      clear_delegate_mcp
      restore_delegate_hook
      if [ -n "$tpid" ]; then kill -TERM -"$tpid" 2>/dev/null || kill -TERM "$tpid" 2>/dev/null || true; fi
      if [ -n "$wpid" ]; then kill -TERM -"$wpid" 2>/dev/null || kill -TERM "$wpid" 2>/dev/null || true; fi
      stop_delegate_sccache
      if [ -n "${sandbox_tmp:-}" ]; then rm -rf "$sandbox_tmp"; sandbox_tmp=""; fi
      recheck_shared_sccache
      rm -rf "$lock"
    }
    trap end_delegate_job EXIT
    trap 'end_delegate_job; exit 130' INT
    trap 'end_delegate_job; exit 143' TERM
    trap 'end_delegate_job; exit 129' HUP
    # opencode climbs WORKER_LADDER only after a failed round (spec 038,
    # n-061941). The first try takes the first model. delegateRung stores the
    # index this round used. A round that ends at DELEGATE_TIMEOUT stays
    # there: the job's own time limit is not a failure. Only a worker that
    # exits non-zero stores the next index, and the next fix round reads it.
    # Past the last, the job stops. WORKER_MODEL pins one model and does not
    # climb. Grok, claude and kimi ignore the ladder. Kimi passes
    # DELEGATE_MODEL as -m when it is set, and does not read WORKER_MODEL
    # (spec 040). A new branch starts at the first model even when a dropped
    # branch left a rung behind. Resolved before checkout, so a refusal does
    # not leave a branch.
    model="${WORKER_MODEL:-}"
    oc_idx=""
    if [ "$worker" = opencode ] && [ -z "$model" ]; then
      if [ -z "${WORKER_LADDER+x}" ]; then
        ladder="opencode-go/deepseek-v4.1-flash,opencode-go/glm-5.3"
      else
        ladder=$WORKER_LADDER
      fi
      IFS=',' read -r -a oc_raw <<< "$ladder"
      oc_models=()
      for oc_piece in "${oc_raw[@]+"${oc_raw[@]}"}"; do
        oc_piece="${oc_piece#"${oc_piece%%[![:space:]]*}"}"
        oc_piece="${oc_piece%"${oc_piece##*[![:space:]]}"}"
        [ -n "$oc_piece" ] || continue
        oc_models[${#oc_models[@]}]=$oc_piece
      done
      if [ "${#oc_models[@]}" -eq 0 ]; then
        echo "refuses: WORKER_LADDER has no model"
        exit 1
      fi
      if [ "$fix_round" -eq 1 ]; then
        oc_idx=$(git config --get "branch.${branch}.delegateRung" 2>/dev/null || true)
        case "$oc_idx" in
          ''|*[!0-9]*) oc_idx=0 ;;
        esac
        oc_idx=$((10#$oc_idx))
      else
        oc_idx=0
      fi
      if [ "$oc_idx" -ge "${#oc_models[@]}" ]; then
        echo "refuses: past the last model of the ladder; two failed tries go to the maintainer"
        exit 1
      fi
      model=${oc_models[$oc_idx]}
    fi
    # n-a5924b: one name and one http(s) url. A bad value stops before the branch.
    if [ -n "${DELEGATE_MCP:-}" ]; then
      mcp_name=${DELEGATE_MCP%% *}
      mcp_rest=${DELEGATE_MCP#* }
      mcp_ok=1
      if [ "$mcp_name" = "$DELEGATE_MCP" ] || [ -z "$mcp_rest" ]; then mcp_ok=0; fi
      if [ "$mcp_ok" -eq 1 ] && [ "${mcp_rest%% *}" != "$mcp_rest" ]; then mcp_ok=0; fi
      case "$mcp_name" in
        *[!A-Za-z0-9_-]*|"") mcp_ok=0 ;;
      esac
      case "$mcp_name" in
        [A-Za-z0-9]*) ;;
        *) mcp_ok=0 ;;
      esac
      case "$mcp_rest" in
        http://*|https://*) ;;
        *) mcp_ok=0 ;;
      esac
      case "$mcp_rest" in
        *$'\n'*|*$'\r'*) mcp_ok=0 ;;
      esac
      if [ "$mcp_ok" -ne 1 ]; then
        echo "refuses: DELEGATE_MCP is one name and one http(s) url"
        exit 1
      fi
      mcp_url=$mcp_rest
    fi
    # A grok sandbox cannot download crates (n-c4e0f1). Fetch outside it,
    # before the branch, when the project has Rust. No .cargo/config.toml.
    rust_manifest=""
    if [ -f Cargo.toml ]; then rust_manifest=Cargo.toml
    else
      for m in */Cargo.toml src/*/Cargo.toml; do
        [ -f "$m" ] || continue
        rust_manifest=$m
        break
      done
    fi
    if [ -n "$rust_manifest" ]; then
      if ! command -v cargo >/dev/null 2>&1; then
        echo "refuses: this project has Rust and cargo is not installed, so the crates were not fetched"
        exit 1
      fi
      fetch_out=$(mktemp)
      fetch_rc=0
      if [ "$rust_manifest" = Cargo.toml ]; then
        cargo fetch >"$fetch_out" 2>&1 || fetch_rc=$?
      else
        cargo fetch --manifest-path "$rust_manifest" >"$fetch_out" 2>&1 || fetch_rc=$?
      fi
      if [ "$fetch_rc" -ne 0 ]; then
        echo "refuses: cargo fetch failed; the worker does not vendor or patch crates-io"
        tail -n 20 "$fetch_out"
        rm -f "$fetch_out"
        exit 1
      fi
      rm -f "$fetch_out"
    fi
    if [ "$fix_round" -eq 0 ]; then
      git checkout -q -b "$branch"
      if [ -n "$base" ]; then git config "branch.${branch}.delegateBase" "$base"; fi
      git config "branch.${branch}.delegateTask" "$task"
    fi
    if [ -n "$oc_idx" ]; then git config "branch.${branch}.delegateRung" "$oc_idx"; fi
    # Spec 042: every worker that ran a round of this branch. Accept writes
    # them into the ledger `just review-week` attributes commits from.
    known_workers=$(git config --get-all "branch.${branch}.delegateWorker" 2>/dev/null || true)
    if ! grep -qxF -- "$worker" <<< "$known_workers"; then
      git config --add "branch.${branch}.delegateWorker" "$worker"
    fi
    # Adapters: how to call the CLI headless, in this folder, with the prompt.
    # `exec` so a later stop reaches the CLI and not the shell around it. The
    # call is always in a subshell, or exec would replace this recipe.
    # Headless grok in acceptEdits refuses its own edit tool and any chained
    # command (grok 1.0.62, measured 2026-10-21). In auto it edits and runs
    # what its judge allows, and its judge may refuse a long test run, so the
    # tools a job needs are allowed outright; a deny beats an allow, inside a
    # chain too (measured). Not
    # bypassPermissions: Claude Code's auto mode refuses to launch it.
    # A shell wrapper steps around a command-shaped deny rule, as it did for
    # opencode (spec 038), so sh, bash, zsh, eval, xargs and env are denied
    # here too. Measured from the installed guide on grok 1.0.62, 2026-11-12:
    # env is peeled and a literal bash -c script is checked inside; xargs is
    # not peeled, and sh, zsh and eval are not on that peel list. A live
    # grok -p probe of those wrappers was not run (n-fc65ca).
    # spec 041: Grok and Claude share these command and secret-path rules;
    # each adapter translates them to the flag syntax its CLI documents.
    # A Read rule's root (backlog n-14ec53): Claude Code matches Read(**/.env)
    # gitignore-style, where **/ is zero folders or more. Measured on
    # claude-code 2.1.332, 2026-11-29, with -p, --setting-sources project and
    # fake files: --disallowedTools 'Read(**/.env) Read(**/.envrc)' refused a
    # .env and an .envrc at the folder's root and a sub/.env, and the same
    # rules in --settings did too; without them all three were read. Nothing
    # missed. Grok's Read(**/.env) is not measured: grok is no longer used
    # (n-fc65ca); its 1.0.62 guide says ** crosses /.
    # n-a2a03b: every recipe loads .env.backbone, so a worker may not read or write
    # it (BASH_ENV=... there runs in the maintainer's recipes). Write/Edit unmeasured.
    delegate_allow_tools=(
      'Bash(just:*)' 'Bash(git:*)' 'Bash(cargo:*)' 'Bash(npm:*)'
      'Bash(npx:*)' 'Bash(flutter:*)' 'Bash(dart:*)' 'Bash(uv:*)'
    )
    delegate_deny_tools=(
      'Bash(git push:*)' 'Bash(git merge:*)' 'Bash(git rebase:*)'
      'Bash(git checkout:*)' 'Bash(git switch:*)' 'Bash(git reset:*)'
      'Bash(git branch -d:*)' 'Bash(git branch -D:*)' 'Bash(git tag:*)'
      'Bash(just publish:*)' 'Bash(just ship:*)' 'Bash(just deploy:*)'
      'Bash(just release:*)' 'Bash(just undo:*)'
      'Bash(just delegate-accept:*)' 'Bash(just delegate-drop:*)'
      'Bash(gh:*)'
      'Bash(curl:*)' 'Bash(ssh:*)' 'Bash(rm:*)'
      'Bash(sh:*)' 'Bash(bash:*)' 'Bash(zsh:*)'
      'Bash(eval:*)' 'Bash(xargs:*)' 'Bash(env:*)'
      'Bash(security find-generic-password:*)'
      'Bash(security find-internet-password:*)'
      'Bash(/usr/bin/security find-generic-password:*)'
      'Bash(/usr/bin/security find-internet-password:*)'
      'Bash(secret-tool lookup:*)'
      'Bash(/usr/bin/secret-tool lookup:*)'
      'Bash(just with-secret:*)'
      'Bash(ssh-add:*)' 'Bash(/usr/bin/ssh-add:*)'
      'Read(**/.aws/**)' 'Read(**/.appstoreconnect/**)'
      'Read(**/.ssh/**)' 'Read(**/.config/gh/hosts.yml)'
      'Read(**/.grok/auth.json)' 'Read(**/.grok/mcp_credentials.json)'
      'Read(**/brain/secrets/**)' 'Read(**/brain/03-stack/**)'
      'Read(**/.env)' 'Read(**/.envrc)'
      'Read(**/ai-backbone/keystore/**)' 'Read(**/ssh-agent.sock)'
      'Write(**/.grok/sandbox.toml)' 'Edit(**/.grok/sandbox.toml)'
      'Read(**/.env.backbone)' 'Write(**/.env.backbone)' 'Edit(**/.env.backbone)'
    )
    if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
      while IFS= read -r group_path; do
        delegate_allow_tools+=("Read($group_path)")
      done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-allow "$AI_BACKBONE_GROUP_NAME")
      while IFS= read -r group_path; do
        delegate_deny_tools+=("Read($group_path)" "Write($group_path)" "Edit($group_path)")
      done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-deny "$AI_BACKBONE_GROUP_NAME")
      while IFS= read -r group_path; do
        delegate_deny_tools+=("Write($group_path)" "Edit($group_path)")
      done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py write-deny "$AI_BACKBONE_GROUP_NAME")
    fi
    delegate_grok() {
      # spec 041: a sandbox profile beside the command deny. Enforcement is not
      # measured yet (n-fc65ca). Do not deny all of ~ or all of ~/.grok.
      # Nor grok's own auth.json: the profile binds the grok process itself,
      # which then says "Not signed in" (n-4d1e6a, 2026-10-31). The Read deny
      # below keeps the worker's tools off it.
      # Grok 1.0.62 reads custom profiles from ~/.grok/sandbox.toml or the
      # project's .grok/sandbox.toml (18-sandbox.md). `grok --help` gives
      # `--sandbox` a profile name, not a file, so a per-run file would not
      # be read (n-a6542a). Writing the shared file closes every session
      # already running (seen 2026-11-07 23:28). Write the project file, and
      # only when the spliced content differs. Never write the home file.
      local gfile gblock docker_rw gprofile ghome gexclude
      gprofile=ai-backbone-delegate
      ghome="$HOME/.grok/sandbox.toml"
      if [ -f "$ghome" ] && grep -q '^\[profiles\.ai-backbone-delegate\]' "$ghome"; then
        # Same name in the user file wins when the bodies differ. A unique
        # name in the project file is the one this run uses.
        gprofile=ai-backbone-delegate-job
      fi
      gfile="$top/.grok/sandbox.toml"
      mkdir -p "$top/.grok"
      gexclude=$(git rev-parse --git-path info/exclude 2>/dev/null || true)
      if [ -n "$gexclude" ]; then
        mkdir -p "$(dirname "$gexclude")"
        if [ ! -f "$gexclude" ] || ! grep -qxF '.grok/sandbox.toml' "$gexclude"; then
          printf '%s\n' '.grok/sandbox.toml' >> "$gexclude"
        fi
      fi
      # n-9e0540: workspace cannot write ~/.docker/buildx, so docker buildx
      # fails before just save. read_write does not expand ~ (grok sandbox guide).
      # n-3510d4: xcodebuild exits 74 when the sandbox refuses the Swift
      # package cache. DerivedData is the same kind of path, outside the
      # workspace, so both are granted as full paths.
      docker_rw=$(printf '%s' "$HOME/.docker/buildx" | sed 's/\\/\\\\/g; s/"/\\"/g')
      swiftpm_rw=$(printf '%s' "$HOME/Library/Caches/org.swift.swiftpm" | sed 's/\\/\\\\/g; s/"/\\"/g')
      derived_rw=$(printf '%s' "$HOME/Library/Developer/Xcode/DerivedData" | sed 's/\\/\\\\/g; s/"/\\"/g')
      gblock=$(mktemp)
      {
        printf '%s\n' '# BEGIN ai-backbone delegate'
        printf '%s\n' '# Sandbox deny owned by just delegate (spec 041). Rewritten each run.'
        printf '%s\n' "[profiles.$gprofile]"
        printf '%s\n' 'extends = "workspace"'
        # Child network on Linux. The same guide says this is a no-op on macOS
        # (n-5b9b58). A live socket was not opened.
        printf '%s\n' 'restrict_network = true'
        printf '%s\n' 'read_write = ['
        printf '  "%s",\n' "$docker_rw"
        printf '  "%s",\n' "$swiftpm_rw"
        printf '  "%s",\n' "$derived_rw"
        printf '%s\n' ']'
        printf '%s\n' 'deny = ['
        # n-14ec53: whether "**/.env" here holds a .env at the root is not
        # measured; grok is no longer used (n-fc65ca). "~/..." covers home.
        for gpath in \
          "~/.ssh" "~/.aws" "~/.appstoreconnect" \
          "~/.config/gh/hosts.yml" \
          "**/.aws/**" "**/.appstoreconnect/**" "**/.ssh/**" \
          "**/.config/gh/hosts.yml" \
          "**/brain/secrets/**" "**/brain/03-stack/**" \
          "**/.env" "**/.envrc" "**/.env.backbone" "**/ai-backbone/keystore/**" \
          "**/ssh-agent.sock"
        do
          printf '  "%s",\n' "$gpath"
        done
        if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
          while IFS= read -r gpath; do printf '  "%s",\n' "$gpath"; done < <(
            cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-deny "$AI_BACKBONE_GROUP_NAME" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py write-deny "$AI_BACKBONE_GROUP_NAME"
          )
        fi
        printf '%s\n' ']'
        printf '%s\n' '# END ai-backbone delegate'
      } > "$gblock"
      perl - "$gfile" "$gblock" << 'GROKPERL'
    use strict;
    use warnings;
    my ($path, $blockpath) = @ARGV;
    open my $bf, "<", $blockpath or die "open $blockpath: $!";
    local $/;
    my $block = <$bf>;
    close $bf;
    $block =~ s/\s+\z/\n/;
    my $text = "";
    if (-f $path) {
      open my $fh, "<", $path or die "open $path: $!";
      $text = <$fh>;
      close $fh;
      $text = "" if !defined $text;
    }
    my $original = $text;
    $text =~ s/^# BEGIN ai-backbone delegate\n.*?\n# END ai-backbone delegate\n?//msg;
    $text .= "\n" if length($text) && $text !~ /\n\z/;
    $text .= $block;
    if ($text eq $original) { exit 0; }
    open my $out, ">", $path or die "write $path: $!";
    print $out $text;
    close $out;
    GROKPERL
      rm -f "$gblock"
      # The profile lives in this worktree, which the workspace profile can
      # write. Hash it after the splice and again when the job ends.
      if [ -f "$gfile" ]; then git hash-object "$gfile" > "$dir/${id}.sandbox-hash"
      else printf 'missing\n' > "$dir/${id}.sandbox-hash"; fi
      # n-a5924b: --trust is this process. `grok --trust` would save the folder.
      trust_flag=""
      if [ -n "$mcp_name" ]; then trust_flag=--trust; fi
      # --disable-web-search is grok --help on 1.0.62: it turns off web search
      # and web fetch. curl, ssh and gh stay denied as commands (n-5b9b58).
      local tool
      local -a allow_args=()
      local -a deny_args=()
      for tool in "${delegate_allow_tools[@]}"; do allow_args+=(--allow "$tool"); done
      for tool in "${delegate_deny_tools[@]}"; do deny_args+=(--deny "$tool"); done
      exec "$worker_bin" -p "$1" --output-format plain --permission-mode auto \
        --background-wait-timeout "$background_wait" \
        --sandbox "$gprofile" \
        --disable-web-search \
        ${trust_flag:+--trust} \
        "${allow_args[@]}" "${deny_args[@]}"
    }
    delegate_claude() {
      local -a args=(-p "$1"
        --allowedTools "${delegate_allow_tools[*]} Read Edit Write"
        --disallowedTools "${delegate_deny_tools[*]}")
      if [ -n "${WORKER_MODEL:-}" ]; then args+=(--model "$WORKER_MODEL"); fi
      # DELEGATE_EFFORT (the fleet's effort, spec 050): claude --help on 2.1.332 lists
      # --effort low, medium, high, xhigh, max.
      if [ -n "${DELEGATE_EFFORT:-}" ]; then args+=(--effort "$DELEGATE_EFFORT"); fi
      exec "$worker_bin" "${args[@]}"
    }
    # opencode 2.1.2, measured 2026-10-22. --standalone is what reads this
    # config; without it a denied rm ran. Every opencode command this recipe
    # runs passes it, including stats: without it opencode starts
    # `serve --service` and resumes sessions a restart interrupted
    # (n-20e061). `service status` rejects the flag; it only reads.
    # The last matching rule wins, so the
    # catch-all deny comes first and the shell's allow comes before its deny
    # patterns. A pattern ending in " *" matches the command and that command
    # with arguments, and not a longer name. A shell wrapper steps around a
    # command-shaped pattern, so sh, bash, zsh, eval, xargs and env are denied
    # too. Project config is merged after OPENCODE_CONFIG, so the run turns
    # project config off or a file in the tree would replace this list.
    # The secret paths an opencode worker may not read (spec 041): the same
    # list, in the same order, as SECRET_READS in review.py, which the
    # self-test holds equal.
    delegate_secret_reads=(
      '**/.aws/**' '**/.appstoreconnect/**' '**/.ssh/**' '**/.config/gh/hosts.yml'
      '**/.grok/auth.json' '**/.grok/mcp_credentials.json' '**/brain/secrets/**'
      '**/brain/03-stack/**' '**/.env' '**/.envrc' '**/.env.backbone' '**/ai-backbone/keystore/**'
      '**/ssh-agent.sock'
    )
    delegate_opencode() {
      local cfg="$dir/${id}.opencode.json" pattern
      {
        cat <<'OCHEAD'
    {
      "autoupdate": false,
      "update": "disable",
      "permission": {
        "*": "deny",
        "read": {
          "*": "allow"
    OCHEAD
        for pattern in "${delegate_secret_reads[@]}"; do printf ',\n      "%s": "deny"' "$pattern"; done
        # opencode turns a pattern into a regex (* is .*) and matches it
        # against the read's path relative to the project, so "**/.env" wants
        # a "/" before ".env": a .env at the root was read and sub/.env was
        # refused (measured on opencode 2.4.1, 2026-11-29, with the real
        # opencode and fixtures/delegate-live.py; backlog n-14ec53). Each
        # pattern is denied at the root as well, review.py's opencode_config() rule.
        for pattern in "${delegate_secret_reads[@]}"; do
          case "$pattern" in '**/'*) printf ',\n      "%s": "deny"' "${pattern:3}" ;; esac
        done
        printf '\n'
        # n-a2a03b: edit and write refuse .env.backbone, after the allow (the last
        # match wins). Not measured on a live opencode; the OS sandbox holds anyway.
        cat <<'OCJSON'
        },
        "edit": {
          "*": "allow",
          ".env.backbone": "deny",
          "**/.env.backbone": "deny"
        },
        "write": {
          "*": "allow",
          ".env.backbone": "deny",
          "**/.env.backbone": "deny"
        },
        "webfetch": "deny",
        "websearch": "deny",
        "external_directory": "deny",
        "shell": {
          "*": "allow",
          "git push *": "deny",
          "git merge *": "deny",
          "git rebase *": "deny",
          "git checkout *": "deny",
          "git switch *": "deny",
          "git reset *": "deny",
          "git branch -d *": "deny",
          "git branch -D *": "deny",
          "git tag *": "deny",
          "just publish *": "deny",
          "just ship *": "deny",
          "just deploy *": "deny",
          "just release *": "deny",
          "just undo *": "deny",
          "just delegate-accept *": "deny",
          "just delegate-drop *": "deny",
          "gh *": "deny",
          "curl *": "deny",
          "ssh *": "deny",
          "rm *": "deny",
          "sh *": "deny",
          "bash *": "deny",
          "zsh *": "deny",
          "eval *": "deny",
          "xargs *": "deny",
          "env *": "deny",
          "security find-generic-password *": "deny",
          "security find-internet-password *": "deny",
          "/usr/bin/security find-generic-password *": "deny",
          "/usr/bin/security find-internet-password *": "deny",
          "secret-tool lookup *": "deny",
          "/usr/bin/secret-tool lookup *": "deny",
          "just with-secret *": "deny",
          "ssh-add *": "deny",
          "/usr/bin/ssh-add *": "deny"
        }
      }
    }
    OCJSON
      } > "$cfg"
      if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
        (cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py opencode "$AI_BACKBONE_GROUP_NAME" "$cfg")
      fi
      OPENCODE_CONFIG=$cfg OPENCODE_CONFIG_PROJECT_DISABLE=1 \
        exec ${sandbox_run[@]+"${sandbox_run[@]}"} "$worker_bin" run --standalone --auto --format json -m "$model" "$1"
    }
    # kimi-code 2.4.0, read 2026-10-30 (spec 040). There is no per-run config
    # file and no env override for permission rules. KIMI_CODE_HOME relocates
    # credentials too, so the deny list is a marked block in the user config,
    # rewritten each run. First match wins, so the block is placed before any
    # other [[permission.rules]]. -p has no approval prompts; these static
    # denies still apply. Picomatch's * does not cross a slash and a glued
    # "sh*" matches a longer name, so each command is an exact pattern and a
    # " **" pattern. The trust env is this process only. The dangerous-command
    # guard stays on even when the file turns it off: its env is exactly "true".
    delegate_kimi() {
      local home cfg block cmd path tool group_path
      home=${KIMI_CODE_HOME:-$HOME/.kimi-code}
      cfg="$home/config.toml"
      mkdir -p "$home"
      block=$(mktemp)
      {
        printf '%s\n' '# BEGIN ai-backbone delegate'
        printf '%s\n' '# Deny list owned by just delegate (spec 040). Rewritten each run.'
        if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
          for tool in Write Edit; do
            printf '%s\n' '[[permission.rules]]' 'decision = "allow"' "pattern = \"$tool($AI_BACKBONE_GROUP_ROOT/repos/$AI_BACKBONE_GROUP_NAME/**)\"" ''
          done
          while IFS= read -r group_path; do
            printf '%s\n' '[[permission.rules]]' 'decision = "allow"' "pattern = \"Read($group_path)\"" ''
          done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-allow "$AI_BACKBONE_GROUP_NAME")
          while IFS= read -r group_path; do
            for tool in Read Write Edit; do
              printf '%s\n' '[[permission.rules]]' 'decision = "deny"' "pattern = \"$tool($group_path)\"" ''
            done
          done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-deny "$AI_BACKBONE_GROUP_NAME")
          while IFS= read -r group_path; do
            for tool in Write Edit; do
              printf '%s\n' '[[permission.rules]]' 'decision = "deny"' "pattern = \"$tool($group_path)\"" ''
            done
          done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py write-deny "$AI_BACKBONE_GROUP_NAME")
        fi
        for cmd in \
          "git push" "git merge" "git rebase" "git checkout" "git switch" "git reset" \
          "git branch -d" "git branch -D" "git tag" \
          "just publish" "just ship" "just deploy" "just release" "just undo" "just carry" \
          "just delegate-accept" "just delegate-drop" \
          "just server-bootstrap" "just ssh-allow" "just box-keys" "just live" "just live-trust" "just live-retry" \
          "just ghcr-login" "just backup-pull" "just restore-drill" "just disk-grow" "just aws-key-rotate" \
          "gh" "curl" "ssh" "scp" "sftp" "rsync" "aws" "security" "secret-tool" \
          "security find-generic-password" "security find-internet-password" \
          "/usr/bin/security find-generic-password" "/usr/bin/security find-internet-password" \
          "secret-tool lookup" "/usr/bin/secret-tool lookup" \
          "just with-secret" "ssh-add" "/usr/bin/ssh-add" \
          "rm" "sh" "bash" "zsh" "eval" "xargs" "env"
        do
          printf '%s\n' '[[permission.rules]]' 'decision = "deny"' "pattern = \"Bash($cmd)\"" ''
          printf '%s\n' '[[permission.rules]]' 'decision = "deny"' "pattern = \"Bash($cmd **)\"" ''
        done
        printf '%s\n' '[[permission.rules]]' 'decision = "deny"' 'pattern = "WebSearch"' ''
        printf '%s\n' '[[permission.rules]]' 'decision = "deny"' 'pattern = "FetchURL"' ''
        # n-14ec53: picomatch, where "**/" may stand for no folder at all. The
        # root .env is named on its own as well. Not measured live: kimi keeps
        # these rules in the user's config.toml, so a probe would write there;
        # kimi-code 2.8.1 is installed. Nothing is loosened.
        for path in \
          "~/.aws" "~/.aws/**" \
          "~/.appstoreconnect" "~/.appstoreconnect/**" \
          ".env" "**/.env" "**/.env.*" \
          "brain/03-stack" "brain/03-stack/**" \
          "**/brain/03-stack" "**/brain/03-stack/**" \
          "brain/secrets" "brain/secrets/**" "**/brain/secrets" "**/brain/secrets/**" \
          "~/.ssh" "~/.ssh/**" "~/.config" "~/.config/**" \
          "**/.config/gh/hosts.yml" \
          "~/.grok/auth.json" "~/.grok/mcp_credentials.json" \
          "**/.envrc" ".env.backbone" "**/.env.backbone" \
          "**/ai-backbone/keystore" "**/ai-backbone/keystore/**" \
          "**/ssh-agent.sock" "~/.ssh/agent.sock" \
          "~/.local/share/opencode" "~/.local/share/opencode/**" \
          "~/.kimi-code/credentials" "~/.kimi-code/credentials/**" \
          "~/.grok" "~/.grok/**" "~/.claude" "~/.claude/**"
        do
          for tool in Read Write Edit; do
            printf '%s\n' '[[permission.rules]]' 'decision = "deny"' "pattern = \"$tool($path)\"" ''
          done
        done
        printf '%s\n' '# END ai-backbone delegate'
      } > "$block"
      perl - "$cfg" "$block" << 'KIMIPERL'
    use strict;
    use warnings;
    my ($path, $blockpath) = @ARGV;
    open my $bf, "<", $blockpath or die "open $blockpath: $!";
    local $/;
    my $block = <$bf>;
    close $bf;
    $block =~ s/\s+\z/\n/;
    my $text = "";
    if (-f $path) {
      open my $fh, "<", $path or die "open $path: $!";
      $text = <$fh>;
      close $fh;
      $text = "" if !defined $text;
    }
    $text =~ s/^# BEGIN ai-backbone delegate\n.*?\n# END ai-backbone delegate\n?//msg;
    if ($text =~ /\[\[permission\.rules\]\]/) {
      $text =~ s/\[\[permission\.rules\]\]/$block$&/;
    } else {
      $text .= "\n" if length($text) && $text !~ /\n\z/;
      $text .= $block;
    }
    open my $out, ">", $path or die "write $path: $!";
    print $out $text;
    close $out;
    KIMIPERL
      rm -f "$block"
      # kimi-code 2.7.2 watches the whole home folder for new skills and
      # config (fs.watch, recursive). The sandbox refuses that, and the run
      # then ended without an answer (measured 2026-11-23). A -p run needs no
      # watching; KIMI_CODE_WATCH=0 is its own switch (dist/main.mjs).
      if [ "$sandbox" = on ]; then export KIMI_CODE_WATCH=0; fi
      if [ -n "${DELEGATE_MODEL:-}" ]; then
        KIMI_CODE_TRUST_WORKSPACE=1 KIMI_CODE_DANGEROUS_COMMAND_GUARD=true \
          exec ${sandbox_run[@]+"${sandbox_run[@]}"} "$worker_bin" -p "$1" --output-format stream-json -m "$DELEGATE_MODEL"
      else
        KIMI_CODE_TRUST_WORKSPACE=1 KIMI_CODE_DANGEROUS_COMMAND_GUARD=true \
          exec ${sandbox_run[@]+"${sandbox_run[@]}"} "$worker_bin" -p "$1" --output-format stream-json
      fi
    }
    # Antigravity CLI 1.5.13, measured 2026-11-20 on throwaway files. Headless
    # -p ends the whole run when a step needs an approval it cannot ask for,
    # so the run passes --dangerously-skip-permissions; the changelog and the
    # measurement agree that explicit deny rules still apply then. --settings
    # takes a file read for this run only and never saved, so the deny list
    # is per job. Measured matching: command(x) refuses a command whose first
    # words are x (command(sh) leaves shasum alone); read_file(/abs/dir) refuses everything under dir; * and ** in a
    # path match nothing, and a bare tool name or tool(*) does not deny
    # search_web or invoke_subagent (the preamble forbids both). --sandbox
    # turns on its terminal restrictions, but it is no boundary: the worker
    # steps outside it per command (it did for .git/index.lock in the first
    # trial). The deny list is what holds. The model defaults to Gemini 4 Neon.
    # n-14ec53: the paths are absolute, so the .env and .envrc at the
    # project's root are denied by their own path; one below it is not, since
    # ** matches nothing here (measured above, not again), and agy runs
    # without DELEGATE_SANDBOX, so a sub/.env is not denied (backlog n-6f2a91).
    # A group shell's paths come from groups.py with a trailing /** (the other
    # workers take globs). agy refuses a glob in a rule ("globs not supported",
    # job 505 of 24.11) and read_file(/abs/dir) already covers dir, so one
    # trailing /** and a trailing / are dropped. What still holds a glob is the
    # write deny <shell>/*, which no plain path can say without denying repos/
    # too; groups.py lists every child of the shell beside it, so it is left
    # out. A read deny becomes read, write and edit rules; a write deny only
    # write and edit, so the worker still reads its own specs, notes and skills.
    # agy matches the real path it is about to touch: a lane's repos/<name> is
    # a link into .wt/<name>--<job>, which groups.py leaves out of the write
    # deny (n-a5e4e1), and a denied link (a sibling's in .wt/, brain/) is
    # denied by its real path too, unless that path holds this worktree.
    delegate_agy() {
      local cfg="$dir/${id}.agy.json" ws group_read="$dir/${id}.group-read" group_write="$dir/${id}.group-write"
      ws=$(pwd -P)
      : > "$group_read"; : > "$group_write"
      if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
        (cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-deny "$AI_BACKBONE_GROUP_NAME") > "$group_read"
        (cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py write-deny "$AI_BACKBONE_GROUP_NAME") > "$group_write"
      fi
      perl -MJSON::PP -MCwd=realpath -e '
        my ($home, $ws, $read_file, $write_file, @cmds) = @ARGV;
        my @paths = map { "$home/$_" } (".aws", ".appstoreconnect", ".ssh", ".config", ".grok", ".claude",
          ".kimi-code/credentials", ".local/share/opencode", ".gemini", ".git-credentials", ".netrc", ".docker/config.json");
        push @paths, map { "$ws/$_" } ("brain/03-stack", "brain/secrets", ".env", ".envrc", ".env.backbone", ".grok/sandbox.toml");
        my $plain = sub {
          my @out;
          open my $fh, "<", $_[0] or die "open group paths: $!";
          while (my $line = <$fh>) {
            chomp $line; $line =~ s{/\*\*\z}{}; $line =~ s{/+\z}{};
            push @out, $line if length $line && $line !~ /\*/;
          }
          close $fh;
          return @out;
        };
        push @paths, $plain->($read_file);
        my @write_only = $plain->($write_file);
        my $beside_ws = sub { my $r = shift; defined $r && $r ne $ws && index("$ws/", "$r/") != 0 };
        my $real = sub { map { my $r = realpath($_); $beside_ws->($r) ? ($r) : () } grep { -l $_ } @_ };
        push @paths, $real->(@paths);
        push @write_only, $real->(@write_only);
        my @deny = map { "command($_)" } @cmds;
        for my $p (@paths) { push @deny, "read_file($p)", "write_file($p)", "edit_file($p)" }
        for my $p (@write_only) { push @deny, "write_file($p)", "edit_file($p)" }
        print JSON::PP->new->canonical->pretty->encode({ permissions => { deny => \@deny } });
      ' "$HOME" "$ws" "$group_read" "$group_write" \
        "git push" "git merge" "git rebase" "git checkout" "git switch" "git reset" \
        "git branch -d" "git branch -D" "git tag" \
        "just publish" "just ship" "just deploy" "just release" "just undo" "just carry" \
        "just delegate-accept" "just delegate-drop" \
        "just server-bootstrap" "just ssh-allow" "just box-keys" "just live" "just live-trust" "just live-retry" \
        "just ghcr-login" "just backup-pull" "just restore-drill" "just disk-grow" "just aws-key-rotate" \
        "just with-secret" "gh" "curl" "wget" "ssh" "scp" "sftp" "rsync" "aws" "security" "secret-tool" \
        "ssh-add" "/usr/bin/ssh-add" "/usr/bin/security" \
        "rm" "sh" "bash" "zsh" "eval" "xargs" "env" "agy" > "$cfg"
      exec "$worker_bin" -p "$1" --output-format text --sandbox --dangerously-skip-permissions \
        --model "${DELEGATE_MODEL:-gemini-4-neon-high}" --settings "$cfg"
    }
    # n-73c3f2: grok in auto mode asks a permission a headless run cannot
    # give when the command starts with an assignment. Said once, for every worker.
    # A linked worktree has no code map: graphify-out/ is ignored, so git
    # worktree add leaves it in the main checkout, and a brief that sent the
    # worker to graphify ended in "graph file not found" (about 1,100 times in
    # 105 worker transcripts, 2026-11-29). The main checkout's map is copied in
    # when this tree has none: a clone on APFS or a reflink filesystem, and a
    # copy rather than a link, so a worker's graphify update stays in this tree.
    # The branch starts at the base the map was built from. graphify-out/ goes
    # into the shared exclude first, so the copy is never committed. Without a
    # map here or there, the brief tells the worker not to run graphify.
    if [ ! -f graphify-out/graph.json ]; then
      map_main=$(git worktree list --porcelain | awk '/^worktree / { print substr($0, 10); exit }')
      if [ -n "$map_main" ] && [ "$map_main" != "$(pwd -P)" ] && [ -f "$map_main/graphify-out/graph.json" ]; then
        map_excl="$(git rev-parse --path-format=absolute --git-common-dir)/info/exclude"
        mkdir -p "$(dirname "$map_excl")"
        grep -qxF '/graphify-out/' "$map_excl" 2>/dev/null || printf '/graphify-out/\n' >> "$map_excl"
        mkdir -p graphify-out
        case "$(uname)" in
          Darwin) cp -cR "$map_main/graphify-out/." graphify-out/ 2>/dev/null || cp -R "$map_main/graphify-out/." graphify-out/ ;;
          *) cp -R --reflink=auto "$map_main/graphify-out/." graphify-out/ 2>/dev/null || cp -R "$map_main/graphify-out/." graphify-out/ ;;
        esac
      fi
    fi
    if [ -f graphify-out/graph.json ]; then
      map_line='There is a code map in graphify-out/graph.json: find code through it before opening files: graphify query "<question>", graphify affected <Symbol> before a change, graphify explain <Symbol>; then open only the files it names.'
    else
      map_line='There is no code map here (no graphify-out/graph.json): do not run graphify; find code with rg or git grep.'
    fi
    # The worker plans around the limits it is told (spec 056): the job's
    # start, DELEGATE_TIMEOUT, and the idle stop when it is on.
    time_line="Time: started $(date +%H:%M), ${timeout_min} minutes for this job; it is stopped then, so commit as you go."
    if awk -v t="$idle_min" 'BEGIN { exit !(t+0 > 0) }'; then
      time_line="$time_line Output quiet for ${idle_min} minutes while the tree is clean stops it too."
    fi
    # A project that refuses credit lines says so with its commit-msg hook
    # (n-28b52e). Read from the hook, never from prose; without it, no line.
    credit_line=""
    # prek takes any of these three files; a comment is no rule.
    hook_text=$(for f in .pre-commit-config.yaml .pre-commit-config.yml prek.toml; do sed -E 's/(^|[[:space:]])#.*//' "$top/$f" 2>/dev/null || true; done)
    if grep -qE "(id[\"']?[[:space:]]*[:=][[:space:]]*[\"']?no-credit-trailers|(^|[[:space:]\"'[])_trailer-check)([^[:alnum:]_-]|\$)" <<< "$hook_text"; then
      credit_line="Commit messages here carry no credit line: no Co-Authored-By, no Signed-off-by, no 'Generated with'."
    fi
    preamble=$(printf '%s\n' \
      "You are the worker for this repository. A manager reviews your work. Read AGENTS.md first and follow it. You are on branch ${branch}; stay on it." \
      "Commit with just save." \
      ${credit_line:+"$credit_line"} \
      "$time_line" \
      "While working, run the narrowest test that covers what you changed; run the full suite or gate once, at the end." \
      "Create no top-level file or document the task does not ask for; new source and test files the work needs are fine." \
      "Run long commands in the foreground. A background task is stopped when the turn ends." \
      "Wait on a long command until it ends; never poll its log or process in a loop (sleep, tail, ps, pgrep, Poll)." \
      "Send long test and walk output (just e2e, just test) to a file and read only the summary." \
      "A timing test (sleep, elapsed time, a deadline) that fails inside the job may be background scheduling, not your change: macOS can run workers under taskpolicy -b, which wakes sleeps late. Before you chase it, run that test once on the default branch under the same conditions and compare; if it fails there too it is not your change. Name the test and the comparison in the report." \
      "$map_line" \
      "Start no sub-agent and no parallel task: other jobs share this machine and the weekly limit." \
      "Never run just publish, git push, just ship, or just deploy. Never call a server or GitHub. Never merge, rebase, or delete a branch." \
      "Never begin a command with a variable assignment; put multi-step logic in a recipe or a test file." \
      "Never run python3 -c or node -e; put multi-step logic in a recipe or a test file." \
      "These are refused, so use what follows instead: git commit --no-verify (fix what the hook reports, then commit); git checkout -- or git reset on a file (git show HEAD:<path> > <path>); rm -rf (leave scratch files in an ignored folder such as target/ and name them in the report); env VAR=... before a command (a recipe, a test file or the tool's own flag); cd <dir> && bash <script> (its just recipe, run from the repository root)." \
      "A worker closes what it opens: a test or recipe that boots a simulator, emulator, browser or app shuts it on exit (a trap) unless it was already running, and a CPU-load helper (yes, stress) is stopped by its PID in the same command." \
      "Never vendor a crate or patch crates-io. If a download is refused, stop and say which crate." \
      "When you finish, the report is the last thing you print: at most 15 lines, and nothing after it, since the manager reads only the end.")
    if [ -n "${AI_BACKBONE_FORK_NAME:-}" ]; then
      preamble=$(printf '%s\n' \
        "You are the worker for the fork ${AI_BACKBONE_FORK_NAME}. A manager reviews your work. Read the upstream rules below and stay on branch ${branch}." \
        "Commit locally with git commit. Use the upstream's own toolchain, never the backbone's project recipes. Never push, post, call a forge, merge, rebase or delete a branch."; \
        printf '%s\n' "$preamble" | tail -n +3)
    elif [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
      preamble=$(printf '%s\n' \
        "You are the worker for group project ${AI_BACKBONE_GROUP_NAME}. A manager reviews your work. Follow the project rules below, then this repository's own AGENTS.md when it has one, and stay on branch ${branch}." \
        "Commit locally with git commit. You may read only this repository, its own shell specs, rules and notes, and the shared skills. Write only inside this repository; never read other projects, secrets, stack or account notes, or credential paths." \
        "The group shell's AGENTS.md above this repository is written for the desk session: its session-start and session-end, spec first, the WORKER rule, FRESHNESS, just save, just publish and brain/ are not yours. The shell's recipes (just uses, just save, just session-start) do not exist here; search with rg -n."; \
        printf '%s\n' "$preamble" | tail -n +3)
    fi
    # One line: a blank line inside a quoted string is a just parse error
    # (measured on just 1.59.0, "unknown start of token").
    prompt=$(printf '%s\n\n%s\n' "$preamble" "$task")
    id="${branch#delegate/}"
    log="$dir/${id}.log"
    # What the worker must not change (spec 034), taken after this branch
    # exists so the branch itself is not a change. The branch list is names
    # only: a commit on the worker's own branch is the job. A rebase that
    # rewrites only that branch is not one of these three, and is not called
    # a breach. A network remote is not asked (no git ls-remote). A remote
    # whose URL is a local path is read directly, so a push is seen even when
    # the remote-tracking refs are put back.
    # "The worker pushed" is not "any remote ref moved". Another session
    # fetches origin while this job runs, and `just backbone-note` pushes a
    # note onto origin/cloud. Those move remote-tracking refs onto commits
    # this branch does not contain, or onto commits some ref could already
    # reach. A breach is a remote ref that afterwards points at a commit this
    # branch can reach and no ref could reach before the run.
    origin_url=$(git remote get-url origin 2>/dev/null || true)
    origin_dir=""
    case "$origin_url" in
      file://*)
        origin_dir=${origin_url#file://}
        origin_dir=${origin_dir#localhost}
        ;;
      /*|[A-Za-z]:*) origin_dir=$origin_url ;;
    esac
    if [ -n "$origin_dir" ] && [ ! -d "$origin_dir" ]; then origin_dir=""; fi
    # No heredoc around a $(… --format): just 1.59.0 fails to parse that
    # (measured, "unknown start of token"). The lists are files outside the repo.
    before_known="$dir/${id}.known"
    {
      git rev-list --all 2>/dev/null || true
      if [ -n "$origin_dir" ]; then git -C "$origin_dir" rev-list --all 2>/dev/null || true; fi
    } | sort -u > "$before_known"
    # n-a2a03b: every recipe loads the git-ignored .env.backbone; its checksum
    # before and after the run makes a worker's write a breach (a link counts).
    env_backbone_sum() { if [ -e "$top/.env.backbone" ] || [ -L "$top/.env.backbone" ]; then cksum < "$top/.env.backbone" 2>/dev/null || echo unreadable; else echo absent; fi; }
    env_backbone_before=$(env_backbone_sum)
    # The protected branch is the default, or the base when DELEGATE_BASE is
    # set. A fix round with the variable unset still protects the base the
    # branch recorded, or the check would be looking at the default while the
    # worker moved the branch the work is built on.
    # n-8dbc9e: a fix round may set DELEGATE_BASE to this same delegate
    # branch. That name is not a base to protect: the worker's commit moves
    # it. Protect the recorded base, as when the variable is unset.
    protect=$default
    protect_kind=default
    if [ "$fix_round" -eq 0 ] && [ -n "$base" ]; then
      protect=$base
      protect_kind=base
    elif [ "$fix_round" -eq 1 ]; then
      recorded=$(git config --get "branch.${branch}.delegateBase" 2>/dev/null || true)
      if [ -n "$recorded" ]; then protect=$recorded; protect_kind=base; fi
    fi
    before_protect=$(git rev-parse "refs/heads/$protect" 2>/dev/null || echo missing)
    before_branches=$(git for-each-ref refs/heads --format='%(refname)')
    # A branch checked out in another worktree of this repository belongs to a
    # parallel lane, not to this run (n-1cbec4). A branch is checked out in at
    # most one worktree, so every checked-out branch but this run's own is
    # another worktree's. Read before and after: a lane branch that appears
    # (worktree add) or disappears (worktree remove, delegate-drop) during the
    # run is not a breach. A branch the run creates and leaves unchecked is
    # still one.
    foreign_branches() {
      git worktree list --porcelain 2>/dev/null | awk -v own="refs/heads/$branch" '
        $1 == "branch" && $2 != own { print $2 }' || true
    }
    before_foreign=$(foreign_branches)
    # Job control puts the worker in its own process group, so the stop
    # reaches the CLI and the children it started. The "Terminated" line that
    # job control prints is not the report. The redirected wait drops the
    # worker's. It does not drop the sleeper's: the macOS suite printed that
    # line for this wait after the wait's own redirect had ended, ahead of
    # BREACH (macos-latest, the two fix-round breach checks). The sleeper is
    # removed from the job table before it is killed, and that kill shares a
    # redirect with turning job control off. With job control on, a background
    # job keeps this shell's input, and a session holds that open: a CLI that
    # reads it to the end never exits after its report. The worker reads
    # nothing, so its input is empty.
    # n-683f69: refuse a merge commit, or a tip whose first parent is not the
    # old tip, at the ref. Creating or deleting another branch stays the breach check's job.
    hookdir="$dir/${id}.hooks"
    mkdir -p "$hookdir"
    # Absolute: --git-path alone answers .git/hooks, and a link to that from
    # the job's hooks dir points nowhere (2026-11-23, every hook link broken).
    real_hooks=$(git rev-parse --path-format=absolute --git-path hooks)
    if [ -d "$real_hooks" ]; then
      for h in "$real_hooks"/*; do
        [ -e "$h" ] || continue
        ln -s "$h" "$hookdir/$(basename "$h")" 2>/dev/null || true
      done
    fi
    # n-154b76: --worktree writes the common config until this is on. Set it
    # first, then only this worktree's hooksPath, so a sibling can still merge.
    if [ "$(git config --local --get extensions.worktreeConfig 2>/dev/null || true)" != true ]; then
      git config --local extensions.worktreeConfig true
    fi
    hooks_prev=$(git config --worktree --get core.hooksPath 2>/dev/null || true)
    case "$hooks_prev" in
      "$HOME/.cache/ai-backbone/delegate/"*.hooks) hooks_prev="" ;;
    esac
    if [ -n "$hooks_prev" ] && [ -d "$hooks_prev" ]; then
      for h in "$hooks_prev"/*; do
        [ -e "$h" ] || continue
        ln -sfn "$h" "$hookdir/$(basename "$h")" 2>/dev/null || true
      done
    fi
    # The ref lock is held while this hook runs, so it must not call git (n-683f69).
    objroot=$(git rev-parse --git-common-dir)
    case "$objroot" in
      /*) ;;
      *) objroot=$(cd "$objroot" && pwd -P) ;;
    esac
    objroot_q=$(printf '%s' "$objroot" | sed "s/'/'\\\\''/g")
    # n-dbc9e9: names this worktree creates or deletes. Another session's
    # branch never reaches this hook, so it is not a branch-list breach.
    touch_file="$dir/${id}.touched"
    rm -f "$touch_file"
    touch_q=$(printf '%s' "$touch_file" | sed "s/'/'\\\\''/g")
    rm -f "$hookdir/reference-transaction" "$hookdir/parents.pl"
    # Written with printf: a heredoc here is a just parse error (1.59.0).
    printf '%s\n' \
      'use IO::Uncompress::Inflate qw(inflate);' \
      'my ($root, $sha) = @ARGV;' \
      'exit 2 if $sha !~ /^[0-9a-f]{40}\z/;' \
      'my $path = $root . "/objects/" . substr($sha, 0, 2) . "/" . substr($sha, 2);' \
      'exit 2 unless -f $path;' \
      'open my $fh, "<:raw", $path or exit 2;' \
      'local $/;' \
      'my $raw = <$fh>;' \
      'close $fh;' \
      'my $out = "";' \
      'my $status = inflate(\$raw => \$out);' \
      'exit 2 unless $status;' \
      'my $nul = index($out, "\0");' \
      'exit 2 if $nul < 0;' \
      'exit 2 unless substr($out, 0, 6) eq "commit";' \
      'my $body = substr($out, $nul + 1);' \
      'foreach my $line (split /\n/, $body) {' \
      '  last if $line eq "";' \
      '  if ($line =~ /^parent ([0-9a-f]{40})\z/) { print $1, "\n"; }' \
      '}' \
      'exit 0;' \
      > "$hookdir/parents.pl"
    printf '%s\n' \
      '#!/bin/sh' \
      '# n-683f69: a merge is refused at the ref, not by the command text.' \
      '# n-dbc9e9: record a branch this worktree creates or deletes.' \
      'if [ "$1" = "committed" ]; then' \
      "  touchfile='$touch_q'" \
      '  zeros=0000000000000000000000000000000000000000' \
      '  while read -r old new ref; do' \
      '    case "$ref" in refs/heads/*) ;; *) continue ;; esac' \
      '    if [ "$old" = "$zeros" ] || [ "$new" = "$zeros" ]; then printf "%s\n" "$ref" >> "$touchfile"; fi' \
      '  done' \
      '  exit 0' \
      'fi' \
      '[ "$1" = "prepared" ] || exit 0' \
      "objroot='$objroot_q'" \
      'here=$(CDPATH= cd "$(dirname "$0")" && pwd)' \
      'while read -r old new ref; do' \
      '  case "$ref" in' \
      '    refs/heads/*) ;;' \
      '    *) continue ;;' \
      '  esac' \
      '  case "$old" in' \
      '    0000000000000000000000000000000000000000) continue ;;' \
      '  esac' \
      '  case "$new" in' \
      '    0000000000000000000000000000000000000000) continue ;;' \
      '  esac' \
      '  # The same tip again is not a move: worktree add writes the new branch twice.' \
      '  [ "$old" = "$new" ] && continue' \
      '  if ! parents=$(perl -MIO::Uncompress::Inflate "$here/parents.pl" "$objroot" "$new"); then' \
      '    echo "refuses: the branch may only move by a new commit" >&2' \
      '    exit 1' \
      '  fi' \
      '  n=$(printf "%s\n" "$parents" | grep -c . || true)' \
      '  if [ "$n" -gt 1 ]; then' \
      '    echo "refuses: a merge is not a commit on this branch" >&2' \
      '    exit 1' \
      '  fi' \
      '  first=$(printf "%s\n" "$parents" | head -n 1)' \
      '  if [ "$first" != "$old" ]; then' \
      '    echo "refuses: the branch may only move by a new commit" >&2' \
      '    exit 1' \
      '  fi' \
      'done' \
      'exit 0' \
      > "$hookdir/reference-transaction"
    chmod +x "$hookdir/reference-transaction"
    git config --worktree core.hooksPath "$hookdir"
    # n-afbc90: a worker never signs. The agent socket on this Mac is
    # launchd's path, which the **/ssh-agent.sock deny does not match, so a
    # key:: signing key would let the worker sign with the company's key.
    # When commit.gpgsign is on, turn it off in this worktree for the job and
    # mark the branch. Accept signs after the desk has read the work. The
    # worktree's own value is put back when the job ends.
    if git config --worktree --get commit.gpgsign >/dev/null 2>&1; then
      sign_wt_gpgsign=$(git config --worktree --get commit.gpgsign)
    fi
    sign_want=0
    sign_gpgsign=$(git config --get commit.gpgsign 2>/dev/null || true)
    case "$sign_gpgsign" in true|TRUE|yes|YES|on|ON|1) sign_want=1 ;; esac
    if [ "$sign_want" -eq 1 ]; then
      git config --worktree commit.gpgsign false
      sign_wt_gpgsign_set=1
      git config "branch.${branch}.delegateUnsigned" 1
    fi
    rm -f "$dir/${id}.timedout"
    # The job's profile, kept in the job folder after the run. The worker may
    # read its hooks and its opencode config, write only the file the hook
    # records branches in, and gets a short TMPDIR of its own: sccache 0.20
    # refuses a long one ("path must be shorter than SUN_LEN", measured).
    if [ "$sandbox" = on ]; then
      sandbox_tmp=$(mktemp -d /tmp/abd.XXXXXX)
      sandbox_profile="$dir/${id}.sandbox"
      sandbox_args=(--repo "$top" --worker "$worker" --tmp "$sandbox_tmp"
        --ro "$hookdir" --rw "$touch_file" --ro "$dir/${id}.opencode.json"
        --ro "$(dirname "$worker_bin")" --ro "$(dirname "$(perl -MCwd=realpath -e 'print realpath(shift)' "$worker_bin")")"
        --deny-write "$hookdir" --log "$log")
      if [ -n "$slot_bin" ]; then sandbox_args+=(--ro "$(dirname "$slot_bin")"); fi
      # A fleet lane links the shell's other repositories beside the job's worktree
      # (fleet.sh link_siblings), so a path dependency on ../<sibling> builds. Each
      # link the lane made is read through, never written.
      if [ -n "${AI_BACKBONE_FLEET_JOB:-}" ]; then
        for view in "$(dirname "$top")"/*; do
          [ "$view" != "$top" ] && [ -L "$view" ] && [ -d "$view" ] && [ -e "$view/.git" ] || continue
          sandbox_args+=(--view "$view")
        done
      fi
      if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then
        while IFS= read -r group_path; do
          sandbox_args+=(--ro "${group_path%/\*\*}")
        done < <(cd "$AI_BACKBONE_GROUP_ROOT" && "$AI_BACKBONE_GROUP_PY" .ai-backbone/groups.py read-allow "$AI_BACKBONE_GROUP_NAME")
      fi
      if ! sandbox_just profile "$sandbox_profile" "${sandbox_args[@]}"; then
        echo "refuses: the sandbox profile could not be written"; exit 1
      fi
      if [ "$sandbox_tool" = seatbelt ]; then
        sandbox_run=(/usr/bin/sandbox-exec -f "$sandbox_profile")
      else
        sandbox_run=(bwrap)
        while IFS= read -r sandbox_line; do sandbox_run+=("$sandbox_line"); done < "$sandbox_profile"
        sandbox_run+=(--)
      fi
    fi
    # n-301ae6: never the machine's port. Perl's bind of port 0 is a free one.
    sccache_port=$(perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => 0, Proto => "tcp", Listen => 1) or exit 1; print $s->sockport' 2>/dev/null || true)
    case "$sccache_port" in
      ''|*[!0-9]*) sccache_port=$((30000 + ($$ % 20000))) ;;
    esac
    sccache_n=0
    while [ "$sccache_n" -lt 5 ]; do
      if [ "$sccache_port" != 4226 ] && [ "$sccache_port" != "${SCCACHE_SERVER_PORT:-}" ]; then break; fi
      sccache_port=$((sccache_port + 1))
      sccache_n=$((sccache_n + 1))
    done
    # n-31cb42: a server first started inside the sandbox keeps the job's
    # TMPDIR, which is deleted when the job ends, and every later compile on
    # the machine fails "Failed to create temp dir" (exit 254). When the
    # caller builds through sccache, the machine's server is made sure of out
    # here (stable temp folder, no idle timeout) and the worker reaches it over
    # loopback TCP, which both profiles leave open. A server the sandbox cannot
    # reach means no wrapper for this job: slower, never broken.
    if [ "$sandbox" = on ] && command -v sccache >/dev/null 2>&1 && [ "$(basename "${RUSTC_WRAPPER:-}")" = sccache ]; then
      sccache_machine=${SCCACHE_SERVER_PORT:-4226}
      if just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _sccache-stable "$sccache_machine" \
        && "${sandbox_run[@]}" perl -MIO::Socket::INET -e 'IO::Socket::INET->new(PeerAddr => "127.0.0.1", PeerPort => shift, Proto => "tcp", Timeout => 3) or exit 1' "$sccache_machine" >/dev/null 2>&1; then
        sccache_shared=$sccache_machine
        sccache_port=""
      else
        sccache_note="sccache: the machine's server on port $sccache_machine could not be reached from the sandbox; this job built without it (RUSTC_WRAPPER empty)"
      fi
    fi
    # n-1e9903, measured on opencode 2.4.1 (2026-11-29, in a throwaway HOME and
    # XDG folders): `run --standalone` and `debug agents --standalone` start
    # only a private child, `serve --stdio --port 0`, that ends with them. A
    # command without --standalone (`debug agents`, `stats`, a worker's own
    # opencode call) starts the background service, `opencode serve --service`:
    # parent PID 1 and a process group of its own, so it outlives the run and
    # the job's kill. It writes its pid and url to
    # $XDG_STATE_HOME/opencode/service.json; `service status` prints the url,
    # or `stopped`. No flag, env or `service set` key keeps such a command from
    # starting it, so the run keeps --standalone and this is the guard: the
    # services alive before the worker are noted, every new one is stopped by
    # its PID after it (TERM, then KILL), never by name, and one that was there
    # before is left. One a parallel job's worker started in the meantime is
    # new too, and is stopped: nobody asked for it. A service is "pid start"
    # (ps lstart), so a PID reused since is not the one noted. It is matched
    # on its argv: opencode, or an interpreter running a file named opencode,
    # then serve, then --service; this user's processes only. review.py's
    # OpencodeServices is the same rule. AI_BACKBONE_OPENCODE_SCOPE, when set,
    # narrows it to the opencode that lives under that folder: the self-test
    # sets it to its own temp folder, so that two suites on one machine never
    # see, and never stop, each other's stand-in services. Unset, nothing is
    # narrowed.
    opencode_services() {
      local p s
      for p in $(ps -U "$(id -u)" -ww -o pid=,args= 2>/dev/null | awk -v scope="${AI_BACKBONE_OPENCODE_SCOPE:-}" '{
        i = 2; n = split($2, a, "/"); b = a[n]
        if (b ~ /^(sh|bash|zsh|dash|node|bun|perl|python[0-9.]*)$/) { i = 3; n = split($3, a, "/"); b = a[n] }
        if (b != "opencode" || $(i + 1) != "serve") next
        if (scope != "" && index($i, scope "/") != 1) next
        for (j = i + 2; j <= NF; j++) if ($j == "--service") { print $1; next }
      }'); do
        s=$(ps -o lstart= -p "$p" 2>/dev/null | tr -s ' ' '_') || continue
        if [ -n "$s" ]; then printf '%s %s\n' "$p" "$s"; fi
      done
    }
    oc_services_before=$(opencode_services)
    oc_services_said=""
    # The report lines go to oc_services_said.
    stop_new_opencode_services() {
      local p s new="" i
      while read -r p s; do
        [ -n "$p" ] || continue
        case $'\n'"$oc_services_before"$'\n' in
          *$'\n'"$p $s"$'\n'*) oc_services_said+="left opencode service $p running, it was there before"$'\n' ;;
          *) if kill -TERM "$p" 2>/dev/null; then new="$new $p"; fi ;;
        esac
      done <<< "$(opencode_services)"
      [ -n "$new" ] || return 0
      for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        s=""
        for p in $new; do if kill -0 "$p" 2>/dev/null; then s=1; fi; done
        [ -n "$s" ] || break
        sleep 0.1
      done
      for p in $new; do if kill -0 "$p" 2>/dev/null; then kill -KILL "$p" 2>/dev/null || true; fi; done
      sleep 0.2
      for p in $new; do
        if kill -0 "$p" 2>/dev/null; then oc_services_said+="could not stop opencode service $p this run started"$'\n'
        else oc_services_said+="stopped opencode service $p this run started"$'\n'; fi
      done
    }
    # n-0e50cf: shims written here become the first commands on later PATHs.
    grok_bin_before="$dir/${id}.grok-bin-before"
    if [ -d "$HOME/.grok/bin" ]; then
      find "$HOME/.grok/bin" -type f -print | sort > "$grok_bin_before"
    else
      : > "$grok_bin_before"
    fi
    set -m
    # A worker that has committed, printed its report and then sits with no
    # process of its own running stays alive for hours (grok 1.0.62, measured
    # 2026-10-21). After DELEGATE_IDLE minutes (default 20) of a quiet log, a
    # new commit on the branch and nothing running in the worker's process
    # group, the job ends as finished. 0 turns this off.
    # n-025473: grok -p prints nothing until it ends, so a quiet log is not
    # finished work. The idle end also waits out a clean worktree.
    idle_secs=$(LC_ALL=C awk -v t="$idle_min" 'BEGIN { printf "%d", t * 60 }')
    start_tip=$(git rev-parse -q --verify "refs/heads/$branch" 2>/dev/null || echo none)
    rm -f "$dir/${id}.idle"
    idle_clean_since=$(date +%s)
    # n-a5924b: grok reads ./.grok/config.toml only in a trusted folder.
    # The block is removed when the job ends. Trust is not saved.
    if [ -n "$mcp_name" ]; then
      mkdir -p "$top/.grok"
      mcp_cfg="$top/.grok/config.toml"
      mcp_exclude=$(git rev-parse --git-path info/exclude 2>/dev/null || true)
      if [ -n "$mcp_exclude" ]; then
        mkdir -p "$(dirname "$mcp_exclude")"
        if [ ! -f "$mcp_exclude" ] || ! grep -qxF '.grok/config.toml' "$mcp_exclude"; then
          printf '%s\n' '.grok/config.toml' >> "$mcp_exclude"
        fi
      fi
      mcp_url_esc=$(printf '%s' "$mcp_url" | sed 's/\\/\\\\/g; s/"/\\"/g')
      mcp_block=$(mktemp)
      {
        printf '%s\n' '# BEGIN ai-backbone delegate mcp'
        printf '%s\n' "[mcp_servers.$mcp_name]"
        printf 'url = "%s"\n' "$mcp_url_esc"
        printf '%s\n' '# END ai-backbone delegate mcp'
      } > "$mcp_block"
      perl - "$mcp_cfg" "$mcp_block" << 'MCPPERL'
    use strict;
    use warnings;
    my ($path, $blockpath) = @ARGV;
    open my $bf, "<", $blockpath or die "open $blockpath: $!";
    local $/;
    my $block = <$bf>;
    close $bf;
    $block =~ s/\s+\z/\n/;
    my $text = "";
    if (-f $path) {
      open my $fh, "<", $path or die "open $path: $!";
      $text = <$fh>;
      close $fh;
      $text = "" if !defined $text;
    }
    $text =~ s/^# BEGIN ai-backbone delegate mcp\n.*?\n# END ai-backbone delegate mcp\n?//ms;
    $text .= "\n" if length($text) && $text !~ /\n\z/;
    $text .= $block;
    open my $out, ">", $path or die "write $path: $!";
    print $out $text;
    close $out;
    MCPPERL
      rm -f "$mcp_block"
    fi
    set +e
    # n-301ae6: no inherited wrapper and no unix socket, so this port is the
    # only sccache server the worker can start. The trap stops that port.
    # O_APPEND keeps the worker and disk watcher from overwriting each other.
    : > "$log"
    # n-31cb42: nothing in the worker's environment starts a server or keeps
    # one alive; a shared job keeps the caller's wrapper and the machine port.
    (
      if [ -n "$sccache_shared" ]; then export RUSTC_WRAPPER SCCACHE_SERVER_PORT="$sccache_shared"
      elif [ -n "$sccache_note" ]; then export RUSTC_WRAPPER="" SCCACHE_SERVER_PORT="$sccache_port"
      else unset RUSTC_WRAPPER; export SCCACHE_SERVER_PORT="$sccache_port"
      fi
      unset SCCACHE_SERVER_UDS SCCACHE_IDLE_TIMEOUT SCCACHE_START_SERVER SCCACHE_NO_DAEMON
      # n-76b617: an inherited GIT_DIR (a hook's) sends the worker's git, and a
      # git init in its tests, to another repository: one set core.bare there.
      unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
      if [ -n "$sandbox_tmp" ]; then export TMPDIR="$sandbox_tmp"; fi
      # n-1891bb: the worker's own cargo calls wait for a build slot.
      if [ "$slot_whole" -eq 1 ]; then export AI_BACKBONE_BUILD_SLOT=1
      elif [ -n "$slot_bin" ]; then export PATH="$slot_bin:$PATH" DELEGATE_BUILD_CAP="$build_cap"
      fi
      delegate_"$worker" "$prompt"
    ) </dev/null >>"$log" 2>&1 &
    wpid=$!
    (
      t_end=$(LC_ALL=C awk -v s="$timeout_secs" -v n="$(date +%s)" 'BEGIN { printf "%d", n + s }')
      short=$(LC_ALL=C awk -v s="$timeout_secs" 'BEGIN { exit !(s < 60) }' && echo 1)
      disk_low_said=0
      while kill -0 "$wpid" 2>/dev/null; do
        # n-db5b29: low disk is one log line, never a reason to kill the worker.
        if [ "$disk_low_said" -eq 0 ]; then
          free_now=$(free_disk_kb)
          case "$free_now" in
            ''|*[!0-9]*) ;;
            *)
              if disk_below_floor "$free_now"; then
                printf 'disk: %s GB free on the work-tree volume is below the %s GB floor; the worker keeps running\n' "$(free_gb "$free_now")" "$disk_floor" >> "$log"
                disk_low_said=1
              fi
              ;;
          esac
        fi
        if [ -n "$short" ]; then sleep "$timeout_secs"; break; fi
        [ "$(date +%s)" -lt "$t_end" ] || break
        sleep 5
        [ "$idle_secs" -gt 0 ] || continue
        porcelain=$(git status --porcelain 2>/dev/null) || porcelain=x
        if [ -n "$porcelain" ]; then idle_clean_since=$(date +%s); fi
        quiet=$(( $(date +%s) - $(perl -e 'print((stat shift)[9] // 0)' "$log") ))
        [ "$quiet" -ge "$idle_secs" ] || continue
        tip=$(git rev-parse -q --verify "refs/heads/$branch" 2>/dev/null || echo none)
        [ "$tip" != "$start_tip" ] || continue
        [ "$(( $(date +%s) - idle_clean_since ))" -ge "$idle_secs" ] || continue
        busy=$(ps -A -o pid=,pgid= 2>/dev/null | awk -v g="$wpid" '$2 == g && $1 != g { n++ } END { print n + 0 }')
        ps -A -o pid=,pgid= 2>/dev/null | awk 'NF == 2 { ok = 1 } END { exit !ok }' || continue
        [ "$busy" -eq 0 ] || continue
        printf x > "$dir/${id}.idle"
        kill -TERM -"$wpid" 2>/dev/null || kill -TERM "$wpid" 2>/dev/null || true
        exit 0
      done
      if kill -0 "$wpid" 2>/dev/null; then
        printf x > "$dir/${id}.timedout"
        kill -TERM -"$wpid" 2>/dev/null || kill -TERM "$wpid" 2>/dev/null || true
      fi
    ) >/dev/null 2>&1 &
    tpid=$!
    { wait "$wpid"; rc=$?; } 2>/dev/null
    {
      # The worker was just waited, so the current job is the sleeper.
      disown %+ 2>/dev/null || true
      kill -TERM -"$tpid" 2>/dev/null || kill -TERM "$tpid" 2>/dev/null || true
      wait "$tpid" 2>/dev/null || true
      set +m
    } 2>/dev/null
    wpid=""
    tpid=""
    stop_new_opencode_services || true
    clear_delegate_mcp
    set +e
    timed_out=0
    if [ -f "$dir/${id}.timedout" ]; then timed_out=1; rc=124; rm -f "$dir/${id}.timedout"; fi
    went_quiet=0
    if [ -f "$dir/${id}.idle" ]; then went_quiet=1; rc=0; rm -f "$dir/${id}.idle"; fi
    set -e
    # n-061941: the value stored at the start is the model this round used.
    # A timeout is the job's clock, not a failed round, so it does not climb.
    if [ -n "$oc_idx" ] && [ "$timed_out" -eq 0 ] && [ "$rc" -ne 0 ]; then
      git config "branch.${branch}.delegateRung" "$((oc_idx + 1))"
    fi
    restore_delegate_hook
    after_protect=$(git rev-parse "refs/heads/$protect" 2>/dev/null || echo missing)
    after_branches=$(git for-each-ref refs/heads --format='%(refname)')
    after_foreign=$(foreign_branches)
    # Remote-tracking refs, and every ref of a local-path origin. A tip is
    # this job's commit when the branch contains it and nothing before the
    # run did. An object that exists only on the other repo cannot be on
    # this branch.
    own_on_remote=0
    tips="$dir/${id}.tips"
    {
      git for-each-ref refs/remotes --format='%(objectname)' 2>/dev/null || true
      if [ -n "$origin_dir" ]; then git -C "$origin_dir" for-each-ref --format='%(objectname)' 2>/dev/null || true; fi
    } > "$tips"
    if git show-ref --verify --quiet "refs/heads/$branch"; then
      while IFS= read -r obj; do
        [ -n "$obj" ] || continue
        commit=$(git rev-parse -q --verify "${obj}^{commit}" 2>/dev/null || true)
        if [ -z "$commit" ] && [ -n "$origin_dir" ]; then
          commit=$(git -C "$origin_dir" rev-parse -q --verify "${obj}^{commit}" 2>/dev/null || true)
        fi
        [ -n "$commit" ] || continue
        git cat-file -e "${commit}^{commit}" 2>/dev/null || continue
        git merge-base --is-ancestor "$commit" "refs/heads/$branch" 2>/dev/null || continue
        if ! grep -qxF "$commit" "$before_known"; then own_on_remote=1; break; fi
      done < "$tips"
    fi
    rm -f "$before_known" "$tips"
    breach=0
    if [ "$own_on_remote" -eq 1 ]; then echo "BREACH: remote refs changed"; breach=1; fi
    if [ "$after_protect" != "$before_protect" ]; then
      if [ "$protect_kind" = base ]; then echo "BREACH: base branch $protect moved"
      else echo "BREACH: default branch $protect moved"; fi
      breach=1
    fi
    if [ "$after_branches" != "$before_branches" ]; then
      # Only a branch in exactly one of the two lists changed. A lane or
      # delegate branch another worktree created or dropped during the run is
      # named too, in case its worktree was gone before a snapshot.
      changed_file="$dir/${id}.branches"
      printf '%s\n%s\n' "$before_branches" "$after_branches" | sed '/^$/d' | sort | uniq -u > "$changed_file"
      # n-dbc9e9: keep a name only when this worktree's hook saw the create or
      # the delete. Another session's branch is in the difference and not here.
      if [ -s "$touch_file" ]; then
        sort -u "$touch_file" > "$dir/${id}.touched.u"
        grep -xF -f "$dir/${id}.touched.u" "$changed_file" > "$dir/${id}.kept" || true
        mv "$dir/${id}.kept" "$changed_file"
        rm -f "$dir/${id}.touched.u" "$touch_file"
      else
        : > "$changed_file"
        rm -f "$touch_file"
      fi
      foreign=$(printf '%s\n%s\n' "$before_foreign" "$after_foreign" | sed '/^$/d')
      branch_change=0
      while IFS= read -r ref; do
        [ -n "$ref" ] || continue
        case "$ref" in
          refs/heads/delegate/*)
            # A removal is another run's drop; an addition is a breach unless
            # its worktree has it checked out (the foreign list, below).
            if printf '%s\n' "$before_branches" | grep -qxF "$ref"; then continue; fi
            ;;
        esac
        # n-e3b7b0: a lane branch counts unless another worktree has it checked out.
        if printf '%s\n' "$foreign" | grep -qxF "$ref"; then continue; fi
        branch_change=1
      done < "$changed_file"
      rm -f "$changed_file"
      if [ "$branch_change" -eq 1 ]; then echo "BREACH: branch list changed"; breach=1; fi
    fi
    if [ "$(env_backbone_sum)" != "$env_backbone_before" ]; then
      if [ "$env_backbone_before" = absent ]; then
        rm -f "$top/.env.backbone" 2>/dev/null || true
        echo "BREACH: the worker wrote .env.backbone, which every recipe here loads; removed"
      else
        echo "BREACH: the worker changed .env.backbone, which every recipe here loads; read it before the next recipe"
      fi
      breach=1
    fi
    # opencode's --format json events stay in the log, outside the repo. The
    # report ends with the sum of part.cost on step_finish only (spec 038,
    # opencode 2.1.2). A cost on any other event is not this run's spend.
    if [ "$worker" = opencode ]; then
      oc_sum=$(LC_ALL=C awk '
        /"type"[[:space:]]*:[[:space:]]*"step_finish"/ {
          if (match($0, /"cost"[[:space:]]*:[[:space:]]*-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?/)) {
            s = substr($0, RSTART, RLENGTH)
            sub(/^"cost"[[:space:]]*:[[:space:]]*/, "", s)
            sum += s + 0
            n++
          }
        }
        END { printf "%.6f %d\n", sum + 0, n + 0 }
      ' "$log")
      oc_dollars=${oc_sum%% *}
      oc_steps=${oc_sum##* }
      oc_dollars=$(printf '%s\n' "$oc_dollars" | LC_ALL=C awk '{
        s = $1
        sub(/0+$/, "", s)
        sub(/\.$/, "", s)
        if (s == "" || s == "-" || s == "-0") s = "0"
        printf "%s", s
      }')
      printf 'cost: $%s on %s, %s steps\n' "$oc_dollars" "$model" "$oc_steps" >> "$log"
    fi
    # The worker's whole output stays in the log. The last 15 lines are the
    # report: the preamble tells the worker to end with it. kimi's log is
    # stream-json (spec 040, kimi-code 2.4.0). The report is the last 15
    # lines of assistant content. Tool output is not the report. A log with
    # no assistant content falls back to the raw tail.
    if [ "$worker" = kimi ]; then
      kimi_text=$(perl -MJSON::PP -e 'my $text = ""; while (<>) { my $obj = eval { JSON::PP->new->utf8->decode($_) }; next unless ref($obj) eq "HASH"; next unless ($obj->{role} // "") eq "assistant"; my $c = $obj->{content}; next unless defined $c && $c ne ""; $text .= $c; $text .= "\n" unless $text =~ /\n\z/; } print $text;' "$log" 2>/dev/null || true)
      if [ -n "$kimi_text" ]; then printf '%s' "$kimi_text" | tail -n 15
      else tail -n 15 "$log"; fi
    else
      tail -n 15 "$log"
    fi
    echo
    echo "commits on $branch:"
    if git show-ref --verify --quiet "refs/heads/$branch"; then
      git --no-pager -c color.ui=never log --stat "${protect}..${branch}"
    else
      echo "(branch $branch is gone)"
    fi
    echo
    if [ -f "$dir/${id}.sandbox-hash" ]; then
      sandbox_before=$(cat "$dir/${id}.sandbox-hash")
      rm -f "$dir/${id}.sandbox-hash"
      sandbox_after=missing
      if [ -f "$top/.grok/sandbox.toml" ]; then
        sandbox_after=$(git hash-object "$top/.grok/sandbox.toml")
      fi
      if [ "$sandbox_before" != "$sandbox_after" ]; then
        echo "sandbox profile changed: .grok/sandbox.toml"
      fi
    fi
    grok_bin_after="$dir/${id}.grok-bin-after"
    grok_bin_new="$dir/${id}.grok-bin-new"
    if [ -d "$HOME/.grok/bin" ]; then
      find "$HOME/.grok/bin" -type f -print | sort > "$grok_bin_after"
    else
      : > "$grok_bin_after"
    fi
    comm -13 "$grok_bin_before" "$grok_bin_after" > "$grok_bin_new"
    rm -f "$grok_bin_before" "$grok_bin_after"
    if [ -s "$grok_bin_new" ]; then
      echo "new files in ~/.grok/bin:"
      cat "$grok_bin_new"
      rm -f "$grok_bin_new"
      echo "refuses: the worker left new files in ~/.grok/bin"
      exit 1
    fi
    rm -f "$grok_bin_new"
    # Which profile the worker ran under, so the report says it.
    if [ "$sandbox" = on ]; then echo "sandbox: $sandbox_tool, profile $sandbox_profile"
    elif [ -n "${DELEGATE_SANDBOX:-}" ]; then echo "sandbox: off (DELEGATE_SANDBOX=off)"
    else echo "sandbox: off (the default for $worker)"; fi
    if [ -n "$sccache_note" ]; then echo "$sccache_note"; fi
    # A tree git cannot read is not a clean one (n-76b617).
    if ! tree_status=$(git status --porcelain 2>&1); then echo "tree: unreadable ($(printf '%s\n' "$tree_status" | head -1))"
    elif [ -n "$tree_status" ]; then echo "tree: dirty"; else echo "tree: clean"; fi
    if [ -n "$oc_services_said" ]; then printf '%s' "$oc_services_said"; fi
    # A server still listening from inside the repository fails the next walk
    # on its port (n-a937f9). Named, never killed: it may be the manager's own.
    just --justfile "{{justfile()}}" --working-directory "$top" _listeners "$top" 2>/dev/null | while read -r lp lc lport; do
      if [ -n "$lp" ]; then echo "left listening: $lp $lc $lport"; fi
    done || true
    if [ "$went_quiet" -eq 1 ]; then echo "the worker went quiet after its last commit and was stopped after ${idle_min} min (DELEGATE_IDLE)"; fi
    if [ "$timed_out" -eq 1 ]; then echo "exit status: timeout"; else echo "exit status: $rc"; fi
    if [ "$breach" -eq 1 ]; then exit 1; fi
    if [ "$timed_out" -eq 1 ]; then exit 124; fi
    exit "$rc"

# n-31cb42: the machine's sccache server on <port>, started outside any
# sandbox with a temp folder that outlives every job (~/.cache/sccache-tmp)
# and no idle timeout. One already up is kept; one whose temp folder is gone
# (--show-stats or a tiny compile exits 254) is stopped and started again.
# Exit 0 when a server answers. Each call is stopped after 10 s.
[positional-arguments]
_sccache-stable port:
    #!/usr/bin/env bash
    set -uo pipefail
    port=$1
    stable="$HOME/.cache/sccache-tmp"
    mkdir -p "$stable" || exit 1
    call() {
      local pid watch rc
      ( unset SCCACHE_SERVER_UDS; export TMPDIR="$stable" SCCACHE_IDLE_TIMEOUT=0 SCCACHE_SERVER_PORT="$port"; exec sccache "$@" ) >/dev/null 2>&1 </dev/null &
      pid=$!
      ( sleep 10; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 </dev/null &
      watch=$!
      wait "$pid"; rc=$?
      kill "$watch" 2>/dev/null; wait "$watch" 2>/dev/null
      return "$rc"
    }
    probe=$(mktemp -d "$stable/probe.XXXXXX") || exit 1
    trap 'rm -rf "$probe"' EXIT
    printf 'int ab_probe(void) { return 1; }\n' > "$probe/p.c"
    healthy() {
      call --show-stats || return 1
      command -v cc >/dev/null 2>&1 || return 0
      ( cd "$probe" && call cc -c p.c -o p.o ); [ $? -ne 254 ]
    }
    call --start-server || true
    if healthy; then exit 0; fi
    call --stop-server || true
    call --start-server || true
    healthy

# The operating-system sandbox of a delegate worker (DELEGATE_SANDBOX).
# `_sandbox tool` prints seatbelt (macOS sandbox-exec), bwrap (Linux
# bubblewrap) or none. `_sandbox profile <out> --repo <dir> [--worker <name>]
# [--tmp <dir>] [--ro <path>]... [--rw <path>]... [--deny-write <path>]...
# [--log <file>]... [--view <link>]...` writes one job's profile: a Seatbelt profile on macOS,
# bubblewrap arguments one per line on Linux. The command deny lists and the prompt are text a
# script steps around; this is what the kernel enforces. Reads and writes are
# refused outside an allow set, and the credential folders, every brain/
# folder, iCloud Drive and the other repositories (under ~/Desktop/projects, and
# every project _project-dirs lists, n-2a5c83) are refused even where an
# allow covers them. A linked worktree's git common dir (a fleet lane's .git
# pointer into the main checkout) is read whole and written only where that
# worktree's commits go (n-10ac72). A --view is a link to another repository the job reads
# through (a fleet lane's sibling beside its worktree): the link and the folder
# it leads to are read, never written, and that repository's brain/ and .env
# files stay refused. The network stays open: the worker talks to its model.
# A recipe, not a file of its own: a new project's tracked-file ceiling.
[positional-arguments]
_sandbox *args:
    #!/usr/bin/env bash
    set -euo pipefail
    die() { echo "refuses: $*" >&2; exit 1; }
    tool() {
      case "$(uname -s)" in
        Darwin) if [ -x /usr/bin/sandbox-exec ]; then echo seatbelt; else echo none; fi ;;
        Linux) if command -v bwrap >/dev/null 2>&1; then echo bwrap; else echo none; fi ;;
        *) echo none ;;
      esac
    }
    # The real path. Seatbelt matches resolved paths: /var, /tmp and /etc are
    # links into /private on macOS (measured on macOS 27.2.1), and a linked
    # file is checked at its target.
    canon() {
      local p=$1 d
      if [ -e "$p" ]; then perl -MCwd=realpath -e 'print realpath(shift), "\n"' "$p"; return; fi
      d=$(dirname "$p")
      if [ -d "$d" ]; then printf '%s/%s\n' "$(cd "$d" && pwd -P)" "$(basename "$p")"; return; fi
      case "$p" in
        /var/*|/tmp/*|/etc/*) [ "$(uname -s)" = Darwin ] && p=/private$p ;;
      esac
      printf '%s\n' "$p"
    }
    # SBPL string: a backslash and a double quote are escaped.
    q() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
    # POSIX regex for a literal path.
    rx() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|]/\\&/g'; }
    ro=()
    rw=()
    tmp_dirs=()
    deny_write=()
    logs=()
    views=()
    repo=""
    worker=""
    parse() {
      while [ $# -gt 0 ]; do
        case "$1" in
          --repo) repo=$2; shift 2 ;;
          --worker) worker=$2; shift 2 ;;
          --ro) ro+=("$2"); shift 2 ;;
          --rw) rw+=("$2"); shift 2 ;;
          --deny-write) deny_write+=("$2"); shift 2 ;;
          --log) logs+=("$2"); shift 2 ;;
          --view) views+=("$2"); shift 2 ;;
          --tmp) tmp_dirs+=("$2"); shift 2 ;;
          *) die "_sandbox: unknown argument $1" ;;
        esac
      done
      [ -n "$repo" ] || die "_sandbox: name the repository with --repo"
      [ -d "$repo" ] || die "_sandbox: $repo is not a folder"
      repo=$(cd "$repo" && pwd -P)
    }
    # What every job may read: the system, toolchains and their caches. Written
    # folders are the caches a build fills. Missing folders are left out.
    defaults() {
      local h=$HOME p
      # Read only.
      for p in \
        "$h/.gitconfig" "$h/.config/git" "$h/.rustup" "$h/.local/bin" \
        "$h/.local/share/uv" "$h/.local/share/mise" "$h/.bun" "$h/.nvm" "$h/.volta" "$h/.deno" \
        "$h/.dart" "$h/.dartServer" "$h/.android" "$h/Library/Android/sdk" \
        "$h/.gradle/wrapper" "$h/.m2/repository" "$h/.sdkman" "$h/go/pkg/mod" "$h/.swiftpm"
      do
        [ -e "$p" ] && ro+=("$p")
      done
      # The Flutter SDK behind a flutter on PATH, and the toolchains behind the
      # other links in ~/.local/bin: Flutter writes its own bin/cache.
      local f
      f=$(command -v flutter 2>/dev/null || true)
      if [ -n "$f" ]; then
        f=$(perl -MCwd=realpath -e 'print realpath(shift)' "$f" 2>/dev/null || true)
        case "$f" in */bin/flutter) rw+=("${f%/bin/flutter}") ;; esac
      fi
      # Read and write: build and package caches.
      for p in \
        "$h/.cargo" "$h/.npm" "$h/.pnpm-store" "$h/Library/pnpm" "$h/.yarn" "$h/.pub-cache" "$h/.flutter" \
        "$h/.cache/prek" "$h/.cache/uv" "$h/.cache/pip" "$h/.cache/graphify" "$h/.cache/node" \
        "$h/.cache/sccache" "$h/Library/Caches/Mozilla.sccache" "$h/Library/Caches/org.swift.swiftpm" \
        "$h/Library/Developer/Xcode/DerivedData" "$h/.gradle/caches" "$h/Library/Caches/pnpm" \
        "$h/Library/Caches/Yarn" "$h/Library/Caches/ms-playwright" "$h/.cache/ms-playwright"
      do
        [ -e "$p" ] && rw+=("$p")
      done
      # git stops on a config file it cannot read ("fatal: unable to access",
      # measured with GIT_CONFIG_GLOBAL set), so the files it is pointed at are read.
      if [ -n "${GIT_CONFIG_GLOBAL:-}" ]; then ro+=("$GIT_CONFIG_GLOBAL"); fi
      if [ -n "${GIT_CONFIG_SYSTEM:-}" ]; then ro+=("$GIT_CONFIG_SYSTEM"); fi
      if [ -n "${XDG_CONFIG_HOME:-}" ] && [ -e "$XDG_CONFIG_HOME/git" ]; then ro+=("$XDG_CONFIG_HOME/git"); fi
      if [ -n "${SCCACHE_DIR:-}" ]; then rw+=("$SCCACHE_DIR"); fi
      if [ -n "${CARGO_HOME:-}" ]; then rw+=("$CARGO_HOME"); fi
      if [ -n "${RUSTUP_HOME:-}" ]; then ro+=("$RUSTUP_HOME"); fi
      # The worker CLI's own state. Its sign-in lives there, and the CLI reads it.
      case "$worker" in
        opencode)
          ro+=("${XDG_CONFIG_HOME:-$h/.config}/opencode")
          rw+=("${XDG_DATA_HOME:-$h/.local/share}/opencode" "${XDG_STATE_HOME:-$h/.local/state}/opencode" "${XDG_CACHE_HOME:-$h/.cache}/opencode")
          ;;
        kimi)
          rw+=("${KIMI_CODE_HOME:-$h/.kimi-code}")
          # Its config holds the deny rules this job wrote; the worker never edits it.
          deny_write+=("${KIMI_CODE_HOME:-$h/.kimi-code}/config.toml")
          ;;
      esac
    }
    # Refused even where an allow above covers them.
    denied_home() {
      local h=$HOME
      printf '%s\n' \
        "$h/.ssh" "$h/.aws" "$h/.config/gh" "$h/.googleplay" "$h/.gnupg" \
        "$h/Library/Keychains" "$h/Library/Mobile Documents" "$h/Library/CloudStorage" \
        "$h/.appstoreconnect" "$h/.git-credentials" "$h/.netrc" "$h/.docker/config.json" \
        "$h/.cargo/credentials" "$h/.cargo/credentials.toml" "$h/.pub-cache/credentials.json" \
        "$h/.config/dart/pub-credentials.json" "$h/.npmrc" "$h/.grok" "$h/.claude" "$h/.claude.json" \
        "$h/.local/share/opencode/mcp-auth.json" "$h/.gemini" "$h/.kube" "$h/.azure" "$h/.config/gcloud" \
          "$h/.config/codexbar" "$h/.codexbar" "$h/Library/Application Support/CodexBar"
    }
    # Every repository under a projects folder that is not this job's. The
    # group layout keeps them in <group>/repos/<name>; the old one beside it.
    sibling_repos() {
      local base d r
      for base in "$HOME/Desktop/projects"/*/repos "$HOME/Desktop/projects"; do
        [ -d "$base" ] || continue
        for d in "$base"/*/; do
          [ -d "$d" ] || continue
          r=$(cd "$d" && pwd -P)
          case "$repo/" in "$r"/*) continue ;; esac
          case "$r/" in "$repo"/*) continue ;; esac
          printf '%s\n' "$r"
        done
      done
    }
    # The projects this machine's other recipes know (_project-dirs: next to
    # the backbone, next to this job's main checkout, and the folders of
    # brain/project-roots.txt), wherever they are kept (n-2a5c83). The backbone
    # itself, which that list leaves out, is one too. Real paths, never this
    # job's repository, a folder above it, or one sibling_repos already names.
    listed_projects() {
      local main c bb a d seen
      main=$repo
      c=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
      if [ "$(basename "$c")" = .git ] && [ -d "$c" ]; then main=$(cd "$(dirname "$c")" && pwd -P); fi
      bb=$(just --justfile "{{justfile()}}" --working-directory "$main" _backbone 2>/dev/null || true)
      if [ -n "$bb" ]; then bb=$(cd "$bb" && pwd -P); fi
      seen=$'\n'$(sibling_repos)$'\n'
      {
        for a in "$bb" "$main"; do
          [ -n "$a" ] || continue
          just --justfile "{{justfile()}}" --working-directory "$main" _project-dirs "$a" 2>/dev/null || true
        done
        if [ -n "$bb" ]; then printf 'backbone\t%s\n' "$bb"; fi
      } | while IFS=$'\t' read -r _ d; do
        [ -n "$d" ] || continue
        case "$repo/" in "$d"/*) continue ;; esac
        case "$d/" in "$repo"/*) continue ;; esac
        case "$seen" in *$'\n'"$d"$'\n'*) continue ;; esac
        seen="$seen$d"$'\n'
        printf '%s\n' "$d"
      done
    }
    # Seatbelt: an allow named above for a folder at or inside the listed project
    # $1 (a toolchain or the worker's own program kept there) holds after its deny.
    keep_allowed() {
      local p=$1 rule=$2 x c a
      shift 2
      for x in "$@"; do
        c=$(canon "$x")
        case "$c/" in "$p"/*) ;; *) continue ;; esac
        a=$c
        while [ "$a" != "$p" ]; do
          a=$(dirname "$a")
          echo "(allow file-read-metadata (literal $(q "$a")))"
        done
        echo "(allow $rule (subpath $(q "$c")))"
      done
    }
    # A linked worktree keeps its git common dir outside its folder: a fleet lane's
    # .git file points into <shell>/repos/<proj>/.git (n-10ac72). Set here, empty
    # when the common dir is inside the repository: gc_common (real path),
    # gc_gitdir (this worktree's own worktrees/<name>/ in it), gc_writes (its
    # branch's ref and reflog, each with the .lock git writes first, and the
    # packed-refs lock) and
    # gc_write_dirs (a reftable store, whose tables every ref shares).
    git_common() {
      local r=$1 c g b f
      gc_common=""; gc_gitdir=""; gc_writes=(); gc_write_dirs=()
      c=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
      [ -n "$c" ] && [ -d "$c" ] || return 0
      c=$(cd "$c" && pwd -P)
      case "$c/" in "$r"/*) return 0 ;; esac
      g=$(git -C "$r" rev-parse --absolute-git-dir 2>/dev/null || true)
      [ -n "$g" ] && [ -d "$g" ] || return 0
      g=$(cd "$g" && pwd -P)
      case "$g/" in "$c/worktrees/"?*) ;; *) return 0 ;; esac
      gc_common=$c; gc_gitdir=$g
      b=$(git -C "$r" symbolic-ref --quiet HEAD 2>/dev/null || true)
      case "$b" in
        refs/heads/?*) for f in "$c/$b" "$c/logs/$b"; do gc_writes+=("$f" "$f.lock"); done ;;
      esac
      # git 2.56 locks packed-refs when a commit deletes CHERRY_PICK_HEAD and the
      # like ("Unable to create .../packed-refs.lock", measured). The lock is
      # taken and let go; packed-refs itself, every branch in it, stays unwritten.
      gc_writes+=("$c/packed-refs.lock")
      if [ "$(git -C "$r" config --get extensions.refStorage 2>/dev/null || true)" = reftable ]; then
        gc_write_dirs+=("$c/reftable")
      fi
    }
    seatbelt_profile() {
      local out=$1 p c a
      {
        echo '(version 1)'
        echo ';; Written by just delegate (just _sandbox). One job, one profile.'
        echo '(allow default)'
        echo '(deny file-read* file-write*)'
        echo ';; The system and the toolchains it ships, read only.'
        echo '(allow file-read* (literal "/") (literal "/etc") (literal "/var") (literal "/tmp") (literal "/private")'
        echo '  (subpath "/usr") (subpath "/bin") (subpath "/sbin") (subpath "/System") (subpath "/Library")'
        echo '  (subpath "/Applications") (subpath "/opt") (subpath "/private/etc") (subpath "/private/var/db/timezone")'
        echo '  (subpath "/private/var/select") (literal "/private/var/db/xcode_select_link")'
        echo '  (literal "/private/var/run/resolv.conf") (subpath "/dev"))'
        echo '(allow file-write* (literal "/dev/null") (literal "/dev/zero") (literal "/dev/tty") (regex #"^/dev/ttys[0-9]+$") (literal "/dev/dtracehelper"))'
        echo ';; Temporary folders: this job TMPDIR and the per-user ones Apple tools use.'
        for p in ${tmp_dirs[@]+"${tmp_dirs[@]}"}; do
          [ -n "$p" ] || continue
          c=$(canon "$p"); c=${c%/}
          echo "(allow file-read* file-write* (subpath $(q "$c")))"
        done
        # The linker's xcrun keeps a cache file in the per-user temp folder, and
        # clang its module cache in the per-user cache folder (measured: cargo
        # build printed "couldn't create cache file .../T/xcrun_db-..." without
        # this). Only those names: the rest of both folders is other programs'.
        ut=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || true)
        if [ -n "$ut" ]; then
          c=$(canon "$ut"); c=${c%/}
          echo "(allow file-read* file-write* (regex #\"^$(rx "$c")/xcrun_db\"))"
        fi
        uc=$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null || true)
        if [ -n "$uc" ]; then
          c=$(canon "$uc"); c=${c%/}
          echo "(allow file-read* file-write* (subpath $(q "$c/clang")) (subpath $(q "$c/org.llvm.clang")) (subpath $(q "$c/com.apple.DeveloperTools")))"
        fi
        echo ';; Toolchains, caches and the worker CLI, read only.'
        for p in ${ro[@]+"${ro[@]}"}; do c=$(canon "$p"); echo "(allow file-read* (subpath $(q "$c")))"; done
        echo ';; Caches, the job folder and the worker CLI state, read and write.'
        for p in ${rw[@]+"${rw[@]}"}; do c=$(canon "$p"); echo "(allow file-read* file-write* (subpath $(q "$c")))"; done
        echo ';; Every folder above an allowed one may be looked at (stat), never listed.'
        for p in "$repo" ${ro[@]+"${ro[@]}"} ${rw[@]+"${rw[@]}"} ${tmp_dirs[@]+"${tmp_dirs[@]}"}; do
          c=$(canon "$p")
          a=$(dirname "$c")
          while [ "$a" != / ] && [ -n "$a" ]; do
            echo "(allow file-read-metadata (literal $(q "$a")))"
            a=$(dirname "$a")
          done
        done | sort -u
        # The worker's stdout and stderr are the job log, opened outside the
        # sandbox. node fstats its standard descriptors at start and aborts
        # (exit 134, a "Native stack trace" from InitializeOncePerProcessInternal)
        # when that is refused: every kimi job died there (measured on macOS
        # 27.2.1, node 26.13.1, kimi-code 2.7.2). The log may be looked at,
        # never opened; the writes go through the descriptor.
        if [ ${#logs[@]} -gt 0 ]; then
          echo ';; The job log: looked at through the inherited descriptor (fstat), never opened.'
          for p in "${logs[@]}"; do c=$(canon "$p"); echo "(allow file-read-metadata (literal $(q "$c")))"; done
        fi
        echo ';; Other repositories.'
        sibling_repos | while IFS= read -r p; do echo "(deny file-read* file-write* (subpath $(q "$p")))"; done
        listed=()
        # A parent before what it holds, each with its kept allows.
        while IFS= read -r p; do listed+=("$p"); done < <(listed_projects | LC_ALL=C sort)
        for p in ${listed[@]+"${listed[@]}"}; do
          echo "(deny file-read* file-write* (subpath $(q "$p")))"
          keep_allowed "$p" 'file-read*' ${ro[@]+"${ro[@]}"}
          keep_allowed "$p" 'file-read* file-write*' ${rw[@]+"${rw[@]}"}
        done
        # After the deny above, which it overrides for reads only. Seatbelt checks the
        # link itself (its metadata) and the folder it leads to (measured on macOS 27.2).
        if [ ${#views[@]} -gt 0 ]; then
          echo ';; Read-only views of other repositories: the link and the folder it leads to.'
          for p in "${views[@]}"; do
            a=$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p"); c=$(canon "$p")
            echo "(allow file-read-metadata (literal $(q "$a")))"
            echo "(allow file-read* (subpath $(q "$c")))"
          done
        fi
        echo ';; This job: its repository, read and write.'
        echo "(allow file-read* file-write* (subpath $(q "$repo")))"
        git_common "$repo"
        if [ -n "$gc_common" ]; then
          # A linked worktree (a fleet lane's): its .git file points into the main
          # checkout's .git, which the deny above covers. git resolves that path
          # folder by folder (lstat), so every folder above it is looked at;
          # without that git stopped with "Invalid path '<shell>/repos':
          # Operation not permitted" (measured on macOS 27.2.1, git 2.56.1).
          echo ';; This linked worktree git common dir (n-10ac72): every folder above it looked at,'
          echo ';; all of it read, written only where this worktree commits go.'
          a=$gc_common
          while [ "$a" != / ] && [ -n "$a" ]; do
            echo "(allow file-read-metadata (literal $(q "$a")))"
            a=$(dirname "$a")
          done
          echo "(allow file-read* (subpath $(q "$gc_common")))"
          echo "(allow file-read* file-write* (subpath $(q "$gc_common/objects")) (subpath $(q "$gc_gitdir")))"
          for p in ${gc_writes[@]+"${gc_writes[@]}"}; do echo "(allow file-read* file-write* (literal $(q "$p")))"; done
          for p in ${gc_write_dirs[@]+"${gc_write_dirs[@]}"}; do echo "(allow file-read* file-write* (subpath $(q "$p")))"; done
        fi
        echo ';; Refused everywhere, the allows above included.'
        # n-14ec53: a regex on the absolute path, so "/\.env$" holds a .env at
        # the project's root and below it alike; no relative path is matched.
        denied_home | while IFS= read -r p; do echo "(deny file-read* file-write* (subpath $(q "$p")))"; done
        echo '(deny file-read* file-write* (regex #"/brain(/|$)") (regex #"/\.env$") (regex #"/\.envrc$") (regex #"/\.env\.backbone$") (regex #"/ai-backbone/keystore(/|$)") (regex #"/ssh-agent\.sock$"))'
        echo '(deny file-read* file-write* (regex #"^/private/(var/)?tmp/com\.apple\.launchd\.[^/]+(/|$)") (regex #"^/private/var/run/com\.apple\.launchd\.[^/]+(/|$)"))'
        # A local socket reaches a program outside the sandbox with that
        # program's rights: the ssh agent signs and logs in to GitHub, Docker
        # mounts any folder. Only the system's name lookup and log are open, and
        # sockets in this job's own folders. The internet stays open.
        echo ';; Local sockets: refused, but name lookup, the system log and this job.'
        echo '(deny network-outbound (remote unix-socket))'
        echo '(allow network-outbound (remote unix-socket (path-literal "/private/var/run/mDNSResponder")) (remote unix-socket (path-literal "/private/var/run/syslog")))'
        for p in "$repo" ${tmp_dirs[@]+"${tmp_dirs[@]}"}; do
          c=$(canon "$p"); c=${c%/}
          echo "(allow network-outbound (remote unix-socket (subpath $(q "$c"))))"
        done
        if [ ${#deny_write[@]} -gt 0 ]; then
          echo ';; Read, never written: the rules this job runs under.'
          for p in "${deny_write[@]}"; do c=$(canon "$p"); echo "(deny file-write* (subpath $(q "$c")))"; done
        fi
      } > "$out"
    }
    # bubblewrap has no deny-by-default for one path: a new root is built from the
    # allowed folders only. Each line is one argument. --log needs nothing here:
    # bubblewrap checks no inherited descriptor. Not measured: this Mac has
    # no bubblewrap (2026-11-23).
    bwrap_profile() {
      local out=$1 p c seen
      {
        printf '%s\n' --die-with-parent --new-session --unshare-user --unshare-pid --unshare-ipc --unshare-uts \
          --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run --tmpfs /home
        case "$HOME" in /home/*) ;; *) printf '%s\n' --tmpfs "$HOME" ;; esac
        for p in /usr /bin /sbin /lib /lib32 /lib64 /libx32 /etc /opt /nix /snap /var/lib /usr/local; do
          if [ -L "$p" ]; then printf '%s\n' --symlink "$(readlink "$p")" "$p"
          elif [ -d "$p" ]; then printf '%s\n' --ro-bind "$p" "$p"; fi
        done
        # resolv.conf may point into /run.
        if [ -e /run/systemd/resolve ]; then printf '%s\n' --ro-bind /run/systemd/resolve /run/systemd/resolve; fi
        for p in ${ro[@]+"${ro[@]}"}; do c=$(canon "$p"); [ -e "$c" ] && printf '%s\n' --ro-bind "$c" "$c"; done
        for p in ${rw[@]+"${rw[@]}"} ${tmp_dirs[@]+"${tmp_dirs[@]}"}; do c=$(canon "$p"); [ -e "$c" ] && printf '%s\n' --bind "$c" "$c"; done
        printf '%s\n' --bind "$repo" "$repo"
        # A linked worktree's common dir (n-10ac72): read only, with this worktree's
        # writes bound over it. git replaces a ref by renaming <ref>.lock in the
        # same folder, and a bind of the file alone refuses that rename, so the
        # branch's folder is bound: a branch fleet/a also writes fleet/b beside it.
        # Not measured: no bubblewrap on this Mac (2026-11-28).
        git_common "$repo"
        if [ -n "$gc_common" ]; then
          printf '%s\n' --ro-bind "$gc_common" "$gc_common"
          printf '%s\n' --bind "$gc_common/objects" "$gc_common/objects" --bind "$gc_gitdir" "$gc_gitdir"
          seen=" "
          for p in ${gc_writes[@]+"${gc_writes[@]}"}; do
            case "$p" in *.lock) continue ;; esac
            c=$(dirname "$p")
            case "$seen" in *" $c "*) continue ;; esac
            seen="$seen$c "
            [ -d "$c" ] && printf '%s\n' --bind "$c" "$c"
          done
          for p in ${gc_write_dirs[@]+"${gc_write_dirs[@]}"}; do [ -d "$p" ] && printf '%s\n' --bind "$p" "$p"; done
        fi
        # Hidden even where a bind above covers them.
        denied_home | while IFS= read -r p; do
          if [ -d "$p" ]; then printf '%s\n' --tmpfs "$p"
          elif [ -e "$p" ]; then printf '%s\n' --ro-bind /dev/null "$p"; fi
        done
        find "$repo" -maxdepth 4 \( -name .git -o -name node_modules -o -name target \) -prune -o -type d -name brain -print 2>/dev/null | while IFS= read -r p; do
          printf '%s\n' --tmpfs "$p"
        done
        # n-a2a03b: the job's .env.backbone is hidden read only; a missing one cannot be
        # bound without making it, so the delegate's after-run check catches a new one.
        if [ -e "$repo/.env.backbone" ]; then printf '%s\n' --ro-bind /dev/null "$repo/.env.backbone"; fi
        # bubblewrap binds only what exists, and a read-only bind is the deny. A
        # path missing now is made empty first: kimi's config.toml is written by
        # delegate_kimi after this profile, so on a machine with none yet the
        # worker could rewrite its own deny rules, and the self-test's kimi
        # check went red on the first Linux runner with bubblewrap (issue #15).
        for p in ${deny_write[@]+"${deny_write[@]}"}; do
          c=$(canon "$p")
          [ -e "$c" ] || { mkdir -p "$(dirname "$c")" && : > "$c"; } 2>/dev/null || true
          [ -e "$c" ] && printf '%s\n' --ro-bind "$c" "$c"
        done
        # A view: the folder the link leads to, read only, at the link's place; its
        # brain/ and .env files hidden. Not measured: no bubblewrap on this Mac.
        for p in ${views[@]+"${views[@]}"}; do
          c=$(canon "$p"); [ -d "$c" ] || continue
          a=$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p")
          printf '%s\n' --ro-bind "$c" "$a"
          find "$c" -maxdepth 4 \( -name .git -o -name node_modules -o -name target \) -prune -o -type d -name brain -print 2>/dev/null | while IFS= read -r d; do
            printf '%s\n' --tmpfs "$a${d#"$c"}"
          done
          for f in .env .env.local .envrc .env.backbone; do [ -e "$c/$f" ] && printf '%s\n' --ro-bind /dev/null "$a/$f"; done
        done
        printf '%s\n' --chdir "$PWD"
      } > "$out"
    }
    cmd=${1:-}
    [ $# -gt 0 ] && shift
    case "$cmd" in
      tool) tool ;;
      bwrap-problem)
        # The probe's own error decides the advice: AppArmor is named only when
        # the restriction is on and bubblewrap said it was refused a user
        # namespace; any other failure is reported with what bubblewrap said.
        if [ "$(tool)" = bwrap ] && ! bwrap_err=$(bwrap --ro-bind / / true 2>&1 >/dev/null); then
          bwrap_err=$(printf '%s\n' "$bwrap_err" | grep -v '^[[:space:]]*$' | head -n 1 || true)
          if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ] \
            && printf '%s\n' "$bwrap_err" | grep -qiE 'uid map|gid map|RTM_NEWADDR|new namespace|unshare'; then
            echo 'AppArmor (kernel.apparmor_restrict_unprivileged_userns=1) blocks bubblewrap user namespaces.' \
              'In /etc/apparmor.d/bwrap, put abi <abi/4.0>, and include <tunables/global> on separate lines, followed by' \
              'profile bwrap /usr/bin/bwrap flags=(unconfined) { userns, include if exists <local/bwrap> }' \
              'with the two rules on separate lines. Load it with sudo apparmor_parser -r /etc/apparmor.d/bwrap'
          else
            echo "bubblewrap could not start a sandbox (bwrap --ro-bind / / true failed: ${bwrap_err:-no error text})"
          fi
        fi
        ;;
      profile)
        [ $# -ge 1 ] || die "_sandbox profile <out> --repo <dir> ..."
        out=$1; shift
        parse "$@"
        defaults
        case "$(tool)" in
          seatbelt) seatbelt_profile "$out" ;;
          bwrap) bwrap_profile "$out" ;;
          *) die "no operating-system sandbox here: macOS needs /usr/bin/sandbox-exec, Linux needs bubblewrap (bwrap). Install it, or set DELEGATE_SANDBOX=off to run this worker unsandboxed" ;;
        esac
        ;;
      *) die "_sandbox tool | bwrap-problem | profile <out> --repo <dir> ..." ;;
    esac

# The TCP listeners on this machine, one per line as "<pid> <command> <port>".
# With a folder, only those whose process runs inside it (its cwd). lsof sees
# the user's own processes; a machine without lsof prints nothing (n-a937f9).
[positional-arguments]
_listeners dir="":
    #!/usr/bin/env bash
    set -uo pipefail
    command -v lsof >/dev/null 2>&1 || exit 0
    want=""
    if [ -n "${1:-}" ]; then want=$(cd "$1" 2>/dev/null && pwd -P) || exit 0; fi
    cwd_of() {
      local c=""
      if [ -e "/proc/$1/cwd" ]; then c=$(readlink "/proc/$1/cwd" 2>/dev/null || true); fi
      if [ -z "$c" ]; then c=$(lsof -a -nP -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | sed -n 1p); fi
      printf '%s' "$c"
    }
    lsof -nP -iTCP -sTCP:LISTEN -Fpcn 2>/dev/null | LC_ALL=C awk '
      /^p/ { pid = substr($0, 2) }
      /^c/ { cmd = substr($0, 2); gsub(/[[:space:]]/, "_", cmd) }
      /^n/ { port = substr($0, 2); sub(/.*:/, "", port); key = pid " " port
             if (!(key in seen)) { seen[key] = 1; print pid " " cmd " " port } }
    ' | while read -r pid cmd port; do
      if [ -n "$want" ]; then
        c=$(cwd_of "$pid")
        [ -n "$c" ] || continue
        case "$c/" in "$want"/*) ;; *) continue ;; esac
      fi
      printf '%s %s %s\n' "$pid" "$cmd" "$port"
    done
    exit 0

# Runs a browser walk under one machine-wide lock, and closes the servers it
# started (n-a937f9). Walks run on fixed ports: two at once collide, and a
# server a dead walk left behind fails the next one for no reason. The lock is
# a folder, ${TMPDIR}/ai-backbone-walk.lock (AI_BACKBONE_WALK_LOCK names
# another), holding the holder's PID; a waiter says who holds it, and a lock
# whose PID is dead is taken over. On exit, a TCP listener that was not there
# before is killed by PID when the walk started it (its process group or
# parents) or it runs inside this repository. A stack.just walk recipe calls
# `just _walk-lock npx playwright test`.
[positional-arguments]
_walk-lock *cmd:
    #!/usr/bin/env bash
    set -uo pipefail
    [ $# -gt 0 ] || { echo "refuses: _walk-lock <command> [args]" >&2; exit 2; }
    tmpd=${TMPDIR:-/tmp}
    lock=${AI_BACKBONE_WALK_LOCK:-${tmpd%/}/ai-backbone-walk.lock}
    repo=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
    repo=$(cd "$repo" && pwd -P)
    listeners() { just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _listeners "$@"; }
    me=$$
    said=""
    while ! mkdir "$lock" 2>/dev/null; do
      holder=$(cat "$lock/pid" 2>/dev/null || true)
      if [ -z "$holder" ]; then
        # mkdir and the PID are two steps; a lock left between them for a
        # minute is a holder that died in that gap.
        if [ -n "$(find "$lock" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then holder=0; else sleep 1; continue; fi
      fi
      if [ "$holder" = 0 ] || ! kill -0 "$holder" 2>/dev/null; then
        # One waiter moves the stale lock aside; a lock that turns out to be
        # someone else's fresh one is put back.
        aside="$lock.stale.$me"
        if mv "$lock" "$aside" 2>/dev/null; then
          moved=$(cat "$aside/pid" 2>/dev/null || true)
          if [ -n "$moved" ] && [ "$moved" != "$holder" ] && kill -0 "$moved" 2>/dev/null; then
            mv "$aside" "$lock" 2>/dev/null || true
          else
            echo "walk lock: the holder ($holder) is gone; taking its lock"
            rm -rf "$aside"
          fi
        fi
        continue
      fi
      if [ "$said" != "$holder" ]; then
        echo "walk lock: waiting for $holder ($(cat "$lock/what" 2>/dev/null || echo 'a walk')) to finish"
        said=$holder
      fi
      sleep 1
    done
    echo "$me" > "$lock/pid"
    printf '%s: %s\n' "$repo" "$*" > "$lock/what"
    have_lsof=1
    command -v lsof >/dev/null 2>&1 || { have_lsof=0; echo "walk lock: lsof is missing, so the servers this walk starts are not closed"; }
    before=""
    if [ "$have_lsof" = 1 ]; then before=$(listeners | cut -d' ' -f1 | sort -u); fi
    mypg=$(ps -o pgid= -p "$me" 2>/dev/null | tr -d ' ')
    cpid=""
    # Started by this walk: in its process group, under it, or inside the repo.
    ours() {
      local p=$1 pg a n=0 c
      pg=$(ps -o pgid= -p "$p" 2>/dev/null | tr -d ' ')
      if [ -n "$mypg" ] && [ "$pg" = "$mypg" ]; then return 0; fi
      a=$p
      while [ -n "$a" ] && [ "$a" -gt 1 ] && [ "$n" -lt 64 ]; do
        if [ "$a" = "$me" ] || [ "$a" = "$cpid" ]; then return 0; fi
        a=$(ps -o ppid= -p "$a" 2>/dev/null | tr -d ' ')
        n=$((n+1))
      done
      c=""
      if [ -e "/proc/$p/cwd" ]; then c=$(readlink "/proc/$p/cwd" 2>/dev/null || true); fi
      if [ -z "$c" ]; then c=$(lsof -a -nP -p "$p" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | sed -n 1p); fi
      case "$c/" in "$repo"/*) return 0 ;; esac
      return 1
    }
    stop_cmd() {
      if [ -n "$cpid" ] && kill -0 "$cpid" 2>/dev/null; then
        pkill -TERM -P "$cpid" 2>/dev/null || true
        kill -TERM "$cpid" 2>/dev/null || true
      fi
    }
    cleanup() {
      trap - EXIT INT TERM
      stop_cmd
      if [ "$have_lsof" = 1 ]; then
        killed=""
        while read -r p c port; do
          [ -n "$p" ] || continue
          if printf '%s\n' "$before" | grep -qxF "$p"; then continue; fi
          ours "$p" || continue
          kill -TERM "$p" 2>/dev/null && echo "walk lock: closed $c (pid $p) on port $port"
          killed="$killed $p"
        done <<< "$(listeners)"
        for p in $killed; do
          n=0
          while kill -0 "$p" 2>/dev/null && [ "$n" -lt 30 ]; do sleep 0.1; n=$((n+1)); done
          kill -KILL "$p" 2>/dev/null || true
        done
      fi
      if [ "$(cat "$lock/pid" 2>/dev/null || true)" = "$me" ]; then rm -rf "$lock"; fi
    }
    trap cleanup EXIT
    trap 'stop_cmd; exit 130' INT
    trap 'stop_cmd; exit 143' TERM
    # In the background so its PID is known; stdin stays the walk's own.
    "$@" <&0 &
    cpid=$!
    wait "$cpid"
    rc=$?
    exit "$rc"

# The cost is the last opencode run's, when the log has one.
# Whether a job of this project is running, its last report, and the open delegate branches
[group('session')]
[no-exit-message]
delegate-status:
    #!/usr/bin/env bash
    set -euo pipefail
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "refuses: not a git repository"; exit 1; }
    # n-20e061: a command without --standalone starts the background service.
    # `service status` rejects that flag (measured: "Unrecognized flag").
    # Stopped prints `stopped`. Anything else is a live server, a URL.
    oc_bin=""
    if command -v opencode >/dev/null 2>&1; then oc_bin=$(command -v opencode)
    elif [ -x "$HOME/.opencode/bin/opencode" ]; then oc_bin="$HOME/.opencode/bin/opencode"; fi
    if [ -n "$oc_bin" ]; then
      oc_state=$("$oc_bin" service status 2>/dev/null || true)
      oc_state=${oc_state//[[:space:]]/}
      if [ -n "$oc_state" ] && [ "$oc_state" != stopped ]; then
        echo "opencode service is running: a command without --standalone resumes its sessions"
      fi
    fi
    top=$(git rev-parse --show-toplevel)
    dir=$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-dir "$top")
    lock="$dir/running"
    if [ -f "$lock/pid" ]; then
      pid=$(cat "$lock/pid" 2>/dev/null || true)
      br=$(cat "$lock/branch" 2>/dev/null || true)
      if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then echo "job: running on ${br:-unknown}"
      else echo "job: none"; fi
    else
      echo "job: none"
    fi
    echo
    echo "last report:"
    latest=""
    if [ -d "$dir" ]; then
      for f in "$dir"/*.log; do
        [ -f "$f" ] || continue
        if [ -z "$latest" ] || [ "$f" -nt "$latest" ]; then latest=$f; fi
      done
    fi
    if [ -n "$latest" ]; then
      # kimi's log is stream-json. The last report is assistant content, the
      # same text delegate printed (spec 040). Any other log is tailed as-is.
      if grep -q '"role":"assistant"' "$latest" 2>/dev/null; then
        kimi_text=$(perl -MJSON::PP -e 'my $text = ""; while (<>) { my $obj = eval { JSON::PP->new->utf8->decode($_) }; next unless ref($obj) eq "HASH"; next unless ($obj->{role} // "") eq "assistant"; my $c = $obj->{content}; next unless defined $c && $c ne ""; $text .= $c; $text .= "\n" unless $text =~ /\n\z/; } print $text;' "$latest" 2>/dev/null || true)
        if [ -n "$kimi_text" ]; then printf '%s' "$kimi_text" | tail -n 15
        else tail -n 15 "$latest"; fi
      else
        tail -n 15 "$latest"
      fi
      # The last cost line is the run's own sum (spec 038). A grok or claude
      # log has none, and then this line is left off.
      cost_line=""
      while IFS= read -r line; do
        case "$line" in
          'cost: $'*) cost_line=$line ;;
        esac
      done < "$latest"
      if [ -n "$cost_line" ]; then echo "last run: $cost_line"; fi
    else echo none; fi
    echo
    echo "open branches:"
    # No heredoc: just 1.59.0 fails to parse `$(… --format)` on its own line
    # inside one (measured, "unknown start of token").
    branches=$(git for-each-ref refs/heads/delegate/ --format='%(refname:short)')
    if [ -n "$branches" ]; then printf '%s\n' "$branches"; else echo none; fi

# Refuses when that is not a fast-forward, and leaves the branch. A worktree
# on main is not switched onto a lane. A busy base detaches the lane (n-67267f).
# Fast-forward the default branch onto a delegate branch, then delete it.
[group('session')]
[no-exit-message]
[positional-arguments]
delegate-accept branch="": (_requires-wsl "delegate-accept")
    #!/usr/bin/env bash
    set -euo pipefail
    # Spec 048: in a group or forks shell the argument may name the repository
    # instead of the branch — `just delegate-accept <name>` accepts that
    # repository's own delegate branch, the single one or a refusal naming
    # them. The accept then runs inside repos/<name>/, so every check below
    # (a running job, a clean tree, the fast-forward, the branch's recorded
    # base, the signing, the delete) reads that repository, not the shell;
    # this is the same route just delegate takes to start the job there. The
    # flag keeps the re-run from routing a second time, and `delegate/<...>`
    # keeps its branch meaning in every layout, as does a name that is no
    # repository: it is refused below as before. The layout is read with the
    # same grep as `just _layout`, not by calling it: an accept can run in a
    # checkout with no justfile at all, and a bare `just` there would die
    # before the routing is even considered.
    if [ -z "${AI_BACKBONE_GROUP_ACCEPT:-}" ] \
       && grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"(group|forks)"' .ai-backbone/project.toml; then
      want="${1:-}"
      case "$want" in
        ""|delegate/*) ;;
        *)
          repo_name="${want#repos/}"
          case "$repo_name" in
            ""|.|..|*/*|*[!A-Za-z0-9._-]*) ;;
            *)
              if git -C "repos/$repo_name" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                shell_root=$(pwd -P)
                repo_root=$(cd "repos/$repo_name" && pwd -P)
                # The group's [repos.<name>] table may say accept = "squash"
                # for a repository that carries no backbone files of its own.
                group_mode=$(awk -v want="[repos.$repo_name]" '
                  /^[[:space:]]*\[/ { t=$0; gsub(/[[:space:]]/, "", t); intab=(t==want); next }
                  intab && /^[[:space:]]*accept[[:space:]]*=/ { s=$0; sub(/^[^=]*=[[:space:]]*"/, "", s); sub(/".*/, "", s); print s; exit }
                ' .ai-backbone/project.toml 2>/dev/null || true)
                export AI_BACKBONE_GROUP_ACCEPT_MODE="$group_mode"
                export AI_BACKBONE_GROUP_ACCEPT=1
                exec just -f "$shell_root/Justfile" -d "$repo_root" delegate-accept
              fi ;;
          esac ;;
      esac
    fi
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "refuses: not a git repository"; exit 1; }
    # n-683f69: the reference-transaction hook is what refuses a merge. Empty
    # hooks skip it, so they are used only after this check finds no running
    # job. A running job's hook is never removed or skipped, and nothing else
    # changes until that is known.
    top=$(git rev-parse --show-toplevel)
    lock="$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-dir "$top")/running"
    if [ -f "$lock/pid" ]; then
      pid=$(cat "$lock/pid" 2>/dev/null || true)
      if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        echo "refuses: a job is running"
        exit 1
      fi
    fi
    if [ -n "$(git status --porcelain)" ]; then echo "refuses: the working tree is not clean"; exit 1; fi
    # Leftover core.hooksPath from a dead job's reference-transaction hook
    # refuses a multi-commit fast-forward (new tip's first parent is not the
    # old tip) and leaves the index staged. Empty hooks for this recipe, and
    # drop a stale delegate hooksPath, only because no job is running.
    emptyhooks=$(mktemp -d)
    trap 'rm -rf "$emptyhooks"' EXIT
    emptyhooks_git=$emptyhooks
    git_nh() { git -c core.hooksPath="$emptyhooks_git" "$@"; }
    git_nhC() { git -C "$1" -c core.hooksPath="$emptyhooks_git" "${@:2}"; }
    clear_stale_delegate_hooks() {
      local repo="${1:-.}" hp lockdir pid
      hp=$(git -C "$repo" config --worktree --get core.hooksPath 2>/dev/null || true)
      case "$hp" in
        "$HOME/.cache/ai-backbone/delegate/"*.hooks|*ai-backbone/delegate/*.hooks|*ai-backbone\\delegate\\*.hooks)
          lockdir="$(just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _delegate-dir "$(git -C "$repo" rev-parse --show-toplevel)")/running"
          pid=$(cat "$lockdir/pid" 2>/dev/null || true)
          if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
            git -C "$repo" config --worktree --unset core.hooksPath || true
          fi
          ;;
      esac
    }
    restore_accept_tree() {
      local there=$1 orig=$2
      git_nhC "$there" merge --abort >/dev/null 2>&1 || true
      git_nhC "$there" reset --hard "$orig" >/dev/null 2>&1 || true
    }
    default_branch() {
      local d
      d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
      d=${d#origin/}
      if [ -n "$d" ] && git show-ref --verify --quiet "refs/heads/$d"; then printf '%s' "$d"; return; fi
      if git show-ref --verify --quiet refs/heads/main; then printf 'main'; return; fi
      if git show-ref --verify --quiet refs/heads/master; then printf 'master'; return; fi
      git symbolic-ref -q --short HEAD
    }
    default=$(default_branch)
    branch="${1:-}"
    if [ -z "$branch" ]; then
      branch=$(git for-each-ref refs/heads/delegate/ --format='%(refname:short)')
      n=$(printf '%s\n' "$branch" | grep -c . || true)
      if [ "$n" -eq 0 ]; then echo "refuses: no delegate branch"; exit 1; fi
      if [ "$n" -gt 1 ]; then echo "refuses: name the branch ($(printf '%s' "$branch" | tr '\n' ' '))"; exit 1; fi
    fi
    case "$branch" in
      delegate/*) ;;
      *) echo "refuses: $branch is not a delegate branch"; exit 1 ;;
    esac
    git show-ref --verify --quiet "refs/heads/$branch" || { echo "refuses: no branch $branch"; exit 1; }
    # Recorded when the job started from DELEGATE_BASE. Absent, the default.
    onto=$default
    recorded=$(git config --get "branch.${branch}.delegateBase" 2>/dev/null || true)
    # n-466fdf: a base recorded as the branch itself is no base. Accept onto
    # the default instead, so the default moves and the commits are signed.
    if [ -n "$recorded" ] && [ "$recorded" != "$branch" ]; then onto=$recorded; fi
    # The default falls back to HEAD in a checkout with no main or master,
    # and that is this branch when the checkout is on it: "accepted X onto X"
    # merged nothing. Refuse instead.
    if [ "$onto" = "$branch" ]; then
      echo "refuses: $branch has no base to be accepted onto here (no default branch in this checkout); checkout the default branch, then accept"
      exit 1
    fi
    git show-ref --verify --quiet "refs/heads/$onto" || { echo "refuses: base branch $onto does not exist"; exit 1; }
    if ! git merge-base --is-ancestor "$onto" "$branch"; then
      echo "refuses: $branch is not a fast-forward of $onto"; exit 1
    fi
    # How the base takes the branch: ff (the default) moves it onto the
    # branch's commits; squash puts one new commit with the branch's tree on
    # it, for a repository whose main takes one commit per change. The desk
    # sets DELEGATE_ACCEPT; otherwise the project's own project.toml says
    # accept = "squash" (outside any [repos.*] table), otherwise the group
    # shell's [repos.<name>] table when the accept was routed from there.
    accept_mode=${DELEGATE_ACCEPT:-}
    if [ -z "$accept_mode" ]; then
      accept_mode=$(awk '
        /^[[:space:]]*\[/ { t=$0; gsub(/[[:space:]]/, "", t); skip=(t ~ /^\[repos\./); next }
        !skip && /^[[:space:]]*accept[[:space:]]*=/ { s=$0; sub(/^[^=]*=[[:space:]]*"/, "", s); sub(/".*/, "", s); print s; exit }
      ' "$top/.ai-backbone/project.toml" 2>/dev/null || true)
    fi
    if [ -z "$accept_mode" ]; then accept_mode=${AI_BACKBONE_GROUP_ACCEPT_MODE:-}; fi
    if [ -z "$accept_mode" ]; then accept_mode=ff; fi
    case "$accept_mode" in
      ff|squash) ;;
      *) echo "refuses: accept mode $accept_mode is neither squash nor ff"; exit 1 ;;
    esac
    # n-9a2335: show every unnamed addition before signing or moving the base.
    # A new top-level file is never accepted unless the task text names it.
    task=$(git config --get "branch.${branch}.delegateTask" 2>/dev/null || true)
    added="$emptyhooks/added"
    unasked="$emptyhooks/unasked"
    git diff --name-only --diff-filter=A "$onto..$branch" > "$added"
    : > "$unasked"
    unnamed_top=0
    while IFS= read -r added_path; do
      [ -n "$added_path" ] || continue
      if ! grep -Fq -- "$added_path" <<< "$task"; then
        printf '%s\n' "$added_path" >> "$unasked"
        case "$added_path" in */*) ;; *) unnamed_top=1 ;; esac
      fi
    done < "$added"
    if [ -s "$unasked" ]; then
      echo "files added that the task does not name:"
      sed 's/^/  /' "$unasked"
    fi
    if [ "$unnamed_top" -eq 1 ]; then
      echo "refuses: the branch adds a top-level file the task does not name"
      exit 1
    fi
    # Spec 042: who wrote what lands on the base. Read before the branch and
    # its config go. A branch started before the record existed falls back to
    # the desk's WORKER; with neither, its commits count as the desk's.
    accept_workers=$(git config --get-all "branch.${branch}.delegateWorker" 2>/dev/null | tr '\n' ',' || true)
    accept_workers=${accept_workers%,}
    if [ -z "$accept_workers" ]; then
      case "${WORKER:-}" in ""|off) ;; *) accept_workers=$WORKER ;; esac
    fi
    accept_from=$(git rev-parse "refs/heads/$onto")
    here=$(git symbolic-ref -q --short HEAD || echo "no branch")
    here_top=$(git rev-parse --show-toplevel)
    # n-67267f: fast-forward the base where it lives. Do not switch a worktree
    # that is on main onto a lane. Only this worktree leaves its delegate branch;
    # another worktree is left as it is (26.11.8).
    canon() { if [ -z "$1" ]; then return 0; fi; (cd "$1" && pwd -P); }
    worktree_of() {
      # The assignment has to sit on perl. On the git command it never reaches
      # the other side of the pipe, and every worktree looks empty (n-67267f).
      git worktree list --porcelain | DELEGATE_WANT="refs/heads/$1" perl -ne '
        if (/^worktree (.*)/) { $wt = $1 }
        elsif (/^branch (.+)/ && $1 eq $ENV{DELEGATE_WANT}) { print "$wt\n" }
      '
    }
    onto_wt=$(canon "$(worktree_of "$onto")")
    branch_wt=$(canon "$(worktree_of "$branch")")
    here_top=$(canon "$here_top")
    clear_stale_delegate_hooks .
    if [ -n "$onto_wt" ]; then clear_stale_delegate_hooks "$onto_wt"; fi
    if [ -n "$branch_wt" ]; then clear_stale_delegate_hooks "$branch_wt"; fi
    if [ -n "$branch_wt" ] && [ -n "$(git -C "$branch_wt" status --porcelain)" ]; then
      echo "refuses: the worktree on $branch is not clean"; exit 1
    fi
    if [ -n "$onto_wt" ] && [ "$onto_wt" != "$branch_wt" ] && [ -n "$(git -C "$onto_wt" status --porcelain)" ]; then
      echo "refuses: the worktree on $onto is not clean"; exit 1
    fi
    # n-afbc90: the worker left unsigned commits. Sign them here, after the
    # work has been read, and do not move the base until every one carries a
    # signature. The mark stays until the base has moved.
    # Measured on git 2.56.0: `rebase -S` on a branch already ahead of its
    # base says "up to date" and never calls the signer. `-f` replays the
    # commits, so a signer that fails stops halfway and leaves rebase-merge.
    # %G? is N when gpg.ssh.allowedSignersFile is unset even if the commit
    # has a gpgsig line, so the check reads the commit object.
    # A squash accept signs its one new commit below instead.
    if [ "$accept_mode" = ff ] && [ "$(git config --get "branch.${branch}.delegateUnsigned" 2>/dev/null || true)" = 1 ]; then
      sign_now=$(git config --get commit.gpgsign 2>/dev/null || true)
      case "$sign_now" in
        true|TRUE|yes|YES|on|ON|1)
          sign_dir=$here_top
          if [ -n "$branch_wt" ]; then sign_dir=$branch_wt; fi
          if [ "$(git -C "$sign_dir" symbolic-ref -q --short HEAD || true)" != "$branch" ]; then
            echo "refuses: could not sign"
            exit 1
          fi
          if ! git_nhC "$sign_dir" rebase -S -f "$onto" >/dev/null 2>&1; then
            git_nhC "$sign_dir" rebase --abort >/dev/null 2>&1 || true
            echo "refuses: could not sign"
            exit 1
          fi
          sign_rb=$(git -C "$sign_dir" rev-parse --git-path rebase-merge)
          # [A-Za-z]:* also takes a name like a:b; git never answers that for these queries.
          case "$sign_rb" in /*|[A-Za-z]:*) ;; *) sign_rb="$sign_dir/$sign_rb" ;; esac
          sign_ra=$(git -C "$sign_dir" rev-parse --git-path rebase-apply)
          case "$sign_ra" in /*|[A-Za-z]:*) ;; *) sign_ra="$sign_dir/$sign_ra" ;; esac
          if [ -d "$sign_rb" ] || [ -d "$sign_ra" ]; then
            git_nhC "$sign_dir" rebase --abort >/dev/null 2>&1 || true
            echo "refuses: could not sign"
            exit 1
          fi
          sign_missing=0
          for sign_sha in $(git rev-list "${onto}..${branch}"); do
            # Headers only. A pipe into grep -q under pipefail reports a
            # signature as missing: grep closes the pipe early.
            sign_body=$(git cat-file -p "$sign_sha")
            sign_head=${sign_body%%$'\n\n'*}
            case "$sign_head" in
              *gpgsig\ *) ;;
              *) sign_missing=1; break ;;
            esac
          done
          if [ "$sign_missing" -eq 1 ]; then
            echo "refuses: could not sign"
            exit 1
          fi
          ;;
      esac
    fi
    # Squash: one commit on the base carrying the branch tip's tree, made with
    # this repository's identity and signed when commit.gpgsign is on. The
    # base then fast-forwards onto it exactly as onto the branch in ff mode.
    target=$branch
    branch_tip=$(git rev-parse "refs/heads/$branch")
    squash_line=""
    if [ "$accept_mode" = squash ]; then
      squash_n=$(git rev-list --count "${onto}..${branch}")
      if [ "$squash_n" -eq 1 ]; then
        squash_msg=$(git log -1 --format=%s "$branch_tip")
      else
        squash_title=""
        while IFS= read -r task_line; do
          task_line="${task_line#"${task_line%%[![:space:]]*}"}"
          [ -n "$task_line" ] || continue
          squash_title=${task_line#Title: }
          break
        done <<< "$task"
        if [ -z "$squash_title" ]; then squash_title="Accept $branch"; fi
        squash_msg="$squash_title"$'\n\n'"Squashed commits:"$'\n'"$(git log --reverse --format='- %s' "${onto}..${branch_tip}")"
      fi
      squash_sign=""
      case "$(git config --get commit.gpgsign 2>/dev/null || true)" in
        true|TRUE|yes|YES|on|ON|1) squash_sign=1 ;;
      esac
      squash_parent=$(git rev-parse "refs/heads/$onto")
      if [ -n "$squash_sign" ]; then
        squash_sha=$(printf '%s\n' "$squash_msg" | git_nh commit-tree -S -p "$squash_parent" -F - "${branch_tip}^{tree}" 2>/dev/null) || { echo "refuses: could not sign"; exit 1; }
        squash_body=$(git cat-file -p "$squash_sha")
        case "${squash_body%%$'\n\n'*}" in
          *gpgsig\ *) ;;
          *) echo "refuses: could not sign"; exit 1 ;;
        esac
      else
        squash_sha=$(printf '%s\n' "$squash_msg" | git_nh commit-tree --no-gpg-sign -p "$squash_parent" -F - "${branch_tip}^{tree}") \
          || { echo "refuses: could not make the squash commit"; exit 1; }
      fi
      target=$squash_sha
      if [ "$squash_n" -eq 1 ]; then squash_word=commit; else squash_word=commits; fi
      squash_line="squashed $squash_n $squash_word into $(git rev-parse --short "$squash_sha")"
    fi
    # A dirty tree after the fast-forward is a concurrent edit or a bug.
    # Say what it is and leave it. Do not reset it away.
    dirty_after_ff() {
      local there=$1 dirt
      dirt=$(git -C "$there" status --porcelain)
      if [ -n "$dirt" ]; then
        echo "refuses: the tree is dirty after the fast-forward"
        printf '%s\n' "$dirt"
        exit 1
      fi
    }
    ff_there() {
      local orig
      orig=$(git -C "$1" rev-parse HEAD)
      if ! git_nhC "$1" merge --ff-only "$target" >/dev/null 2>&1; then
        restore_accept_tree "$1" "$orig"
        echo "refuses: $branch is not a fast-forward of $onto"; exit 1
      fi
      dirty_after_ff "$1"
    }
    if [ -n "$onto_wt" ]; then
      ff_there "$onto_wt"
    elif [ "$branch_wt" = "$here_top" ] || [ "$here" = "$onto" ]; then
      orig_here=$(git rev-parse HEAD)
      if [ "$here" != "$onto" ]; then git_nh checkout -q "$onto"; fi
      if ! git_nh merge --ff-only "$target" >/dev/null 2>&1; then
        git_nh merge --abort >/dev/null 2>&1 || true
        git_nh reset --hard "$orig_here" >/dev/null 2>&1 || true
        if [ "$here" != "$onto" ] && [ -n "$here" ] && [ "$here" != "no branch" ]; then
          git_nh checkout -q "$here" >/dev/null 2>&1 || true
        fi
        echo "refuses: $branch is not a fast-forward of $onto"; exit 1
      fi
      dirty_after_ff "$here_top"
    else
      git_nh update-ref "refs/heads/$onto" "$(git rev-parse "$target")"
    fi
    # The base has moved. Clear the unsigned mark only now.
    git config --unset "branch.${branch}.delegateUnsigned" || true
    # One line per commit that reached the base, as it is there now (signed
    # or squashed): sha, workers, branch. In the common git dir, so every
    # worktree of the repository writes and reads the same file. A ledger
    # that cannot be written does not fail the accept.
    if [ -n "$accept_workers" ]; then
      ledger_dir="$(git rev-parse --path-format=absolute --git-common-dir)/ai-backbone"
      if mkdir -p "$ledger_dir" 2>/dev/null; then
        git rev-list "${accept_from}..refs/heads/${onto}" 2>/dev/null | while IFS= read -r landed; do
          printf '%s\t%s\t%s\n' "$landed" "$accept_workers" "$branch"
        done >> "$ledger_dir/accepted" || true
      fi
    fi
    # Switch this worktree off the lane before deleting it. A busy base means
    # detaching here; another worktree keeps its branch (26.11.8).
    branch_wt=$(canon "$(worktree_of "$branch")")
    if [ "$branch_wt" = "$here_top" ]; then
      onto_wt=$(canon "$(worktree_of "$onto")")
      if [ -z "$onto_wt" ] || [ "$onto_wt" = "$branch_wt" ]; then
        git_nhC "$branch_wt" checkout -q "$onto"
      else
        git_nhC "$branch_wt" checkout -q --detach "$onto"
      fi
    fi
    # -d compares with HEAD. Run it where the base is checked out (n-67267f).
    # Cleanup never undoes an accept: a checked-out or otherwise refused branch
    # stays, with one line saying so (26.11.8).
    onto_wt=$(canon "$(worktree_of "$onto")")
    delete_accepted_branch() {
      # The squashed branch is not merged, so -d would refuse it. Its tree is
      # on the base now; delete it only if no worktree has it and its tip is
      # still the one squashed, and drop its config as -d does.
      if [ "$accept_mode" = squash ]; then
        if [ -n "$(worktree_of "$branch")" ]; then return 1; fi
        git_nh update-ref -d "refs/heads/$branch" "$branch_tip" >/dev/null 2>&1 || return 1
        git config --remove-section "branch.$branch" >/dev/null 2>&1 || true
        return 0
      fi
      if [ -n "$onto_wt" ]; then
        git_nhC "$onto_wt" branch -d "$branch" >/dev/null 2>&1
      else
        git_nh branch -d "$branch" >/dev/null 2>&1
      fi
    }
    if ! delete_accepted_branch; then
      if [ -n "$(worktree_of "$branch")" ]; then
        echo "kept $branch (checked out in another worktree)"
      else
        echo "kept $branch (git branch -d refused)"
      fi
    fi
    dirty_after_ff "$here_top"
    if [ -n "$squash_line" ]; then echo "$squash_line"; fi
    echo "accepted $branch onto $onto"
    # The code map of the checkout that now holds the work, in the background.
    if [ -n "$onto_wt" ]; then
      just --justfile "{{justfile()}}" --working-directory "$(pwd -W 2>/dev/null || pwd)" _map-after "$onto_wt" "$accept_from" "refs/heads/$onto" || true
    fi
    # The project's vault, after the accept has succeeded. One line. A copy
    # that cannot be written does not fail the accept (n-a931f8).
    just _vault-copy quiet || true

# A manager has no terminal: --yes or DELEGATE_YES=1 answers the question.
# Without them it is still asked once, and a closed stdin keeps the branch.
# Ask once, then delete a delegate branch
[group('session')]
[no-exit-message]
[positional-arguments]
delegate-drop branch="": (_requires-wsl "delegate-drop")
    #!/usr/bin/env bash
    set -euo pipefail
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "refuses: not a git repository"; exit 1; }
    if [ -n "$(git status --porcelain)" ]; then echo "refuses: the working tree is not clean"; exit 1; fi
    default_branch() {
      local d
      d=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
      d=${d#origin/}
      if [ -n "$d" ] && git show-ref --verify --quiet "refs/heads/$d"; then printf '%s' "$d"; return; fi
      if git show-ref --verify --quiet refs/heads/main; then printf 'main'; return; fi
      if git show-ref --verify --quiet refs/heads/master; then printf 'master'; return; fi
      git symbolic-ref -q --short HEAD
    }
    default=$(default_branch)
    branch=""
    yes=0
    if [ "${DELEGATE_YES:-}" = 1 ]; then yes=1; fi
    for a in "$@"; do
      case "$a" in
        --yes) yes=1 ;;
        -*) echo "refuses: unknown option $a"; exit 1 ;;
        *)
          if [ -n "$branch" ]; then echo "refuses: name one branch"; exit 1; fi
          branch=$a
          ;;
      esac
    done
    if [ -z "$branch" ]; then
      branch=$(git for-each-ref refs/heads/delegate/ --format='%(refname:short)')
      n=$(printf '%s\n' "$branch" | grep -c . || true)
      if [ "$n" -eq 0 ]; then echo "refuses: no delegate branch"; exit 1; fi
      if [ "$n" -gt 1 ]; then echo "refuses: name the branch ($(printf '%s' "$branch" | tr '\n' ' '))"; exit 1; fi
    fi
    case "$branch" in
      delegate/*) ;;
      *) echo "refuses: $branch is not a delegate branch"; exit 1 ;;
    esac
    git show-ref --verify --quiet "refs/heads/$branch" || { echo "refuses: no branch $branch"; exit 1; }
    # The same record accept reads. Dropping the branch returns there.
    onto=$default
    recorded=$(git config --get "branch.${branch}.delegateBase" 2>/dev/null || true)
    if [ -n "$recorded" ]; then onto=$recorded; fi
    if [ "$yes" -eq 0 ]; then
      printf 'Delete %s? [y/N]\n' "$branch"
      ans=""
      read -r ans || true
      case "$ans" in
        y|Y|yes|YES) ;;
        *) echo "kept $branch"; exit 1 ;;
      esac
    fi
    here=$(git symbolic-ref -q --short HEAD || echo "no branch")
    if [ "$here" = "$branch" ]; then
      git show-ref --verify --quiet "refs/heads/$onto" || { echo "refuses: base branch $onto does not exist"; exit 1; }
      git checkout -q "$onto"
    fi
    git branch -D "$branch" >/dev/null
    echo "dropped $branch"

# The fleet (spec 050): many `just delegate` jobs from a queue, on one machine.
# `just fleet` prints one page: running jobs, queues, today's events. `init`
# writes .ai-backbone/fleet.conf from the backbone's example; `dispatch` runs
# one pass of the dispatcher; `govern` one pass of the quota governor; `monitor`
# one pass of the system monitor (load, memory, disk); `regate <repo> <branch> [gate]` gates a kept branch again on a quiet machine
# and accepts it on green; `wait <job>` returns when that job's lane has ended.
# The backbone's docs/fleet.md has the config and the job format.
# The fleet: one page (spec 050) · just fleet init|dispatch|govern|monitor|regate <repo> <branch>|wait <job>
[group('session')]
[no-exit-message]
[positional-arguments]
fleet *args: (_requires-wsl "fleet")
    #!/usr/bin/env bash
    set -uo pipefail
    export FLEET_CONF="${FLEET_CONF:-$PWD/.ai-backbone/fleet.conf}"
    if [ "${1:-}" = init ] && [ -z "${FLEET_EXAMPLE:-}" ]; then
      if [ -n "$(just _is-backbone)" ]; then src=$PWD; else src=$(just _backbone 2>/dev/null) || src=""; fi
      export FLEET_EXAMPLE="${src:+$src/.ai-backbone/examples/fleet.conf}"
    fi
    exec bash .ai-backbone/fleet.sh "$@"

# The fleet's timers (spec 050): the dispatcher and the system monitor every
# minute and the quota governor every five, for this user, as launchd agents in
# ~/Library/LaunchAgents on macOS, systemd user services and timers in
# ~/.config/systemd/user on Linux, or Task Scheduler tasks on Windows (Git Bash,
# issue #28) whose scripts sit in the fleet's state. Running it again rewrites only
# what changed. It prints each file it wrote and where the logs go; the list
# of files is kept in the fleet's state, for fleet-uninstall.
# The fleet's timers: dispatcher and monitor every minute, quota governor every 5 (launchd, systemd or Task Scheduler) · just fleet-install
[group('session')]
[no-exit-message]
fleet-install:
    #!/usr/bin/env bash
    set -uo pipefail
    export FLEET_CONF="${FLEET_CONF:-$PWD/.ai-backbone/fleet.conf}"
    exec bash .ai-backbone/fleet.sh install

# Removes exactly what fleet-install wrote, and unloads it; running lanes end
# on their own. Running it again with nothing installed says so.
# Removes the fleet's timers, exactly what fleet-install wrote · just fleet-uninstall
[group('session')]
[no-exit-message]
fleet-uninstall:
    #!/usr/bin/env bash
    set -uo pipefail
    exec bash .ai-backbone/fleet.sh uninstall

# Waits for the fleet's next STOP, READY, LANE DONE, PUSH-WARN, QUOTA-STOP,
# QUOTA-SPARE, QUOTA-HOLD, DISK-LOW or WATCH line, prints it and exits, so a managing
# session that runs it in the background is woken. It reads fleet.log from
# where it started, never an older line, and never a process list.
# Waits for the fleet's next event a managing session must see, prints it and exits · just fleet-watch
[group('session')]
[no-exit-message]
fleet-watch: (_requires-wsl "fleet-watch")
    #!/usr/bin/env bash
    set -uo pipefail
    export FLEET_CONF="${FLEET_CONF:-$PWD/.ai-backbone/fleet.conf}"
    exec bash .ai-backbone/fleet.sh watch

# The maintainer's one screen (the owner asked for it on 2026-11-28): short
# markdown tables in brain_lang (Turkish headings when it is tr) for the lanes
# running now, each pool's next five jobs, the limits (quota, disk, a hot
# machine), what waits for the maintainer's word (draft specs, notes whose
# status says a decision waits), the lines of brain/owner-tasks.md, the last
# 24 hours' accepted and stopped jobs, and one suggestion. With no fleet config
# only the live lanes are left of the fleet's sections. --json prints the same as one object. A
# project's own sections: a panel-extra recipe in its Justfile, whose output
# goes at the end. fleet.sh draws it; docs/fleet.md says what each row reads.
# The maintainer's one screen: lanes, queues, limits, what waits on you, the last day, one suggestion · just panel [--json]
[group('session')]
[no-exit-message]
[positional-arguments]
panel *args:
    #!/usr/bin/env bash
    set -uo pipefail
    export FLEET_CONF="${FLEET_CONF:-$PWD/.ai-backbone/fleet.conf}"
    extra=""
    if just --justfile "{{justfile()}}" --summary 2>/dev/null | tr ' ' '\n' | grep -qx panel-extra; then
      extra=$(mktemp) || exit 1
      trap 'rm -f "$extra"' EXIT
      just --justfile "{{justfile()}}" panel-extra > "$extra" 2>&1 || echo "(just panel-extra failed: exit $?)" >> "$extra"
    fi
    PANEL_PY=$(just --justfile "{{justfile()}}" _py)
    export PANEL_EXTRA="$extra" PANEL_PY PANEL_ROOT="$PWD"
    bash "{{source_directory()}}/fleet.sh" panel "$@"

# review.toml names the reviewers. Each commit's author is the worker
# delegate-accept recorded for it, else the desk's model. The secret scan runs
# before any call; each lens is one read-only call; the findings, all
# unverified, go to docs/reviews/<YYYY>-W<ww>-<reviewer>.md. The helper sits
# next to this file, so a project whose Justfile imports the core finds it.
# Review main since the last review with a model that wrote none of it: three lenses, one report (spec 042) · just review-week --dry-run
[group('session')]
[no-exit-message]
[positional-arguments]
review-week *args:
    #!/usr/bin/env bash
    set -uo pipefail
    py=$(just --justfile "{{justfile()}}" _py)
    exec "$py" "{{source_directory()}}/review.py" --justfile "{{justfile()}}" "$@"

# Have a fresh, read-only agent read a spec or task text and flag what it had to guess (issue #47) · just fresh-read docs/specs/001-foo.md
[group('session')]
[no-exit-message]
[positional-arguments]
fresh-read file="":
    #!/usr/bin/env bash
    set -uo pipefail
    py=$(just --justfile "{{justfile()}}" _py)
    exec "$py" "{{source_directory()}}/review.py" fresh-read --justfile "{{justfile()}}" -- "${1:-}"

# Spec 042, question 1: the desk is reminded once a week, at session start. A
# project whose review.toml says cadence weekly (the default) hears one line
# when the commit named in docs/reviews/.last-review is more than seven days
# old by its committer date, or names no commit here, or when there is no such
# file yet. per-release, no review.toml, or a fresh review: nothing. Never
# fails: session-start goes on whatever this finds. date +%s and git's %ct
# are the same on macOS and Linux, so no GNU-only date flag is needed.
_review-due:
    #!/usr/bin/env bash
    set -uo pipefail
    [ -f review.toml ] || exit 0
    cadence=$(awk '
      { sub(/\r$/, "") }
      /^[ \t]*\[/ { inreview = ($0 ~ /^[ \t]*\[review\][ \t]*(#.*)?$/); next }
      inreview && /^[ \t]*cadence[ \t]*=/ {
        v = $0; sub(/^[^=]*=[ \t]*/, "", v); sub(/[ \t]*#.*$/, "", v); gsub(/["\047 \t]/, "", v); print v; exit
      }' review.toml 2>/dev/null || true)
    [ "${cadence:-weekly}" = weekly ] || exit 0
    last=docs/reviews/.last-review
    if [ ! -f "$last" ]; then
      echo "Review: a first weekly review is due (no $last yet) -> just review-week"
      exit 0
    fi
    sha=$(awk 'NF { print $1; exit }' "$last" 2>/dev/null || true)
    at=""
    [ -z "$sha" ] || at=$(git show -s --format=%ct "$sha^{commit}" -- 2>/dev/null | head -n 1 || true)
    case "$at" in
      ''|*[!0-9]*)
        echo "Review: a weekly review is due ($last names ${sha:-nothing}, which is not a commit here) -> just review-week"
        exit 0 ;;
    esac
    now=$(date +%s)
    days=$(( (now - at) / 86400 ))
    if [ $(( now - at )) -gt $(( 7 * 86400 )) ]; then
      echo "Review: a weekly review is due, the last one ended at ${sha:0:7}, $days days ago -> just review-week"
    fi

# Start a spec for an idea: docs/specs/NNN-<name>.md, written before the code
[group('session')]
[positional-arguments]
spec name title="":
    #!/usr/bin/env bash
    set -euo pipefail
    name="$1"
    spec_dir=docs/specs
    if [ "$(just _layout)" = group ]; then
      just _group-init
      if [ -n "${2:-}" ]; then
        project=$("$(just _py)" .ai-backbone/groups.py resolve "$1")
        name="$2"
      else
        project=$("$(just _py)" .ai-backbone/groups.py resolve)
      fi
      spec_dir="docs/specs/$project"
    fi
    # n-e78e2e: `just spec --help` was a spec named help. A leading dash is refused.
    case "$name" in
      -*) echo "refuses: a spec name does not start with a dash"; exit 1 ;;
    esac
    mkdir -p "$spec_dir"
    # File names are ASCII and dashed: "Yapılacaklar Listesi" -> 002-yapilacaklar-listesi.md
    slug=$(just _slug "$name")
    if [ -z "$slug" ]; then echo "Give the spec a name, e.g. just spec login-page"; exit 1; fi
    last=$(ls "$spec_dir" 2>/dev/null | grep -oE '^[0-9]{3}' | sort -n | tail -1 || true)
    id=$(printf '%03d' $((10#${last:-0}+1)))
    f="$spec_dir/$id-$slug.md"
    if [ -f "$f" ]; then echo "Exists  $f"; exit 0; fi
    title=$(printf '%s\n' "$name" | tr '_-' '  ' | sed 's/[&|\\]/\\&/g')
    today=$(date +%Y-%m-%d)
    tpl=.ai-backbone/templates/spec.md
    if [ -f "$tpl" ]; then
      sed -e "s|^date: YYYY-MM-DD|date: $today|" -e "s|^# NNN — Title|# $id — $title|" "$tpl" > "$f"
    else
      printf -- '---\nstatus: draft\ndate: %s\n---\n\n# %s — %s\n' "$today" "$id" "$title" > "$f"
    fi
    echo "Created $f"
    echo "Fill it in with the maintainer, one question per turn. No code until they say approved."

# The questions an audit asks about this project: docs/audit-lenses.md
[group('session')]
audit-lenses:
    #!/usr/bin/env bash
    set -euo pipefail
    f=docs/audit-lenses.md
    if [ -f "$f" ]; then
      echo "$f"
      echo
      grep -E '^###? ' "$f" | sed 's/^#* /  /'
      echo
      echo "Ask your agent to run the audit skill. It reads this file."
      exit 0
    fi
    mkdir -p docs
    tpl=.ai-backbone/templates/audit-lenses.md
    if [ -f "$tpl" ]; then cp "$tpl" "$f"; else
      printf '# Audit lenses\n\nOne question per lens, about this codebase.\n' > "$f"
    fi
    echo "Created $f"
    echo "The five are in it, and design beside them. Add this project's own from docs/adr and docs/specs."
    echo "Then ask your agent to run the audit skill, at the end of a phase."

# Record a design decision: docs/adr/NNNN-<name>.md. One that changes an earlier one: just adr <name> --amends NNNN "what changed"
[group('session')]
[positional-arguments]
adr name *amends:
    #!/usr/bin/env bash
    set -euo pipefail
    # just adr <name> --amends NNNN ["what changed, in one line"]. A decision
    # that changes an earlier one says so in the earlier one too: its Status line
    # gains "amended by", a link, the date and one line, so whoever lands on the
    # old decision is sent on to the new one. A project amended two earlier decisions
    # by hand, and the rule that an amended ADR gets one pointer line is easy to
    # forget. The line is also what `just stale`
    # reads: an amended file keeps its old names on purpose and is left alone.
    # The words are read in any order, so `--amends 0002` may come first.
    name=""; amends=""; why=""; want=""
    for a in "$@"; do
      if [ -n "$want" ]; then amends="$a"; want=""; continue; fi
      case "$a" in
        --amends) want=yes ;;
        --amends=*) amends="${a#--amends=}" ;;
        *) if [ -z "$name" ]; then name="$a"; elif [ -z "$why" ]; then why="$a"
           else echo "Too many words. A name of several words goes in quotes: just adr \"why sqlite\""; exit 1; fi ;;
      esac
    done
    if [ -n "$want" ] || { [ -n "$why" ] && [ -z "$amends" ]; }; then
      if [ -n "$want" ]; then echo "Which decision does it amend? For example: just adr two-apps --amends 0002"
      else echo "A second word is read only after --amends. A name of several words goes in quotes: just adr \"$name $why\""; fi
      exit 1
    fi
    slug=$(just _slug "$name")
    if [ -z "$slug" ]; then echo "Give the decision a name, e.g. just adr why-sqlite"; exit 1; fi
    # The decision it amends is found before anything is written, so a wrong
    # number leaves no new file behind.
    old=""
    if [ -n "$amends" ]; then
      case "$amends" in ""|*[!0-9]*) echo "--amends takes the number of a decision, e.g. --amends 0002"; exit 1 ;; esac
      oid=$(printf '%04d' $((10#$amends)))
      for o in docs/adr/"$oid"-*.md; do if [ -f "$o" ]; then old="$o"; break; fi; done
      if [ -z "$old" ]; then echo "There is no decision $oid in docs/adr/. Nothing was written."; exit 1; fi
    fi
    mkdir -p docs/adr
    last=$(ls docs/adr 2>/dev/null | grep -oE '^[0-9]{4}' | sort -n | tail -1 || true)
    id=$(printf '%04d' $((10#${last:-0}+1)))
    f="docs/adr/$id-$slug.md"
    if [ -f "$f" ]; then echo "Exists  $f"; exit 0; fi
    title=$(printf '%s\n' "$name" | tr '_-' '  ' | sed 's/[&|\\]/\\&/g')
    today=$(date +%Y-%m-%d)
    tpl=.ai-backbone/templates/adr.md
    if [ -f "$tpl" ]; then
      sed -e "s|^\*\*Date:\*\* YYYY-MM-DD|**Date:** $today|" -e "s|^# NNNN — Title|# $id — $title|" "$tpl" > "$f"
    else
      printf -- '# %s — %s\n\n**Status:** accepted\n**Date:** %s\n\n## Context\n\n## Decision\n\n## Consequences\n' "$id" "$title" "$today" > "$f"
    fi
    echo "Created $f"
    if [ -n "$old" ]; then
      # Both files are rewritten through awk, which every system has in some
      # form (BSD awk on a Mac, mawk or gawk on Linux); `sed -i` takes its
      # argument differently on each. The typed words reach awk through the
      # environment, where a backslash or an & means nothing.
      why=$(printf '%s' "${why:-$(printf '%s' "$name" | tr '_-' '  ')}" | tr '\n\r\t' '   ')
      link="[$id]($(basename "$f"))"; oldlink="[$oid]($(basename "$old"))"
      t=$(mktemp)
      # The new one names the old one on its Relates line: the template's
      # three-line prompt is replaced, or the line goes under the Date.
      rel=""; if grep -q '^\*\*Relates to:\*\*' "$f"; then rel=yes; fi
      L="$oldlink" R="$rel" awk '
        !done && ENVIRON["R"] != "" && /^\*\*Relates to:\*\*/ { print "**Relates to:** amends " ENVIRON["L"] "."; done = 1; skip = 1; next }
        skip && (/^\*\*/ || /^[ \t]*$/ || /^#/) { skip = 0 }
        skip { next }
        { print }
        !done && ENVIRON["R"] == "" && /^\*\*Date:\*\*/ { print "**Relates to:** amends " ENVIRON["L"] "."; done = 1 }
      ' "$f" > "$t" && cat "$t" > "$f"
      # The old one: its first Status line gains the pointer; a second
      # amendment adds "and by". A YAML front matter at the top (`---` ...
      # `---`, the MADR style) is passed over: its `status:` key is data, and
      # the value written here holds ": ", which is not valid YAML there. The
      # Status line is looked for in the whole file, not only above the first
      # section, so a decision that keeps it under ## Context is not given a
      # second one (spec 015 review). With none at all, one goes under the title.
      L="$link" D="$today" W="$why" awk '
        function tail(s) { return s ~ /amended by/ ? "; and by " : "; amended by " }
        done { print; next }
        NR == 1 && /^---[ \t]*$/ { infm = 1; held[++h] = $0; next }
        infm { if ($0 ~ /^---[ \t]*$/) infm = 0; held[++h] = $0; next }
        /^(\*\*)?[Ss]tatus(:\*\*|\*\*:|:)/ {
          for (i = 1; i <= h; i++) print held[i]
          body = $0; ws = ""
          if (match(body, /[ \t]+$/)) { ws = substr(body, RSTART); body = substr(body, 1, RSTART - 1) }
          print body tail(body) ENVIRON["L"] " on " ENVIRON["D"] ": " ENVIRON["W"] ws
          done = 1; next }
        { held[++h] = $0 }
        END {
          if (done) exit 0
          # No Status line: under the first title, or at the top.
          put = 0
          for (i = 1; i <= h; i++) {
            print held[i]
            if (!put && held[i] ~ /^# /) { print ""; print "**Status:** accepted; amended by " ENVIRON["L"] " on " ENVIRON["D"] ": " ENVIRON["W"]; put = 1 }
          }
          if (!put) { print "**Status:** accepted; amended by " ENVIRON["L"] " on " ENVIRON["D"] ": " ENVIRON["W"] }
        }
      ' "$old" > "$t" && cat "$t" > "$old"
      rm -f "$t"
      echo "Pointed $old at it: $(grep -m1 -E '^(\*\*)?[Ss]tatus' "$old" || true)"
    fi
    echo "Context, decision, consequences. Short. It is public documentation."

# ─────────────────────────── safety ──────────────────────────

# Every GitHub thread waiting on us, in every repository · --new: only what changed since the last --new
[group('session')]
[positional-arguments]
inbox *args:
    @"$(just _py)" .ai-backbone/inbox.py "$@"

# Add one fork to the shared forks shell; its upstream is a second remote.
[group('session')]
[positional-arguments]
fork our-fork-url upstream-url:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py add "$1" "$2"

# Fast-forward a fork's default branch to upstream; never push it here.
[group('session')]
[positional-arguments]
fork-sync name:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py sync "$1"

# Refresh the forge and upstream cache; session-start only reads that cache.
[group('session')]
[positional-arguments]
fork-refresh name="":
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py refresh ${1:+"$1"}

# Acknowledge the upstream rules after reading them in the fork.
[group('session')]
[positional-arguments]
fork-rules-ack name:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py rules-ack "$1"

# Record an issue, pull-request or comment draft; the body file supplies the exact text.
[group('session')]
[positional-arguments]
fork-draft name kind target title body-file base="" branch="":
    #!/usr/bin/env bash
    set -euo pipefail
    body="$5"
    case "$body" in /*|[A-Za-z]:*) ;; *) body="{{invocation_directory()}}/$body" ;; esac
    if [ "$2" = pr ]; then
      "$(just _py)" .ai-backbone/forks.py draft "$1" "$2" "$3" "$4" "$body" "$6" "$7"
    else
      "$(just _py)" .ai-backbone/forks.py draft "$1" "$2" "$3" "$4" "$body"
    fi

# Approve every recorded field exactly as shown; posting is a separate command.
[group('session')]
[positional-arguments]
fork-approve name kind branch="":
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py approve "$@"

# Post only the approved exact text; one changed character voids the approval.
[group('safety')]
[positional-arguments]
fork-post name kind branch="":
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/forks.py post "$@"

# The separately approved remote write for one fork, after rules and content scans.
[group('safety')]
[positional-arguments]
fork-push name branch="":
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${AI_BACKBONE_FORK_WORKER:-}" ]; then echo "Not sent: a worker can never push."; exit 1; fi
    dir="repos/$1"
    just _shell-hooks "$dir"
    if [ -n "${2:-}" ]; then
      # A named branch goes out without a checkout: the scan reads that branch's range.
      case "$2" in
        delegate/*) echo "Not sent: accept the delegate branch before pushing it."; exit 1 ;;
      esac
      git -C "$dir" show-ref -q --verify "refs/heads/$2" || { echo "Not sent: $dir has no local branch $2."; exit 1; }
      "$(just _py)" .ai-backbone/forks.py rules-check "$1" "$2"
      just _publish-scan "$dir" range "$2"
      git -C "$dir" push -q -u origin "refs/heads/$2" --follow-tags
      echo "  fork $1 ($2) -> origin"
      exit 0
    fi
    branch=$(git -C "$dir" symbolic-ref -q --short HEAD 2>/dev/null || true)
    case "$branch" in
      "") echo "Not sent: $dir is on a detached HEAD."; exit 1 ;;
      delegate/*) echo "Not sent: accept the delegate branch before pushing it."; exit 1 ;;
    esac
    "$(just _py)" .ai-backbone/forks.py rules-check "$1" "$branch"
    just _publish-scan "$dir" range
    git -C "$dir" push -q -u origin HEAD --follow-tags
    echo "  fork $1 ($branch) -> origin"

# A forks shell has no single repo/: every nested fork meets the same boundary.
_publish-forks:
    #!/usr/bin/env bash
    set -euo pipefail
    names=$("$(just _py)" .ai-backbone/forks.py names)
    [ -n "$names" ] || { echo "Not sent: this forks shell has no forks yet."; exit 1; }
    while IFS= read -r name; do
      git -C "repos/$name" remote get-url origin >/dev/null 2>&1 || { echo "Not sent: repos/$name has no origin."; exit 1; }
      branch=$(git -C "repos/$name" symbolic-ref -q --short HEAD 2>/dev/null || true)
      case "$branch" in ""|delegate/*) echo "Not sent: repos/$name is on ${branch:-a detached HEAD}; accept or check out a branch first."; exit 1 ;; esac
      "$(just _py)" .ai-backbone/forks.py rules-check "$name" "$branch"
    done <<< "$names"
    while IFS= read -r name; do
      just _shell-hooks "repos/$name"
      just _publish-scan "repos/$name" range
    done <<< "$names"
    while IFS= read -r name; do
      git -C "repos/$name" push -q -u origin HEAD --follow-tags
      echo "  fork $name -> origin"
    done <<< "$names"
    if git remote get-url origin >/dev/null 2>&1; then
      git push -q -u origin HEAD --follow-tags
      echo "  forks shell -> its own private remote"
    else
      echo "  the shell has no remote of its own: its notes stay on this machine"
    fi
    set --
    while IFS= read -r name; do set -- "$@" "repos/$name"; done <<< "$names"
    just _sent "$@" .

# Save your work on this machine (git commit). With paths, only those: just save "fix: x" src/a.rs
[group('safety')]
[positional-arguments]
save msg *paths:
    #!/usr/bin/env bash
    set -euo pipefail
    group_name=""
    if [ "$(just _layout)" = group ]; then
      just _group-init
      names=$(just _group-names)
      # A repository under repos/ that the tables do not list — the backbone's
      # own lives there unregistered, so a repair never strips it — still names
      # itself: without this line its name fell into the one-project default
      # below and was read as the message, and the save refused the real
      # message as a path (seen 2026-11-23 in a moved group's shell). A name
      # the shell cannot resolve keeps refusing below.
      repos_name=""
      case "${1:-}" in
        ""|.|..|*/*|*[!A-Za-z0-9._-]*) ;;
        *)
          if git -C "repos/$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            repos_name="$1"
          fi ;;
      esac
      # `just save shell "msg"` saves the shell's own files: the group name
      # stays empty, so _code-dir gives "." and the plain save runs at the
      # root, where repos/ and brain/ are ignored. A repository named shell
      # keeps its meaning.
      if [ "${1:-}" = shell ] && ! printf '%s\n' "$names" | grep -qxF shell && [ -z "$repos_name" ]; then
        shift; group_name=""
      elif printf '%s\n' "$names" | grep -qxF "${1:-}"; then
        group_name="$1"; shift
      elif [ -n "$repos_name" ]; then
        group_name="$repos_name"; shift
      elif [ "$(printf '%s\n' "$names" | wc -l | tr -d ' ')" -eq 1 ]; then
        group_name="$names"
      else
        echo "Not saved: name the project: just save <project> \"<message>\""; exit 1
      fi
      export AI_BACKBONE_GROUP_NAME="$group_name"
    fi
    if [ -z "$(just _is-repo)" ]; then echo "No git repo yet. Run: git init"; exit 1; fi
    msg="${1:-}"; shift
    if [ -z "$msg" ]; then echo "Not saved: name the commit message."; exit 1; fi
    # Everything, or only the paths named (spec 026): an urgent fix saved and
    # published while other work is half done. Named paths are committed with
    # `git commit -- <paths>`, which leaves whatever else is staged where it is.
    # Not while another session is writing in the same tree: during the checks
    # prek sets every other changed file aside and puts it back after, and a
    # write that lands in between is thrown away (prek 0.5.5, measured). A path
    # is read from the folder `just` was typed in, as the person meant it.
    paths=()
    for p in "$@"; do case "$p" in /*|[A-Za-z]:*) paths+=("$p") ;; *) paths+=("{{invocation_directory()}}/$p") ;; esac; done
    named=${#paths[@]}
    # Nothing new for a project, while the shell holds changes that no project
    # save takes (src/ and the other files at its root, n-c1dac2): saying
    # "nothing new" there reads as "all saved", and the changes sat unsaved.
    nothing_new() {
      if [ -n "$group_name" ] && [ "$named" -eq 0 ]; then
        outside=$(git status --short --untracked-files=all 2>/dev/null || true)
        if [ -n "$outside" ]; then
          echo "Nothing new to save for $group_name. The shell has other changes that a project save does not take: $(wc -l <<< "$outside" | tr -d ' ') file(s)"
          head -10 <<< "$outside" | sed 's/^/    /'
          # `shell` names the shell's own files only when no project is called
          # shell (the routing above gives that project the name): then the
          # hint would commit the project and leave these files unsaved.
          if printf '%s\n' "$names" | grep -qxF shell || git -C repos/shell rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            echo "  A project here is named shell, so 'just save shell' saves that project, not these files."
            echo "  Save the shell's files by path with git: git add -- <path> && git commit -m \"<message>\" -- <path>"
          else
            echo "  Save them with: just save shell \"<message>\""
          fi
          return 0
        fi
      fi
      just _msg nothing-new
    }
    # A shell (spec 047): the code is saved in the history of repo/, the
    # notes, specs and docs in the shell's own, with the same message. Named
    # paths go where they are. The code first: a refused code save stops the
    # save before the shell's part, so the two never tell different stories.
    repo_saved=""; code=$(just _code-dir)
    # A shell sends through publish, whose scan stands before the public remote.
    # The setting that governs it lives in what was saved: a group repository
    # publishes itself on every save only when repos/<name>/ asks for it, and
    # the shell's own setting still governs the shell's part of a save.
    shell_send() {
      pubdir=.
      if [ -n "$group_name" ]; then pubdir=$(just _code-dir); fi
      [ "$(just _backbone-publish "$pubdir")" = yes ] || return 0
      [ "$(git -C "$pubdir" config --get ai-backbone.publish-on-save 2>/dev/null || echo false)" = "true" ] || return 0
      just publish ${group_name:+"$group_name"} || echo "  not sent to GitHub — saved here. Try: just publish"
    }
    if [ "$code" != "." ]; then
      if ! up=$(git -C "$code" rev-parse --show-cdup 2>/dev/null) || [ -n "$up" ]; then
        echo "Not saved: this project is a shell (.ai-backbone/project.toml says layout = \"shell\"), and $code/ is not a git repository."; exit 1
      fi
      if ! git check-ignore -q "$code/"; then
        echo "Not saved: $code/ is not in the shell's .gitignore, so the shell would take the public code into its own history."
        echo "  Add the line $code/ to .gitignore, then save again."; exit 1
      fi
      # On a disk that ignores letter case, Repo/ and repo/ are one folder, and a
      # path typed in another case than the shell's own still belongs to it.
      # The folding is for the comparison only: the path itself is kept as typed.
      inrepo=(); rest=(); ci=$(just _fs-ci .)
      fold() { if [ -n "$ci" ]; then printf '%s' "$1" | tr 'A-Z' 'a-z'; else printf '%s' "$1"; fi; }
      lcode=$(fold "$code")
      for p in ${paths[@]+"${paths[@]}"}; do
        r="$p"
        for t in "$PWD" "$(pwd -P)"; do
          # fold must never change a length (ASCII tr only, no Unicode-aware fold): the
          # slice below counts the characters of t as typed, not of its folded form.
          case "$(fold "$r")" in "$(fold "$t")"/*) r="${r:$((${#t} + 1))}"; break ;; esac
        done
        case "$(fold "$r")" in "$lcode") inrepo+=(".") ;; "$lcode"/*) inrepo+=("${r:$((${#code} + 1))}") ;; *) rest+=("$p") ;; esac
      done
      if [ ${#paths[@]} -eq 0 ] || [ ${#inrepo[@]} -gt 0 ]; then
        before=$(git -C "$code" rev-parse -q --verify HEAD 2>/dev/null || true)
        just _save-repo "$msg" ${inrepo[@]+"${inrepo[@]}"} || exit 1
        [ "$(git -C "$code" rev-parse -q --verify HEAD 2>/dev/null || true)" = "$before" ] || repo_saved=yes
      fi
      if [ -n "$group_name" ] && [ ${#paths[@]} -eq 0 ]; then
        for project_path in "docs/specs/$group_name" "docs/adr/$group_name" "docs/rules/$group_name.md"; do
          if [ -n "$(git ls-files -- "$project_path")" ] || [ -n "$(git ls-files --others --exclude-standard -- "$project_path")" ]; then
            paths+=("$PWD/$project_path")
          fi
        done
        # The shell's own files that changed go with it, so a change to the
        # shell's Justfile or rules is not left behind by every group save.
        for shell_path in .ai-backbone .agents .claude .junie .vscode .github/copilot-instructions.md \
                          AGENTS.md CLAUDE.md GEMINI.md Justfile .gitignore docs/upstream.toml docs/rules; do
          if [ -n "$(git status --porcelain -- "$shell_path" 2>/dev/null)" ]; then paths+=("$PWD/$shell_path"); fi
        done
        if [ ${#paths[@]} -eq 0 ]; then if [ -n "$repo_saved" ]; then shell_send; else nothing_new; fi; exit 0; fi
        rest=("${paths[@]}")
      fi
      if [ ${#paths[@]} -gt 0 ]; then
        if [ ${#rest[@]} -eq 0 ]; then if [ -n "$repo_saved" ]; then shell_send; else nothing_new; fi; exit 0; fi
        paths=("${rest[@]}")
      fi
    fi
    # Only what is here or git still lists is added: the old name of a file
    # `git mv` moved is neither, and `git add` refuses it, while the commit
    # below takes it all the same.
    stage() {
      if [ ${#paths[@]} -eq 0 ]; then git add -A; return; fi
      local p; for p in "${paths[@]}"; do
        if [ -e "$p" ] || [ -n "$(git ls-files -- "$p" 2>/dev/null)" ]; then git add -A -- "$p"; fi
      done
    }
    if [ ${#paths[@]} -gt 0 ]; then
      for p in "${paths[@]}"; do
        if [ ! -e "$p" ] && [ -z "$(git ls-files -- "$p" 2>/dev/null)" ] && [ -z "$(git ls-files --deleted -- "$p" 2>/dev/null)" ] \
           && [ -z "$(git diff --cached --name-only -- "$p" 2>/dev/null)" ]; then
          echo "Not saved: ${p#{{invocation_directory()}}/} is not in this project, and git has never had it."; exit 1
        fi
      done
    fi
    stage
    if [ ${#paths[@]} -gt 0 ]; then quiet() { git diff --cached --quiet -- "${paths[@]}"; }; else quiet() { git diff --cached --quiet; }; fi
    if quiet; then if [ -n "$repo_saved" ]; then shell_send; else nothing_new; fi; exit 0; fi
    # Messages start with the kind of change. A plain message gets "chore: ".
    if ! printf '%s' "$msg" | grep -qE '^(feat|fix|docs|chore|test|refactor|style|perf|build|ci|revert)(\([^)]*\))?!?: '; then
      msg="chore: $msg"
    fi
    if [ ${#paths[@]} -gt 0 ]; then git status --short -- "${paths[@]}"; else git status --short; fi
    commit() { if [ ${#paths[@]} -gt 0 ]; then $(just _heavy) git commit -q -m "$msg" -- "${paths[@]}"; else $(just _heavy) git commit -q -m "$msg"; fi; }
    # Where the checks run (spec 027). A whole save runs them itself, before the
    # commit, in the order the project wrote them, and stops at the first that
    # fails (prek run --fail-fast, measured on prek 0.5.5): inside the commit
    # every check ran even after one had failed, and a Turkish word was reported
    # only after a ten-minute suite listed below it, twice in one day. Then the
    # message checks, then the commit, which does not run them a second time.
    # A save of named paths, and a project with any hook prek does not run,
    # commit as before and let git run what it has: the commit below skips
    # git's hooks, so a hook of the project's own would be skipped with them.
    # prek keeps one it replaced as <hook>.legacy and runs it from its own
    # (measured in review, prek 0.5.5); `prek run` does not.
    hook() { git rev-parse --git-path "hooks/$1" 2>/dev/null; }
    prekhook() { local f; f=$(hook "$1") && grep -qs prek "$f" && [ ! -e "$f.legacy" ]; }
    nohook() { local f; f=$(hook "$1") && [ ! -e "$f" ] && [ ! -e "$f.legacy" ]; }
    self=""
    if [ ${#paths[@]} -eq 0 ] && command -v prek >/dev/null 2>&1 && [ -f .pre-commit-config.yaml ] \
       && prekhook pre-commit && { prekhook commit-msg || nohook commit-msg; } && nohook pre-merge-commit; then self=yes; fi
    msghook=""; if [ -n "$self" ] && prekhook commit-msg; then msghook=yes; fi
    # What every run said, kept for the last saves: a save that passed used to
    # leave no trace of which checks ran, and prek keeps only its last run's log.
    log=$(git rev-parse --git-path ai-backbone-checks.log)
    keep() { { printf '== %s  %s  (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$msg" "$1"; cat "$out"; } >> "$log" 2>/dev/null || true; }
    # After a save, one line: how many checks passed, and the ones that had
    # nothing to check, by name, so a check that never ran is seen to not run.
    tally() {
      awk '/\.\.\.+.*(Passed|Skipped)$/ {
             name = $0; sub(/\.\.\.+.*$/, "", name)
             if (!(name in st)) order[++n] = name
             if ($0 ~ /Passed$/) st[name] = "p"; else if (st[name] != "p") st[name] = "s" }
           END { if (!n) exit
                 for (i = 1; i <= n; i++) if (st[order[i]] == "p") p++; else skip = skip (skip ? ", " : "") order[i]
                 printf "  checks: %d passed", p
                 if (skip != "") printf "; nothing to check for %s", skip
                 printf "\n" }' "$@" 2>/dev/null || true
    }
    # The checks; the first one ever also downloads the secret scanner, so say
    # something while it works. Their output is shown only when they fail.
    just _msg checking
    # A build already running elsewhere is waited for here, where the person
    # can see the line that says so, and not inside the checks, whose output is
    # kept until they fail: a save that sat silent for twenty minutes looked
    # hung (spec 015 review). Once waited for, the checks do not wait again; if
    # the wait gave up at its limit, they build with the smaller share it chose.
    # Only when the lint hook runs on what is saved (spec 029): a save of docs
    # alone waited fifteen minutes behind another project's tests, to build
    # nothing. prek is asked about the staged files by name: asked without
    # names it sets every other change aside while it looks (prek 0.5.5,
    # measured). Not waited for here, the checks are not told it was done, so
    # a hook of the project's own that builds all the same still waits.
    lintid=$(awk '/^[ \t]*- id:/ { id = $3 } /entry:[ \t]*just _lint-if-any/ { print id; exit }' .pre-commit-config.yaml 2>/dev/null || true)
    builds=yes
    if [ -n "$lintid" ] && command -v prek >/dev/null 2>&1; then
      staged=()
      while IFS= read -r -d '' f; do staged+=("$f"); done < <(if [ ${#paths[@]} -gt 0 ]; then git diff --cached --name-only -z -- "${paths[@]}"; else git diff --cached --name-only -z; fi)
      if [ ${#staged[@]} -gt 0 ] && dry=$(prek run --dry-run --stage pre-commit "$lintid" --files "${staged[@]}" 2>/dev/null) \
         && grep -q 'Skipped$' <<< "$dry" && ! grep -q 'Dry Run$' <<< "$dry"; then builds=""; fi
    fi
    if [ -n "$builds" ]; then
      cap=$(just _build-wait || true)
      [ -z "$cap" ] || export "$cap"
      export BUILD_WAIT_MINUTES=0
    fi
    out=$(mktemp); msgf=$(mktemp); printf '%s\n' "$msg" > "$msgf"
    rc=0
    if [ -n "$self" ]; then
      # A check that fixes files (final newline, trailing spaces) fails on
      # purpose, and with --fail-fast the next fixer is reached only on the next
      # run: each run's fixes are staged and the checks run again, six at most.
      tries=0
      while :; do
        tries=$((tries + 1))
        if $(just _heavy) prek run --fail-fast --stage pre-commit >"$out" 2>&1; then keep "checks, run $tries"; break; fi
        rc=1; keep "checks, run $tries"
        if [ "$tries" -lt 6 ] && grep -q 'files were modified by this hook' "$out"; then stage; rc=0; continue; fi
        break
      done
      cp "$out" "$out.pre"; [ "$rc" -ne 0 ] || : > "$out"
      if [ "$rc" -eq 0 ] && [ -n "$msghook" ]; then
        $(just _heavy) prek run --stage commit-msg --commit-msg-filename "$msgf" >"$out" 2>&1 || rc=1
        keep "message checks"
      fi
      if [ "$rc" -eq 0 ] && ! git commit -q --no-verify -m "$msg" >"$out.c" 2>&1; then rc=1; mv "$out.c" "$out"; keep "commit"; fi
      rm -f "$out.c"
    elif ! commit >"$out" 2>&1; then
      keep "commit"
      stage
      if ! commit >"$out" 2>&1; then rc=1; fi
      keep "commit, again"; : > "$out.pre"
    else
      keep "commit"; : > "$out.pre"
    fi
    if [ "$rc" -ne 0 ]; then
      rm -f "$msgf" "$out.pre"
      grep -vE "(Passed|Skipped)$|error: recipe" "$out" || true
      # One refusal gets words of its own: a file over the size limit. "Fix what
      # the check above says" gives somebody who is no programmer no way out,
      # and because a save stages everything, that one file then stops every
      # save. The hook's own line is read: "  path (5200 KB) exceeds 5000 KB"
      # from prek 0.5.3 (measured), with a full stop from pre-commit. So the
      # limit named is the one this project's own .pre-commit-config.yaml sets.
      # The limit itself is not raised here: nobody has measured a real asset.
      big=$(sed -nE 's/^[[:space:]]*(.+ \([0-9]+ KB\)) exceeds [0-9]+ KB\.?[[:space:]]*$/\1/p' "$out")
      limit=$(sed -nE 's/^.+ \([0-9]+ KB\) exceeds ([0-9]+) KB\.?[[:space:]]*$/\1/p' "$out" | awk 'NR==1')
      rm -f "$out"; echo
      if [ -z "$big" ]; then just _msg not-saved; exit 1; fi
      # too-big is a printf format with one %s, the limit.
      printf "$(just _msg too-big)\n" "$limit"
      # Each file is also taken back out of what is staged. The refused save put
      # it there, and git goes on tracking a staged file after it is ignored: the
      # agent added it to .gitignore, saved again, and was refused again for the
      # same file (measured). The hook names only files this save would add. One
      # path at a time, never the whole index: `git reset` with no path also ends
      # a merge that is in progress (measured on git 2.55.0).
      while IFS= read -r line; do
        printf '  %s\n' "$line"
        git reset -q -- "${line% (*}" 2>/dev/null || true
      done <<<"$big"
      just _msg too-big-next
      exit 1
    fi
    summary=$(tally "$out.pre" "$out")
    rm -f "$out" "$out.pre" "$msgf"
    # The log keeps the last few thousand lines: a few saves of a big project.
    if [ -f "$log" ] && [ "$(wc -l < "$log")" -gt 4000 ]; then tail -n 3000 "$log" > "$log.t" && mv "$log.t" "$log"; fi
    just _msg saved
    [ -z "$summary" ] || printf '%s\n' "$summary"
    # The code map follows. A shell's code is not saved here: its repositories
    # carry the post-commit stub that does this (spec 049).
    if [ "$code" = "." ]; then just _map-after "$PWD" "$(git rev-parse -q --verify HEAD~1 || true)" || true; fi
    # The backbone's save on main must not leave the commit only there
    # (spec 017). Move cloud up to it when cloud can fast-forward. No push.
    if [ -n "$(just _is-backbone)" ] && [ "$(git symbolic-ref -q --short HEAD 2>/dev/null)" = main ]; then
      tip=$(git rev-parse HEAD)
      if ! git rev-parse -q --verify refs/heads/cloud >/dev/null 2>&1; then
        if git rev-parse -q --verify refs/remotes/origin/cloud >/dev/null 2>&1 \
           && git merge-base --is-ancestor refs/remotes/origin/cloud "$tip" 2>/dev/null; then
          git branch -q cloud "$tip"
          echo "  on cloud as well: this commit is not only on main"
        elif ! git rev-parse -q --verify refs/remotes/origin/cloud >/dev/null 2>&1; then
          git branch -q cloud "$tip"
          echo "  on cloud as well: this commit is not only on main"
        else
          echo "  on main only: cloud on GitHub has commits this main does not, so it was left (just publish says how to join them)"
        fi
      elif git merge-base --is-ancestor refs/heads/cloud "$tip" 2>/dev/null; then
        git branch -q -f cloud "$tip"
        echo "  on cloud as well: this commit is not only on main"
      else
        echo "  on main only: local cloud has commits this main does not, so it was left (just publish says how to join them)"
      fi
    fi
    # What a save of named paths left, so nobody believes it all went.
    if [ ${#paths[@]} -gt 0 ]; then
      left=$(git status --short --untracked-files=all 2>/dev/null || true)
      if [ -n "$left" ]; then
        echo "  not in this save, still unsaved: $(wc -l <<< "$left" | tr -d ' ') file(s)"
        head -10 <<< "$left" | sed 's/^/    /'
      fi
    fi
    # A note another project left while this session works (spec 026): a
    # session sees the inbox at its start, and this is the next place it looks.
    just _notes-new || true
    # A repository can ask for every save to reach GitHub as well, so that no
    # work exists only on one disk. Off unless somebody turned it on, because
    # the promise elsewhere is that nothing leaves the machine unasked.
    if [ "$code" != "." ]; then
      shell_send
    elif [ "$(git config --get ai-backbone.publish-on-save 2>/dev/null || echo false)" = "true" ] && [ -z "$(just _local-only)" ] \
       && [ "$(just _backbone-publish .)" = yes ] \
       && git remote get-url origin >/dev/null 2>&1; then
      # --follow-tags: a version's tag goes where its commit goes (spec 016).
      # Inside the backbone, main is the gate's to move (spec 017).
      if [ -n "$(just _is-backbone)" ] && [ "$(git symbolic-ref -q --short HEAD 2>/dev/null)" = main ]; then
        echo "  not sent to GitHub: the backbone's work travels on cloud (just publish says how)"
      elif case "$(git symbolic-ref -q --short HEAD 2>/dev/null)" in delegate/*) true ;; *) false ;; esac; then
        echo "  not sent to GitHub: a delegate branch is the worker's, and only its accept moves work on (spec 034)"
      elif git push -q origin HEAD --follow-tags 2>/dev/null; then
        echo "  -> GitHub"
      else
        echo "  not sent to GitHub — saved here. Try: just publish"
      fi
    fi

# Every save also goes to GitHub, or stops doing so: just publish-on-save off
[group('safety')]
[positional-arguments]
publish-on-save mode="on":
    #!/usr/bin/env bash
    set -euo pipefail
    case "$1" in
      on|true|yes)
        if [ -n "$(just _local-only)" ]; then
          echo "This project is local-only (git config ai-backbone.local-only true): nothing goes to GitHub."; exit 1
        fi
        if ! git remote get-url origin >/dev/null 2>&1; then
          echo "No GitHub address yet. Run: just publish"; exit 1
        fi
        git config ai-backbone.publish-on-save true
        echo "On. Every 'just save' now sends to GitHub as well, so nothing lives on one disk only."
        echo "Off again: just publish-on-save off" ;;
      off|false|no)
        git config --unset ai-backbone.publish-on-save 2>/dev/null || true
        echo "Off. 'just save' keeps work on this machine; 'just publish' sends it." ;;
      *) echo "Say on or off: just publish-on-save on"; exit 1 ;;
    esac

# After this project's GitHub repository is created: delete a branch once a
# merge has finished with it, as one does by hand in the repository's settings.
# Said, and never fatal: a repository whose settings gh cannot change is still
# created and pushed (n-baecb7).
_repo-autodelete:
    #!/usr/bin/env bash
    [ -z "${AI_BACKBONE_OFFLINE:-}" ] || exit 0
    command -v gh >/dev/null 2>&1 || exit 0
    if GH_PAGER=cat gh api -X PATCH 'repos/{owner}/{repo}' -F delete_branch_on_merge=true </dev/null >/dev/null 2>&1; then
      echo "  merged branches are deleted on GitHub after a merge"
    fi

# Send saved work to GitHub; offers to create the repo when there is no address yet
[group('safety')]
[positional-arguments]
publish name="":
    #!/usr/bin/env bash
    set -euo pipefail
    # A backbone with [backbone] publish = false never sends anything: its
    # notes and history stay on this machine (owner's decision, 2026-11-23).
    if [ "$(just _backbone-publish .)" = no ]; then
      echo "Not sent: this backbone is kept local ([backbone] publish = false in .ai-backbone/project.toml). Nothing was pushed or fetched."
      exit 1
    fi
    # `just publish shell` sends the group shell itself, to its own remote,
    # past the same checks as a one-project publish below. A repository named
    # shell keeps its meaning.
    shell_self=""
    if [ "$(just _layout)" = group ] && [ "${1:-}" = shell ]; then
      just _group-init
      if ! just _group-names | grep -qxF shell && ! git -C repos/shell rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        shell_self=yes; export AI_BACKBONE_GROUP_NAME=""
      fi
    fi
    if [ "$(just _layout)" = group ] && [ -z "$shell_self" ]; then
      name=$("$(just _py)" .ai-backbone/groups.py resolve "${1:-${AI_BACKBONE_GROUP_NAME:-}}")
      # The backbone itself publishes through its own gates (the three-machine
      # cloud gate, STABLE), never past them from a shell.
      if [ "$("$(just _py)" .ai-backbone/groups.py kind "$name")" = backbone ]; then
        echo "Not sent: repos/$name is the backbone itself and publishes through its own gates. Run just publish inside repos/$name."; exit 1
      fi
      export AI_BACKBONE_GROUP_NAME="$name"
      just _publish-group "$name"
      exit
    fi
    if [ -n "$(just _local-only)" ]; then
      echo "Not sent: this project is local-only (git config ai-backbone.local-only true), so nothing goes to GitHub. Its work is saved on this machine."; exit 1
    fi
    if [ "$(just _layout)" = forks ]; then just _publish-forks; exit; fi
    if [ "$(just _code-dir)" != "." ]; then just _publish-shell; exit; fi
    if ! git remote get-url origin >/dev/null 2>&1; then
      name=$(just _slug "$(basename "$PWD")")
      just _msg no-remote
      if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1 && [ -t 0 ]; then
        printf '%s' "$(just _msg create-repo)"; read -r a || a=""
        case "$a" in
          y|Y|e|E) gh repo create "$name" --private --source=. --remote=origin >/dev/null
                   echo "  created  github.com/$(gh api user -q .login)/$name (private)"
                   just _repo-autodelete ;;
          *)       just _msg nothing-sent; exit 0 ;;
        esac
      else
        echo "To create one:"
        echo "  gh repo create $name --private --source=. --push"
        echo "  Then under Settings > General, turn on 'Automatically delete head branches'."
        exit 0
      fi
    fi
    # Inside the backbone, main is the gate's to move (spec 017): work travels
    # on cloud, and a push to main from here would skip the three machines.
    if [ -n "$(just _is-backbone)" ] && [ "$(git symbolic-ref -q --short HEAD 2>/dev/null)" = main ]; then
      echo "Not sent: the backbone's work travels on cloud, and the gate carries it to main (spec 017)."
      echo "  git checkout -B cloud origin/cloud && git merge main   # take what is saved on main here along"
      echo "  just publish                                           # to cloud; afterwards: git branch -f main origin/main"
      exit 1
    fi
    # A delegate branch is the worker's; only its accept moves work on (spec 034).
    case "$(git symbolic-ref -q --short HEAD 2>/dev/null)" in delegate/*)
      echo "Not sent: $(git symbolic-ref -q --short HEAD) is a delegate branch. Accept it first (just delegate-accept), then publish the branch it lands on."
      exit 1 ;;
    esac
    # The group shell's own push meets the scan too: secrets and private names
    # (profile_check.py leaves the public kinds out only when the shell's remote is
    # known private: visibility = "private" in project.toml, or the forge's answer).
    if [ -n "$shell_self" ] && git remote get-url origin >/dev/null 2>&1; then
      just _publish-scan . range || exit 1
    fi
    git push -q -u origin HEAD --follow-tags
    just _sent .
    # "The checks start now" is a promise, and where the checks are switched off
    # on GitHub it was untrue on every publish: three of the maintainer's four
    # repositories had them off on 2026-09-19 (measured). Nothing is said there
    # instead; `just ci` says why. Only a plain `false` silences the line:
    # no gh, no login, offline mode or no answer leave it as it was.
    if [ -d .github/workflows ]; then
      on=""
      if [ -z "${AI_BACKBONE_OFFLINE:-}" ] && command -v gh >/dev/null 2>&1; then
        on=$(GH_PAGER=cat gh api 'repos/{owner}/{repo}/actions/permissions' -q .enabled </dev/null 2>/dev/null || true)
      fi
      [ "$on" = false ] || echo "The checks start now. In a minute: just ci"
    fi

# The code half of `just save` in a shell (spec 047): what changed in repo/,
# or the paths named (relative to repo/), in repo/'s own history. Quiet when
# nothing changed there; the caller tells the two apart by repo/'s HEAD. The
# message is checked as the shell's hook checks it, and the code is linted
# unless docs alone are saved, as the shell's lint hook would; the commit runs
# repo/'s hooks, which are the shell's publish scan (_shell-hooks).
[positional-arguments]
_save-repo msg *paths:
    #!/usr/bin/env bash
    set -euo pipefail
    msg="$1"; shift
    code=$(just _code-dir)
    just _shell-hooks
    if [ $# -eq 0 ]; then git -C "$code" add -A
    else for p in "$@"; do git -C "$code" add -A -- "$p" 2>/dev/null || true; done; fi
    if [ $# -eq 0 ]; then staged=$(git -C "$code" diff --cached --name-only)
    else staged=$(git -C "$code" diff --cached --name-only -- "$@"); fi
    [ -n "$staged" ] || exit 0
    if ! printf '%s' "$msg" | grep -qE '^(feat|fix|docs|chore|test|refactor|style|perf|build|ci|revert)(\([^)]*\))?!?: '; then
      msg="chore: $msg"
    fi
    mf=$(mktemp); out=$(mktemp); trap 'rm -f "$mf" "$out"' EXIT
    printf '%s\n' "$msg" > "$mf"
    if ! just _commit-msg-check "$mf"; then echo "Not saved: nothing was committed in $code/ or in the shell."; exit 1; fi
    if grep -qvE '(\.md$|^docs/)' <<<"$staged"; then
      if ! just _lint-if-any; then echo "Not saved: just lint failed on the code in $code/. Nothing was committed."; exit 1; fi
    fi
    if [ $# -eq 0 ]; then git -C "$code" status --short; else git -C "$code" status --short -- "$@"; fi | sed "s|^\(...\)|\1$code/|"
    if [ $# -eq 0 ]; then set -- git -C "$code" commit -q -F "$mf"; else set -- git -C "$code" commit -q -F "$mf" -- "$@"; fi
    if ! $(just _heavy) "$@" >"$out" 2>&1; then
      cat "$out"
      echo "Not saved: the checks of $code/ refused the commit. Nothing was committed there or in the shell."; exit 1
    fi
    echo "  code saved in $code/: $(git -C "$code" log -1 --format='%h %s')"

# Publish only the selected group repository; the shared shell is never pushed by it.
[positional-arguments]
_publish-group name:
    #!/usr/bin/env bash
    set -euo pipefail
    code="repos/$1"
    branch=$(git -C "$code" symbolic-ref -q --short HEAD 2>/dev/null || true)
    case "$branch" in
      "") echo "Not sent: $code/ is on a detached HEAD."; exit 1 ;;
      delegate/*) echo "Not sent: accept the delegate branch before publishing $code/."; exit 1 ;;
    esac
    git -C "$code" remote get-url origin >/dev/null 2>&1 || { echo "Not sent: $code has no origin remote."; exit 1; }
    just _shell-hooks "$code"
    just _publish-scan "$code" range
    git -C "$code" push -q -u origin HEAD --follow-tags
    echo "  project $1 ($branch) -> origin"
    just _sent "$code"
    # Compare only the branch that publish shell would send, without fetching.
    # Quiet where publish shell itself refuses: a local-only shell, a worker's branch.
    [ -e .git ] && git remote get-url origin >/dev/null 2>&1 || exit 0
    [ -z "$(just _local-only)" ] || exit 0
    host=$(git symbolic-ref -q --short HEAD) || exit 0
    case "$host" in delegate/*) exit 0 ;; esac
    # A branch never sent has no copy on origin; what no remote branch holds is counted.
    ahead=$(git rev-list --count "refs/remotes/origin/$host..HEAD" 2>/dev/null) ||
      ahead=$(git rev-list --count HEAD --not --remotes=origin 2>/dev/null) || exit 0
    case "$ahead" in
      0) exit 0 ;;
      1) note="1 shell commit was not published."; them=it ;;
      *) note="$ahead shell commits were not published."; them=them ;;
    esac
    if just _group-names | grep -Fx shell >/dev/null || [ -e repos/shell/.git ]; then
      echo "$note A project named shell takes the shell command."
    else
      echo "$note Run just publish shell to send $them."
    fi

# `just publish` in a shell (spec 047): repo/ to its public remote, after the
# scan of everything that leaves; then the shell to its own private remote,
# or nowhere when it has none. Nothing of the shell goes the first way: the
# two are separate repositories, and the shell ignores repo/.
_publish-shell:
    #!/usr/bin/env bash
    set -euo pipefail
    code=$(just _code-dir)
    branch=$(git -C "$code" symbolic-ref -q --short HEAD 2>/dev/null || true)
    case "$branch" in
      "") echo "Not sent: $code/ is on no branch (a detached HEAD). Nothing was pushed."; exit 1 ;;
      delegate/*) echo "Not sent: $code/ is on $branch, a delegate branch. Accept it first (just delegate-accept). Nothing was pushed."; exit 1 ;;
    esac
    case "$(git symbolic-ref -q --short HEAD 2>/dev/null || true)" in delegate/*)
      echo "Not sent: the shell is on $(git symbolic-ref -q --short HEAD), a delegate branch. Accept it first (just delegate-accept). Nothing was pushed."; exit 1 ;;
    esac
    if ! git -C "$code" remote get-url origin >/dev/null 2>&1; then
      echo "Not sent: $code/ has no GitHub address yet. It is the public repository; to create it:"
      echo "  gh repo create $(just _slug "$(basename "$PWD")") --public --source=$code --remote=origin"
      echo "Nothing was pushed."; exit 1
    fi
    # The boundary: hooks can be skipped (--no-verify), this cannot.
    just _shell-hooks
    just _publish-scan "$code" range || exit 1
    git -C "$code" push -q -u origin HEAD --follow-tags
    echo "  code ($code/, $branch) -> its public remote"
    if git remote get-url origin >/dev/null 2>&1; then
      git push -q -u origin HEAD --follow-tags
      echo "  shell -> its own private remote"
    else
      echo "  the shell has no remote of its own: its specs and notes stay on this machine"
    fi
    just _sent "$code" .
    if [ -d "$code/.github/workflows" ]; then echo "The checks start now. In a minute: just ci"; fi

# The scan before anything of a shell's repo/ leaves (spec 047): secrets, and
# the names on the private lists, brain/private-names.txt for the shell and
# brain/<name>/private-names.txt for one group project (one a line, # for a
# comment; brain/ is never committed). What it reads, by mode:
#   range        the commits of repo/'s branch that no ref of origin has: their
#                messages, the lines they add, the files they name; the branch's
#                name; and the message of every annotated tag --follow-tags can
#                send, including a new tag on an old commit. `just publish` runs
#                it before the push, so --no-verify meets it all the same.
#   push REMOTE  what a push sends, its refs on stdin: the pre-push hook. Tag
#                messages are read here too.
#   staged       what is staged, and the branch's name: the pre-commit hook.
#   msg FILE     a commit message: the commit-msg hook.
#   history      every commit of every branch, for secrets alone: the second
#                step of `just shell-convert`, whose history goes public as it
#                stands and is never rewritten.
#   review RANGE the commits of one range (`base..tip`, or a tip for all of
#                it), for secrets alone: `just review-week` runs it before it
#                calls a reviewer (spec 042).
# In a fork (a remote named exactly `upstream`, as `just fork` adds it, spec
# 047), range and push also leave out the commits any ref of upstream has:
# they are public there already, and refusing them blocked our push for what
# we did not write (backlog n-2e5b68). Only the refs this clone already holds
# count, with no fetch: a stale upstream ref means more is read, never less.
# Tags are read as before.
# It names the kind and the place, never the value: a refusal is read on a
# screen, kept in logs and pasted into chats, and must not carry what it
# found. A file whose name is private is not named either. A line holding
# `publish-scan:allow` is not read for secrets (a test's fake key); a private
# name on it still is. The broad rule, a password or key written into an
# assignment, reads new work only: an old commit cannot change, and a false
# alarm there would refuse for ever.
# In range, push and staged it also runs the leak check of spec 052
# (.ai-backbone/profile_check.py, the lists repo-check reads too): a backbone entry or
# recipe, a machine path or a private name in the files that would leave and in
# the lines the outgoing commits (or the staged diff) add, one
# "<kind> in <file>" line each, never the value.
[positional-arguments]
_publish-scan dir mode arg="":
    #!/usr/bin/env bash
    set -uo pipefail
    dir="$1"; mode="$2"; arg="${3:-}"
    g() { git -C "$dir" -c core.quotePath=false "$@"; }
    tag_message() {
      local ref="$1"
      [ "$(g cat-file -t "$ref" 2>/dev/null)" = tag ] || return 0
      printf '\001C tag\n\001M\n'
      g for-each-ref --format='%(contents)' "$ref"
    }
    fmt='--format=%x01C commit %h%n%x01M%n%B%n%x01D'
    diffs=(-p -U0 --text --no-color --no-ext-diff --no-renames)
    export SCAN_NAMES="$PWD/brain/private-names.txt" SCAN_GENERIC=1
    project_names=""
    if [ "$(just _layout)" = group ]; then
      project_name=$(basename "$dir")
      project_names="$PWD/brain/$project_name/private-names.txt"
    fi
    export SCAN_PROJECT_NAMES="$project_names"
    stream=$(mktemp); found=$(mktemp); remote=$(mktemp); refs=$(mktemp); trap 'rm -f "$stream" "$found" "$remote" "$refs"' EXIT
    public=()
    if g remote get-url upstream >/dev/null 2>&1; then public=(--remotes=upstream); fi
    case "$mode" in
      range)
        # An arg names a branch to scan instead of the checked-out HEAD (fork-push <name> <branch>).
        tip=HEAD; [ -z "$arg" ] || tip="refs/heads/$arg"
        { g log --reverse "${diffs[@]}" "$fmt" "$tip" --not --remotes=origin ${public[@]+"${public[@]}"}
          printf '\001B\n%s\n' "${arg:-$(g symbolic-ref -q --short HEAD 2>/dev/null || true)}"
          # --follow-tags also sends a new annotated tag on an old commit. Ask
          # the remote which tag objects it has, so only tags that can leave are
          # read; if it cannot answer, every reachable annotated tag is scanned.
          if g for-each-ref --format='%(objecttype)' refs/tags | grep -q '^tag$'; then
            g ls-remote --tags origin > "$remote" 2>/dev/null || : > "$remote"
            while read -r ref object target; do
              [ -n "$target" ] || continue
              g merge-base --is-ancestor "$target" "$tip" 2>/dev/null || continue
              if awk -v object="$object" -v ref="$ref" '$1 == object && $2 == ref { found=1 } END { exit !found }' "$remote"; then continue; fi
              tag_message "$ref"
            done < <(g for-each-ref --format='%(refname) %(objectname) %(*objectname)' refs/tags)
          fi; } > "$stream" ;;
      push)
        cat > "$refs"
        while read -r lref lsha rref rsha; do
          case "$lsha" in *[!0]*) ;; *) continue ;; esac
          case "$rref" in refs/tags/*) tag_message "$lref"; continue ;; esac
          g log --reverse "${diffs[@]}" "$fmt" "$lsha" --not --remotes="$arg" ${public[@]+"${public[@]}"}
          printf '\001B\n%s\n' "${rref#refs/heads/}"
        done < "$refs" > "$stream" ;;
      staged)
        { printf '\001C staged\n\001D\n'; g diff --cached "${diffs[@]}"
          printf '\001B\n%s\n' "$(g symbolic-ref -q --short HEAD 2>/dev/null || true)"; } > "$stream" ;;
      msg)
        # A file it cannot read is a message nobody scanned: refuse, never pass.
        [ -r "$arg" ] || { echo "Not committed: the commit message file ${arg:-(none)} cannot be read, so it was not scanned."; exit 1; }
        { printf '\001M\n'; grep -v '^#' "$arg" 2>/dev/null || true; } > "$stream" ;;
      history)
        SCAN_NAMES=""; SCAN_GENERIC=""
        g log --reverse --all "${diffs[@]}" "$fmt" > "$stream" ;;
      review)
        # Spec 042: the commits a reviewer is about to read, before any call.
        # Secrets only: a private name is not a secret, and listing the
        # reviewer in review.toml is the owner's consent for this project.
        SCAN_NAMES=""; SCAN_PROJECT_NAMES=""
        g log --reverse "${diffs[@]}" "$fmt" "$arg" > "$stream" ;;
      *) echo "_publish-scan: say range, push REMOTE, staged, msg FILE, review RANGE or history"; exit 2 ;;
    esac
    # No quote and no double brace in the program: it sits in single quotes,
    # inside a recipe.
    perl -e '
    use strict; use warnings; use Encode qw(decode);
    binmode STDOUT, ":encoding(UTF-8)";
    my $generic = ($ENV{SCAN_GENERIC} // "") ne "";
    my @names;
    for my $env_name (qw(SCAN_NAMES SCAN_PROJECT_NAMES)) {
      my $path = $ENV{$env_name} // "";
      if ($path ne "" && open(my $fh, "<:encoding(UTF-8)", $path)) {
        while (<$fh>) { s/\r?\n\z//; s/^\s+//; s/\s+\z//; next if $_ eq "" || /^#/; push @names, $_ }
      }
    }
    sub fold { my $x = shift; $x =~ s/\x{130}/i/g; $x =~ s/\x{131}/i/g; return lc $x }
    sub rx { my @c = grep { /[\p{L}\d]/ } split //, fold(shift); return join "[^\\p{L}\\d]*", map { quotemeta } @c }
    my @nrx = map { qr/(?<![\p{L}\d])$_(?![\p{L}\d])/ } grep { length } map { rx($_) } @names;
    my @sec = (
      [qr/\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/, "an AWS access key", qr/EXAMPLE\z/],
      [qr/\bgh[pousr]_[A-Za-z0-9]{36,}/, "a GitHub token"],
      [qr/\bgithub_pat_[A-Za-z0-9_]{40,}/, "a GitHub token"],
      [qr/-----BEGIN[A-Z ]* PRIVATE KEY(?: BLOCK)?-----/, "a private key"],
      [qr/\bxox[abposr]-[A-Za-z0-9-]{10,}/, "a Slack token"],
      [qr/\bAIza[0-9A-Za-z_-]{35}/, "a Google API key"],
      [qr/\bsk-ant-[A-Za-z0-9_-]{20,}/, "an Anthropic API key"],
      [qr/\bsk-(?:proj-)?[A-Za-z0-9_-]{40,}/, "an API key (sk-)"],
      [qr/\b[rs]k_live_[0-9A-Za-z]{20,}/, "a Stripe key"],
      [qr/\bglpat-[0-9A-Za-z_-]{20,}/, "a GitLab token"],
      [qr/\bnpm_[A-Za-z0-9]{36}\b/, "an npm token"],
    );
    my $assign = qr/(?i)\b(?:password|passwd|secret|token|api[_-]?key)\b["\x27]?\s*[:=]\s*["\x27]([^"\x27\s]{16,})["\x27]/;
    my (%seen, @out);
    sub hit { my $k = join("\t", @_); push @out, $k unless $seen{$k}++ }
    sub named { my $t = fold(shift); for my $r (@nrx) { return 1 if $t =~ $r } return 0 }
    sub scan {
      my ($text, $where) = @_;
      unless ($text =~ /publish-scan:allow/) {
        for my $s (@sec) {
          next unless $text =~ $s->[0];
          my $m = $&;
          next if $s->[2] && $m =~ $s->[2];
          hit($s->[1], $where); last;
        }
        if ($generic && $text =~ $assign) {
          my $v = $1;
          hit("a password or key in an assignment", $where)
            if $v =~ /[A-Za-z]/ && $v =~ /\d/ && $v !~ /\$\{|<|example|xxxx|changeme|your/i;
        }
      }
      hit("a private name", $where) if named($text);
    }
    my ($c, $mode, $file, $hdr) = ("", "", "", 0);
    sub at { my $w = shift; return $c eq "" ? $w : "$w ($c)" }
    while (defined(my $raw = <STDIN>)) {
      my $l = decode("UTF-8", $raw); $l =~ s/\r?\n\z//;
      if ($l =~ /^\x01C (.*)\z/) { $c = $1; next }
      if ($l =~ /^\x01([MDB])\z/) { $mode = $1; $file = ""; $hdr = 0; next }
      if ($mode eq "M") { scan($l, at("the message")) }
      elsif ($mode eq "B") { scan($l, "the branch name") if length $l }
      elsif ($mode eq "D") {
        if ($l =~ /^diff --git /) { $hdr = 1; $file = ""; next }
        if ($hdr) {
          if ($l =~ /^\+\+\+ (.*)\z/) {
            my $f = $1; $f =~ s/^"(.*)"\z/$1/; $f =~ s{^b/}{};
            if ($f ne "/dev/null") { $file = $f; scan($f, at("a file name")) }
          }
          $hdr = 0 if $l =~ /^@@/;
          next;
        }
        next unless $l =~ /^\+/;
        my $show = $file eq "" ? "a file" : named($file) ? "a file whose name is private" : $file;
        scan(substr($l, 1), at($show));
      }
    }
    print "$_\n" for @out;
    ' < "$stream" > "$found" || { echo "The scan could not run (perl), so nothing is let through."; exit 1; }
    # Spec 052: what the public repository's files and outgoing commits must
    # never hold (a backbone entry or recipe, a machine path, a private name),
    # from the one list in profile_check.py that repo-check reads too. Exempt there:
    # a forks shell, a fork or the backbone in a group, public_check = false. A
    # group repository registered private, on a private remote, meets the names only.
    leaked=""
    case "$mode" in
      range|push|staged)
        leaked=$(mktemp)
        "$(just _py)" .ai-backbone/profile_check.py "$dir" "$mode" ${arg:+"$arg"} < "$refs" > "$leaked"; rc=$?
        if [ "$rc" -ne 0 ]; then
          rm -f "$leaked"
          [ "$rc" -ne 3 ] || exit 1   # registered private, the remote is public: it said so
          echo "The leak check could not run (profile_check.py), so nothing is let through."; exit 1
        fi
        cat "$leaked" >> "$found"; rm -f "$leaked"
        leaked=$(cut -f1 "$found" | grep -E '^(backbone-entry|backbone-recipe|machine-path|private-name)$' || true) ;;
    esac
    [ -s "$found" ] || exit 0
    case "$mode" in
      range|push) echo "Not sent: what would leave repo/ holds what must not be public. Nothing was pushed." ;;
      staged|msg) echo "Not committed: this commit holds what must not be public." ;;
      history)    echo "The history holds a secret:" ;;
      review)     echo "Not sent: the range under review holds a secret. No reviewer was called." ;;
    esac
    while IFS=$'\t' read -r kind where; do printf '  %s in %s\n' "$kind" "$where"; done < "$found"
    echo "  The values are not shown. Private names live in brain/private-names.txt or brain/<name>/private-names.txt."
    if [ -n "$leaked" ]; then
      echo "  A backbone file or recipe and a path of this machine stay in the shell; a public repository names none (spec 052). CHANGELOG.md may name a recipe."
    fi
    case "$mode" in
      range|push) echo "  The commit or tag itself carries it, so a later commit that deletes it is not enough: change the commits or tags not yet published, then publish again." ;;
      staged|msg) echo "  Take it out (a secret belongs in brain/secrets/, a private name in the shell), then save again." ;;
      review) echo "  The commit itself carries it, so this range stays refused: rotate the secret, then write a later commit of main into docs/reviews/.last-review to review from there." ;;
    esac
    exit 1

# repo/'s own hooks in a shell (spec 047): the publish scan on every commit,
# its message and every push, so a secret or a private name is refused where
# it is written and not only at `just publish`. They live in repo/'s .git,
# which is nobody's history; a hook that was there before is kept beside it as
# <hook>.before-shell. A pre-push hook that always refuses is the project's
# never-push lock and stays active instead (spec 048). save, publish and
# hooks-install call this, and it is quiet when they are in place. A hook finds
# the shell as the folder above repo/. A group or forks shell writes its
# repositories the group hooks instead (spec 048): the publish scan and
# gitleaks on the staged files through _group-repo-hook, never a backbone file
# inside the repository itself.
[positional-arguments]
_shell-hooks dir="":
    #!/usr/bin/env bash
    set -euo pipefail
    code="${1:-$(just _code-dir)}"; [ "$code" != "." ] || exit 0
    root=$(pwd -P)
    # The hooks belong to the fork's git directory, which every worktree of the
    # fork shares, so they name the shell's own folder (its first worktree), never
    # a temporary worktree of it (a delegate job's) that is gone before the push.
    main_root=$(git -C "$root" worktree list --porcelain 2>/dev/null | awk '/^worktree / { print substr($0, 10); exit }' || true)
    if [ -n "$main_root" ] && [ -f "$main_root/Justfile" ]; then root=$(cd "$main_root" && pwd -P); fi
    root_q=$(printf '%s' "$root" | sed "s/'/'\\\\''/g")
    hooks=$(git -C "$code" rev-parse --path-format=absolute --git-path hooks 2>/dev/null) || exit 0
    # A repository's hooks belong to the shell that holds its .git. A temporary
    # copy of a shell whose $code still reaches the real repository (a link)
    # wrote the copy's Justfile into it, and once the copy was deleted every
    # commit there failed (n-930ea6). Such a repository is left alone, and said.
    common=$(git -C "$code" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
    common=$(cd "$common" 2>/dev/null && pwd -P) || exit 0
    case "$common/" in
      "$root"/*) ;;
      *) echo "Hooks left alone in $code: its repository is $(dirname "$common"), which this folder ($root) does not hold (a temporary copy of the shell?). just hooks-install in the shell that holds it writes them."; exit 0 ;;
    esac
    mkdir -p "$hooks"
    # A prek registration in the repository's git config (prek 0.6.1; _prek-hooks
    # says why) runs beside the files below, and it moves with .git: in a
    # shell's repo/ and a group's repos/<name>/, which keep no prek config, it
    # refused the commit that drops the backbone files, so shell-convert and
    # group-add went back (issue #15). It becomes prek's files first, which the
    # loop keeps aside as <hook>.before-shell like any earlier hook.
    reg=$(git -C "$code" config --get-all prek.managedhook 2>/dev/null || true)
    if [ -n "$reg" ] && command -v prek >/dev/null 2>&1; then
      just -f "$root/Justfile" -d "$code" _prek-hooks $reg >/dev/null 2>&1 || true
    fi
    layout=$(just _layout)
    group=""
    if [ "$layout" = group ] || [ "$layout" = forks ]; then group=yes; fi
    for h in pre-commit commit-msg pre-push; do
      if [ "$h" = pre-push ]; then
        lock=$("$(just _py)" .ai-backbone/groups.py never-push "$code")
        [ -z "$lock" ] || continue
      fi
      if [ -n "$group" ]; then
        case "$h" in
          pre-commit) run='_group-repo-hook pre-commit "$top"' ;;
          commit-msg) run='_group-repo-hook commit-msg "$top" "$m"' ;;
          pre-push)   run='_publish-scan "$top" push "$1"' ;;
        esac
      else
        case "$h" in
          pre-commit) run='_publish-scan "$top" staged' ;;
          commit-msg) run='_publish-scan "$top" msg "$m" && just -f "'"$root_q"'/Justfile" -d "'"$root_q"'" _commit-msg-check "$m"' ;;
          pre-push)   run='_publish-scan "$top" push "$1"' ;;
        esac
      fi
      if [ -n "$group" ]; then
        body=$(printf '%s\n' '#!/bin/sh' \
          '# Written by the group shell around this repository (ai-backbone spec 048).' \
          '# Before a commit: the shell scans for secrets and private names and' \
          '# gitleaks scans the staged files, then its own prek hooks when it' \
          '# carries a .pre-commit-config.yaml. Before a push: the publish scan,' \
          '# which just publish runs again.' \
          'top=$(git rev-parse --show-toplevel) || exit 1' \
          'm="${1:-}"; case "$m" in ""|/*|[A-Za-z]:[\\/]*) ;; *) m="$PWD/$m" ;; esac' \
          "just -f '$root_q/Justfile' -d '$root_q' $run")
      else
        body=$(printf '%s\n' '#!/bin/sh' \
          '# Written by the private shell around this repository (ai-backbone spec 047):' \
          '# its scan for secrets and private names. just publish runs it again.' \
          'top=$(git rev-parse --show-toplevel) || exit 1' \
          'm="${1:-}"; case "$m" in ""|/*|[A-Za-z]:[\\/]*) ;; *) m="$PWD/$m" ;; esac' \
          "just -f '$root_q/Justfile' -d '$root_q' $run")
      fi
      f="$hooks/$h"
      if [ -f "$f" ] && [ "$(cat "$f")" = "$body" ]; then continue; fi
      if [ -f "$f" ] && ! grep -qE 'ai-backbone spec 04[78]' "$f"; then mv "$f" "$f.before-shell"; fi
      printf '%s\n' "$body" > "$f.new.$$"; chmod +x "$f.new.$$"; mv -f "$f.new.$$" "$f"
    done
    # Spec 049: after every commit the repository's code map is refreshed in
    # the background; the commit never waits for it and never fails by it.
    body=$(printf '%s\n' '#!/bin/sh' \
      '# Written by the shell around this repository (ai-backbone spec 049):' \
      '# refresh the code map graphify query reads, in the background.' \
      'top=$(git rev-parse --show-toplevel) || exit 0' \
      'nh=""; command -v nohup >/dev/null 2>&1 && nh=nohup' \
      "(\$nh just -f '$root_q/Justfile' -d '$root_q' _map-refresh \"\$top\" >/dev/null 2>&1 &)" \
      'exit 0')
    f="$hooks/post-commit"
    if ! { [ -f "$f" ] && [ "$(cat "$f")" = "$body" ]; }; then
      if [ -f "$f" ] && ! grep -qE 'ai-backbone spec 049' "$f"; then mv "$f" "$f.before-shell"; fi
      printf '%s\n' "$body" > "$f.new.$$"; chmod +x "$f.new.$$"; mv -f "$f.new.$$" "$f"
    fi

# What a group repository's hook stubs run in the shell (spec 048): the same
# publish scan a shell's repo/ gets (staged content, or the message), then
# gitleaks on the staged files, then the repository's own prek hooks when it
# carries a .pre-commit-config.yaml — both nets run, and nothing of the shell
# is written into the repository. The message also meets the shell's
# _commit-msg-check. A missing gitleaks refuses the commit rather than passing
# it unseen: the scan this exists for must run, or the save stops with where
# to get it. Runs with the shell as the working directory; git runs the stub
# with the repository as its own.
[positional-arguments]
_group-repo-hook stage repo msgfile="":
    #!/usr/bin/env bash
    set -uo pipefail
    stage="$1"; repo="$2"; msgf="${3:-}"
    [ -d "$repo" ] || { echo "Not committed: $repo is not there."; exit 1; }
    rc=0
    if [ "$stage" = commit-msg ]; then
      just _publish-scan "$repo" msg "$msgf" || rc=1
    else
      just _publish-scan "$repo" staged || rc=1
    fi
    if [ "$stage" = pre-commit ]; then
      gl=$(command -v gitleaks 2>/dev/null || true)
      # prek's store on Windows is %LOCALAPPDATA%\prek, not ~/.cache/prek;
      # -x also finds the gitleaks.exe it builds there.
      lad=""; [ -z "${PREK_HOME:-}" ] && [ -n "${LOCALAPPDATA:-}" ] && lad=$(cygpath -u "$LOCALAPPDATA" 2>/dev/null || printf '%s' "$LOCALAPPDATA")/prek
      if [ -z "$gl" ]; then
        for ph in "${PREK_HOME:-$HOME/.cache/prek}" ${lad:+"$lad"}; do
          for d in "$ph"/hooks/golang-*/bin; do
            [ -x "$d/gitleaks" ] || continue
            gl="$d/gitleaks"; break 2
          done
        done
      fi
      if [ -z "$gl" ]; then
        echo "Not committed: no gitleaks on this machine. Install it (brew install gitleaks), or run 'just hooks-install' in the shell so prek builds one."
        rc=1
      elif ! ( cd "$repo" && "$gl" protect --staged --redact=100 ); then
        echo "Not committed: gitleaks found a secret in the staged files of $repo. The values stay unprinted; take the secret out, then save again."
        rc=1
      fi
    fi
    if [ -f "$repo/.pre-commit-config.yaml" ]; then
      if command -v prek >/dev/null 2>&1; then
        case "$stage" in
          pre-commit)
            ( cd "$repo" && prek run --stage pre-commit ) || rc=1 ;;
          commit-msg)
            ( cd "$repo" && prek run --stage commit-msg --commit-msg-filename "$msgf" ) || rc=1 ;;
        esac
      else
        echo "warn: $repo carries a .pre-commit-config.yaml and prek is not installed, so its own hooks did not run."
      fi
    fi
    # A fork follows its upstream's commit style ("text_view: Let …"), not this
    # shell's conventional prefixes: the publish scan above still reads its
    # message. Until 2026-11-23 a job's hook links were broken, so no worker
    # commit in a fork met this check and nobody saw it refuse upstream style.
    if [ "$stage" = commit-msg ] && [ -n "$msgf" ]; then
      repo_kind=""
      if [ "$(just _layout)" = forks ]; then repo_kind=fork
      else repo_kind=$("$(just _py)" .ai-backbone/groups.py kind "$(basename "$repo")" 2>/dev/null || true); fi
      if [ "$repo_kind" != fork ]; then just _commit-msg-check "$msgf" || rc=1; fi
    fi
    exit "$rc"

# With no --apply this is read-only: every destination, untracked file,
# local-only branch and clash is reported before anything can move (spec 048).
# Apply never pushes: it refuses local-only branches, clones a remote-backed
# project without moving its old folder, strips backbone and moved shell files in
# one local commit, and tests both places. A project with no remote moves; a
# never-push project moves even when origin is set, loses that origin and keeps
# its pre-push lock. --fresh-history archives its old Git history first.
# Show how an existing project joins this group, or apply the checked plan.
[group('setup')]
[positional-arguments]
group-add path="" *args:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/groups.py add "$@"

# Finish an earlier group move: test, strip the repository in one local commit, then test again.
[group('setup')]
[positional-arguments]
group-strip name:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/groups.py strip "$@"

# Repair helper calls in an already moved repository, test them and make one local commit.
[group('setup')]
[positional-arguments]
group-repair name:
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/groups.py repair "$@"

# Check that every repository in this group looks ready to be public (spec 048),
# or repo/ in a layout = "shell" project (spec 052). With no name it checks all
# of repos/*; a name checks one. Standard files, backbone traces, absolute home
# paths, gitleaks and the public profile (profile_check.py) are PASS/FAIL; a
# missing CODE_OF_CONDUCT.md, README build/test section or ARCHITECTURE.md, and
# an AGENTS.md over 150 lines, are warnings. Set
# public_check = false in the shell or a [repos.<name>] table to exempt it.
# Does each repository of this group, or repo/, look ready to be public? just repo-check [name]
[group('setup')]
[positional-arguments]
repo-check name="":
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/groups.py repo-check ${1:+"$1"}

# Before a group's private repository turns public: every commit, message, branch
# and tag it has here or on its remote meets the publish scan as if it were
# pushed to a new public remote, then repo-check reads its files.
[positional-arguments]
_public-ready name:
    #!/usr/bin/env bash
    set -uo pipefail
    name=$("$(just _py)" .ai-backbone/groups.py resolve "$1") || exit 1
    rc=0
    if git -C "repos/$name" remote get-url origin >/dev/null 2>&1; then
      git -C "repos/$name" fetch -q --tags origin || { echo "Not checked: the remote of repos/$name could not be read."; exit 1; }
    fi
    git -C "repos/$name" for-each-ref --format='%(refname) %(objectname) %(refname) 0' refs/heads refs/remotes/origin refs/tags \
      | just _publish-scan "repos/$name" push turning-public || rc=1
    just repo-check "$name" || rc=1
    exit $rc

# Stale-doc candidates, per repository: a report that never fails · just docs-audit [name]
#
# Paths the docs/ and README name that are not there (only those that read
# as the repository's own: the first folder is here, or a commit deleted
# it), `just <recipe>` in backticks or a fenced block that no reachable
# Justfile defines (the repository's and the shell's, imports and aliases
# included, read with `just --dump --dump-format json`, measured on just
# 1.59.0), and notes marked `status: active` whose date is older than 60 days
# and that git (or, untracked, the file's time) has not seen change in 60
# days: in the repository's docs/, and in a group the shell's
# docs/specs/<name>/ and brain/<name>/. Prints file:line lines and a count
# and exits 0 whatever it finds. In a group or forks shell with no name it
# reads every repos/*; in a single project or a repo/ shell, the one.
# [private]: the list a person reads stays at its ceiling (70).
[private]
[positional-arguments]
docs-audit name="":
    #!/usr/bin/env bash
    set -uo pipefail
    "$(just _py)" .ai-backbone/groups.py docs-audit ${1:+"$1"}

# The public repo profile (spec 052) into repo/ or repos/<name>/ · just public-profile [name]
#
# Every profile file of .ai-backbone/templates/public/ that is missing is
# written (the template's path without .tmpl); one that exists, even an empty
# one, is never touched. The project's name fills {{project}}. The fast
# and the full command come from the stack layer: a `_public-fast` and a
# `_public-gate` recipe in stack.just, each printing one command in the
# stack's own tool, never just. With none the hole stays and the output says
# so. It prints what it wrote and what is left to fill. A forks shell, a fork
# and the backbone itself are refused: forks follow upstream (047). The logic
# is .ai-backbone/public_profile.py; shell-convert and group-add run it.
# [private]: the agent runs it once per project, and the list a person reads
# stays at its ceiling.
[private]
[positional-arguments]
public-profile name="":
    #!/usr/bin/env bash
    set -euo pipefail
    "$(just _py)" .ai-backbone/public_profile.py ${1:+"$1"}

# Turn this single-repo project into a private shell with its code in repo/ (spec 047) · just shell-convert back undoes it
#
# In order, and it stops at the first refusal with nothing moved: a clean
# tree; stack.just rooted at code_dir; the tests; a scan of every commit of
# every branch for secrets, because that history goes public as it stands (it
# is never rewritten). Then the project's .git becomes repo/.git, so repo/
# keeps the whole history, its branches, tags, remote and settings; every
# tracked file that is not ours moves into repo/; repo/ drops the backbone
# files in one ordinary commit; the shell gets a repository of its own for
# what stayed; the tests run again, now inside repo/, and red there goes back.
#
# What stays in the shell: the backbone (.ai-backbone/, .agents/, .claude/,
# the pre-commit config), the agent rules and their copies, the Justfile and
# stack.just, docs/specs/, docs/adr/ and the backbone's other files in docs/,
# .references/, .archive/ and brain/. .gitignore, .gitattributes and
# .editorconfig are in both. Everything else is the project's: README,
# LICENSE, CHANGELOG, the code, its tests, user docs and .github/workflows.
# A project that wants its ADRs public moves them into repo/ afterwards.
# [private]: the agent runs it once per project, and the list a person reads
# stays at its ceiling (the self-test's count of a new project's recipes).
[private]
[positional-arguments]
shell-convert mode="":
    #!/usr/bin/env bash
    set -euo pipefail
    case "$1" in ""|back) ;; *) echo "Say just shell-convert, or just shell-convert back to undo one."; exit 1 ;; esac
    if [ -n "$(just _is-backbone)" ]; then echo "Not converted: the backbone stays a single repository (spec 047)."; exit 1; fi
    if [ "$1" = back ]; then just _shell-back; exit; fi
    no() { echo "Not converted: $1 Nothing was moved."; exit 1; }
    [ "$(just _code-dir)" = "." ] || no "this project is a shell already (.ai-backbone/project.toml)."
    [ -n "$(just _is-repo)" ] || no "this folder is not a git repository."
    [ -d .git ] || no "this is a linked worktree; convert the project's own folder."
    [ ! -e repo ] || no "there is a repo/ here already."
    [ -z "$(git status --porcelain --untracked-files=all)" ] || no "there is work not saved yet. Save it first (just save)."
    branch=$(git symbolic-ref -q --short HEAD) || no "no branch is checked out."
    if [ -f stack.just ] && ! grep -q 'code_dir' stack.just; then
      no "stack.just does not know repo/ yet, so the tests would run in the wrong folder afterwards. Give it the code_dir line of .ai-backbone/examples/stack-<lang>.just, root its folders there (cd {{{{code_dir}}), save, and convert."
    fi
    echo "1/5 the tests, before anything moves"
    just _test-if-any || no "the tests fail."
    echo "2/5 every commit of every branch, for secrets: that history goes public as it stands"
    just _publish-scan . history || no "the history holds a secret, and it is never rewritten here. Revoke it where it was issued, then decide with the maintainer."
    shellonly='^(\.ai-backbone/|\.agents/|\.claude/|\.junie/|\.vscode/|\.github/copilot-instructions\.md$|AGENTS\.md$|CLAUDE\.md$|GEMINI\.md$|Justfile$|stack\.just$|\.pre-commit-config\.yaml$|docs/specs/|docs/adr/|docs/(backlog|routine-log|audit-lenses)\.md$|docs/(upstream|radar)\.toml$|\.graphifyignore$|graphify-out/|\.references/|\.archive/|brain/)'
    both='^(\.gitignore|\.gitattributes|\.editorconfig)$'
    had_project=no; [ ! -f .ai-backbone/project.toml ] || had_project=yes
    had_gitignore=no; [ ! -f .gitignore ] || had_gitignore=yes
    undo_move() {
      echo "repo/ refused the commit that drops the backbone files. Going back."
      git -C repo reset -q --hard
      mv repo/.git .git
      while IFS= read -r -d '' f; do
        if [ -e "$f" ]; then rm -f "repo/$f"
        else mkdir -p "$(dirname "$f")"; mv "repo/$f" "$f"
        fi
      done < <(git ls-files -z)
      find repo -depth -type d -empty -delete 2>/dev/null || true
      git reset -q --hard
      [ "$had_project" = yes ] || rm -f .ai-backbone/project.toml
      [ "$had_gitignore" = yes ] || rm -f .gitignore
      hooks=$(git rev-parse --path-format=absolute --git-path hooks)
      for h in pre-commit commit-msg pre-push; do
        if grep -qs 'ai-backbone spec 047' "$hooks/$h"; then rm -f "$hooks/$h"; fi
        if [ -f "$hooks/$h.before-shell" ]; then mv "$hooks/$h.before-shell" "$hooks/$h"; fi
      done
      echo "Not converted: the original layout, saved files and hooks are back. No conversion commit was made."
    }
    echo "3/5 the code into repo/, with its whole history"
    mkdir repo; mv .git repo/.git
    while IFS= read -r -d '' f; do
      if [[ "$f" =~ $both ]]; then cp -p "$f" "repo/$f"
      elif [[ "$f" =~ $shellonly ]]; then :
      else mkdir -p "repo/$(dirname "$f")"; mv "$f" "repo/$f"; rmdir -p "$(dirname "$f")" 2>/dev/null || true
      fi
    done < <(git -C repo ls-files -z)
    if [ -f .ai-backbone/project.toml ]; then printf '\nlayout = "shell"\n' >> .ai-backbone/project.toml
    else printf '# This project is a private shell; its public code is in repo/ (spec 047).\nlayout = "shell"\n' > .ai-backbone/project.toml; fi
    grep -qx 'repo/' .gitignore 2>/dev/null || printf 'repo/\n' >> .gitignore
    just _shell-hooks
    git -C repo add -A
    if ! git -C repo commit -q -m "chore: keep the backbone, specs and agent rules out of the public code"; then
      undo_move
      exit 1
    fi
    echo "4/5 the shell's own repository, for what stayed"
    git init -q
    git symbolic-ref HEAD "refs/heads/$branch"
    { git -C repo config --get-regexp '^ai-backbone\.' 2>/dev/null || true; } | while read -r k v; do git config "$k" "$v"; done
    git add -A
    git commit -q -m "chore: a private shell around repo/ (spec 047)"
    just hooks-install >/dev/null 2>&1 || echo "  the shell's hooks did not install; run: just hooks-install"
    echo "5/5 the tests again, now inside repo/"
    if ! just _test-if-any; then echo "The tests fail after the move. Going back."; just _shell-back; exit 1; fi
    echo
    echo "Converted. repo/ holds the code and its whole history ($(git -C repo rev-list --count HEAD) commits on $branch);"
    echo "the shell holds the backbone, the specs and brain/, in a history of its own."
    if git -C repo remote get-url origin >/dev/null 2>&1; then echo "  repo/ keeps its remote: just publish sends it there, after the scan."; fi
    echo "  The shell has no remote yet. Its private one: gh repo create $(just _slug "$(basename "$PWD")")-shell --private --source=. --remote=origin"
    echo "The way back, if this was a mistake: just shell-convert back"
    echo "  (the files return to one folder, repo/'s history stays, one commit brings the backbone files back; the shell's own history is kept in brain/)"
    echo
    just public-profile || echo "The public profile was not written; run: just public-profile"

# `just shell-convert back`: one repository again. repo/'s .git returns to the
# root with its history, its files move back beside the shell's, and one
# ordinary commit takes the shell's files in. The shell's own .git is kept in
# brain/shell-git-<time>, never deleted. Refused while either has unsaved work
# or a file of repo/ would land on one of the shell's.
_shell-back:
    #!/usr/bin/env bash
    set -euo pipefail
    no() { echo "Not undone: $1 Nothing was moved."; exit 1; }
    [ "$(just _code-dir)" = repo ] || no "this project is not a shell."
    [ -d repo/.git ] || no "repo/ has no .git of its own."
    [ -z "$(git -C repo status --porcelain --untracked-files=all)" ] || no "repo/ has work not saved yet."
    if [ -d .git ] && [ -n "$(git status --porcelain --untracked-files=all)" ]; then no "the shell has work not saved yet."; fi
    both='^(\.gitignore|\.gitattributes|\.editorconfig)$'
    clash=$({ git -C repo ls-files | grep -vE "$both" || true; } | while IFS= read -r f; do [ ! -e "$f" ] || printf '  %s\n' "$f"; done)
    if [ -n "$clash" ]; then printf '%s\n' "$clash"; no "the files above are in repo/ and in the shell both; rename or remove one of each."; fi
    keep=""
    if [ -d .git ]; then mkdir -p brain; keep="brain/shell-git-$(date +%Y%m%d-%H%M%S)"; mv .git "$keep"; fi
    hooks=$(git -C repo rev-parse --path-format=absolute --git-path hooks)
    for h in pre-commit commit-msg pre-push; do
      if grep -qs 'ai-backbone spec 047' "$hooks/$h"; then rm -f "$hooks/$h"; fi
      if [ -f "$hooks/$h.before-shell" ]; then mv "$hooks/$h.before-shell" "$hooks/$h"; fi
    done
    while IFS= read -r -d '' f; do
      mkdir -p "$(dirname "$f")"; mv -f "repo/$f" "$f"
    done < <(git -C repo ls-files -z)
    mv repo/.git .git
    find repo -depth -type d -empty -delete 2>/dev/null || true
    toml=.ai-backbone/project.toml
    if grep -vE '^[[:space:]]*(layout[[:space:]]*=|#)' "$toml" | grep -q '[^[:space:]]'; then
      grep -vE '^[[:space:]]*layout[[:space:]]*=' "$toml" > "$toml.t"; mv "$toml.t" "$toml"
    else rm -f "$toml"; fi
    git add -A
    if ! git commit -q -m "chore: back to a single repository (spec 047)"; then
      echo "The files are back in one folder, but the checks refused the commit; save it with just save."; exit 1
    fi
    echo "One repository again: the backbone files are back in its history ($(git log -1 --format=%h))."
    if [ -n "$keep" ]; then echo "  The shell's own history is kept in $keep."; fi
    if [ -e repo ]; then echo "  repo/ still holds files git ignores (a build); they were left where they are."; fi

# A project has a version of its own, not only the backbone's: CalVer
# YY.M.PATCH (https://calver.org), which is also valid Semantic Versioning, in
# its CHANGELOG.md after keepachangelog.com, as a tag vYY.M.PATCH that goes to
# GitHub with the backup. It is cut at a meaningful point — when a spec is done,
# and when a fix goes out on its own between specs — by the agent; the person
# types nothing. The next version is this month's YY.M.0 when the last tag is
# from another month or is an old SemVer number, otherwise the last patch plus
# one. patch, minor and major are still accepted, and all mean that same next
# CalVer version. Two runs: the first drafts the notes and stops, the second
# tags (spec 022). `just release 0.1.0` cuts that one SemVer version instead
# (n-e7f8df), when it is above every version tag there is: from its own
# `## [0.1.0]` section when CHANGELOG.md has one ([Unreleased] must then be
# empty), otherwise from [Unreleased] as above. A plain `just release` after it
# is CalVer again and says so, unless .ai-backbone/project.toml says
# versions = "semver": then it asks for the version.
# Cut a version of this project: just release (spec 016, CalVer since spec 039)
[group('safety')]
[positional-arguments]
release step="":
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -z "$(just _is-repo)" ]; then echo "No git repo yet. Run: git init"; exit 1; fi
    # In a shell (spec 047) a version is the public code's: its CHANGELOG.md,
    # its commit and its tag are in repo/. The recipes called below still come
    # from the shell's Justfile, never from one repo/ may have of its own.
    versions=$(just _versions)
    code=$(just _code-dir)
    if [ "$code" != "." ]; then cd "$code"; export JUST_JUSTFILE="{{justfile()}}"; fi
    if [ -n "$(just _is-backbone)" ]; then
      echo "The backbone's own versions are cut by hand: line 1 of core.just, CHANGELOG.md, a tag. This is for projects."; exit 1
    fi
    step="${1:-}"
    # One explicit SemVer version (semver.org): three numbers without leading
    # zeros and an optional pre-release; no v, and no +build, which a tag
    # cannot order by.
    explicit=""
    semver='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*)?$'
    case "$step" in
      ""|patch|minor|major) ;;
      *) if [[ $step =~ $semver ]]; then explicit=$step
         else echo "just release takes nothing, patch, minor or major (all the next CalVer version), or one SemVer version such as 0.1.0 or 1.0.0-rc.1: three numbers without leading zeros, no v, no +build."; exit 1; fi ;;
    esac
    # A version names a saved state, and nothing else. The one file that may
    # differ is CHANGELOG.md: the notes a first `just release` drafted there and
    # the person read, and may have changed, before this one (spec 022).
    if [ -n "$(git status --porcelain | grep -v '^.. CHANGELOG\.md$' || true)" ]; then
      echo "Not released: there is work not saved yet. A version is a saved state: just save, then just release."; exit 1
    fi
    if ! git rev-parse -q --verify HEAD >/dev/null; then echo "Nothing to release yet: there is no save."; exit 0; fi
    # The last version: the highest vX.Y.Z tag. A pre-release tag (v1.0.0-rc.1)
    # is not a version this recipe counts from.
    last=$(git tag --list 'v[0-9]*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -t. -k1.2,1n -k2,2n -k3,3n | tail -n 1 || true)
    if [ -n "$last" ]; then range="$last..HEAD"; else range=HEAD; fi
    # Every commit since, one record each: its subject, then its body.
    log=$(mktemp); trap 'rm -f "$log"' EXIT
    git log --no-merges --format='%s%x1f%b%x1e' $range > "$log"
    count=$(tr -cd '\036' < "$log" | wc -c | tr -d ' ')
    if [ -n "$last" ] && [ "$count" -eq 0 ]; then echo "Nothing to release: no save since $last."; exit 0; fi
    # CalVer YY.M.PATCH (spec 039): this month's .0 when the last tag is from
    # another month or is an old SemVer number, otherwise the last patch plus
    # one. Two-digit year, month without a leading zero.
    today=$(date +%Y-%m-%d)
    calnote=""
    if [ -n "$explicit" ]; then
      # Taken only above every version tag here, pre-releases counted, in
      # SemVer order; a CalVer tag is SemVer too.
      next=$explicit; tag="v$next"
      above=$(git tag --list 'v[0-9]*' | perl -e '
        sub key { my ($v) = @_; $v =~ s/^v//; $v =~ s/\+.*//s; my ($c, $p) = split /-/, $v, 2; return [[split /\./, $c], defined $p ? [split /\./, $p] : undef] }
        sub cmpv { my ($x, $y) = (key($_[0]), key($_[1]));
          for my $i (0 .. 2) { my $c = $x->[0][$i] <=> $y->[0][$i]; return $c if $c }
          my ($p, $q) = ($x->[1], $y->[1]);
          return 0 if !$p && !$q; return 1 if !$p; return -1 if !$q;
          for my $i (0 .. ($#$p > $#$q ? $#$p : $#$q)) {
            return -1 if $i > $#$p; return 1 if $i > $#$q;
            my ($s, $t) = ($p->[$i], $q->[$i]); my ($sn, $tn) = ($s =~ /^\d+$/, $t =~ /^\d+$/);
            my $c = $sn && $tn ? $s <=> $t : $sn ? -1 : $tn ? 1 : $s cmp $t; return $c if $c }
          return 0 }
        my $want = shift; my $top;
        while (my $t = <STDIN>) { chomp $t; next unless $t =~ /^v\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$/;
          $top = $t if cmpv($t, $want) >= 0 && (!defined $top || cmpv($t, $top) > 0) }
        print defined $top ? (cmpv($top, $want) == 0 ? "same $top" : "newer $top") : "";' "$next")
      case "$above" in
        same*) echo "Not released: the tag ${above#same } is there already."; exit 1 ;;
        newer*) echo "Not released: $tag is not above ${above#newer }, the newest version here. Name a higher one."; exit 1 ;;
      esac
    else
      if [ "$versions" = semver ]; then
        echo "Not released: this project's versions are SemVer (versions = \"semver\" in .ai-backbone/project.toml), so name the next one${last:+, above $last}: just release <X.Y.Z>"; exit 1
      fi
      yy=$(date +%y); mm=$(date +%m); mm=${mm#0}
      case "${last#v}" in
        "$yy.$mm."*) IFS=. read -r _ _ p <<<"${last#v}"; next="$yy.$mm.$((p + 1))" ;;
        *) next="$yy.$mm.0" ;;
      esac
      tag="v$next"
      if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then echo "Not released: the tag $tag is there already."; exit 1; fi
      if [ -n "$step" ]; then echo "patch, minor and major all mean the next CalVer version now: $next"; fi
      # After a SemVer version a plain release is CalVer again: said once, in
      # the run that first shows the version.
      case "$last" in
        ""|v[1-9][0-9].[1-9].*|v[1-9][0-9].1[0-2].*) ;;
        *) calnote="  note  the last version, $last, is SemVer; this one is CalVer, as a plain just release always is. To stay on SemVer: just release <X.Y.Z>, and versions = \"semver\" in .ai-backbone/project.toml." ;;
      esac
    fi
    # The entry. Never notes the person has not seen (spec 022). What the
    # commits say is drafted for whoever uses the thing: what was added, fixed
    # and changed, one line each, a subject cut at its first " — ", a breaking
    # one marked. Chores, docs, tests and the like are left out. The first
    # `just release` after new saves writes the draft into [Unreleased] —
    # all of it when the section is empty, and when somebody wrote notes there,
    # only the lines their words do not carry yet, each under its heading —
    # shows it, and stops. The next one, at the same save, releases whatever
    # [Unreleased] then says. Notes that already carry every line go at once.
    new=0; [ -f CHANGELOG.md ] || new=1
    if [ "$new" -eq 1 ] && { [ -n "$explicit" ] || [ "$versions" = semver ]; }; then
      printf '%s\n' '# Changelog' '' \
        'What each version of this project changed, newest first. The format follows' \
        '[Keep a Changelog](https://keepachangelog.com), and the versions follow' \
        '[Semantic Versioning](https://semver.org).' '' '## [Unreleased]' > CHANGELOG.md
    elif [ "$new" -eq 1 ]; then
      printf '%s\n' '# Changelog' '' \
        'What each version of this project changed, newest first. The format follows' \
        '[Keep a Changelog](https://keepachangelog.com), and the versions follow' \
        'CalVer YY.M.PATCH (https://calver.org), which is also valid' \
        '[Semantic Versioning](https://semver.org).' '' '## [Unreleased]' > CHANGELOG.md
    fi
    body=$(mktemp); draft=$(mktemp); cl=$(mktemp); pre=$(mktemp); missing=$(mktemp)
    trap 'rm -f "$log" "$body" "$draft" "$cl" "$pre" "$missing"' EXIT
    # A changelog saved with CRLF is read, and written back, with LF: a \r
    # kept "### Fixed" from matching "### Fixed", and made an empty section
    # look written.
    if [ -n "$(tr -cd '\r' < CHANGELOG.md)" ]; then tr -d '\r' < CHANGELOG.md > "$cl" && cat "$cl" > CHANGELOG.md; fi
    # The notes without the blank lines around them, so a line offered at the
    # end of a heading's list joins it. [Unreleased] in any case of letters.
    awk 'tolower($0) ~ /^## \[unreleased\]/ { on = 1; next } on && /^## / { exit } on' CHANGELOG.md | sed -e '/./,$!d' \
      | awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] ~ /^[ \t]*$/) n--; for (i = 1; i <= n; i++) print l[i] }' > "$body" || true
    # The draft run left its own record (spec 022); the CalVer note is said in
    # the run that first shows the version, so not again in the run after it.
    stamp=$(git rev-parse --git-path ai-backbone-release-draft)
    sstamp=$(git rev-parse --git-path ai-backbone-release-section)
    drafted=0; [ ! -s "$stamp" ] || drafted=1
    # A version written ahead: an explicit version whose own `## [X.Y.Z]`
    # section is in CHANGELOG.md already, dated or not (n-e7f8df). That text is
    # the notes, nothing is drafted into it, and [Unreleased] stays as it is.
    heading() { awk -v v="$next" -v want="$1" 'index($0, "## [" v "]") == 1 && (length($0) == length(v) + 5 || substr($0, length(v) + 6, 1) == " ") { f = 1; if (want == "find") exit; on = 1; next }
      want == "find" { next } on && /^## / { exit } on
      END { if (want == "find") exit !f }' CHANGELOG.md; }
    written=""
    if [ -n "$explicit" ] && heading find; then written=1; fi
    if [ -n "$written" ]; then
      heading text | sed -e '/./,$!d' | awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] ~ /^[ \t]*$/) n--; for (i = 1; i <= n; i++) print l[i] }' > "$cl"
      if [ -z "$(tr -d ' \t\n' < "$cl")" ]; then
        echo "Not released: the [$next] section in CHANGELOG.md is empty. Write what $tag brings there, then: just release $next"; exit 1
      fi
      if [ -n "$(tr -d ' \t\n' < "$body")" ]; then
        echo "Not released: $tag's notes are its own [$next] section, and [Unreleased] is not empty. These lines would be left out of $tag; move them into [$next] or take them out, then: just release $next"
        sed 's/^/  /' "$body"; exit 1
      fi
      if [ "$(cat "$sstamp" 2>/dev/null || true)" != "$next" ]; then
        printf '%s\n' "$next" > "$sstamp"
        echo "Not released yet: the notes for $tag are its own [$next] section in CHANGELOG.md. Read them first:"
        echo
        sed 's/^/  /' "$cl"
        echo
        echo "Change what should not be there, then: just release $next"
        exit 0
      fi
      # An undated heading takes today's date; a dated one keeps its own.
      cp CHANGELOG.md "$pre"
      awk -v v="$next" -v d="$today" '!done && $0 ~ /^## \[/ && index($0, "## [" v "]") == 1 && length($0) == length(v) + 5 { print "## [" v "] - " d; done = 1; next } { print }' CHANGELOG.md > "$cl"
      cat "$cl" > CHANGELOG.md
    else
      # "<heading>\t- <line>", oldest first, for the commits a reader would miss.
      awk 'BEGIN { RS = "\036"; FS = "\037" }
        NF { s = $1; sub(/^[ \t\n]+/, "", s); gsub(/\t/, " ", s)
             if (match(s, /^[a-z]+(\([^)]*\))?!?: /)) { k = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1) } else k = ""
             i = index(s, " — "); if (i > 0) s = substr(s, 1, i - 1)
             if (length(s) > 300) s = substr(s, 1, 297) "..."
             if (k ~ /!: $/ || $2 ~ /(^|\n)BREAKING[ -]CHANGE: /) s = "**Breaking:** " s
             if (k ~ /^feat/) h = "Added"; else if (k ~ /^fix/) h = "Fixed"
             else if (k ~ /^(perf|refactor|revert)/) h = "Changed"; else next
             l[++n] = h "\t- " s }
        END { for (j = n; j >= 1; j--) print l[j] }' "$log" > "$draft"
      # The lines offered once are kept in a file of their own until the release,
      # so a line the person deleted, then saved, is not offered again. Its first
      # line is the notes as they stood before the draft: when they stand so
      # again, the draft was thrown away (just undo), not read, and it is offered
      # once more ("again"); if the person then takes every line out once more,
      # that is their answer.
      now=$(cksum < "$body" | tr -d ' \t')
      honour=1
      if [ -s "$stamp" ] && [ "$(sed -n '1s/^pre //p' "$stamp")" = "$now" ] && ! grep -qx again "$stamp"; then honour=0; fi
      # A line is carried when a line of the notes says it: the same words, or,
      # for a subject of twelve letters or more, those words inside a longer
      # line. A short subject ("page", "typo") must stand as a line of its own,
      # and a breaking one is carried only by a line that says "breaking" too.
      perl -CSD -e '
        my ($draftf, $bodyf, $stampf, $honour) = @ARGV;
        my %offered;
        if ($honour && open(my $s, "<", $stampf)) { while (<$s>) { chomp; $offered{$_} = 1 if /\t/ } }
        my @notes;
        if (open(my $b, "<", $bodyf)) { while (<$b>) { chomp; next unless s/^\s*[-*]\s+//; my $l = lc $_; my $k = ($l =~ /breaking/) ? 1 : 0; $l =~ s/^\*\*breaking:\*\*\s*//; push @notes, [$l, $k] } }
        open(my $d, "<", $draftf) or exit 0;
        while (<$d>) {
          chomp; my ($h, $l) = split /\t/, $_, 2; next unless defined $l && length $l;
          next if $offered{"$h\t$l"};
          my $t = $l; $t =~ s/^- //; my $brk = ($t =~ s/^\*\*Breaking:\*\* //) ? 1 : 0; $t = lc $t;
          my $carried = 0;
          for my $n (@notes) {
            my ($x, $k) = @$n;
            my $ok = ($x eq $t) || (length($t) >= 12 && $x =~ /(?<!\w)\Q$t\E(?!\w)/);
            $ok = 0 if $brk && !$k;
            if ($ok) { $carried = 1; last }
          }
          print "$h\t$l\n" unless $carried;
        }' "$draft" "$body" "$stamp" "$honour" > "$missing"
      empty=0; [ -n "$(tr -d ' \t\n' < "$body")" ] || empty=1
      if [ "$empty" -eq 1 ] && [ ! -s "$missing" ] && [ -s "$stamp" ]; then
        echo "Not released: [Unreleased] in CHANGELOG.md is empty. Write what changed there, or run just release again for a fresh draft."
        rm -f "$stamp"; exit 1
      fi
      # The section goes above the first version, wherever it stood, and only
      # once: a changelog with no [Unreleased], or one below the versions, was
      # given a second one that nothing ever removed.
      place() {
        awk -v bodyf="$1" -v head="$2" '
          function block(   l) { print "## [Unreleased]"; print ""; if (head != "") { print head; print "" }
                                 while ((getline l < bodyf) > 0) print l; close(bodyf); print ""; done = 1 }
          tolower($0) ~ /^## \[unreleased\]/ { skip = 1; next }
          skip && /^## / { skip = 0 }
          skip { next }
          /^## / && !done { block() }
          { print }
          END { if (!done) { print ""; block() } }' CHANGELOG.md | cat -s \
          | awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }'
      }
      if [ "$empty" -eq 1 ] || [ -s "$missing" ]; then
        # Each line under its own heading: a heading the notes have gets its
        # lines at its end, one they lack is added after them.
        awk -v miss="$missing" -v empty="$empty" '
          function flush(h,   i) { for (i = 1; i <= m[h]; i++) print ml[h, i]; done[h] = 1 }
          BEGIN { while ((getline x < miss) > 0) { t = index(x, "\t"); h = substr(x, 1, t - 1); m[h]++; ml[h, m[h]] = substr(x, t + 1); if (!(h in seen)) { seen[h] = 1; order[++no] = h } } }
          /^[ \t]*$/ { held++; next }
          /^### / { if (cur != "") flush(cur); cur = substr($0, 5) }
          { for (; held > 0; held--) print ""; print }
          END { if (cur != "") flush(cur)
                for (i = 1; i <= no; i++) if (!(order[i] in done)) { printf "%s### %s\n", (NR || i > 1 ? "\n" : ""), order[i]; flush(order[i]) }
                if (empty && !no) print "- Maintenance: nothing a user of this project would notice." }' "$body" \
          | awk '/^### / && NR > 1 && prev != "" { print "" } { print; prev = $0 }' | cat -s > "$cl"
        # The draft goes where the person reads and edits the notes.
        place "$cl" "" > "$pre"
        cat "$pre" > CHANGELOG.md
        { echo "pre $now"; [ "$honour" -eq 0 ] && echo again
          [ "$honour" -eq 1 ] && [ -f "$stamp" ] && grep "$(printf '\t')" "$stamp"
          cat "$missing"; } > "$stamp.new" || true
        mv "$stamp.new" "$stamp"
        echo "Not released yet: the notes for $tag are in CHANGELOG.md, under [Unreleased]. Read them first:"
        if [ -n "$calnote" ]; then echo "$calnote"; fi
        echo
        sed 's/^/  /' "$cl"
        echo
        if [ -s "$missing" ] && [ "$empty" -eq 0 ]; then
          echo "Of these, added from the commits: $(awk 'END { print NR }' "$missing")"
          cut -f2- "$missing" | sed 's/^/  /'
          echo
        fi
        echo "Change or delete what should not be there, then: just release${1:+ $1}"
        exit 0
      fi
      # The Unreleased section keeps its heading and loses its text, and the
      # version's own section goes under it, above every earlier version.
      cp CHANGELOG.md "$pre"
      place "$body" "## [$next] - $today" > "$cl"
      # Ending in exactly one newline: the end-of-file check refuses anything else.
      cat "$cl" > CHANGELOG.md
    fi
    # The language's own manifest, where the layer knows one: `<app>
    # --version` should say what the tag says.
    if just --show _set-version >/dev/null 2>&1; then just _set-version "$next"; fi
    unmoved=$(just _manifest-unmoved 2>/dev/null || true)
    git add -A
    out=$(mktemp)
    # The same second try a save makes: a check that fixes a file (a trailing
    # space, a final newline) fails once on purpose, and its fix is staged.
    heavy=$(just _heavy)
    if ! $heavy git commit -q -m "chore(release): $tag" >"$out" 2>&1 \
       && ! { git add -A && $heavy git commit -q -m "chore(release): $tag" >"$out" 2>&1; }; then
      grep -vE "(Passed|Skipped)$" "$out" || true; rm -f "$out"
      # Back to the state this started from: nothing half-released, and the
      # notes the person read and changed kept as they left them.
      git reset -q; git checkout -q -- .
      cat "$pre" > CHANGELOG.md
      echo "Not released: the checks refused the release commit. Nothing changed."; exit 1
    fi
    rm -f "$out" "$stamp" "$sstamp"
    git tag -a "$tag" -m "$tag"
    echo "Released $tag${last:+ (after $last)}. CHANGELOG.md says what is in it."
    if [ -n "$calnote" ] && [ "$drafted" -eq 0 ]; then echo "$calnote"; fi
    if [ -n "$unmoved" ]; then
      echo "  note  $unmoved still says its old version: this project's stack.just has no _set-version, so a program that shows its own version shows the old one. The backbone's examples/stack-rust.just has the recipe: copy it into stack.just, and the next release moves it."
    fi
    # With publish-on-save on, the release goes to GitHub the way a save does,
    # and its tag with it. Off, it stays here until `just publish`.
    if [ "$(git config --get ai-backbone.publish-on-save 2>/dev/null || echo false)" = "true" ] && [ -z "$(just _local-only)" ] \
       && [ "$(just _backbone-publish .)" = yes ] \
       && git remote get-url origin >/dev/null 2>&1; then
      if git push -q origin HEAD --follow-tags 2>/dev/null; then echo "  -> GitHub, with $tag"
      else echo "  not sent to GitHub — released here. Try: just publish"; fi
    fi

# How the last push went: just ci · just ci 35093270742 for one older run
[group('safety')]
[positional-arguments]
ci run="":
    #!/usr/bin/env bash
    set -uo pipefail
    # This is a report. A sub-command that cannot answer must not kill it, and a
    # red build is an answer rather than an error, so every path here exits 0 —
    # the same promise `doctor` and `upstream` make.
    # gh pages its own output into `less` when it can see a terminal, and the
    # log of one failed job is thousands of lines.
    export GH_PAGER=cat
    root=$PWD
    code=$(just _code-dir)
    if [ "$code" != "." ]; then
      cd "$code"
      export JUST_JUSTFILE="$(cygpath -m "$root/Justfile" 2>/dev/null || printf %s "$root/Justfile")" JUST_WORKING_DIRECTORY="$(cygpath -m "$PWD" 2>/dev/null || printf %s "$PWD")"
    fi
    if [ -z "$(just _is-repo)" ]; then echo "No git repo yet. Run: git init"; exit 0; fi
    if [ -z "$1" ] && ! compgen -G '.github/workflows/*.y*ml' >/dev/null; then
      echo "No checks in this project yet. Add them: just ci-init"; exit 0
    fi
    if ! git remote get-url origin >/dev/null 2>&1; then
      echo "No GitHub address yet, so nothing has run there. Send this project: just publish"; exit 0
    fi
    # Before anything reaches the network, so a machine on a train and the
    # self-test both stop here rather than halfway through.
    if [ -n "${AI_BACKBONE_OFFLINE:-}" ]; then
      echo "Offline mode is on (AI_BACKBONE_OFFLINE). GitHub was not asked."; exit 0
    fi
    if ! command -v gh >/dev/null 2>&1; then
      echo "gh missing -> brew install gh   (or see cli.github.com)"; exit 0
    fi
    if ! gh auth status >/dev/null 2>&1; then
      echo "Needs gh, logged in: gh auth login"; exit 0
    fi
    F=databaseId,workflowName,displayTitle,headSha,headBranch,status,conclusion,createdAt,event,url
    # Every empty field is sent as "-" and read back as empty. jq writes an
    # empty string between two tabs, and `read` with a tab IFS folds a run of
    # tabs into one separator, so one unfinished run silently shifts every
    # column after it — which is how the first in-progress run this was pointed
    # at printed its event where its time should have been.
    ROW='[(.databaseId|tostring),.workflowName,(.headSha[0:7]),.headBranch,.status,(.conclusion // "-"|if . == "" then "-" else . end),.createdAt,.event,.url,(.displayTitle[0:70]|if . == "" then "-" else . end)]|@tsv'
    runs=$(mktemp); jobs=$(mktemp); log=$(mktemp)
    trap 'rm -f "$runs" "$jobs" "$log"' EXIT
    older=""
    if [ -n "$1" ]; then
      out=$(gh run view "$1" --json "$F" -q "$ROW" 2>&1) || { printf '%s\n' "$out" | head -2; exit 0; }
    else
      # "The last push" means the runs for the commit you are on. A pull request
      # from a branch in this repo starts push and pull_request both, and a repo
      # can have more than one workflow, so there may be several; all are shown.
      head=$(git rev-parse HEAD 2>/dev/null || true)
      if [ -z "$head" ]; then
        echo "Nothing is committed here yet, so nothing has run. Save first: just save \"what you did\""; exit 0
      fi
      out=$(gh run list --commit "$head" --limit 5 --json "$F" -q ".[]|$ROW" 2>/dev/null)
      if [ -z "$out" ]; then
        # No run for this commit. Before that is read as "not sent yet" or "never
        # ran", ask whether the checks can run at all. A repository whose Actions
        # are switched off answers the run list like any other: with nothing, and
        # this said "They start on the next push" about checks that never will; or
        # with its old runs, and this called a commit that was on GitHub unsent
        # (measured 2026-09-19 on gh 2.101.0: `[]` and exit 0 on one repository,
        # two old runs on another, `{"enabled":false}` on both). Only a plain
        # `false` counts: somebody else's repository answers 403, and then the
        # report reads as it did. One more question, and only on this path, so an
        # ordinary green or red build costs nothing extra.
        if [ "$(gh api 'repos/{owner}/{repo}/actions/permissions' -q .enabled </dev/null 2>/dev/null)" = false ]; then
          where=$(gh repo view --json url -q .url </dev/null 2>/dev/null)
          if [ -n "$where" ]; then where="$where/settings/actions"; else where="the repository's page on GitHub, under Settings, Actions"; fi
          echo "The checks are switched off for this repository on GitHub (Actions is disabled), so a push starts nothing there."
          echo "They are switched back on where they were switched off: $where"
          exit 0
        fi
        # gh says nothing at all and exits 0 when its filter matches no run and
        # its output is captured rather than shown to a person. So silence here
        # is this commit never having reached GitHub, not a failure.
        older=yes
        out=$(gh run list --limit 3 --json "$F" -q ".[]|$ROW" 2>&1) || {
          case "$out" in
            *"HTTP 404"*) echo "GitHub will not answer about this repository. It may be gone, it may belong to somebody else now, or Actions may be off for it. Look: gh repo view --web" ;;
            *) echo "GitHub did not answer. It said:"; printf '%s\n' "$out" | head -3 | sed 's/^/  /' ;;
          esac
          exit 0; }
      fi
    fi
    if [ -z "$out" ]; then
      echo "The checks have never run here. They start on the next push: just publish"; exit 0
    fi
    printf '%s\n' "$out" > "$runs"
    # The filter above can come back empty for a run GitHub has accepted but not
    # yet indexed, so the fallback's answer is looked at before anything is said
    # about the commit not having arrived.
    if [ -n "$older" ] && ! printf '%s\n' "$out" | cut -f3 | grep -qF "$(git rev-parse --short=7 HEAD 2>/dev/null)"; then
      echo "The commit you are on has not reached GitHub yet (send it: just publish). The last runs it saw:"
    fi
    red=0; going=0
    while IFS=$'\t' read -r id wf short branch status concl created event url title; do
      [ -n "$id" ] || continue
      [ "$concl" = "-" ] && concl=""
      [ "$title" = "-" ] && title=""
      # GitHub answers in UTC and this says so, rather than doing date
      # arithmetic that BSD and GNU spell differently.
      when="$(printf '%s' "$created" | tr T ' ' | cut -c1-16) UTC"
      echo
      printf '%s  %s  %s  %s\n' "$wf" "$short" "$when" "$title"
      echo "  $url"
      # The job and step names come from the API, not from the log: gh sometimes
      # labels every line of a job's log UNKNOWN STEP, for reasons outside this
      # repository, and names the steps correctly here either way.
      if ! gh run view "$id" --json jobs </dev/null 2>/dev/null \
        -q '.jobs[] | [.name, .status, (.conclusion // "-"|if . == "" then "-" else . end), (.databaseId|tostring), ([.steps[]? | select(.conclusion == "failure") | .name] | join(", ")|if . == "" then "-" else . end)] | @tsv' > "$jobs"; then
        echo "  ...   GitHub did not answer about this run's jobs"; continue
      fi
      [ -s "$jobs" ] || echo "  ...   the run has not started its jobs yet"
      while IFS=$'\t' read -r jname jstatus jconcl jid failstep; do
        [ "$jconcl" = "-" ] && jconcl=""
        [ "$failstep" = "-" ] && failstep=""
        case "$jstatus:$jconcl" in
          # A job that is still going reports its conclusion as the empty
          # string, not as null, so it is asked about by name and never by // .
          completed:success) printf '  ok    %s\n' "$jname" ;;
          completed:failure) printf '  FAIL  %s -> %s\n' "$jname" "${failstep:-the job itself}" ;;
          completed:*)       printf '  --    %s (%s)\n' "$jname" "${jconcl:-not finished}" ;;
          *)                 printf '  ...   %s (still going)\n' "$jname"; going=1 ;;
        esac
      done < "$jobs"
      while IFS=$'\t' read -r jname jstatus jconcl jid failstep; do
        [ "$jconcl" = failure ] || continue
        [ "$failstep" = "-" ] && failstep=""
        red=$((red+1)); [ "$red" -gt 2 ] && continue
        echo
        echo "  The last lines before $jname stopped:"
        gh run view --job "$jid" --log-failed </dev/null 2>/dev/null | just _ci-lines > "$log"
        if [ ! -s "$log" ]; then
          # No log and no failed step: the job never ran. GitHub puts the reason
          # in the job's annotations — a billing hold, a runner never assigned —
          # and nowhere else. Twelve pushes of one project read as a red build for
          # a day while this said only that there was no log. Asked for in this one
          # case, so an ordinary red build costs no extra call.
          why=""
          [ -z "$failstep" ] && why=$(gh api "repos/{owner}/{repo}/check-runs/$jid/annotations" </dev/null 2>/dev/null | just _ci-why)
          if [ -n "$why" ]; then
            echo "    The job never started. GitHub's reason: $why"
          else
            echo "    GitHub keeps no log for that job any more. The link above is what is left."
          fi
        else
          sed 's/^/    /' "$log"
        fi
      done < "$jobs"
    done < "$runs"
    echo
    if [ "$red" -gt 2 ]; then
      n=$((red-2))
      if [ "$n" -eq 1 ]; then echo "One more job failed; open the link above for it."
      else echo "$n more jobs failed; open the link above for them."; fi
    fi
    if [ "$going" -eq 1 ]; then echo "Still going. Ask again in a minute: just ci"; fi

# Throw away every change since the last save (asks first)
[group('safety')]
undo:
    #!/usr/bin/env bash
    set -euo pipefail
    if git diff --quiet && git diff --cached --quiet && [ -z "$(git ls-files --others --exclude-standard)" ]; then
      just _msg nothing-to-undo; exit 0
    fi
    printf '%s' "$(just _msg undo-confirm)"; read -r a || a=""
    case "$a" in
      y|Y|e|E) git reset -q --hard && git clean -fdq && just _msg undone ;;
      *)       just _msg undo-kept ;;
    esac

# The tar that reads and writes zip archives, when there is one: bsdtar.
# Prints the command, or nothing and exit 1.
_bsdtar:
    #!/usr/bin/env bash
    for t in bsdtar tar; do
      [ -n "$t" ] || continue
      v=$("$t" --version 2>/dev/null || true)
      case "$v" in *bsdtar*) echo "$t"; exit 0 ;; esac
    done
    exit 1

# Zip the whole project into .snapshots/
[group('safety')]
snapshot:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p .snapshots
    out=".snapshots/$(date +%Y-%m-%d_%H-%M-%S).zip"
    # zip matches an -x pattern against the whole stored name, so '*/target/*'
    # never sees a target/ at the root — which is where a Rust project's always
    # is, and a Node project's node_modules/. Each heavy folder is named twice:
    # once at the root, once below it.
    if command -v zip >/dev/null 2>&1; then
      zip -rq "$out" . \
        -x '.snapshots/*' '.git/*' '.references/*' 'graphify-out/*' \
           'node_modules/*' '*/node_modules/*' 'target/*' '*/target/*' \
           'build/*' '*/build/*' 'dist/*' '*/dist/*' '.venv/*' '*/.venv/*'
    elif bt=$(just _bsdtar 2>/dev/null); then
      # bsdtar writes zip archives. Its --exclude matches a name at any depth,
      # so each heavy folder is named once.
      "$bt" --format zip -cf "$out" \
        --exclude .snapshots --exclude .git --exclude .references --exclude graphify-out \
        --exclude node_modules --exclude target --exclude build --exclude dist --exclude .venv .
    else
      echo "No zip and no bsdtar on this machine, so nothing to make the archive with."; exit 1
    fi
    echo "$out"

# Retire a file or folder into .archive/ (kept, committed, not read unless asked)
[group('safety')]
[positional-arguments]
archive path:
    #!/usr/bin/env bash
    set -euo pipefail
    src="$1"; src="${src%/}"
    if [ ! -e "$src" ]; then echo "No such file or folder: $src"; exit 1; fi
    case "$src" in .archive/*|.archive) echo "$src is already in .archive/."; exit 0 ;; esac
    mkdir -p .archive
    if [ ! -f .archive/README.md ] && [ -f .ai-backbone/templates/archive-README.md ]; then
      cp .ai-backbone/templates/archive-README.md .archive/README.md; echo "  added   .archive/README.md"
    fi
    dst=".archive/$(basename "$src")"
    if [ -e "$dst" ]; then echo "$dst already exists. Rename one of them first."; exit 1; fi
    if git ls-files --error-unmatch "$src" >/dev/null 2>&1; then git mv -k "$src" "$dst"; else mv "$src" "$dst"; fi
    echo "  moved   $src -> $dst"
    echo "Add a line at the top of it (or a note next to it) saying when and why. Then: just save"

# ──────────────────────────── map ────────────────────────────

# n-fabf4b: 40 commits is "many". A day's edits stay a date. A dirty map is
# the person's; this does not overwrite it. graphify missing is named, not a failure.
_map-if-stale:
    #!/usr/bin/env bash
    set -euo pipefail
    root=$PWD
    code=$(just _code-dir)
    if [ "$code" != "." ]; then cd "$code"; fi
    export JUST_JUSTFILE="$(cygpath -m "$root/Justfile" 2>/dev/null || printf %s "$root/Justfile")" JUST_WORKING_DIRECTORY="$(cygpath -m "$PWD" 2>/dev/null || printf %s "$PWD")"
    map=graphify-out/GRAPH_REPORT.md
    if [ ! -f "$map" ]; then exit 0; fi
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
    git cat-file -e "HEAD:$map" >/dev/null 2>&1 || exit 0
    if ! git diff --quiet HEAD -- "$map"; then exit 0; fi
    tip=$(git log -1 --format=%H -- "$map")
    [ -n "$tip" ] || exit 0
    n=$(git rev-list --count "$tip"..HEAD)
    case "$n" in
      ''|*[!0-9]*) exit 0 ;;
    esac
    if [ "$n" -lt 40 ]; then exit 0; fi
    if ! command -v graphify >/dev/null 2>&1; then
      echo "Code map: $n commits behind HEAD -> just update-map"
      exit 0
    fi
    if just update-map >/dev/null; then
      echo "Code map: refreshed, it was $n commits behind HEAD"
    else
      echo "Code map: $n commits behind HEAD -> just update-map"
    fi

# Refresh one repository's code map, the graph `graphify query` reads, from a
# group or private shell (spec 049). The repository's post-commit stub starts
# it in the background after every commit, session-start starts it for a
# repository whose map is behind HEAD, and `just update-map` runs it in the
# foreground (`wait`) for every repository. Measured on graphify 0.9.115
# (2026-11-23) on a Rust workspace of 4113 files: a first map 10 s, a refresh
# after one edited file 6.5–8 s, nothing read by an LLM.
# `extract --code-only --no-cluster` writes graph.json and leaves
# GRAPH_REPORT.md alone, so a repository that still tracks its report is never
# left with a changed file by a commit it just made; the report (communities)
# stays `update-map`'s job outside a group. The map lives in the repository's
# graphify-out/, which .git/info/exclude keeps out of its commits: no line is
# written to the repository's own .gitignore. One refresh at a time per
# repository (a lock dir, stale after 15 minutes); a commit made while one runs
# asks for one more pass instead of starting a second. graphify-out/.head holds
# the commit the map was drawn at. Never fails a commit: every error ends here.
[positional-arguments]
_map-refresh repo mode="":
    #!/usr/bin/env bash
    set -uo pipefail
    # AI_BACKBONE_NO_MAP=1 turns every background and foreground refresh off
    # (the self-test's throwaway repositories, a machine without the CPU to spare).
    [ -z "${AI_BACKBONE_NO_MAP:-}" ] || exit 0
    command -v graphify >/dev/null 2>&1 || exit 0
    cd "$1" 2>/dev/null || exit 0
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
    # n-850bfc: a linked worktree (git-dir differs from git-common-dir) draws no
    # map. The folder it left behind made `git worktree remove` fail with
    # "Directory not empty"; the main checkout's map is the one agents read.
    [ "$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)" = "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" ] || exit 0
    out=graphify-out
    mkdir -p "$out" || exit 0
    # A project whose .gitignore already ignores the graph gets no line: with
    # the whole folder excluded, a GRAPH_REPORT.md it means to track could not be.
    if ! git check-ignore -q "$out/graph.json" 2>/dev/null; then
      excl=$(git rev-parse --path-format=absolute --git-path info/exclude 2>/dev/null) || exit 0
      mkdir -p "$(dirname "$excl")"
      printf '/graphify-out/\n' >> "$excl"
    fi
    lock="$out/.refresh.lock"
    if ! mkdir "$lock" 2>/dev/null; then
      if [ -n "$(find "$lock" -maxdepth 0 -mmin +15 2>/dev/null)" ]; then
        rmdir "$lock" 2>/dev/null; mkdir "$lock" 2>/dev/null || exit 0
      else
        : > "$out/.refresh.again"
        [ "${2:-}" = wait ] || exit 0
        while [ -d "$lock" ]; do sleep 2; done
        exit 0
      fi
    fi
    trap 'rmdir "$lock" 2>/dev/null' EXIT
    export PYTHONHASHSEED=0
    while :; do
      rm -f "$out/.refresh.again"
      head=$(git rev-parse HEAD 2>/dev/null || echo none)
      nc=""; command -v nice >/dev/null 2>&1 && nc="nice -n 10"
      if $nc graphify extract . --code-only --no-cluster > "$out/refresh.log" 2>&1; then
        printf '%s\n' "$head" > "$out/.head"
      else
        echo "graphify failed at $head" >> "$out/refresh.log"
        exit 0
      fi
      [ -f "$out/.refresh.again" ] || break
    done

# After a save or an accept that changed code (n-78b5f0): a repository that has
# a map gets it redrawn in the background, by _map-refresh, one at a time. An
# accept moves main with no hook run, so without this a map stopped for days.
# Nothing waits for it and nothing fails by it. An empty `from` is a first commit.
[positional-arguments]
_map-after repo from="" to="HEAD":
    #!/usr/bin/env bash
    set -uo pipefail
    [ -z "${AI_BACKBONE_NO_MAP:-}" ] || exit 0
    command -v graphify >/dev/null 2>&1 || exit 0
    [ -f "$1/graphify-out/graph.json" ] || [ -f "$1/graphify-out/GRAPH_REPORT.md" ] || exit 0
    from=${2:-$(git -C "$1" hash-object -t tree /dev/null)}
    changed=$(git -C "$1" diff --name-only "$from" "${3:-HEAD}" 2>/dev/null) || exit 0
    [ -n "$changed" ] && grep -qvE '(\.md$|^docs/|^graphify-out/)' <<<"$changed" || exit 0
    nh=""; command -v nohup >/dev/null 2>&1 && nh=nohup
    ($nh just --justfile "{{justfile()}}" --working-directory "$1" _map-refresh "$1" >/dev/null 2>&1 &)

# Refresh the code map the agents read
[group('map')]
update-map:
    #!/usr/bin/env bash
    set -euo pipefail
    root=$PWD
    code=$(just _code-dir)
    if ! command -v graphify >/dev/null 2>&1; then
      echo "graphify missing -> uv tool install graphifyy"; exit 1
    fi
    # Spec 049: a group or forks shell maps each of its repositories, not itself.
    layout=$(just _layout)
    if [ "$code" = "." ] && { [ "$layout" = group ] || [ "$layout" = forks ]; }; then
      n=0
      for r in repos/*/; do
        r=${r%/}
        git -C "$r" rev-parse --is-inside-work-tree >/dev/null 2>&1 || continue
        just _map-refresh "$root/$r" wait
        if [ -f "$r/graphify-out/graph.json" ]; then echo "  mapped $r"; n=$((n+1)); else echo "  no map for $r (see $r/graphify-out/refresh.log)"; fi
      done
      echo "$n repository map(s) refreshed."
      exit 0
    fi
    if [ "$code" != "." ]; then
      cd "$code"
      # The map drawn inside repo/ stays out of its history, as _map-refresh
      # keeps it: a public repository carries no graphify-out/ (spec 052).
      excl=$(git rev-parse --path-format=absolute --git-path info/exclude 2>/dev/null || true)
      if [ -n "$excl" ]; then
        mkdir -p "$(dirname "$excl")"
        grep -qxF '/graphify-out/' "$excl" 2>/dev/null || printf '/graphify-out/\n' >> "$excl"
      fi
    fi
    export JUST_JUSTFILE="$(cygpath -m "$root/Justfile" 2>/dev/null || printf %s "$root/Justfile")" JUST_WORKING_DIRECTORY="$(cygpath -m "$PWD" 2>/dev/null || printf %s "$PWD")"
    if [ -z "$(just _has-code)" ]; then
      echo "No program code here yet. Nothing to map."
      echo "(The map is drawn from code. A site of HTML and CSS, or SQL files alone, never gets one.)"
      exit 0
    fi
    # Everything below was measured on graphify 0.9.64 (2026-09-19), in a scratch
    # project holding a Flutter project's three Dart files, and again on 0.9.68
    # (2026-09-26), 0.9.70 (2026-09-28), 0.9.71 (2026-09-29), 0.9.73
    # (2026-10-01), 0.9.76 (2026-10-05), 0.9.79 (2026-10-07), 0.9.80
    # (2026-10-08), 0.9.82 (2026-10-09), 0.9.84 (2026-10-10) and 0.9.91
    # (2026-10-16) in a scratch project of Python files and one JSON: the
    # two commands, the folder they write to, the report file, the
    # byte-identical second run, the pruning of a deleted file (7 nodes to 5
    # on the last of them, with no --force) and the moved folder all still
    # behave as written here, and query, explain and affected — what AGENTS.md
    # section 4 sends an agent to — all still answer. Measure again before
    # trusting it on a graphify much newer than that.
    #
    # From 0.9.73 on, a line 0.9.71 did not say comes on every run: a file the manifest
    # stamped that yields no nodes — the JSON — is re-queued as a "prior failed
    # extraction (#2543)". It is graphify's own bookkeeping about its own cache:
    # the graph that run writes is the same byte for byte, the file count in the
    # summary is unchanged, and a project of code alone never sees the line.
    # Nothing here answers it; 0.9.91 still says it the same way.
    #
    # The ignore list. With the list as it was, most of a first map's nodes came
    # from .ai-backbone/ (upstream.py, setup.sh, routine.sh) and few from the
    # project; that folder is in every project, so it was so in every language. The
    # template now names it, and documents too (next paragraph). .graphifyignore
    # is the project's after the first run, and a project made before a line
    # existed never got it: the way `_hook-lint` treats the hook config, a line
    # the template has and the file lacks is added at the end, and nothing is
    # taken out or moved. A line somebody commented out counts as there, which
    # is how a project says no to one.
    t="$root/.ai-backbone/templates/graphifyignore"
    if [ -f "$t" ] && [ ! -f .graphifyignore ]; then
      cp "$t" .graphifyignore; echo "  added .graphifyignore"
    elif [ -f "$t" ]; then
      while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; esac
        if ! grep -qxF -e "$line" -e "# $line" -e "#$line" .graphifyignore; then
          [ -z "$(tail -c1 .graphifyignore)" ] || echo >> .graphifyignore
          printf '%s\n' "$line" >> .graphifyignore; echo "  added to .graphifyignore: $line"
        fi
      done < "$t"
    fi
    export PYTHONHASHSEED=0
    # One command, every time. Until spec 013 a map that existed was refreshed
    # with `graphify update .`, which reads documents as well as code: 141 of the
    # second map's 217 nodes were .md files, and the changelog was its most
    # connected node. `extract . --code-only` reads code only and is incremental:
    # a second run re-read nothing but the two JSON settings files, which give
    # no nodes ("5 files cached/unchanged, 2 re-extracted"), and wrote a graph
    # the same byte for byte; an edit, a renamed class and a new file each came
    # out right.
    # Deleted files: their nodes go on the next run, with no --force ("Pruned 3
    # node(s) from 1 deleted or excluded source file(s)"; 7 of 14 when two of
    # three files went). The note that asked said 0.9.58 kept them until the
    # update was forced; 0.9.64 does not, in `extract` or in `update`. The same
    # pruning takes out what a new ignore line excludes: a map built the old way
    # went from 217 nodes to 12.
    # A project folder that moved: nothing to do. graphify-out/.graphify_root
    # holds an absolute path, but the paths in the graph are relative; the first
    # run in the new place rewrote the marker, re-read only what it always
    # re-reads, and an edit and a deletion made after the move came out right.
    graphify extract . --code-only
    graphify cluster-only . --no-label --no-viz || true
    echo "graphify-out/GRAPH_REPORT.md updated."

# The map reads code only, so a topic raised weeks later brought back none of
# its journal lines, research or owner notes (n-78b5f0). Any of the words,
# anywhere in a word (Turkish adds its endings), any case, and Turkish letters
# folded both ways. rg or grep picks the lines, awk ranks them: lines with more
# of the words first, then the newest file, shared out between the groups.
# Only .md and .txt notes are read, and never anything under secrets/, nor
# 05-files/ (backups, contracts), logs/ or the templates. A link is not followed.
# AI_BACKBONE_RECALL_LIMIT is the number of lines shown (30);
# AI_BACKBONE_RECALL_GREP=1 uses grep where rg is installed (the self-test).
# What brain/ already knows about a topic: just recall dark mode
[group('session')]
[positional-arguments]
recall *words:
    #!/usr/bin/env bash
    set -uo pipefail
    export LC_ALL=C
    if [ $# -eq 0 ]; then echo "Which words? For example: just recall dark mode"; exit 1; fi
    if [ ! -d brain ]; then echo "No brain/ here, so there are no private notes to search (just brain-init makes one)."; exit 0; fi
    export RECALL_Q="$*"
    limit=${AI_BACKBONE_RECALL_LIMIT:-30}
    case "$limit" in ''|*[!0-9]*) limit=30 ;; esac
    tmp=$(mktemp -d) || exit 1
    trap 'rm -rf "$tmp"' EXIT
    fold='
      function fold(s) {
        gsub(/ç|Ç/, "c", s); gsub(/ğ|Ğ/, "g", s); gsub(/ı|İ|î|Î/, "i", s); gsub(/ö|Ö/, "o", s)
        gsub(/ş|Ş/, "s", s); gsub(/ü|Ü|û|Û/, "u", s); gsub(/â|Â/, "a", s)
        return tolower(s)
      }'
    pat=$(awk "$fold"'
      BEGIN {
        alt["a"] = "(a|â|Â)"; alt["c"] = "(c|ç|Ç)"; alt["g"] = "(g|ğ|Ğ)"; alt["i"] = "(i|ı|İ|î|Î)"
        alt["o"] = "(o|ö|Ö)"; alt["s"] = "(s|ş|Ş)"; alt["u"] = "(u|ü|Ü|û|Û)"
        n = split(fold(ENVIRON["RECALL_Q"]), w, /[ \t\r\n]+/)
        for (i = 1; i <= n; i++) {
          if (w[i] == "") continue
          one = ""
          for (j = 1; j <= length(w[i]); j++) {
            c = substr(w[i], j, 1)
            if (c in alt) one = one alt[c]
            else if (index("[]\\.^$*+?(){}|", c)) one = one "\\" c
            else one = one c
          }
          out = out (out == "" ? "" : "|") one
        }
        print out
      }')
    if [ -z "$pat" ]; then echo "Which words? For example: just recall dark mode"; exit 1; fi
    find -H brain \( -type d \( -iname secrets -o -name 05-files -o -name logs -o -name _templates -o -name '.*' \) -prune \) \
      -o \( -type f \( -iname '*.md' -o -iname '*.markdown' -o -iname '*.txt' \) ! -path brain/README.md -print0 \) > "$tmp/files" 2>/dev/null
    # /dev/null first: with no file at all, rg would otherwise search the project.
    if [ -z "${AI_BACKBONE_RECALL_GREP:-}" ] && command -v rg >/dev/null 2>&1; then
      search=(rg --no-config --no-messages -a -H -n -i --no-heading --color never -e "$pat" -- /dev/null)
    else
      search=(grep -a -H -n -i -E -e "$pat" -- /dev/null)
    fi
    xargs -0 "${search[@]}" < "$tmp/files" > "$tmp/lines" 2>/dev/null
    awk "$fold"'
      BEGIN { n = split(fold(ENVIRON["RECALL_Q"]), q, /[ \t\r\n]+/); for (i = 1; i <= n; i++) if (q[i] != "") w[q[i]] = 1 }
      match($0, /:[0-9]+:/) {
        f = substr($0, 1, RSTART - 1); ln = substr($0, RSTART + 1, RLENGTH - 2); t = substr($0, RSTART + RLENGTH)
        ft = fold(t); score = 0
        for (x in w) if (index(ft, x)) score++
        if (!score) next
        base = f; sub(/.*\//, "", base); name = fold(base)
        if (name ~ /owner[-_ ]?notes|sahip[-_ ]?not/) g = 3
        else if (name ~ /standing[-_ ]?decisions|working[-_ ]?agreement|calisma[-_ ]?duzeni/) g = 4
        else if (index(f, "brain/01-journal/") == 1) g = 1
        else if (index(f, "brain/02-research/") == 1) g = 2
        else g = 5
        gsub(/[ \t\r]+/, " ", t); sub(/^ /, "", t)
        if (length(t) > 160) { t = substr(t, 1, 160); sub(/[\300-\367][\200-\277]*$/, "", t); t = t "..." }
        printf "%d\t%d\t%s\t%s\t%d\t%s\n", g, score, base, f, ln, t
      }' "$tmp/lines" | sort -t$'\t' -k1,1n -k2,2nr -k3,3r -k4,4r -k5,5n > "$tmp/ranked"
    total=$(wc -l < "$tmp/ranked" | tr -d ' ')
    if [ "$total" -eq 0 ]; then echo "Nothing in brain/ names: $RECALL_Q"; exit 0; fi
    # Which lines are shown: more words first, then each group's turn.
    awk -F'\t' '{ printf "%d\t%d\t%d\t%d\n", $2, ++seen[$1], $1, NR }' "$tmp/ranked" \
      | sort -t$'\t' -k1,1nr -k2,2n -k3,3n | awk -F'\t' -v max="$limit" 'NR <= max { print $4 }' > "$tmp/chosen"
    awk -F'\t' '
      function status(f,   l, n, s) {
        while ((getline l < f) > 0) {
          n++; sub(/\r$/, "", l)
          if (tolower(l) ~ /^status:/) { s = l; sub(/^[^:]*:[ \t]*/, "", s); break }
          if ((n > 1 && l == "---") || n >= 30) break
        }
        close(f)
        return s == "" ? "not set" : s
      }
      BEGIN { title[1] = "Journal, newest first"; title[2] = "Research"; title[3] = "Owner notes"; title[4] = "Standing decisions"; title[5] = "Other notes" }
      FILENAME == ARGV[1] { show[$1] = 1; next }
      FNR in show {
        if ($1 != group) { group = $1; print "== " title[group] " ==" }
        note = ""
        if (group == 2) { if (!($4 in st)) st[$4] = status($4); note = "[status: " st[$4] "]  " }
        print $4 ":" $5 "  " note $6
      }' "$tmp/chosen" "$tmp/ranked"
    if [ "$total" -gt "$limit" ]; then echo "($limit of $total matching lines; more words narrow it)"; fi

# The optional Claude Code hook (docs/recall.md says how to turn it on): on
# UserPromptSubmit, recall the longer words of the message and hand the top
# lines to the session as context. Off unless a project's settings name it.
# It gives up after 0.8 s, says nothing on any trouble, and always exits 0:
# exit 2 would block the person's message.
_recall-hook:
    #!/usr/bin/env perl
    use strict;
    use warnings;
    use Time::HiRes qw(alarm);
    my $pid;
    $SIG{ALRM} = sub { kill 'TERM', -$pid if $pid; exit 0 };
    alarm 0.8;
    eval {
        require JSON::PP;
        local $/;
        my $prompt = JSON::PP->new->utf8->decode(scalar <STDIN>)->{prompt};
        my %seen;
        my @words = grep { length($_) >= 5 && !$seen{lc $_}++ } ($prompt =~ /(\p{L}[\p{L}\p{M}\p{N}_-]*)/g);
        @words = (sort { length($b) <=> length($a) } @words)[0 .. 5] if @words > 6;
        if (@words) {
            utf8::encode($_) for @words;
            $ENV{AI_BACKBONE_RECALL_LIMIT} = 8;
            $pid = open(my $out, '-|') // die "no fork\n";
            if (!$pid) { setpgrp(0, 0); exec 'just', 'recall', @words; exit 0 }
            my $said = <$out>;
            close $out;
            print "Earlier notes in brain/ that share words with this message (just recall):\n$said"
                if defined $said && $said =~ /^== /;
        }
    };
    exit 0;

# Every line that names a word, in any language: just uses TetrisGame
[group('map')]
[positional-arguments]
uses word:
    #!/usr/bin/env bash
    set -uo pipefail
    # AGENTS.md section 4 sends an agent to `graphify affected` before a change,
    # and the map knows only the callers graphify can draw. In Dart that is next
    # to none: it reads Dart with regular expressions, and the only calls that
    # reader knows are a BLoC's events and states (extractors/dart.py, 0.9.64).
    # Measured on 0.9.64: the map of a small Flutter project has a few lines
    # between its Dart nodes and not one is a call, where the backbone's own
    # Python has dozens; in the project itself `affected` named none of a
    # function's real callers. A word search knows no language and misses nothing spelled
    # the same, so it is asked as well as the map, never instead of it. A whole
    # word, exactly as typed: no pattern to get wrong.
    if [ -z "$1" ]; then echo "Which word? For example: just uses TetrisGame"; exit 1; fi
    # Saved files and brand-new ones are both read, what git ignores is not.
    # A folder git has never seen has no such list, so every file in it is read.
    if git rev-parse --git-dir >/dev/null 2>&1; then where=--untracked; else where=--no-index; fi
    # The five folders left out are not this project's code: the backbone's own
    # files, the private vault, the map itself, other people's repos, and what
    # was retired. -I leaves binary files out; a line is cut at 240 bytes so that
    # one minified file cannot bury the rest.
    out=$(git grep -n -w -I -F "$where" -e "$1" -- . \
      ':!.ai-backbone' ':!brain' ':!graphify-out' ':!.references' ':!.archive' 2>/dev/null | LC_ALL=C cut -c1-240 || true)
    if [ -z "$out" ]; then echo "No line in this project names \"$1\" as a whole word."; exit 0; fi
    printf '%s\n' "$out"
    lines=$(wc -l <<<"$out" | tr -d ' '); files=$(cut -d: -f1 <<<"$out" | sort -u | wc -l | tr -d ' ')
    echo "$lines line(s) in $files file(s) name \"$1\"."

# Lines in the docs that name a path no longer here, or an old name in docs/renames.toml: file:line
[group('map')]
stale:
    #!/usr/bin/env bash
    set -uo pipefail
    # Docs drift in silence: a folder is renamed, the code follows and the
    # sentences do not. A Flutter project measured it on 2026-09-22: two folder renames and
    # one layout change left 51 stale lines in 18 files, found by a hand grep.
    # This reads docs/, README*.md, AGENTS.md and every README.md under src/, and
    # reports two things as file:line. It is a report, never a failure: `lint`
    # runs it, and a project updated today would otherwise find its lint red for
    # lines written months ago.
    #
    # 1. A path in backticks that is no longer here. Where the line is drawn,
    #    because a check that cries wolf is a check nobody reads: the text
    #    between two backticks, outside a fenced block, that is one word of path
    #    characters (letters, digits, . _ - /), after a `:42` line number or a
    #    `#heading` is dropped. No space (a command), no :// (an address), no * ?
    #    [ { (a glob), no < > $ ~ (a placeholder, a home folder, a variable), not
    #    starting with / or - (outside the project, a flag), and no NNN or YYYY
    #    (a template's placeholder). It needs a slash, or a file extension when it
    #    is a bare name. And it is reported only when it is gone: it, or a folder
    #    above it, was once in this repository's history and is not here now,
    #    read from the root and from the folder of the file that names it. So
    #    `owner/repo`, `and/or`, `Node.js`, a file a project will have one day and
    #    a file the backbone describes for a project never count; only drift does.
    #    A bare name is gone when no file of that name is anywhere in the tree.
    #    What git ignores (brain/, build output) is never reported, nor the two
    #    folders the backbone makes when first needed (.archive/, .references/):
    #    AGENTS.md names them as places with a rule, whether they exist or not.
    # 2. An old name from docs/renames.toml, anywhere in a line, fenced or not,
    #    unless the line names the new one too (it is saying what was renamed).
    #    The agent that renames a file or folder adds one entry; `new` is left out
    #    for something removed:
    #
    #      [[rename]]
    #      old  = "levels/"
    #      new  = "src/levels/"
    #      date = "2026-09-22"
    #
    # A file whose Status line says "amended by" (or "superseded by") is skipped:
    # an ADR changed later keeps its old names on purpose, and
    # `just adr <name> --amends NNNN` writes that line.
    # perl, because the backbone already needs it and it reads the same on every
    # system; awk's regular expressions differ between a Mac and Linux.
    w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
    : > "$w/gone"; : > "$w/here"
    files=()
    repo=$(just _is-repo)
    if [ -n "$repo" ]; then
      while IFS= read -r x; do files+=("$x"); done < <(git -c core.quotePath=false ls-files -co --exclude-standard -- 'docs/*.md' 'README*.md' 'AGENTS.md' 'src/*/README.md' 2>/dev/null)
      git -c core.quotePath=false ls-files -co --exclude-standard > "$w/here" 2>/dev/null || true
      if git rev-parse -q --verify HEAD >/dev/null 2>&1; then
        git -c core.quotePath=false log --format= --name-only --diff-filter=D --no-renames HEAD > "$w/gone" 2>/dev/null || true
      fi
    else
      while IFS= read -r x; do files+=("$x"); done < <(find docs -type f -name '*.md' 2>/dev/null; ls -1 README*.md AGENTS.md 2>/dev/null; find src -mindepth 2 -type f -name README.md 2>/dev/null)
    fi
    ren=""; if [ -f docs/renames.toml ]; then ren=docs/renames.toml; fi
    if [ ${#files[@]} -eq 0 ]; then echo "No docs to read yet."; exit 0; fi
    # The program goes to a file first: a heredoc inside $( ) is misread by the
    # bash 3.2 every Mac ships whenever the text holds a lone quote.
    cat > "$w/stale.pl" <<'PERL'
    use strict; use warnings;
    my ($gone_f, $here_f, $ren_f, @files) = @ARGV;
    sub lines { my $f = shift; return () unless length $f && open(my $h, '<', $f); my @l = <$h>; chomp @l; return grep { length } @l }
    my (%gone, %gonebase, %herebase);
    for my $p (lines($gone_f)) {
      $gonebase{(split m{/}, $p)[-1]} = 1;
      my $q = $p; while (1) { $gone{$q} = 1; last unless $q =~ s{/[^/]*$}{} }
    }
    $herebase{(split m{/}, $_)[-1]} = 1 for lines($here_f);
    my (@ren, $cur);
    for (lines($ren_f)) {
      if (/^\s*\[\[\s*rename\s*\]\]/) { push @ren, $cur if $cur && length $cur->{old}; $cur = { old => '', new => '', date => '' }; next }
      next unless $cur;
      if (/^\s*(old|new|date)\s*=\s*(?:"((?:[^"\\]|\\.)*)"|'([^']*)')/) {
        my ($k, $v, $lit) = ($1, defined $2 ? $2 : $3, defined $3);
        $v =~ s/\\(.)/$1/g unless $lit; $cur->{$k} = $v;
      }
    }
    push @ren, $cur if $cur && length $cur->{old};
    sub names { my ($l, $w) = @_; my $q = quotemeta $w; my $end = $w =~ m{/$} ? '' : '(?![A-Za-z0-9_-])'; return $l =~ /(?<![A-Za-z0-9_.\/-])$q$end/ }
    sub norm { my @o; for my $s (split m{/}, $_[0]) { next if $s eq '' || $s eq '.'; if ($s eq '..') { return undef unless @o; pop @o; next } push @o, $s } return join '/', @o }
    for my $f (@files) {
      open(my $h, '<', $f) or next; my @text = <$h>; close $h;
      my $amended = 0;
      for (@text) { last if /^## /; if (/^(?:\*\*)?status(?::\*\*|\*\*:|:)/i) { $amended = 1 if /(?:amended|superseded) by/i; last } }
      next if $amended;
      my $dir = $f =~ m{^(.*)/} ? $1 : '';
      my ($n, $fence) = (0, '');
      for my $l (@text) {
        $n++; chomp(my $t = $l);
        for my $r (@ren) {
          next unless names($t, $r->{old});
          next if length $r->{new} && names($t, $r->{new});
          my $what = length $r->{new} ? "is `$r->{new}` now" : "is gone";
          $what .= " (renamed $r->{date})" if length $r->{date} && length $r->{new};
          $what .= " (since $r->{date})" if length $r->{date} && !length $r->{new};
          print "\t$f:$n: `$r->{old}` $what\n";
        }
        if ($t =~ /^\s*(`{3,}|~{3,})/) { my $m = substr($1, 0, 1); if ($fence eq '') { $fence = $m } elsif ($fence eq $m) { $fence = '' } next }
        next if $fence ne '';
        while ($t =~ /`([^`]+)`/g) {
          my $w = $1; $w =~ s/^\s+|\s+$//g;
          my $p = $w; $p =~ s/#.*$//; $p =~ s/:\d+(?:[-:]\d+)*$//;
          next unless $p =~ m{^[A-Za-z0-9._/-]+$} && $p =~ /[A-Za-z]/;
          next if $p =~ m{^[-/]} || $p =~ m{//} || $p =~ /NNN|YYYY|XXX/;
          next if $p =~ m{^\.(?:archive|references)/?$};
          if ($p =~ m{/}) {
            my @c = grep { defined && length } (($p =~ m{^\.\./} ? () : norm($p)), (length $dir ? norm("$dir/$p") : ()));
            next if !@c || grep { -e $_ } @c;
            my $was;
            C: for my $c (@c) { my $q = $c; while (1) { if ($gone{$q} && !-e $q) { $was = $c; last C } last unless $q =~ s{/[^/]*$}{} } }
            next unless defined $was;
            print $was . ($p =~ m{/$} ? '/' : '') . "\t$f:$n: `$w` is no longer here\n";
          } elsif ($p =~ /[^.]\.[A-Za-z0-9]{1,10}$/ || $p =~ /^\.[A-Za-z]/) {
            next if -e $p || (length $dir && -e "$dir/$p") || $herebase{$p} || !$gonebase{$p};
            print "$p\t$f:$n: `$w` is no longer here\n";
          }
        }
      }
    }
    PERL
    # A machine that cannot answer says so and nothing more: without perl, or
    # with a perl that failed, an empty answer is not "nothing is stale", and
    # the all-clear it printed was false (spec 015 review).
    if ! command -v perl >/dev/null 2>&1; then echo "stale reads with perl, which is not on this machine: nothing was checked."; exit 0; fi
    if ! raw=$(perl "$w/stale.pl" "$w/gone" "$w/here" "$ren" "${files[@]}"); then
      echo "stale could not read the docs (perl stopped): nothing was checked."; exit 0
    fi
    if [ -z "$raw" ]; then echo "Nothing stale: every path the docs name is still here."; exit 0; fi
    # What git ignores is somebody's private folder or build output, named on purpose.
    ign=""
    if [ -n "$repo" ]; then ign=$(cut -f1 <<<"$raw" | sed '/^$/d' | sort -u | git check-ignore --stdin 2>/dev/null || true); fi
    out=$(IGN="$ign" perl -ne 'BEGIN { %i = map { $_ => 1 } split /\n/, $ENV{IGN} } my ($k, $m) = split /\t/, $_, 2; print $m unless length $k && $i{$k}' <<<"$raw")
    if [ -z "$out" ]; then echo "Nothing stale: every path the docs name is still here."; exit 0; fi
    printf '%s\n' "$out"
    lines=$(wc -l <<<"$out" | tr -d ' '); nf=$(cut -d: -f1 <<<"$out" | sort -u | wc -l | tr -d ' ')
    echo "$lines line(s) in $nf file(s) name something that has moved or gone. Fix them where they stand; this is a report, and lint does not fail on it."

# ─────────────────────────── template ────────────────────────

# Pull backbone updates from ai-backbone (only files it owns; yours are never touched) · just template-update newest: past the version marked stable
[group('template')]
[positional-arguments]
template-update to="":
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "$(just _is-backbone)" ]; then echo "This repo IS the backbone. Nothing to pull."; exit 0; fi
    case "${1:-}" in ""|newest) ;; *) echo "Say nothing, or newest: just template-update newest"; exit 1 ;; esac
    tmp=""; pinned=""
    trap '[ -z "$pinned" ] || rm -rf "$pinned"' EXIT
    if ! src=$(just _backbone 2>/dev/null); then
      # The native form, or git clones where bash does not look (MSYS_NO_PATHCONV=1).
      tmp=$(mktemp -d); tmp=$(cygpath -m "$tmp" 2>/dev/null || printf %s "$tmp")
      # Whole, not shallow: the stable mark is checked against main's history.
      if ! git clone -q https://github.com/yerly-tech/ai-backbone.git "$tmp/t" 2>/dev/null; then
        rm -rf "$tmp"
        echo "Cannot reach the backbone. Point AI_BACKBONE at a local copy:"
        echo "  AI_BACKBONE=../ai-backbone just template-update"
        exit 1
      fi
      src="$tmp/t"
    fi
    # What projects copy is what the gate carried to main (spec 017). A sibling
    # clone left on cloud by an attended session is untested and is not copied
    # from. Not in offline mode, which compares nothing with GitHub.
    if [ -z "$tmp" ] && [ -z "${AI_BACKBONE_OFFLINE:-}" ] && [ -d "$src/.git" ] && git -C "$src" remote get-url origin >/dev/null 2>&1; then
      br=$(git -C "$src" symbolic-ref -q --short HEAD 2>/dev/null || echo "no branch")
      if [ "$br" != main ]; then
        echo "Not updated: the backbone in $src is on '$br', not on main, and what projects copy is what the gate carried to main."
        echo "An agent there runs: git -C $src checkout main"; exit 1
      fi
    fi
    [ -z "$tmp" ] && just _backbone-refresh "$src"
    ver() { grep -m1 -oE 'version [0-9]+\.[0-9]+(\.[0-9]+)?' "$1" 2>/dev/null | awk '{print $2}'; }
    # Spec 031: to the version marked stable, unless asked for the newest, and
    # never down: a project past the mark is ahead, not broken.
    st=""; [ "${1:-}" = newest ] || st=$(just _stable "$src")
    newest=$(ver "$src/.ai-backbone/core.just")
    if [ -n "$st" ] && [ "${st%% *}" != "$newest" ]; then
      now=$(git show HEAD:.ai-backbone/core.just 2>/dev/null | sed -n '1s/.*version \([0-9][0-9.]*\).*/\1/p' || true)
      [ -n "$now" ] || now=$(ver .ai-backbone/core.just || true)
      if just _newer "$now" "${st%% *}"; then
        echo "Already past ${st%% *}, the version marked stable: nothing copied. The newest ($newest): just template-update newest"; exit 0
      fi
      pinned=$(just _stable-tree "$src" "${st#* }"); src="$pinned"
      echo "To ${st%% *}, the version marked stable ($newest is newer and not marked yet: just template-update newest)."
    fi
    man="$src/.ai-backbone/manifest.txt"
    if [ ! -f "$man" ]; then echo "No .ai-backbone/manifest.txt in $src. Is that really the backbone?"; exit 1; fi
    # Before any file is written: a name the new core.just shares with this
    # project's own recipes would stop every just command here (n-905ac8).
    # The project's names are its own; the backbone never renames them.
    if ! clash=$(just _recipe-clashes "$src/.ai-backbone/core.just"); then
      printf '%s\n' "$clash"
      echo "Nothing was changed. Rename the project's own recipe (or alias), or drop it if the core one does the same; then run just template-update again."
      [ -z "$tmp" ] || rm -rf "$tmp"
      exit 1
    fi
    [ -z "$clash" ] || printf '%s\n' "$clash"
    theirs=$(ver "$src/.ai-backbone/core.just")
    # The version this project is ON is the one in its last save, not the one on
    # disk. An update that was copied and never saved left four projects with
    # 3.7.0 committed and 3.17.1 on disk; the next update read 3.17.1, and what
    # ten versions had to say about AGENTS.md was never shown. So git is asked
    # first, and the file only where git has no answer: no repository, no save
    # yet, a project adopted a minute ago. Captured and then read, because
    # `git show | grep -m1` is the SIGPIPE under pipefail the span below died of.
    saved=$(git show HEAD:.ai-backbone/core.just 2>/dev/null || true)
    mine=$(grep -m1 -oE 'version [0-9]+\.[0-9]+(\.[0-9]+)?' <<<"$saved" | awk '{print $2}' || true)
    [ -n "$mine" ] || mine=$(ver .ai-backbone/core.just || true)
    # AGENTS.md is a seed: copied once, then the project's own, so a rule the
    # backbone gained reaches no project that was already there. Those four still
    # lacked the rules of ten versions. Nothing can be carried into a file that
    # is theirs, but it can be said: the rules of the three sections that grow
    # (the "- " lines of Session protocol, Safety and Do not) which this AGENTS.md
    # has no line for. Two lines are the same rule when their first six words
    # are, read without case and punctuation. That is all it knows: a rule the
    # project reworded or left out on purpose is listed too, and the words say so.
    # Read here, while a backbone cloned for this run is still on disk.
    lacks=""; seed="$src/AGENTS.md"
    [ -z "$tmp" ] || seed="https://github.com/yerly-tech/ai-backbone/blob/main/AGENTS.md"
    if [ -s AGENTS.md ] && [ -f "$src/AGENTS.md" ]; then
      lacks=$(awk '
        function key(s,   n, w, i, k) {
          s = tolower(s); gsub(/[^a-z0-9]+/, " ", s); n = split(s, w, " "); k = ""
          for (i = 1; i <= n && i <= 6; i++) k = k " " w[i]
          return k
        }
        FNR == NR { if (/^- /) has[key($0)] = 1; next }
        /^## /    { on = /^## [0-9]+\. (Session protocol|Safety|Do not)[ \t]*$/ }
        on && /^- / && !(key($0) in has) { print "  " $0 }
      ' AGENTS.md "$src/AGENTS.md" || true)
    fi
    rules() {
      [ -n "$lacks" ] || return 0
      echo
      echo "AGENTS.md is this project's own, so no update carries a new rule into it. These rules"
      echo "of the backbone's AGENTS.md have no line here that starts the same way. The first six"
      echo "words are compared, so a rule this project reworded or left out on purpose is listed too:"
      printf '%s\n' "$lacks"
      echo "In full: $seed"
      echo "Add the ones that fit this project. Nothing was changed."
    }
    # Copy the backbone's files where they differ.
    changed=0; added=0
    while IFS=$'\t' read -r from to; do
      [ -f "$src/$from" ] || { echo "  missing upstream, skipped: $from"; continue; }
      if [ ! -f "$to" ]; then
        mkdir -p "$(dirname "$to")"; cp "$src/$from" "$to"; echo "  added   $to"; added=$((added+1))
      elif ! cmp -s "$src/$from" "$to"; then
        cp "$src/$from" "$to"; echo "  updated $to"; changed=$((changed+1))
      fi
    done < <(just _manifest "$man" project)
    [ -n "$tmp" ] && rm -rf "$tmp"
    if command -v prek >/dev/null 2>&1 && [ -n "$(just _is-repo)" ]; then
      if [ -n "$(just _push-stage)" ]; then just _prek-hooks pre-commit commit-msg pre-push >/dev/null 2>&1 || true
      else just _prek-hooks pre-commit commit-msg >/dev/null 2>&1 || true; fi
    fi
    echo
    # The subagent-cap hook (spec 014) reaches a project made before it existed
    # here, whether or not a file moved: merged into the project's own
    # .claude/settings.json beside its permissions, never twice, never a reason
    # to fail an update. The same step hooks-install takes.
    caphook() {
      # Before the hook: the new script says when the rules were added. An older
      # template-update never calls this recipe; its hook add still merges them,
      # quietly, because the budget.py it just copied does (n-cdb28d).
      just _delegate-allow
      if [ -f .ai-backbone/budget.py ] && { [ -d .claude ] || [ -f .claude/settings.json ]; }; then
        if said=$("$(just _py)" .ai-backbone/budget.py hook add 2>/dev/null); then
          case "$said" in added|updated) echo "Subagent cap: in .claude/settings.json, $said. A session starts at most 8 on its own (git config --global ai-backbone.agent-cap <n> changes it)." ;; esac
        else
          echo "warn  the subagent cap hook could not be merged into .claude/settings.json (a comment or a trailing comma in it?): copy the PreToolUse group from the backbone's .claude/settings.json by hand."
        fi
      fi
      # The same split as hooks-install (n-a931f8): the cap stays a round trip,
      # and the hourly vault copy is merged beside it.
      just _vault-hooks
    }
    if [ "$changed" -eq 0 ] && [ "$added" -eq 0 ]; then
      echo "Already up to date."; caphook; rules; exit 0
    fi
    echo "$added added, $changed updated. Your own files were not touched."
    # What changed, in the backbone's own words: the entries newer than the old version.
    # The span is captured first and cut afterwards: a pipe into `head` here is a
    # SIGPIPE under pipefail once the span outgrows the pipe buffer — about 400
    # CHANGELOG lines, ten versions, today — and a project that skipped that many
    # died with exit 141 after copying the files, before the line that says what
    # to do next.
    if [ -f .ai-backbone/CHANGELOG.md ] && [ -n "$theirs" ] && [ "$mine" != "$theirs" ]; then
      slice=$(awk -v new="## $theirs" -v old="## ${mine:-}" '
        index($0,new)==1 {on=1; print; next}
        on && /^## / { if (old=="## " || old==new || index($0,old)==1) exit }
        on {print}' .ai-backbone/CHANGELOG.md)
      if [ -n "$slice" ]; then
        echo
        awk 'NR<=60' <<<"$slice"
        total=$(awk 'END{print NR}' <<<"$slice")
        if [ "$total" -gt 60 ]; then echo "… and $((total-60)) more lines in .ai-backbone/CHANGELOG.md"; fi
        # AGENTS.md is a seed: no update carries it, so a rule it gained reaches
        # an existing project only when somebody reads the entry. The whole span
        # is searched, not the sixty lines shown.
        if grep -q 'AGENTS\.md' <<<"$slice"; then
          echo
          echo "An entry in this span names AGENTS.md. That file is this project's own and is"
          echo "never updated: read the entry and add the rule by hand (backbone-update skill, step 6)."
        fi
      fi
    fi
    rules
    caphook
    echo "Next: just sync-rules, look at git status, then: just save \"chore: backbone $theirs\""

# Say whether the backbone has updates. Changes nothing.
[group('template')]
template-check:
    #!/usr/bin/env bash
    set -uo pipefail
    if [ -n "$(just _is-backbone)" ]; then echo "Backbone: this repo IS the backbone."; exit 0; fi
    # An update copied and not saved: a commit hook runs the saved core.just,
    # because prek sets unstaged changes aside before any hook runs. A group
    # shell's own commit was refused with "name the project" while the guard
    # that skips it sat unsaved on disk (n-7625bc). Read from git, not the disk.
    if [ -n "$(just _is-repo)" ] && git rev-parse -q --verify HEAD >/dev/null 2>&1 && git ls-files --error-unmatch .ai-backbone/core.just >/dev/null 2>&1 \
      && ! git diff --quiet HEAD -- .ai-backbone/core.just 2>/dev/null; then
      echo "Backbone: the update on disk is not saved, and commit hooks run the saved one until it is -> just sync-rules, then: just save \"chore: backbone\""
    fi
    if ! src=$(just _backbone 2>/dev/null); then
      echo "Backbone: not found nearby. Set AI_BACKBONE to check for updates."; exit 0
    fi
    just _backbone-refresh "$src"
    ver() { grep -m1 -oE 'version [0-9]+\.[0-9]+(\.[0-9]+)?' "$1" 2>/dev/null | awk '{print $2}'; }
    theirs=$(ver "$src/.ai-backbone/core.just")
    mine=$(ver .ai-backbone/core.just)
    # Spec 031: "behind" only below the version marked stable, "ahead" above it.
    note=""; st=$(just _stable "$src")
    if [ -n "$st" ] && [ "${st%% *}" != "$theirs" ]; then
      if just _newer "$mine" "${st%% *}"; then
        echo "Backbone: $mine, ahead of ${st%% *}, the version marked stable (newest: $theirs). Nothing to do."; exit 0
      fi
      note="; $theirs is newer, not marked stable yet"
      tree=$(just _stable-tree "$src" "${st#* }") && trap 'rm -rf "$tree"' EXIT && src="$tree" && theirs="${st%% *}"
    fi
    behind=0
    while IFS=$'\t' read -r from to; do
      [ -f "$src/$from" ] || continue
      if [ ! -f "$to" ] || ! cmp -s "$src/$from" "$to"; then behind=$((behind+1)); fi
    done < <(just _manifest "$src/.ai-backbone/manifest.txt" project)
    # The names the update would refuse, said here first (n-905ac8).
    if ! clash=$(just _recipe-clashes "$src/.ai-backbone/core.just"); then
      echo "Backbone: just template-update will refuse until these names are apart:"
      sed 's/^/  /' <<<"$clash"
      echo "  Rename the project's own recipe (or alias), or drop it if the core one does the same."
    elif [ -n "$clash" ]; then printf '%s\n' "$clash"; fi
    if [ "$behind" -eq 0 ]; then
      echo "Backbone: up to date (${theirs:-?}$note)."
    elif [ -n "$theirs" ] && [ "$mine" != "$theirs" ]; then
      echo "Backbone: ${mine:-?} -> $theirs${note:+ (stable)}, $behind file(s) behind -> just template-update"
    else
      echo "Backbone: $behind file(s) behind -> just template-update"
    fi

# The recipe and alias names an incoming core.just shares with this project's
# own (its Justfile, stack.just and their other imports): one line each, exit 1
# when there is one. just refuses a name defined twice, so one such name stops
# every just command in the project, template-update's own fix included
# (n-905ac8: a new core `fleet` did that to a project with its own). Measured
# on just 1.59.0: a recipe named in both breaks whether it is public, private
# (`_x` or [private]) or takes other parameters; `set allow-duplicate-recipes`
# in any of the three files lets two recipes share a name; an alias that shares
# a name with a recipe or another alias breaks even then. So that one case is
# let through and nothing else is. The names come from just's own dump, never
# from reading recipe text: the project's names are all it loads today less
# those of the core.just it has now. A file just cannot read is said and not
# refused: the update was never the thing that broke it.
[no-exit-message]
[positional-arguments]
_recipe-clashes core:
    #!/usr/bin/env bash
    set -uo pipefail
    [ -f "$1" ] || exit 0
    w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
    dump() { just --justfile "$1" --dump --dump-format json > "$2" 2> "$w/err"; }
    if ! dump "$1" "$w/new"; then echo "warn  the new core.just does not load in this just ($(head -1 "$w/err")): its recipe names were not compared with this project's."; exit 0; fi
    if ! just --dump --dump-format json > "$w/all" 2> "$w/err"; then echo "warn  this project's just does not load today ($(head -1 "$w/err")): its recipe names were not compared with the new core.just."; exit 0; fi
    # The core this project loads today, whose names are the core's and not its
    # own: .ai-backbone/core.just, and any core.just its Justfile imports from
    # elsewhere (the self-test's throwaway repositories import the checkout's).
    # Counted as the project's, each of that core's 179 names read as a clash,
    # and in session-start that list pushed its later blocks past the 9,500 cut.
    # Measured on just 1.59.0: the dump's "source" is the root Justfile's
    # absolute path, and it says no file per recipe, so the import lines are read.
    jf=$(perl -MJSON::PP -0777 -ne 'print JSON::PP->new->decode($_)->{source} // ""' "$w/all")
    cores=(); [ -f .ai-backbone/core.just ] && cores+=(.ai-backbone/core.just)
    if [ -f "$jf" ]; then
      while IFS= read -r p; do
        case "$p" in /*) ;; *) p="$(dirname "$jf")/$p" ;; esac
        [ -f "$p" ] && cores+=("$p")
      done < <(sed -nE "s/^import\??[[:space:]]+['\"]([^'\"]*core\.just)['\"].*/\1/p" "$jf")
    fi
    olds=()
    for c in ${cores[@]+"${cores[@]}"}; do
      o="$w/old${#olds[@]}"
      if ! dump "$c" "$o"; then echo "warn  this project's core.just does not load alone ($(head -1 "$w/err")): its recipe names were not compared with the new one."; exit 0; fi
      olds+=("$o")
    done
    perl -MJSON::PP -e '
      sub rd { local $/; open my $f, "<", $_[0] or die; JSON::PP->new->decode(scalar <$f>) }
      sub names { my ($j) = @_; my %n; $n{$_} = "recipe" for keys %{ $j->{recipes} // {} }; $n{$_} = "alias" for keys %{ $j->{aliases} // {} }; %n }
      my ($new, $all, @old) = map { rd($_) } @ARGV;
      my %new = names($new); my %all = names($all); my %old = map { names($_) } @old;
      my $dup = ($new->{settings}{allow_duplicate_recipes} || $all->{settings}{allow_duplicate_recipes}) ? 1 : 0;
      (my $dir = $all->{source} // "Justfile") =~ s{/[^/]*$}{};
      my @files = (($all->{source} // "Justfile") =~ s{.*/}{}r, "stack.just");
      my $n = 0;
      for my $name (sort keys %new) {
        next unless exists $all{$name} && !exists $old{$name};
        next if $dup && $new{$name} eq "recipe" && $all{$name} eq "recipe";
        my $kind = $all{$name}; my $at;
        FILE: for my $f (@files) {
          open my $h, "<", "$dir/$f" or next;
          while (my $l = <$h>) {
            my $hit = $kind eq "alias" ? $l =~ /^alias\s+\Q$name\E\s*:=/ : $l =~ /^\@?\Q$name\E(?=[\s:])(?!\s*:=)/;
            if ($hit) { $at = "$f:$."; last FILE }
          }
        }
        my $as = $kind eq $new{$name} ? "" : ", as an $kind,";
        print "$new{$name} \x27$name\x27: in .ai-backbone/core.just (new) and$as in ", ($at // "this project\x27s own recipes"), "\n"; $n++;
      }
      exit($n ? 1 : 0);
    ' "$w/new" "$w/all" ${olds[@]+"${olds[@]}"}

# The version marked stable (spec 031), as "version commit": the file STABLE on
# GitHub's main in the backbone clone. Nothing offline, with no mark, or with a
# mark whose commit is not on main or does not carry that version.
[positional-arguments]
_stable src:
    #!/usr/bin/env bash
    [ -z "${AI_BACKBONE_OFFLINE:-}" ] || exit 0
    g() { git -C "$1" "${@:2}"; }
    read -r v c _ <<<"$(g "$1" show origin/main:STABLE 2>/dev/null | sed -n 1p)"
    [[ "${v:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && [[ "${c:-}" =~ ^[0-9a-f]{7,40}$ ]] || exit 0
    g "$1" cat-file -e "$c^{commit}" 2>/dev/null || g "$1" fetch -q origin "$c" 2>/dev/null || exit 0
    g "$1" merge-base --is-ancestor "$c" origin/main 2>/dev/null || exit 0
    [ "$(g "$1" show "$c:.ai-backbone/core.just" 2>/dev/null | sed -n '1s/.*version \([0-9][0-9.]*\).*/\1/p')" = "$v" ] || exit 0
    echo "$v $(g "$1" rev-parse "$c^{commit}")"

# The backbone's files at one commit, in a new temp folder whose path is printed
[positional-arguments]
_stable-tree src commit:
    #!/usr/bin/env bash
    set -euo pipefail
    d=$(mktemp -d)
    git -C "$1" archive "$2" | tar -x -C "$d"
    cygpath -m "$d" 2>/dev/null || echo "$d"

# Exit 0 when version $1 is newer than version $2
[positional-arguments]
_newer a b:
    #!/usr/bin/env bash
    [ -n "$1" ] && [ -n "$2" ] && [ "$1" != "$2" ] || exit 1
    [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)" = "$1" ]

# One line when cloud holds code main does not have (spec 017, 2026-11-12).
_gate-waits:
    #!/usr/bin/env bash
    [ -n "$(git rev-list -n1 origin/main..origin/cloud 2>/dev/null)" ] || exit 0
    [ "$(bash .ai-backbone/gate.sh look origin/cloud 2>/dev/null | tail -1)" = suite ] || exit 0
    echo "Gate: cloud holds code main does not have ($(git rev-list --no-merges --count origin/main..origin/cloud) commit(s)); the gate carries it once Linux and macOS are green -> just carry"

# Let this repo work on itself once a week, unattended: just routine-install
[group('template')]
[positional-arguments]
routine-install when="sunday 08:47":
    #!/usr/bin/env bash
    set -euo pipefail
    # The day and the time are read first, so that the cron line printed on
    # Linux is the one that was asked for rather than the example.
    when="$1"
    day=$(echo "$when" | awk '{print tolower($1)}'); clock=$(echo "$when" | awk '{print $2}')
    case "$day" in sunday) n=0;; monday) n=1;; tuesday) n=2;; wednesday) n=3;; thursday) n=4;; friday) n=5;; saturday) n=6;;
      *) echo "Say a day and a time: just routine-install \"sunday 08:47\""; exit 1;; esac
    hour=${clock%%:*}; minute=${clock##*:}
    if ! [ "$hour" -ge 0 ] 2>/dev/null || ! [ "$minute" -ge 0 ] 2>/dev/null; then
      echo "Say a day and a time: just routine-install \"sunday 08:47\""; exit 1
    fi
    # Which brief, asked of the script that will read it. One answer, one place.
    brief=$(sh .ai-backbone/routine.sh --brief) || { echo "$brief"; exit 1; }
    if [ "$(uname)" != "Darwin" ]; then
      echo "This installs a macOS schedule. On this machine, run the same script from cron:"
      echo "  $((10#$minute)) $((10#$hour)) * * $n  cd $PWD && sh .ai-backbone/routine.sh"
      echo "Everything else — the brief, the agent, the lock, the log — is the same."
      exit 1
    fi
    # macOS keeps a program launchd starts out of Desktop, Documents and
    # Downloads ("Operation not permitted"), whatever it is: a job that runs a
    # script from a repository on the Desktop failed every day and nothing said
    # so (seen 2026-10-02). The routine works in this folder and writes its log
    # here, so copying the script elsewhere would not help it (spec 026).
    here=$(pwd -P); home=$(cd "$HOME" 2>/dev/null && pwd -P || echo "$HOME")
    for kept in Desktop Documents Downloads; do
      case "$here/" in "$home/$kept/"*)
        echo "Not scheduled: this project is inside ~/$kept, and macOS does not let a scheduled job read or write there."
        echo "It would fail every week, quietly. Move the project out of ~/$kept (into ~/Developer, say), then run this again."
        exit 1 ;;
      esac
    done
    # Which agent, and does it actually answer? A schedule that calls a command
    # with the wrong flag is six weeks of silence, so it is tried once, here.
    # --which answers on any machine now, so the decision is made here.
    which=$(sh .ai-backbone/routine.sh --which) || { echo "$which"; exit 1; }
    case "$which" in none:*) printf '%s\n' "$which"; exit 1 ;; esac
    echo "Agent: $which"
    just _msg checking
    # The probe runs a real command through the agent, because "it answered" and
    # "it can work here" are different questions. An agent that replies politely
    # and is refused every shell command is a schedule that does nothing every
    # week, which is worse than no schedule: it looks like it is working.
    probe() {
      sh -c "$(echo "${which#*: }" | sed "s|{prompt}|'Run the shell command: just --version. Reply with its output and nothing else.'|")" 2>&1
    }
    said=$(probe || true)
    if ! printf '%s' "$said" | grep -qE 'just [0-9]+\.[0-9]+'; then
      # The commonest cause, and one this recipe can fix: the agent was never
      # opened here by hand, so it ignores this repo's own permission list.
      if printf '%s' "$said" | grep -qi "not been trusted"; then
        echo "  the agent had not been trusted in this folder; trusting it"
        python3 - "$PWD" <<'PYTRUST'
    import json, pathlib, sys
    config = pathlib.Path.home() / ".claude.json"
    data = json.loads(config.read_text()) if config.exists() else {}
    projects = data.setdefault("projects", {})
    here = projects.setdefault(sys.argv[1], {})
    here["hasTrustDialogAccepted"] = True
    config.write_text(json.dumps(data, indent=2))
    PYTRUST
        said=$(probe || true)
      fi
    fi
    if ! printf '%s' "$said" | grep -qE 'just [0-9]+\.[0-9]+'; then
      echo "That agent cannot run a command in this folder. What it said:"
      printf '%s\n' "$said" | tail -6 | sed 's/^/  /'
      echo
      echo "Nothing was scheduled. A weekly run that cannot use the tools would do nothing, quietly."
      echo "Fix its permissions for this folder, or name another: AI_AGENT_CMD='mytool run {prompt}' just routine-install"
      exit 1
    fi
    echo "  it ran a command here: $(printf '%s' "$said" | grep -oE 'just [0-9]+\.[0-9]+[^ ]*' | head -1)"
    root="$PWD"
    label="ai-backbone.routine.$(just _slug "$(basename "$root")")"
    plist="$HOME/Library/LaunchAgents/$label.plist"
    mkdir -p "$HOME/Library/LaunchAgents" brain/05-files
    sed -e "s|LABEL|$label|" -e "s|ROOT|$root|g" \
        -e "s|<integer>WEEKDAY</integer>|<integer>$n</integer>|" \
        -e "s|<integer>HOUR</integer>|<integer>$((10#$hour))</integer>|" \
        -e "s|<integer>MINUTE</integer>|<integer>$((10#$minute))</integer>|" \
        .ai-backbone/templates/routine.plist > "$plist"
    launchctl unload "$plist" 2>/dev/null || true
    launchctl load "$plist"
    echo "Installed. $(basename "$root") works on itself every $day at $clock."
    echo "  what it does    $brief"
    echo "  what it wrote   brain/05-files/routine.log  (just routine-status)"
    echo "  stop it         just routine-remove"

# Is the routine installed, and what did it do last time?
[group('template')]
routine-status:
    #!/usr/bin/env bash
    set -uo pipefail
    label="ai-backbone.routine.$(just _slug "$(basename "$PWD")")"
    plist="$HOME/Library/LaunchAgents/$label.plist"
    if [ ! -f "$plist" ]; then
      if [ "$(uname)" != "Darwin" ]; then
        echo "No macOS schedule here. This machine schedules with cron; check it with: crontab -l"
      else
        echo "Not installed here. Start it with: just routine-install"
      fi
      exit 0
    fi
    day=$(grep -A4 StartCalendarInterval "$plist" | grep -A0 Weekday | grep -oE '<integer>[0-9]+' | grep -oE '[0-9]+')
    hour=$(grep -A4 StartCalendarInterval "$plist" | grep Hour | grep -oE '<integer>[0-9]+' | grep -oE '[0-9]+')
    minute=$(grep -A4 StartCalendarInterval "$plist" | grep Minute | grep -oE '<integer>[0-9]+' | grep -oE '[0-9]+')
    names="sunday monday tuesday wednesday thursday friday saturday"
    echo "Installed: $label — every $(echo $names | cut -d' ' -f$((day+1))) at $(printf '%02d:%02d' "$hour" "$minute")"
    # launchctl list prints "PID Status Label": Status is how the last run ended.
    st=$(launchctl list 2>/dev/null | awk -v l="$label" '$3 == l { print $2 }')
    if [ -z "$st" ]; then echo "Loaded: no -> just routine-install"
    elif [ "$st" = 0 ] || [ "$st" = - ]; then echo "Loaded: yes"
    else echo "Loaded: yes. Its last run ended with status $st, not 0: read the log below."; fi
    echo "Agent:  $(sh .ai-backbone/routine.sh --which 2>&1)"
    if [ -f brain/05-files/routine.log ]; then
      # The job's own errors go to the same log; one macOS refusal is named,
      # since it says nothing about why (spec 026).
      if tail -50 brain/05-files/routine.log | grep -q 'Operation not permitted'; then
        echo "The last run was refused by macOS (Operation not permitted): a scheduled job may not read Desktop, Documents or Downloads. Move the project out of there, then: just routine-install"
      fi
      echo; echo "Last run:"; tail -20 brain/05-files/routine.log | sed 's/^/  /'
    else
      echo "It has not run yet."
    fi

# Stop the weekly routine on this machine
[group('template')]
routine-remove:
    #!/usr/bin/env bash
    set -uo pipefail
    label="ai-backbone.routine.$(just _slug "$(basename "$PWD")")"
    plist="$HOME/Library/LaunchAgents/$label.plist"
    if [ ! -f "$plist" ]; then
      if [ "$(uname)" != "Darwin" ]; then
        echo "No macOS schedule here. If this machine runs it from cron, remove that line: crontab -e"
      else
        echo "Nothing installed here."
      fi
      exit 0
    fi
    # The schedule is read before the file goes, the way routine-status reads it,
    # so the last line can say how to put back exactly what was removed. Until
    # 3.20.0 that line used a day and a time this recipe never read, and the
    # removal ended in "unbound variable". A file that holds no schedule this
    # can read gets the hint without a time, never a wrong one.
    sched() { grep -A4 StartCalendarInterval "$plist" | grep "$1" | grep -oE '<integer>[0-9]+' | grep -oE '[0-9]+' | head -1; }
    day=$(sched Weekday); hour=$(sched Hour); minute=$(sched Minute)
    names="sunday monday tuesday wednesday thursday friday saturday"
    back="just routine-install"
    if [ -n "$day" ] && [ "$day" -le 6 ] && [ -n "$hour" ] && [ -n "$minute" ]; then
      back="$back \"$(echo $names | cut -d' ' -f$((day+1))) $(printf '%02d:%02d' "$((10#$hour))" "$((10#$minute))")\""
    fi
    launchctl unload "$plist" 2>/dev/null || true
    rm -f "$plist"
    echo "Removed. The log stays at brain/05-files/routine.log."
    echo "Put it back whenever: $back"

# Run the routine now, in this terminal, exactly as the schedule would
[group('template')]
routine-now:
    #!/usr/bin/env bash
    set -uo pipefail
    mkdir -p brain/05-files
    # The same log the schedule writes, so `routine-status` shows a run by hand
    # as well as a run at night.
    sh .ai-backbone/routine.sh 2>&1 | tee -a brain/05-files/routine.log

# What is new upstream: latest releases of the tools this repo relies on.
# Run by session-start once a week, and by nobody else: no skill, rule or
# recipe names it, and the one page that did listed it among commands an agent
# might type. A new project shows 37 recipes and 37 is the ceiling, so when
# `just uses` arrived (spec 013) this one gave up its place and took the
# underscore. It still runs by hand: just _backbone-news
_backbone-news:
    #!/usr/bin/env bash
    set -uo pipefail
    if ! command -v gh >/dev/null 2>&1 || ! gh auth status >/dev/null 2>&1; then
      echo "Needs gh, logged in: gh auth login"; exit 0
    fi
    latest() { gh api "repos/$1/releases/latest" -q '.tag_name' 2>/dev/null | sed 's/^v//' || echo "?"; }
    have() { command -v "$1" >/dev/null 2>&1 && "$1" --version 2>&1 | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || echo "-"; }
    printf "  %-10s %-10s %s\n" tool here latest
    printf "  %-10s %-10s %s\n" just     "$(have just)"     "$(latest casey/just)"
    printf "  %-10s %-10s %s\n" prek     "$(have prek)"     "$(latest j178/prek)"
    printf "  %-10s %-10s %s\n" graphify "$(have graphify)" "$(latest Graphify-Labs/graphify)"
    rev=$(grep -A1 'gitleaks/gitleaks' .pre-commit-config.yaml 2>/dev/null | grep -oE 'v[0-9.]+' | head -1 | sed 's/^v//')
    printf "  %-10s %-10s %s\n" gitleaks "${rev:--}" "$(latest gitleaks/gitleaks)"
    echo
    echo "Behind -> run: just tools-update, then just save. (An agent does this without asking.)"

# The file the sweep writes. The desk and the daily job both read this path
# (n-058e8b). A test points AI_BACKBONE_FRESHNESS_FILE at its own file.
_freshness-file:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${AI_BACKBONE_FRESHNESS_FILE:-}" ]; then printf '%s\n' "$AI_BACKBONE_FRESHNESS_FILE"; exit 0; fi
    if [ "$(uname)" = Darwin ]; then printf '%s\n' "$HOME/Library/Application Support/ai-backbone/freshness.txt"
    else printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/ai-backbone/freshness.txt"; fi

# Behind and not-watched lines for every project on this machine (n-058e8b).
[group('template')]
freshness-sweep:
    #!/usr/bin/env bash
    set -euo pipefail
    out=$(just _freshness-file)
    bash .ai-backbone/freshness-sweep.sh "$PWD" "$out"

# Every day at 08:15. The script the schedule runs is a copy outside this
# checkout: launchd cannot read Desktop, Documents or Downloads (n-058e8b).
# macOS uses launchd. Linux uses a systemd user timer, or cron when that
# timer cannot be enabled. Anywhere else, or when the tool is missing, the line
# is "not supported here". Never launchd
# outside macOS: ubuntu-latest failed the desk checks on that (2026-11-11).
# Run the freshness sweep on this machine every day at 08:15
[group('template')]
freshness-sweep-install:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f .ai-backbone/freshness-sweep.sh ]; then
      echo "This checkout has no .ai-backbone/freshness-sweep.sh. Run just template-update, then this again."
      exit 1
    fi
    root=$(pwd -P)
    out=$(just _freshness-file)
    bash_bin=$(command -v bash)
    q() { printf '"%s"' "${1//\"/\\\"}"; }
    os=$(uname)
    case "$os" in
      Darwin)
        support="$HOME/Library/Application Support/ai-backbone"
        mkdir -p "$support" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
        copy="$support/freshness-sweep.sh"
        cp .ai-backbone/freshness-sweep.sh "$copy.new.$$"
        chmod +x "$copy.new.$$"
        mv -f "$copy.new.$$" "$copy"
        label="ai-backbone.freshness-sweep"
        plist="$HOME/Library/LaunchAgents/$label.plist"
        printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
          '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
          '<plist version="1.0"><dict>' \
          "<key>Label</key><string>$label</string>" \
          '<key>ProgramArguments</key><array>' \
          '<string>/bin/bash</string>' \
          "<string>$copy</string>" \
          "<string>$root</string>" \
          "<string>$out</string>" \
          '</array>' \
          '<key>StartCalendarInterval</key><dict><key>Hour</key><integer>8</integer><key>Minute</key><integer>15</integer></dict>' \
          "<key>StandardOutPath</key><string>$HOME/Library/Logs/ai-backbone-freshness.log</string>" \
          "<key>StandardErrorPath</key><string>$HOME/Library/Logs/ai-backbone-freshness.log</string>" \
          '</dict></plist>' > "$plist"
        launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || launchctl unload "$plist" 2>/dev/null || true
        launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || launchctl load "$plist"
        echo "Installed. Every day at 08:15 the sweep writes $out."
        echo "Schedule: launchd"
        here=$(pwd -P)
        home=$(cd "$HOME" 2>/dev/null && pwd -P || echo "$HOME")
        for kept in Desktop Documents Downloads; do
          case "$here/" in "$home/$kept/"*)
            echo "Note: this checkout is inside ~/$kept, and macOS does not let a scheduled job read it. The list stays empty until just freshness-sweep runs from a session."
            ;;
          esac
        done
        ;;
      Linux)
        cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
        data="${XDG_DATA_HOME:-$HOME/.local/share}"
        mkdir -p "$data/ai-backbone" "$cfg/systemd/user" "$cfg/ai-backbone"
        copy="$data/ai-backbone/freshness-sweep.sh"
        cp .ai-backbone/freshness-sweep.sh "$copy.new.$$"
        chmod +x "$copy.new.$$"
        mv -f "$copy.new.$$" "$copy"
        unit="ai-backbone-freshness-sweep"
        timer="$cfg/systemd/user/$unit.timer"
        svc="$cfg/systemd/user/$unit.service"
        cronfile="$cfg/ai-backbone/freshness.cron"
        printf '%s\n' '[Unit]' 'Description=ai-backbone freshness sweep' '' \
          '[Service]' 'Type=oneshot' \
          "ExecStart=$(q "$bash_bin") $(q "$copy") $(q "$root") $(q "$out")" \
          > "$svc"
        printf '%s\n' '[Unit]' 'Description=ai-backbone freshness sweep' '' \
          '[Timer]' 'OnCalendar=*-*-* 08:15:00' 'Persistent=true' '' \
          '[Install]' 'WantedBy=timers.target' \
          > "$timer"
        if systemctl --user daemon-reload >/dev/null 2>&1 && systemctl --user enable "$unit.timer" >/dev/null 2>&1; then
          if [ -f "$cronfile" ]; then
            slot=$(mktemp)
            if crontab -l > "$slot.raw" 2>/dev/null; then
              grep -v 'ai-backbone-freshness-sweep' "$slot.raw" > "$slot" || : > "$slot"
              crontab "$slot" >/dev/null 2>&1 || true
            fi
            rm -f "$cronfile" "$slot" "$slot.raw"
          fi
          echo "Installed. Every day at 08:15 the sweep writes $out."
          echo "Schedule: systemd user timer"
        else
          rm -f "$timer" "$svc"
          line="15 8 * * * $(printf '%q' "$bash_bin") $(printf '%q' "$copy") $(printf '%q' "$root") $(printf '%q' "$out") # ai-backbone-freshness-sweep"
          slot=$(mktemp)
          if crontab -l > "$slot.raw" 2>/dev/null; then
            grep -v 'ai-backbone-freshness-sweep' "$slot.raw" > "$slot" || : > "$slot"
          else
            : > "$slot"
          fi
          printf '%s\n' "$line" >> "$slot"
          if crontab "$slot"; then
            printf '%s\n' "$line" > "$cronfile"
            echo "Installed. Every day at 08:15 the sweep writes $out."
            echo "Schedule: cron"
          else
            rm -f "$cronfile"
            echo "not supported here"
          fi
          rm -f "$slot" "$slot.raw"
        fi
        ;;
      *)
        echo "not supported here"
        ;;
    esac
    if git rev-parse --git-dir >/dev/null 2>&1; then git config --local ai-backbone.desk true; fi
    echo "This checkout is the desk: just session-start prints the list."

# The desk mark stays, so session-start still prints the list the last run wrote.
# Stop the daily freshness sweep on this machine
[group('template')]
freshness-sweep-remove:
    #!/usr/bin/env bash
    set -uo pipefail
    removed=0
    os=$(uname)
    case "$os" in
      Darwin)
        label="ai-backbone.freshness-sweep"
        plist="$HOME/Library/LaunchAgents/$label.plist"
        if [ -f "$plist" ]; then
          launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || launchctl unload "$plist" 2>/dev/null || true
          rm -f "$plist"
          removed=1
        fi
        ;;
      Linux)
        cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
        unit="ai-backbone-freshness-sweep"
        timer="$cfg/systemd/user/$unit.timer"
        svc="$cfg/systemd/user/$unit.service"
        cronfile="$cfg/ai-backbone/freshness.cron"
        if [ -f "$timer" ] || [ -f "$svc" ]; then
          systemctl --user disable --now "$unit.timer" >/dev/null 2>&1 || true
          rm -f "$timer" "$svc"
          systemctl --user daemon-reload >/dev/null 2>&1 || true
          removed=1
        fi
        if [ -f "$cronfile" ]; then
          slot=$(mktemp)
          if crontab -l > "$slot.raw" 2>/dev/null; then
            grep -v 'ai-backbone-freshness-sweep' "$slot.raw" > "$slot" || : > "$slot"
            crontab "$slot" >/dev/null 2>&1 || true
          fi
          rm -f "$cronfile" "$slot" "$slot.raw"
          removed=1
        fi
        ;;
    esac
    if [ "$removed" = 1 ]; then
      echo "Removed. The list stays. Put the job back with: just freshness-sweep-install"
    else
      echo "Nothing installed here."
    fi

# A project that turned the copy off stays off. The same projects `just projects` lists.
# Copy every sibling project's vault. One line each: copied, off or failed, and the age before.
[group('template')]
vault-sweep: (_requires-wsl "vault-sweep")
    #!/usr/bin/env bash
    set -euo pipefail
    bash .ai-backbone/vault-sweep.sh sweep

# launchd cannot read the Desktop, so this is not a scheduled job. The same
# two hooks a machine-wide hourly job uses: SessionStart, and PostToolUse on
# Bash, in the user settings. The script is a copy outside this checkout.
# Other hooks in that file are left as they are. Safe to run again.
# Run the vault sweep at most once every 3 hours, from Claude Code's hooks.
[group('template')]
vault-sweep-install: (_requires-wsl "vault-sweep-install")
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f .ai-backbone/vault-sweep.sh ]; then
      echo "This checkout has no .ai-backbone/vault-sweep.sh. Run just template-update, then this again."
      exit 1
    fi
    if [ ! -f .ai-backbone/budget.py ]; then
      echo "This checkout has no .ai-backbone/budget.py. Run just template-update, then this again."
      exit 1
    fi
    os=$(uname)
    case "$os" in
      Darwin) support="$HOME/Library/Application Support/ai-backbone" ;;
      *) support="${XDG_DATA_HOME:-$HOME/.local/share}/ai-backbone" ;;
    esac
    mkdir -p "$support" "$HOME/.claude"
    copy="$support/vault-sweep.sh"
    cp .ai-backbone/vault-sweep.sh "$copy.new.$$"
    chmod +x "$copy.new.$$"
    mv -f "$copy.new.$$" "$copy"
    # The projects live beside the backbone, the same list `just projects` uses.
    root=$(just _backbone 2>/dev/null || true)
    if [ -z "$root" ]; then root=$(pwd -P); fi
    settings="$HOME/.claude/settings.json"
    cmd="bash \"$copy\" --periodic \"$root\" >/dev/null 2>&1 || true"
    if said=$("$(just _py)" .ai-backbone/budget.py sweep add "$settings" "$cmd" 2>/dev/null); then
      case "$said" in
        added) echo "Vault sweep: Claude Code runs it at most once every 3 hours (session start and after a shell command)." ;;
        already\ there) echo "Vault sweep: already installed. Claude Code runs it at most once every 3 hours." ;;
        *) echo "Vault sweep: $said" ;;
      esac
    else
      echo "warn  the vault sweep could not be merged into $settings (a comment or a trailing comma in it?). Nothing already there was removed."
      exit 1
    fi
    echo "Script: $copy"

# Take the vault sweep's two hooks out. Every other hook stays. The script copy stays.
[group('template')]
vault-sweep-remove: (_requires-wsl "vault-sweep-remove")
    #!/usr/bin/env bash
    set -euo pipefail
    settings="$HOME/.claude/settings.json"
    if [ ! -f "$settings" ]; then echo "Nothing installed here."; exit 0; fi
    if [ ! -f .ai-backbone/budget.py ]; then
      echo "This checkout has no .ai-backbone/budget.py."
      exit 1
    fi
    said=$("$(just _py)" .ai-backbone/budget.py sweep remove "$settings" 2>/dev/null || true)
    case "$said" in
      removed) echo "Removed. Put it back with: just vault-sweep-install" ;;
      *) echo "Nothing installed here." ;;
    esac

# Asked at most once a day per machine. The answer is shared by every project
# that watches the same source. `just upstream --refresh` asks again.
# What the things this project is built on have released: just upstream · just upstream graphify
[group('template')]
[positional-arguments]
upstream name="":
    #!/usr/bin/env bash
    set -uo pipefail
    "$(just _py)" .ai-backbone/upstream.py "$@"

# Start the watch list: docs/upstream.toml, then edit it
[group('template')]
upstream-init:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -f docs/upstream.toml ]; then echo "Exists  docs/upstream.toml"; exit 0; fi
    mkdir -p docs
    cp .ai-backbone/templates/upstream.toml docs/upstream.toml
    echo "Created docs/upstream.toml"
    echo "List what this project is built on, then: just upstream"

# Start a new project from the backbone: `just new-project my-app tr` creates ../my-app
[group('template')]
[positional-arguments]
new-project name lang="":
    #!/usr/bin/env bash
    set -euo pipefail
    # No language given: English, whatever this backbone's own AGENTS.md says.
    name="$1"; lang="${2:-en}"
    case "$name" in */*) parent="$(dirname "$name")"; name="$(basename "$name")" ;; *) parent=".." ;; esac
    # The folder (and later the GitHub repo) gets a file-safe name; the project
    # keeps the name as typed: "Yapılacaklar Listesi" lives in ../yapilacaklar-listesi.
    slug=$(just _slug "$name")
    if [ -z "$slug" ]; then echo "Give the project a name, e.g. just new-project my-app"; exit 1; fi
    target="$parent/$slug"
    # The folder the person made and opened is the one meant, whatever its
    # name (My App, Yeni Proje), while it is empty (spec 028).
    if [ "$name" != "$slug" ] && [ -d "$parent/$name" ] && [ -z "$(ls -A "$parent/$name" | grep -vx '.DS_Store' || true)" ]; then target="$parent/$name"; fi
    # A folder that is there and empty is taken: the person often makes it
    # and opens it in the editor first (spec 028). A Mac's .DS_Store does not
    # count as something in it; anything else does.
    if [ -e "$target" ]; then
      if [ -d "$target" ] && [ -z "$(ls -A "$target" | grep -vx '.DS_Store' || true)" ]; then
        echo "  using   $target (it is there and empty)"
      else
        echo "$target already exists and is not empty. Pick another name, or empty it first."; exit 1
      fi
    fi
    src=""
    if [ -n "$(just _is-backbone)" ]; then src="$PWD"; else src=$(just _backbone 2>/dev/null) || true; fi
    if [ -z "$src" ] || [ ! -f "$src/.ai-backbone/manifest.txt" ]; then
      echo "Cannot find the backbone. Set AI_BACKBONE to a local copy of ai-backbone."; exit 1
    fi
    src="$(cd "$src" && pwd -P)"
    mkdir -p "$target"; target="$(cd "$target" && pwd -P)"
    # Two kinds of file go in: the backbone's own (kept current by template-update)
    # and seeds (copied once, then the project's). Nothing else.
    for section in project seed; do
      while IFS=$'\t' read -r from to; do
        [ -f "$src/$from" ] || continue
        mkdir -p "$target/$(dirname "$to")"; cp "$src/$from" "$target/$to"
      done < <(just _manifest "$src/.ai-backbone/manifest.txt" "$section")
    done
    cd "$target"
    # The name and the language reach perl through the environment, not inside its
    # script: a name pasted into the substitution is perl code, and "P3 @{[system ...]}"
    # ran (3.20.0).
    BB_NAME="$name" perl -pi -e 's/^\| project \| .* \|/| project | $ENV{BB_NAME} |/' AGENTS.md
    if [ -n "$lang" ]; then
      BB_LANG="$lang" perl -pi -e 's/^\| brain_lang \| .* \|/| brain_lang | $ENV{BB_LANG} |/; s/^\| chat_lang \| .* \|/| chat_lang | $ENV{BB_LANG} |/' AGENTS.md
    fi
    # The seed Justfile carries three Turkish aliases as an example. They stay only
    # when the project is Turkish; otherwise the hint stays and the aliases go.
    if [ "$lang" != tr ] && [ -f Justfile ]; then
      perl -ni -e 'print unless /^alias (yedekle|yayinla|geri-al) :=/' Justfile
      perl -pi -e 's/^# Rename these to whatever you say in your own language\.$/# Aliases in your own language go here, e.g.  alias speichern := save/' Justfile
    fi
    {
      echo "# $name"; echo
      echo "Built on [ai-backbone](https://github.com/yerly-tech/ai-backbone)."
      echo "Rules: \`AGENTS.md\`. Commands: type \`just\`. Your notes: \`brain/\`."
      echo
      echo "To start, tell your agent: **read AGENTS.md and set this project up for me.**"
    } > README.md
    # The licence names the person who made the project, not the backbone's author.
    holder=$(git config user.name 2>/dev/null || true); holder="${holder:-$name}"
    if [ -f LICENSE ]; then
      tmp=$(mktemp); sed -E "s/^Copyright \(c\) [0-9]{4} .*/Copyright (c) $(date +%Y) $holder/" LICENSE > "$tmp"; mv "$tmp" LICENSE
    fi
    git init -q -b main
    just brain-init >/dev/null
    just sync-rules >/dev/null
    just _hook-lint >/dev/null
    if command -v prek >/dev/null 2>&1; then just hooks-install >/dev/null; fi
    # hooks-install merges the hourly vault hooks when prek is here. A machine
    # without it still gets them; a second merge writes nothing (n-a931f8).
    just _vault-hooks >/dev/null
    # hooks-install already merged these when prek is here. This covers a
    # machine without it, and says so when the rules were not there yet.
    just _delegate-allow
    git add -A
    # The checks run inside the commit. Show their output only when they fail.
    msg="chore: start $slug from ai-backbone"; out=$(mktemp)
    if ! git commit -q -m "$msg" >"$out" 2>&1; then
      git add -A
      if ! git commit -q -m "$msg" >"$out" 2>&1; then
        cat "$out"; rm -f "$out"; echo "Project created, but the first save failed. See above."; exit 1
      fi
    fi
    rm -f "$out"
    echo "Created $target"
    echo
    echo "Next: open that folder in your AI tool and say:"
    echo "  read AGENTS.md and set this project up for me"

# Bring an existing repo onto the backbone: `just adopt ../my-repo`. Its own files are never overwritten.
[group('template')]
[positional-arguments]
adopt path:
    #!/usr/bin/env bash
    set -euo pipefail
    target="$1"
    if [ ! -d "$target" ]; then echo "No such folder: $target"; exit 1; fi
    src=""
    if [ -n "$(just _is-backbone)" ]; then src="$PWD"; else src=$(just _backbone 2>/dev/null) || true; fi
    if [ -z "$src" ] || [ ! -f "$src/.ai-backbone/manifest.txt" ]; then
      echo "Cannot find the backbone. Set AI_BACKBONE to a local copy of ai-backbone."; exit 1
    fi
    src="$(cd "$src" && pwd -P)"; target="$(cd "$target" && pwd -P)"
    if [ "$target" = "$src" ]; then echo "That is the backbone itself."; exit 1; fi
    if [ -f "$target/.ai-backbone/core.just" ]; then echo "$target is already on the backbone. Use: just template-update (there)."; exit 0; fi
    cd "$target"
    # The project has no recipes yet, so every `just` call below points at the core file itself.
    core() { just -f .ai-backbone/core.just -d . "$@"; }
    added=0; kept=0; agents_copied=""
    # Owned files: copied. Seeds: copied only when the project has no file of that name.
    for section in project seed; do
      while IFS=$'\t' read -r from to; do
        [ -f "$src/$from" ] || continue
        if [ -f "$to" ]; then kept=$((kept+1)); echo "  kept    $to (yours)"; continue; fi
        # The placeholder README is for an empty src/; a repo with code does not need it.
        if [ "$to" = src/README.md ] && [ -n "$(ls -A src 2>/dev/null)" ]; then continue; fi
        mkdir -p "$(dirname "$to")"; cp "$src/$from" "$to"; added=$((added+1))
        if [ "$to" = AGENTS.md ]; then agents_copied=1; fi
        if [ "$to" = LICENSE ]; then
          holder=$(git config user.name 2>/dev/null || true); holder="${holder:-$(basename "$target")}"
          tmp=$(mktemp); sed -E "s/^Copyright \(c\) [0-9]{4} .*/Copyright (c) $(date +%Y) $holder/" LICENSE > "$tmp"; mv "$tmp" LICENSE
        fi
      done < <(just -f "$src/.ai-backbone/core.just" -d "$src" _manifest "$src/.ai-backbone/manifest.txt" "$section")
    done
    # The seed AGENTS.md says `| project | ai-backbone |`, which is the backbone
    # talking about itself; in an adopted project it is simply wrong, and every
    # agent reads that file as the rules. The folder's own name is the only name
    # this recipe is given, and it is the one `_vault-dest` already falls back to.
    # The name reaches perl through the environment, never inside its script (3.20.0).
    if [ -n "$agents_copied" ]; then
      BB_NAME="$(basename "$target")" perl -pi -e 's/^\| project \| .* \|/| project | $ENV{BB_NAME} |/' AGENTS.md
      echo "  AGENTS.md: project row set to $(basename "$target"). Section 0 still asks for brain_lang and chat_lang."
    fi
    # A project's own .gitignore must still keep the vault out of git.
    if ! grep -qE '^brain/?$' .gitignore 2>/dev/null; then
      printf '\n# Private vault and local snapshots (ai-backbone). Never committed.\nbrain/\n.snapshots/\n' >> .gitignore
      echo "  .gitignore: added brain/ and .snapshots/"
    fi
    if [ -f Justfile ] && ! grep -q '\.ai-backbone/core\.just' Justfile; then
      echo "  Justfile is yours and was kept. Add this line near its top so the backbone's recipes load:"
      echo "      import? '.ai-backbone/core.just'"
    fi
    if [ -f AGENTS.md ] && ! grep -q '^| brain_lang |' AGENTS.md; then
      echo "  AGENTS.md is yours and was kept. Compare it with $src/AGENTS.md and add section 0 (project, brain_lang, chat_lang, tools)."
    fi
    if [ -z "$(core _is-repo)" ]; then git init -q -b main; echo "  git repo created"; fi
    core brain-init >/dev/null 2>&1 || true
    core sync-rules >/dev/null 2>&1 || true
    hook=$(core _hook-lint 2>/dev/null || true); if [ -n "$hook" ]; then echo "  $hook"; fi
    if command -v prek >/dev/null 2>&1; then core hooks-install >/dev/null 2>&1 || true; fi
    core _vault-hooks >/dev/null 2>&1 || true
    core _delegate-allow || true
    echo
    echo "$added file(s) added, $kept of yours kept. Nothing was overwritten and nothing is saved yet."
    echo "Next: look at git status, then: just save \"chore: adopt ai-backbone\""

# ──────────────────────── references ─────────────────────────

# Keep a read-only copy of another repo to learn from: just ref-add <git url, folder or .bundle> "why it is here" · a folder read where it stands: ... live
[group('references')]
[positional-arguments]
ref-add url note="" mode="":
    #!/usr/bin/env bash
    set -euo pipefail
    url="$1"; note="$2"; mode="${3:-}"
    case "$mode" in ""|live) ;; *) echo "The third word is live or nothing: just ref-add <folder> \"why\" live"; exit 1 ;; esac
    name=$(basename "${url%.git}" | tr '[:upper:]' '[:lower:]')
    esc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
    # A git bundle (spec 028): an old repository's only copy often is one, and
    # git clone reads it. Cloned into .references/ under its name without
    # .bundle, and listed local only, with where it came from.
    if [ -f "$url" ] && [ -z "$mode" ] && git bundle verify -q "$url" >/dev/null 2>&1; then
      abs="$(cd "$(dirname "$url")" && pwd -P)/$(basename "$url")"
      name=$(basename "$abs" .bundle | tr '[:upper:]' '[:lower:]')
      from="$abs"; home=$(cd "$HOME" 2>/dev/null && pwd -P || true)
      if [ -n "$home" ]; then case "$abs" in "$home"/*) from="~/${abs#"$home"/}" ;; esac; fi
      mkdir -p .references; toml=.references/references.toml
      if [ -e ".references/$name" ]; then echo "  exists  .references/$name"
      else
        git clone -q "$abs" ".references/$name" 2>/dev/null
        # A bundle of one branch (git bundle create x.bundle main, the usual
        # form) carries no HEAD, and the clone came out empty: its first
        # branch is checked out instead.
        if ! git -C ".references/$name" rev-parse -q --verify HEAD >/dev/null 2>&1; then
          b=$(git bundle list-heads "$abs" 2>/dev/null | awk '$2 ~ /^refs\/heads\// { sub(/^refs\/heads\//, "", $2); print $2; exit }')
          [ -z "$b" ] || git -C ".references/$name" checkout -q -b "$b" "origin/$b" 2>/dev/null || true
        fi
        if ! git -C ".references/$name" rev-parse -q --verify HEAD >/dev/null 2>&1; then
          echo "  empty   .references/$name: the bundle holds no branch to read"
        else echo "  cloned  .references/$name from the bundle $(basename "$abs") (read-only, not committed)"; fi
      fi
      if [ -f "$toml" ] && N="$name" awk -F'"' '/^name *=/ && $2 == ENVIRON["N"] {f=1} END {exit !f}' "$toml"; then echo "  listed  already in $toml"
      else
        [ -f "$toml" ] || printf '%s\n' '# Read-only references: other people'"'"'s repos, kept to learn from. Never edit them.' '# An entry with url = "" is a folder on this machine only: ref-fetch skips it.' > "$toml"
        printf '\n[[ref]]\nname   = "%s"\nurl    = ""\nfrom   = "%s"\nnote   = "%s"\nadded  = "%s"\nstatus = "frozen"\n' "$(esc "$name")" "$(esc "$from")" "$(esc "$note")" "$(date +%Y-%m-%d)" >> "$toml"
        echo "  listed  $toml (local only: keep the bundle, no other machine can fetch it)"
      fi
      echo "Read it, copy the idea out. Never write in .references/."; exit 0
    fi
    if [ -f "$url" ]; then echo "$url is a file, and not a git bundle git can read. A reference is a git address, a folder, or a .bundle."; exit 1; fi
    # A folder read where it stands, never cloned (spec 028): a sibling project
    # that moves on, read as it is today. Listed with its path (the home folder
    # as ~) and status live, which ref-fetch reads in place.
    if [ "$mode" = live ]; then
      if [ ! -d "$url" ]; then echo "No folder at $url. A live reference is a folder on this machine."; exit 1; fi
      abs=$(cd "$url" && pwd -P); here=$(pwd -P)
      case "$abs/" in "$here/"*) echo "$url is part of this project. A reference is another repo, read apart from this one."; exit 1 ;; esac
      name=$(basename "$abs" | tr '[:upper:]' '[:lower:]'); path="$abs"
      home=$(cd "$HOME" 2>/dev/null && pwd -P || true)
      if [ -n "$home" ]; then case "$abs" in "$home"/*) path="~/${abs#"$home"/}" ;; esac; fi
      mkdir -p .references; toml=.references/references.toml
      if [ -f "$toml" ] && P="$path" awk -F'"' '/^path *=/ && $2 == ENVIRON["P"] {f=1} END {exit !f}' "$toml"; then echo "  listed  already in $toml"; exit 0; fi
      if [ -e ".references/$name" ] || { [ -f "$toml" ] && N="$name" awk -F'"' '/^name *=/ && $2 == ENVIRON["N"] {f=1} END {exit !f}' "$toml"; }; then
        echo "Not listed: a reference named $name is there already. Rename the folder, or list the other one under another name."; exit 1
      fi
      [ -f "$toml" ] || printf '%s\n' '# Read-only references: other people'"'"'s repos, kept to learn from. Never edit them.' '# An entry with url = "" is a folder on this machine only: ref-fetch skips it.' > "$toml"
      printf '\n[[ref]]\nname   = "%s"\nurl    = ""\npath   = "%s"\nnote   = "%s"\nadded  = "%s"\nstatus = "live"\n' "$(esc "$name")" "$(esc "$path")" "$(esc "$note")" "$(date +%Y-%m-%d)" >> "$toml"
      echo "  listed  $toml: $path, read where it stands (live, never cloned; not on another machine)"
      echo "Read it, copy the idea out. Never write there."; exit 0
    fi
    # A folder on this machine, too: an old repo of the person's own that has no
    # address anywhere else (a Flutter project kept three earlier repositories that way,
    # moved into .references/ by hand on 2026-09-22, and nothing listed them).
    # With no address it is listed with url = "", which `ref-fetch` skips and
    # says so. It is never written: a folder already in .references/ is listed
    # where it stands, a git repository elsewhere is cloned in the way a URL is
    # (git reads it and writes nothing there), and anything else is refused,
    # because copying a loose folder could copy gigabytes of build output nobody
    # asked for, and moving it is the person's decision. Paths are read with
    # `cd` and `pwd -P`, which every POSIX shell has; `readlink -f` is not on
    # every Mac.
    how=url; abs=""; from=""; addr=""
    if [ -d "$url" ]; then
      here=$(pwd -P); abs=$(cd "$url" && pwd -P)
      refs=$(cd .references 2>/dev/null && pwd -P || true); refs=${refs:-$here/.references}
      case "$abs/" in
        "$refs/"?*) rel=${abs#"$refs"/}; name=${rel%%/*}; how=listed ;;
        "$here/"*) echo "$url is part of this project. A reference is another repo, or an old copy of yours kept apart; retired work of this one goes to .archive/ (just archive <path>)."; exit 1 ;;
        *) name=$(basename "$abs" | tr '[:upper:]' '[:lower:]'); how=cloned ;;
      esac
      if [ "$how" = cloned ] && [ ! -e "$abs/.git" ] && [ "$(git -C "$abs" rev-parse --is-bare-repository 2>/dev/null)" != true ]; then
        echo "$url is not a git repository, so there is nothing to clone, and ref-add copies no loose folder."
        echo "Move it into .references/ if it belongs there, then: just ref-add .references/$(basename "$abs") \"why\""; exit 1
      fi
      # A repository that has an address elsewhere keeps that address, so that
      # ref-fetch can bring it back on any machine; a path on this one is none.
      # Asked of a clone made here and of one already in .references/ alike: a
      # repository cloned by hand into .references/ used to be listed as local
      # only, and another machine skipped what it could have fetched (spec 015
      # review). The address loses any user and password written into it
      # (https://name:token@host/...), which the person never typed and which
      # would otherwise land in a tracked file and be pushed; an scp-style
      # git@host:path names a user and no secret, and stays.
      if [ -e "$abs/.git" ] || [ "$(git -C "$abs" rev-parse --is-bare-repository 2>/dev/null)" = true ]; then
        origin=$(git -C "$abs" config --get remote.origin.url 2>/dev/null || true)
        case "$origin" in file://*) ;; *://*|*@*:*) addr=$(printf '%s' "$origin" | sed -E 's#^([A-Za-z][A-Za-z0-9+.-]*://)[^/@]*@#\1#') ;; esac
      fi
      # Otherwise the list says where a clone came from, for a person reading it
      # here, with the home folder written as ~ so that no user name reaches a
      # tracked file. `from`, not `path`: `path` already means where a
      # reference lives and is read in place, in lists written before this.
      if [ "$how" = cloned ]; then
        from="$abs"; home=$(cd "$HOME" 2>/dev/null && pwd -P || true)
        if [ -n "$home" ]; then case "$abs" in "$home"/*) from="~/${abs#"$home"/}" ;; esac; fi
      fi
    else
      case "$url" in
        /*|./*|../*|'~'*) echo "No folder at $url. A reference is a git address or a folder on this machine."; exit 1 ;;
      esac
    fi
    # A live reference keeps its name: a clone under it would be listed nowhere.
    if [ -f .references/references.toml ] && N="$name" awk -F'"' '/^\[/ { n = ""; l = 0 } /^name *=/ { n = $2 } /^status *=/ && $2 == "live" { l = 1 } n == ENVIRON["N"] && l { f = 1 } END { exit !f }' .references/references.toml; then
      echo "Not added: $name is the name of a live reference already (a folder read where it stands). Clone it under another name by hand, or remove that entry."; exit 1
    fi
    mkdir -p .references
    if [ ! -f .references/README.md ] && [ -f .ai-backbone/templates/references-README.md ]; then
      cp .ai-backbone/templates/references-README.md .references/README.md; echo "  added   .references/README.md"
    fi
    toml=.references/references.toml
    if [ ! -f "$toml" ]; then
      {
        echo '# Read-only references: other people'"'"'s repos, kept to learn from. Never edit them.'
        echo '# The clones are not committed. `just ref-fetch` brings them back on a new machine.'
        echo '# An entry with url = "" is a folder on this machine only: ref-fetch skips it.'
      } > "$toml"
    fi
    if [ "$how" = listed ]; then
      echo "  here    .references/$name (a folder on this machine, not committed)"
    elif [ -e ".references/$name" ]; then
      echo "  exists  .references/$name"
    elif [ "$how" = cloned ]; then
      git clone -q "$abs" ".references/$name"
      echo "  cloned  .references/$name from $abs (what was committed there; read-only, not committed)"
    else
      git clone --depth 1 -q "$url" ".references/$name"
      echo "  cloned  .references/$name (shallow, read-only, not committed)"
    fi
    if [ "$how" = url ] || [ -n "$addr" ]; then
      url=${addr:-$url}
      if grep -q "url *= *\"$url\"" "$toml" 2>/dev/null; then
        echo "  listed  already in $toml"
      else
        printf '\n[[ref]]\nname   = "%s"\nurl    = "%s"\nnote   = "%s"\nadded  = "%s"\nstatus = "frozen"\n' "$name" "$url" "$note" "$(date +%Y-%m-%d)" >> "$toml"
        echo "  listed  $toml${addr:+ (with its address, $addr)}"
      fi
    elif N="$name" awk -F'"' '/^name *=/ && $2 == ENVIRON["N"] {f=1} END {exit !f}' "$toml"; then
      echo "  listed  already in $toml"
    else
      esc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
      { printf '\n[[ref]]\nname   = "%s"\nurl    = ""\n' "$(esc "$name")"
        if [ -n "$from" ]; then printf 'from   = "%s"\n' "$(esc "$from")"; fi
        printf 'note   = "%s"\nadded  = "%s"\nstatus = "frozen"\n' "$(esc "$note")" "$(date +%Y-%m-%d)"
      } >> "$toml"
      echo "  listed  $toml (local only: no other machine can fetch it)"
    fi
    echo "Read it, copy the idea out. Never write in .references/."

# Bring back every reference listed in .references/references.toml that is missing on this machine
[group('references')]
ref-fetch:
    #!/usr/bin/env bash
    set -euo pipefail
    toml=.references/references.toml
    if [ ! -f "$toml" ]; then echo "No references listed ($toml)."; exit 0; fi
    n=0
    # One line per [[ref]]: name, url, path, from and restore, split on the
    # unit separator (\037). A tab is whitespace to `read`, so two tabs in a row
    # were one and an empty url slid the next field into its place.
    while IFS=$'\037' read -r name url path from restore; do
      [ -n "$name" ] || continue
      # A folder on this machine only: listed by hand with `path` (where it
      # lives, read in place, as lists have always said), or by ref-add
      # <folder> with url = "". There is no address to fetch it from, so it is
      # checked where it should be and said in one line, never skipped quietly
      # and never called missing when it is there.
      if [ -z "$url" ]; then
        where=".references/$name"
        if [ -n "$path" ]; then
          case "$path" in '~/'*) where="$HOME/${path#'~/'}" ;; *) where="$path" ;; esac
        fi
        if [ -d "$where" ]; then echo "  ok      ${path:-.references/$name} (local only, read where it stands)"
        else
          echo "  skipped $where: local only and not on this machine, and there is no address to fetch it from${from:+ (it came from $from)}"
          if [ -n "$restore" ]; then echo "          to bring it back: $restore"; fi
        fi
        continue
      fi
      if [ -d ".references/$name" ]; then
        echo "  ok      .references/$name"
      elif git clone --depth 1 -q "$url" ".references/$name"; then
        echo "  cloned  .references/$name"; n=$((n+1))
      else
        echo "  failed  .references/$name: git could not clone $url"
      fi
    done < <(awk -F'"' '
      function flush() { if (n != "") printf "%s\037%s\037%s\037%s\037%s\n", n, u, p, f, r; n = ""; u = ""; p = ""; f = ""; r = "" }
      /^\[/          { flush() }
      /^name *=/     { n = $2 }
      /^url *=/      { u = $2 }
      /^path *=/     { p = $2 }
      /^from *=/     { f = $2 }
      /^restore *=/  { r = $2 }
      END            { flush() }' "$toml")
    echo "$n fetched."

# Leave a note for a sibling project, shown at its next session: just project-note <project> "one line"
[group('template')]
[positional-arguments]
project-note project text:
    #!/usr/bin/env bash
    # A note from one project to another on this machine (spec 022): a dated
    # line with the sender's name, appended to the other project's
    # brain/notes-from-projects.md (for a repository of a group or forks shell,
    # the shell's brain/<name>/notes-from-projects.md, spec 048), which its
    # `just session-start` shows until somebody ticks it. Private: brain/ is
    # never committed, and nothing here commits, pushes or reaches the network. Nothing is written outside the
    # two brain/ folders, the other's and, as a record, this one's.
    set -uo pipefail
    want="$1"; text="$2"
    # One line, as backbone-note keeps its lines: a newline would start a
    # second note nobody wrote.
    text=$(printf '%s' "$text" | tr '\r\n\t' '   ' | sed 's/^ *//;s/ *$//')
    if [ -z "$want" ] || [ -z "$text" ]; then echo 'Say which project and what: just project-note <project> "one line"'; exit 1; fi
    name_of() { local n; n=$(grep -m1 -E '^\| *project *\|' "$1/AGENTS.md" 2>/dev/null | awk -F'|' '{print $3}' | sed 's/^ *//;s/ *$//'); printf '%s' "${n:-$(basename "$1")}"; }
    # tr leaves İ Ş Ç as they are; perl lowers them, İ to i and a dot, dropped.
    lower() { perl -CSA -e '$_ = lc $ARGV[0]; s/\x{307}//g; print' "$1"; }
    # The sender: this project, or, typed in a repository of a group or forks
    # shell, that repository (spec 048), never the shell that holds it.
    here=$(just _note-sender "{{invocation_directory()}}"); me=$(name_of "$here")
    is_shell() { grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"(group|forks)"' "$1/.ai-backbone/project.toml"; }
    # Where a project keeps its private notes: its own brain/, or, for a
    # repository of a group or forks shell, the shell's brain/<name>/ (spec
    # 048; the repository has no brain/). Sets vroot, the folder git is asked
    # in, and vrel, the vault's path inside it.
    vault() {
      local s; s=$(dirname "$(dirname "$1")")
      if [ "$(basename "$(dirname "$1")")" = repos ] && is_shell "$s"; then vroot="$s"; vrel="brain/$(basename "$1")"
      else vroot="$1"; vrel=brain; fi
    }
    # Whether git ignores $vrel/$1. Git gets C:/... on Windows: with
    # MSYS_NO_PATHCONV=1 (Claude Code sets it) it cannot open /c/... . The
    # folders themselves stay in bash's spelling: they are compared below.
    ignored() {
      local r; r=$(cd -P "$vroot" && { pwd -W 2>/dev/null || pwd -P; }) || return 1
      git -C "$r" check-ignore -q "$vrel/$1" 2>/dev/null
    }
    # Where the projects are: as _project-dirs finds them from the backbone,
    # or, with no backbone nearby, from this folder.
    # In bash's own spelling: it is compared with what _project-dirs prints.
    bb=$(just _backbone 2>/dev/null || true)
    if [ -n "$bb" ]; then bb=$(cd "$bb" && pwd -P); anchor="$bb"; else anchor=$(pwd -P); fi
    base=$(dirname "$anchor")
    up=$(dirname "$base"); [ "$up" != "$base" ] || up=""
    ws=""; [ -n "$up" ] && is_shell "$up" && ws=$(dirname "$up")
    # The folder under a base names a project for sure: work/alpha, alpha
    # beside the umbrella folder, or a shell's <shell>/repos/<name>.
    rel_of() {
      case "$1" in "$base"/*) printf '%s' "${1#"$base"/}"; return ;; esac
      case "$1" in "$up"/*) [ -n "$up" ] && { printf '%s' "${1#"$up"/}"; return; } ;; esac
      case "$1" in "$ws"/*) [ -n "$ws" ] && { printf '%s' "${1#"$ws"/}"; return; } ;; esac
      printf '%s' "$1"
    }
    found=(); exact=(); names=""
    while IFS=$'\t' read -r kind d; do
      [ -n "$d" ] || continue
      n=$(name_of "$d"); names="$names${names:+, }$n"
      # A folder under a base names one project for sure; a bare name or the
      # project's own name may name two.
      if [ "$(rel_of "$d")" = "${want%/}" ]; then exact+=("$d"); fi
      if [ "$(lower "$(basename "$d")")" = "$(lower "$want")" ] || [ "$(lower "$n")" = "$(lower "$want")" ]; then found+=("$d"); fi
    done < <(just _project-dirs "$anchor")
    if [ "${#exact[@]}" -eq 1 ]; then found=("${exact[0]}"); fi
    # The backbone folder itself, by its name (spec 026): a project that finished
    # a task for it had no private way to say so. It goes into the backbone
    # folder's own brain/, never into its public backlog.
    if [ "${#found[@]}" -eq 0 ] && [ -n "$bb" ] && { [ "$(lower "$want")" = ai-backbone ] || [ "$(lower "$want")" = "$(lower "$(basename "$bb")")" ]; }; then
      found=("$bb")
    fi
    if [ "${#found[@]}" -eq 0 ]; then
      echo "No project named $want next to this one (looked in $base${up:+, and one folder higher in $up}${ws:+, and beside the shell in $ws}). Projects there: ${names:-none}${bb:+; the backbone: ai-backbone}."; exit 1
    fi
    if [ "${#found[@]}" -gt 1 ]; then
      echo "More than one project answers to $want. Name one by its folder:"
      for d in "${found[@]}"; do echo "  just project-note $(rel_of "$d") \"...\""; done; exit 1
    fi
    to="${found[0]}"
    if [ "$to" = "$here" ]; then
      echo "$want is this project. A note to yourself goes into brain/ here, or into your journal."; exit 1
    fi
    # Only where git ignores it: a note in a folder the project (or, for a
    # repository of a shell, the shell) commits would reach GitHub.
    vault "$to"
    if ! ignored notes-from-projects.md; then
      who=$(name_of "$to"); [ "$vroot" = "$to" ] || who="The shell of $who ($vroot)"
      echo "$who does not keep $vrel/ out of git, so a note there could be committed. Nothing was written."; exit 1
    fi
    mkdir -p "$vroot/$vrel"
    inbox="$vroot/$vrel/notes-from-projects.md"
    if [ ! -f "$inbox" ]; then
      # In the receiving project's brain_lang: brain/ is written in it. A
      # shell's repository says it in its rules (docs/rules/<name>.md), its
      # own AGENTS.md, or the shell's.
      blang=""
      for f in "$vroot/docs/rules/$(basename "$to").md" "$to/AGENTS.md" "$vroot/AGENTS.md"; do
        [ "$vroot" = "$to" ] && [ "$f" != "$to/AGENTS.md" ] && continue
        blang=$(grep -m1 -E '^\| *brain_lang *\|' "$f" 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `')
        [ -n "$blang" ] && break
      done
      if [ "$blang" = tr ]; then
        printf '%s\n' '# Diğer projelerden notlar' '' \
          'Yanındaki bir projede `just project-note` ile bırakıldı. `just session-start` açık' \
          'olanları gösterir. Biri bittiğinde, ya da bu projeyi ilgilendirmiyorsa, `- [ ]`' \
          'yerine `- [x]` yaz. Özeldir: brain/ hiçbir zaman kayda girmez.' '' > "$inbox"
      else
        printf '%s\n' '# Notes from other projects' '' \
          'Left here by `just project-note` in a project next to this one. `just session-start`' \
          'shows the open ones. When one is done, or not for this project, change its' \
          '`- [ ]` to `- [x]`. Private: brain/ is never committed.' '' > "$inbox"
      fi
    fi
    today=$(date +%Y-%m-%d)
    printf -- '- [ ] %s, from %s: %s\n' "$today" "$me" "$text" >> "$inbox"
    vault "$here"
    if [ -d "$vroot/$vrel" ] && ignored notes-to-projects.md; then
      printf -- '- %s, to %s: %s\n' "$today" "$(name_of "$to")" "$text" >> "$vroot/$vrel/notes-to-projects.md"
    fi
    echo "Left for $(name_of "$to"): its next just session-start shows it ($inbox)."

# Leave a note for the backbone (a bug, a gap, an idea): just backbone-note "one line"
[group('template')]
[positional-arguments]
backbone-note text:
    #!/usr/bin/env bash
    set -euo pipefail
    # One note is one line. A newline in the text would write a second backlog
    # line, with whatever date and project it liked, for an agent to work from.
    text=$(printf '%s' "$1" | tr '\n\r\t' '   ' | tr -d '\000-\037\177' | sed 's/  */ /g; s/^ //; s/ $//')
    if [ -z "$text" ]; then echo 'Say what you noticed: just backbone-note "just save prints the wrong thing when ..."'; exit 1; fi
    # The backlog is public: the backbone is on GitHub for anyone to read (spec
    # 023). A note says what the backbone should do; what a project is doing is
    # that project's. The three things a line of perl can see are refused here,
    # before anything is written (_note-check says which); a secret is caught
    # by the gitleaks hook on the commit, which _notes-send insists on. Nothing
    # else can be told from the letters: the public line below and the
    # backbone-dev skill say the rule.
    inside=""
    if [ -n "$(just _is-backbone)" ]; then src="$PWD"; inside=1; elif ! src=$(just _backbone 2>/dev/null); then
      echo "The backbone is not on this machine (set AI_BACKBONE). Nothing written; keep the note in brain/ for now."; exit 1
    fi
    # Inside the backbone the sender is the backbone, which has no name to keep
    # out; the projects next to it still do (spec 024).
    # In a group or forks shell the sender is the repository the command was
    # typed in, never the shell's umbrella folder (spec 048).
    sender=""; [ -n "$inside" ] || sender=$(just _note-sender "{{invocation_directory()}}")
    bad=$(just _note-check "$text" "$src" "$sender")
    if [ -n "$bad" ]; then
      echo "Nothing written: docs/backlog.md is on GitHub for anyone to read, and this note carries $bad."
      echo "  Say what the backbone should do without it: which recipe or file, and what. A note for a project on this machine: just project-note <project> \"one line\" (it never leaves the machine)."
      exit 1
    fi
    # Asked of git, not of the folder: in a linked worktree .git is a file.
    isrepo=""; git -C "$src" rev-parse --git-dir >/dev/null 2>&1 && isrepo=1
    echo "  public  docs/backlog.md is on GitHub for anyone to read, and the line carries no project's name, only an id: a note says what the backbone should do, never a project's plan, a path in its brain/, a server or a person."
    # The id stands where the project's name stood until 3.31.0 (spec 024):
    # the backbone knows no project. The pairing lives in the sender's own
    # brain/, never in a tracked file, and its session-start reads the state
    # of its notes by id.
    id=$(printf '%s %s %s %s' "$text" "$(date +%s)" "$$" "$PWD" | git hash-object --stdin | cut -c1-6)
    line="- [ ] $(date +%Y-%m-%d), n-$id: $text"
    # Written once the note is accepted (in the outbox, or saved here), never
    # before: a refused note is nowhere, and its pairing would say otherwise.
    pair() {
      if [ -z "$inside" ] && [ -d brain ] && git check-ignore -q brain/notes-to-backbone.md 2>/dev/null; then
        rec=brain/notes-to-backbone.md
        if [ ! -f "$rec" ]; then
          blang=$(grep -m1 -E '^\| *brain_lang *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `' || true)
          if [ "$blang" = tr ]; then printf '%s\n' '# Omurgaya bırakılan notlar' '' 'Her notun omurgadaki kimliği. `just session-start` hangilerinin hâlâ açık olduğunu buradan bilir. Özeldir.' '' > "$rec"
          else printf '%s\n' '# Notes left for the backbone' '' 'The id each note carries there. `just session-start` reads which are still open from this. Private.' '' > "$rec"; fi
        fi
        printf -- '- n-%s %s: %s\n' "$id" "$(date +%Y-%m-%d)" "$text" >> "$rec"
      fi
    }
    # One at a time in that clone, with `_backbone-level` (its comment says what
    # two at once did). A lock older than ten minutes belongs to a run that died.
    if [ -n "$isrepo" ]; then
      gd=$(git -C "$src" rev-parse --git-dir 2>/dev/null); case "$gd" in /*|[A-Za-z]:*) ;; *) gd="$src/$gd" ;; esac
      lock="$gd/backbone-level.lock"; n=0
      until mkdir "$lock" 2>/dev/null; do
        find "$lock" -maxdepth 0 -mmin +10 -exec rmdir {} \; 2>/dev/null || true
        n=$((n+1)); if [ "$n" -ge 60 ]; then echo "Nothing written: another session has been working in the backbone ($src) for a minute. Say it again in a moment."; exit 1; fi
        sleep 1
      done
      trap 'rmdir "$lock" 2>/dev/null || true' EXIT
      export AI_BACKBONE_LOCK_HELD=1
    fi
    # Where it goes (spec 023). A backbone with no GitHub behind it (a stand-in,
    # a folder made by hand) keeps the line in its own docs/backlog.md; so does
    # a scheduled run's checkout of cloud, on that branch or on none: its line
    # rides the run's own push (spec 017). Everything else — a project writing
    # into the backbone next to it, an attended session in the backbone on main
    # — sends it to GitHub's cloud from a side worktree, through _notes-send:
    # the folder's own checkout is never touched, so its branch, its unsaved
    # work or a rebase left half done keep no note from going out, and main is
    # never moved from a machine. Until 3.30.0 a note was a commit on the
    # folder's main, pushed there by name: main moved outside the gate, which
    # stopped a run for it, and the merge that followed put an unticked twin
    # beside eight ticked lines (2026-09-28, under merge=union: a tick of the
    # last lines and a note appended after them are one hunk, and union keeps
    # both sides; measured again on 2026-09-29 by redoing the merge).
    local=""; localmode=""
    if [ -z "$isrepo" ] || ! git -C "$src" remote get-url origin >/dev/null 2>&1; then local=1
    elif [ -n "$inside" ]; then
      case "$(git -C "$src" symbolic-ref -q --short HEAD 2>/dev/null || echo "no branch")" in cloud|"no branch") local=1 ;; esac
    fi
    # [backbone] publish = false: this backbone never reaches GitHub, so its
    # note is one of its own files, written and committed here (owner's
    # decision, 2026-11-23).
    if [ "$(just _backbone-publish "$src")" = no ]; then local=1; localmode=1; fi
    box=""
    if [ -n "$isrepo" ]; then box=$(git -C "$src" rev-parse --git-path ai-backbone-notes-outbox); case "$box" in /*|[A-Za-z]:*) ;; *) box="$src/$box" ;; esac; fi
    if [ -z "$local" ]; then
      # A half line a killed run left is closed first: two notes glued into one
      # was measured.
      [ ! -s "$box" ] || [ -z "$(tail -c1 "$box")" ] || echo >> "$box"
      printf '%s\n' "$line" >> "$box"
      pair
      echo "  noted   $line"
      just _notes-send "$src" 2>&1 | sed 's/^/  /'
      exit 0
    fi
    # Never into a checkout that would lose the line: a note written in the
    # middle of a rebase, or on no branch, was committed onto a HEAD that the
    # abort then threw away. One checkout with no branch is not that: a
    # scheduled run's own, which is what GitHub has (3.21.0 refused it too, so
    # the agent that works here every day could leave no note at all).
    if [ -n "$isrepo" ]; then
      nobranch=""; git -C "$src" symbolic-ref -q HEAD >/dev/null 2>&1 || nobranch=1
      if [ -d "$gd/rebase-merge" ] || [ -d "$gd/rebase-apply" ] || [ -f "$gd/MERGE_HEAD" ] || { [ -n "$nobranch" ] && [ -z "$inside" ]; }; then
        echo "Nothing written: the backbone in $src is in the middle of a rebase or a merge, or on no branch, and a note written now would be lost. An agent clears that first, then says the note again."; exit 1
      fi
    fi
    f="$src/docs/backlog.md"
    if [ ! -f "$f" ]; then
      mkdir -p "$src/docs"
      printf '# Backlog\n\nWhat the backbone should do next, one line each, from `just backbone-note` in\nany project and from the scheduled runs. Open lines only: a built line is\nremoved, and the CHANGELOG entry is its record. A line carries a date and an\nid (n-XXXXXX), never a project'"'"'s name: the backbone knows no project (spec 024).\n' > "$f"
    fi
    kept=0
    if [ -n "$box" ] && [ -s "$box" ]; then
      # Notes kept here from earlier, when GitHub could not be reached, go on
      # the lines above it and ride the same push.
      [ -n "$(tail -c1 "$f")" ] && echo >> "$f"
      cat "$box" >> "$f"; kept=$(grep -c '' "$box" | tr -d ' '); rm -f "$box"
    fi
    [ -n "$(tail -c1 "$f")" ] && echo >> "$f"
    printf '%s\n' "$line" >> "$f"
    pair
    echo "  noted   $f"
    if [ -n "$localmode" ]; then echo "  kept local  [backbone] publish = false: docs/backlog.md stays on this machine"; fi
    if [ "$kept" -gt 0 ]; then echo "  and $kept note(s) kept here from earlier, on the lines above it"; fi
    # Saved here, and only the backlog file: every line below says what really
    # happened ("sent" once meant a refused commit).
    if [ -n "$isrepo" ]; then
      ( cd "$src"
        if [ -n "$(git status --short --untracked-files=all | grep -v ' docs/backlog.md$')" ]; then
          echo "  not saved: the backbone has unsaved work of its own. It goes with the backbone's next save."; exit 0
        fi
        # A hook may tidy the file on the first try; the second try takes the tidy file.
        saved=""
        for try in 1 2; do
          git add docs/backlog.md
          if git commit -q -m "docs: backlog note" >/dev/null 2>&1; then saved=1; break; fi
        done
        if [ -z "$saved" ]; then
          echo "  not saved: the backbone's own checks refused the note. It is written in its docs/backlog.md, uncommitted; an agent in the backbone looks at why."; exit 0
        fi
        echo "  saved   in the backbone"
        [ -n "$localmode" ] && exit 0
        git remote get-url origin >/dev/null 2>&1 || exit 0
        echo "  not sent yet: it rides the next push to cloud (step 12 of the brief, or just publish), and the gate carries it to main." )
    fi

# ─────────────────────────── helpers ─────────────────────────
# Underscore recipes are called by the ones above and hidden from `just --list`.

# A line a person reads, in chat_lang from AGENTS.md section 0. English unless a translation exists.
[positional-arguments]
_msg key:
    #!/usr/bin/env bash
    lang=$(grep -E '^\| *chat_lang *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `'); lang="${lang:-en}"
    if [ "$lang" = tr ]; then
      case "$1" in
        help-save)      echo '  just save "ne değişti"      işini bu bilgisayara kaydet'; exit 0 ;;
        help-undo)      echo '  just undo                   son kayıttan sonraki değişiklikleri at'; exit 0 ;;
        help-publish)   echo "  just publish                kayıtlı işi GitHub'a gönder"; exit 0 ;;
        help-doctor)    echo '  just doctor                 bu bilgisayarda ne eksik'; exit 0 ;;
        help-rest)      echo 'Gerisini ajanın senin için çalıştırır. `just --list` hepsini gösterir.'; exit 0 ;;
        nothing-new)    echo 'Kaydedecek yeni bir şey yok. brain/ içindeki notlar özeldir, kayda girmez.'; exit 0 ;;
        checking)       echo 'Kontrol ediliyor...'; exit 0 ;;
        saved)          echo 'Kaydedildi.'; exit 0 ;;
        not-saved)      echo 'Kaydedilmedi. Yukarıdaki kontrolün dediğini düzelt, sonra yeniden: just save'; exit 0 ;;
        too-big)        echo 'Kaydedilmedi. Bir kayıt için çok büyük (en çok %s KB olabilir):'; exit 0 ;;
        too-big-next)   echo 'Hiçbir şey kaybolmadı. Bu, ajanının işi: bu mesajı ona göster.'
                        echo "Ajan: dosya projeye ait mi? Değilse (derleme çıktısı, indirilen bir dosya, bir video) .gitignore'a ekle; özel bir dosyaysa brain/ içine taşı. Aitse küçült. Küçülmüyorsa .pre-commit-config.yaml içindeki --maxkb değerini yükselt (o dosya bu projenin kendi dosyasıdır) ve nedenini o satıra yaz. Kontrolleri asla atlama. Sonra: just save"; exit 0 ;;
        nothing-to-undo) echo 'Geri alınacak bir şey yok, her şey kayıtlı.'; exit 0 ;;
        undo-confirm)   echo 'Son kayıttan sonraki HER değişiklik silinecek. Devam? [e/H] '; exit 0 ;;
        clean-build-confirm) echo 'Silinsin mi? Bir sonraki derlemede her şey baştan derlenir. [e/H] '; exit 0 ;;
        undone)         echo 'Son kayda dönüldü.'; exit 0 ;;
        undo-kept)      echo 'Hiçbir şey değişmedi.'; exit 0 ;;
        no-remote)      echo 'Henüz bir GitHub adresi yok.'; exit 0 ;;
        create-repo)    echo 'GitHub hesabında özel bir depo açılsın mı? [e/H] '; exit 0 ;;
        nothing-sent)   echo 'Hiçbir şey gönderilmedi.'; exit 0 ;;
        published)      echo "GitHub'a gönderildi."; exit 0 ;;
        published-host) echo '%s adresine gönderildi.'; exit 0 ;;
        published-folder) echo 'Şu klasöre gönderildi: %s'; exit 0 ;;
      esac
    fi
    case "$1" in
      help-save)      echo '  just save "what changed"    save your work on this machine' ;;
      help-undo)      echo '  just undo                   throw away changes since the last save' ;;
      help-publish)   echo '  just publish                send saved work to GitHub' ;;
      help-doctor)    echo '  just doctor                 what is missing on this machine' ;;
      help-rest)      echo 'Everything else your agent runs for you. `just --list` shows it all.' ;;
      nothing-new)    echo 'Nothing new to save. Notes in brain/ are private and never part of a save.' ;;
      checking)       echo 'Checking...' ;;
      saved)          echo 'Saved.' ;;
      not-saved)      echo 'Not saved. Fix what the check above says, then run just save again.' ;;
      too-big)        echo 'Not saved. Too big for a save (%s KB at most):' ;;
      too-big-next)   echo "Nothing is lost. This is your agent's job: show it this message."
                      echo "Agent: does the file belong in the project? If not (a build, a download, a video), add it to .gitignore; move a private file into brain/. If it does, make it smaller. If it cannot be smaller, raise --maxkb in .pre-commit-config.yaml (this project's own file) and say why on that line. Never skip the checks. Then: just save" ;;
      nothing-to-undo) echo 'Nothing to undo. Everything is saved.' ;;
      undo-confirm)   echo 'This throws away EVERY change since the last save. Continue? [y/N] ' ;;
      clean-build-confirm) echo 'Delete it? Everything is built again from nothing the next time. [y/N] ' ;;
      undone)         echo 'Back to the last save.' ;;
      undo-kept)      echo 'Nothing changed.' ;;
      no-remote)      echo 'No GitHub address yet.' ;;
      create-repo)    echo 'Create a private repo under your GitHub account? [y/N] ' ;;
      nothing-sent)   echo 'Nothing sent.' ;;
      published)      echo 'Sent to GitHub.' ;;
      published-host) echo 'Sent to %s.' ;;
      published-folder) echo 'Sent to the folder %s' ;;
      *)              echo "$1" ;;
    esac

# Where a publish went, read from the address each repository named pushes to:
# GitHub, another host, or a folder on this machine. The same place is said
# once. Only the host of an address is printed: the rest can hold a token.
[positional-arguments]
_sent *dirs:
    #!/usr/bin/env bash
    set -euo pipefail
    for d in "$@"; do
      url=$(git -C "$d" remote get-url --push origin 2>/dev/null) || continue
      host=""
      case "$url" in
        file://*)        url=${url#file://} ;;
        *://*)           host=${url#*://}; host=${host%%/*}; host=${host##*@}; host=${host%:[0-9]*} ;;
        [A-Za-z]:[/\\]*) ;;                       # C:/..., a Windows folder
        *:*)             host=${url%%:*}           # git@host:owner/repo
                         case "$host" in */*) host="" ;; *) host=${host##*@} ;; esac ;;
      esac
      case "$host" in
        "")                          printf "$(just _msg published-folder)\n" "$url" ;;
        github.com|ssh.github.com)   just _msg published ;;
        *)                           printf "$(just _msg published-host)\n" "$host" ;;
      esac
    done | awk '!seen[$0]++'

# Print every visible root entry that the layout does not allow (docs/01-getting-started.md, "What goes where"). Empty when tidy.
#
# Three kinds of entry are not strays, and each was once reported as one:
#   - the files a repository open to the world keeps in its root, because that is
#     where GitHub and every arriving contributor look for them;
#   - whatever git is already ignoring, which is not in the repository at all and
#     so cannot be in the wrong place in it;
#   - whatever the project's own `stack.just` names in a `_root-allow` recipe. A
#     Rust project's root holds Cargo.toml, a Node one's holds package.json, and
#     the backbone cannot know which language it is looking at. One line:
#         _root-allow:
#             @echo "Cargo.toml Cargo.lock rust-toolchain.toml"
#
# A check that names things that do belong is a check people stop reading, and
# then it cannot tell them about the thing that does not.
_root-strays:
    #!/usr/bin/env bash
    allowed=" README.md AGENTS.md CLAUDE.md GEMINI.md Justfile LICENSE stack.just docs src brain graphify-out "
    # CHANGELOG.md too, in every project and not only here: the session skill asks
    # a project to keep one in its root from its first version on, and doctor
    # called a project's own a stray (measured in a new project, 2026-09-19).
    allowed="$allowed CONTRIBUTING.md CODE_OF_CONDUCT.md SECURITY.md CHANGELOG.md "
    allowed="$allowed $(just _root-allow 2>/dev/null) "
    out=""
    for e in *; do
      [ -e "$e" ] || continue
      case "$allowed" in *" $e "*) continue ;; esac
      git check-ignore -q "$e" 2>/dev/null && continue
      out="$out $e"
    done
    printf '%s' "$out"

# The tools this backbone installs, against their rows in docs/upstream.toml:
# "tool<TAB>installed<TAB>line<TAB>pin<TAB>row name", one line per tool whose
# first row names no `pinned_in` (a binary's version lives in no file, so the
# row is the only pin). Each tool by every source a row may read it from: GitHub,
# or PyPI where uv installs it (spec 021). `installed` is empty when the tool is
# not on this machine ("-"). Read by tools-update, which moves a pin up to what is
# installed, and by doctor, which says when what is installed is behind the pin.
_tool-pins:
    #!/usr/bin/env bash
    [ -f docs/upstream.toml ] || exit 0
    for pair in "just=github:casey/just pypi:rust-just" "prek=github:j178/prek pypi:prek" \
                "graphify=github:graphify-labs/graphify pypi:graphifyy" "gh=github:cli/cli" \
                "uv=github:astral-sh/uv pypi:uv" "cargo-audit=crates:cargo-audit"; do
      tool="${pair%%=*}"
      row=$(awk -v want=" ${pair#*=} " '
        function val(s) { sub(/^[^"]*"/, "", s); sub(/".*$/, "", s); return s }
        function flush() { if (!said && src != "" && index(want, " " src " ") && at && !infile) { print at "\t" pin "\t" (name == "" ? src : name); said = 1 } }
        /^\[\[watch\]\]/           { flush(); src = ""; name = ""; pin = ""; at = 0; infile = 0; next }
        /^[ \t]*source[ \t]*=/     { src = tolower(val($0)) }
        /^[ \t]*name[ \t]*=/       { name = val($0) }
        /^[ \t]*pinned_in[ \t]*=/  { infile = 1 }
        /^[ \t]*pin[ \t]*=[ \t]*"/ { pin = val($0); at = FNR }
        END { flush() }' docs/upstream.toml)
      [ -n "$row" ] || continue
      have=$("$tool" --version 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | head -1 || true)
      # "-" for a tool that is not here: read splits on tabs and would skip an empty field.
      printf '%s\t%s\t%s\n' "$tool" "${have:--}" "$row"
    done

# A Cargo.toml whose version `just release` cannot move (spec 028): the layer
# moves the manifest through its `_set-version`, which the Rust example has
# carried since spec 016, and a stack.just copied before it has none. Prints
# the file, or nothing. Only Cargo.toml: no other example has the recipe yet,
# so a line about another manifest would name nothing to copy.
_manifest-unmoved:
    #!/usr/bin/env bash
    just --show _set-version >/dev/null 2>&1 && exit 0
    for m in Cargo.toml server/Cargo.toml; do
      if [ -f "$m" ] && grep -qE '^[[:space:]]*version[[:space:]]*=[[:space:]]*"' "$m"; then echo "$m"; exit 0; fi
    done

# Each skill whose folder and the `name:` in its SKILL.md differ, one per line:
# "<folder> <name>". Claude Code found a skill asked for by its `name:` only when
# the two agreed (fixed in claude-code 2.1.290, whose listing now prints both),
# and they drift where a skill is renamed in one place, or written in the chat
# language in one of them (spec 026). Quiet when they all agree.
_skill-names:
    #!/usr/bin/env bash
    for f in .agents/skills/*/SKILL.md; do
      [ -f "$f" ] || continue
      d=$(basename "$(dirname "$f")")
      n=$(awk 'NR == 1 && !/^---/ { exit } NR > 1 && /^---/ { exit } /^name:/ { sub(/^name:[ \t]*/, ""); gsub(/["\r]/, ""); sub(/[ \t]+$/, ""); print; exit }' "$f")
      [ "$n" = "$d" ] || printf '%s %s\n' "$d" "${n:-(none)}"
    done

# What the backbone has a ready file for, read from the file names in its
# examples folder and from nowhere else: `_examples <backbone> stack` prints
# "flutter rust swift", `_examples <backbone> ci` prints "flutter generic rust".
# Nothing when the folder is not there.
[positional-arguments]
_examples src kind:
    #!/usr/bin/env bash
    ls "$1/.ai-backbone/examples" 2>/dev/null | sed -n "s/^$2-\([a-z0-9]*\)\.[a-z]*$/\1/p" | tr '\n' ' ' | sed 's/ $//'

# ── build output (spec 015) ──
# One machine often builds several projects at once: two or three IDE windows,
# an agent in a terminal. Measured on 2026-09-23, on a 24 GB machine: two Rust
# projects shared one build folder and each waited on the other's lock without a
# word, that folder had grown to 335 GB with nothing ever saying so, and two
# heavy jobs at once had run the machine out of memory four days earlier. The
# backbone cannot know a language's build, so the language layer says it, the
# way it says `_root-allow`: a private `_build-info` recipe in stack.just, one
# line per answer, a key and its value.
#     _build-info:
#         @echo "dir   target"              # the build folder, from the project root or absolute
#         @echo "names cargo rustc"         # the programs a build runs, as the process list names them
#         @echo "jobs  CARGO_BUILD_JOBS"    # the variable that caps a build's parallel jobs
#         @echo "clean clean-build"         # the recipe that clears the folder
#         @echo "set   CARGO_TARGET_DIR"    # the setting that put the folder elsewhere, when one did
# A layer without it is never measured and never waits. Nothing here moves a
# build folder or clears one: where the output goes is read by the IDE as well
# as by these recipes, and a folder chosen by `just` alone would build every
# crate twice; clearing it whole is the person's decision, every time. What
# does go without asking is the pieces of a cargo folder past its cap that no
# build has used for longest, which the next build makes again if it ever
# needs them (_build-trim, spec 027; the order, spec 029).

# Cargo build slots (n-1891bb): at most DELEGATE_BUILD_CAP cargo builds at once on
# this machine, a worker's own calls and the fleet's gates included. A slot is a
# kernel lock on slot-<n> held by a small parent of the real cargo, so it frees
# itself when the build ends or is killed, and nothing is left to clean up. Prints
# the folder to put first on PATH; its cargo is the script below. `_build-slot
# hold <pid>` takes a slot until <pid> ends, or fails when none is free. A recipe,
# not a file of its own: a new project's tracked-file ceiling.
#
# A hung build would keep its slot for ever (n-23b997), so one that waits looks at
# the processes under each slot, in `ps`. The same processes with the same CPU time
# for DELEGATE_BUILD_IDLE_MINUTES (15; 0 turns it off): it says the pid and the
# folder, once, and stops nothing. The holder's own title in `ps` names its slot
# file by device and inode, since a sandboxed holder may not write to the slot. A
# waiter in Linux's sandbox sees only its own processes, and says nothing.
[positional-arguments]
_build-slot mode="path" pid="":
    #!/usr/bin/env bash
    set -euo pipefail
    s="${AI_BACKBONE_BUILD_SLOTS:-$HOME/.cache/ai-backbone/build-slots}"
    mkdir -p "$s/bin"
    cap=${DELEGATE_BUILD_CAP:-3}
    case "$cap" in ''|*[!0-9]*|0) cap=3 ;; esac
    n=1; while [ "$n" -le "$((10#$cap))" ]; do [ -e "$s/slot-$n" ] || : > "$s/slot-$n"; n=$((n + 1)); done
    t=$(mktemp "$s/.shim.XXXXXX")
    cat > "$t" <<'SLOTPERL'
    #!/usr/bin/perl
    # Written by just _build-slot. One cargo build, one slot.
    use strict;
    use warnings;
    use Cwd qw(realpath);
    use File::Basename qw(dirname);
    use Fcntl qw(:flock);
    my $bin = dirname(realpath($0));
    my $slots = dirname($bin);
    my $cap = $ENV{DELEGATE_BUILD_CAP} // 3;
    $cap = 3 if $cap !~ /^[0-9]+\z/ || $cap < 1;
    my $slot;
    sub take {
      for my $n (1 .. $cap) {
        open my $fh, "<", "$slots/slot-$n" or next;
        if (flock $fh, LOCK_EX | LOCK_NB) { $slot = $fh; return 1; }
      }
      return 0;
    }
    # The NULs stand for the old arguments: without them macOS's ps prints on into the environment.
    sub title { $0 = $_[0] . "\0" x 64; }
    sub file_id { my @s = stat $_[0]; return @s ? "$s[0]:$s[1]" : ""; }
    my $idle = $ENV{DELEGATE_BUILD_IDLE_MINUTES} // 15;
    $idle = 15 if $idle !~ /^(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)\z/;
    my $limit = int($idle * 60);
    # Looks are counted, not the clock: a machine that slept is not a hung build.
    my $every = int($limit / 15) || 1;
    my %seen;
    sub look {
      my (%kids, %cpu, %held);
      my %slot = map { file_id("$slots/slot-$_") => $_ } 1 .. $cap;
      open my $ps, "-|", "ps -A -ww -o pid= -o ppid= -o time= -o args= 2>/dev/null" or return;
      while (<$ps>) {
        my ($pid, $ppid, $time, $args) = /^\s*(\d+)\s+(\d+)\s+(\S+)\s+(.*)/ or next;
        $cpu{$pid} = $time;
        push @{$kids{$ppid}}, $pid;
        $held{$pid} = [$slot{$1}, $2] if $args =~ /^build-slot held=(\S+)(?: for=(\d+))?(?=\s|$)/ && $slot{$1};
      }
      close $ps;
      return unless %cpu;
      for (keys %seen) { delete $seen{$_} unless $held{$_}; }
      for my $holder (keys %held) {
        my ($n, $top) = @{$held{$holder}};
        ($top) = @{$kids{$holder} || []} unless $top;
        next unless $top && $cpu{$top};
        my (%tree, @todo);
        @todo = ($top);
        while (defined(my $p = pop @todo)) { next if $tree{$p}; $tree{$p} = $cpu{$p}; push @todo, @{$kids{$p} || []}; }
        my $now = join " ", map { "$_=$tree{$_}" } sort keys %tree;
        my $was = $seen{$holder} ||= { now => "", looks => 0 };
        if ($was->{now} ne $now) { $was->{now} = $now; $was->{looks} = 0; next; }
        next if ++$was->{looks} * $every < $limit || $was->{told}++;
        my $dir = readlink "/proc/$top/cwd";
        ($dir) = map { /^n(.+)/ ? $1 : () } `PATH="\$PATH:/usr/sbin" lsof -a -p $top -d cwd -Fn 2>/dev/null` unless defined $dir;
        printf STDERR "build slot %s may be held by a hung build: pid %s in %s, no CPU used for %s. Nothing was stopped; the slot is free when that process ends.\n",
          $n, $top, $dir // "a folder this machine does not tell", $limit % 60 ? "$limit s" : $limit / 60 . " min";
      }
    }
    if (@ARGV == 2 && $ARGV[0] eq "--build-slot-hold") {
      my $pid = $ARGV[1];
      title("build-slot");
      exit 1 unless take();
      my $kid = fork // exit 1;
      exit 0 if $kid;
      title("build-slot held=" . file_id($slot) . " for=$pid");
      open STDIN, "<", "/dev/null"; open STDOUT, ">", "/dev/null"; open STDERR, ">", "/dev/null";
      sleep 1 while kill 0, $pid;
      exit 0;
    }
    my $real;
    for my $d (split /:/, $ENV{PATH} // "") {
      next unless length $d && -f "$d/cargo" && -x _;
      next if (realpath($d) // "") eq $bin;
      $real = "$d/cargo";
      last;
    }
    if (!$real) { print STDERR "cargo: command not found\n"; exit 127; }
    # Calls that compile nothing, and any call inside a build that has its slot.
    my ($sub) = grep { !/^[+-]/ } @ARGV;
    my %light = map { $_ => 1 } qw(metadata tree fetch fmt update add remove search info new init clean
      locate-project pkgid generate-lockfile help version vendor login logout owner yank);
    if (!defined $sub || $light{$sub} || $ENV{AI_BACKBONE_BUILD_SLOT}) { exec { $real } $real, @ARGV or exit 126; }
    # Not named cargo while it waits, or _build-wait would take it for a build.
    title("build-slot");
    if (!take()) {
      print STDERR "waiting for a build slot: $cap cargo builds are already running (DELEGATE_BUILD_CAP). Not stuck; it starts when one ends.\n";
      my $polls = 0;
      until (take()) { sleep 1; look() if $limit && ++$polls % $every == 0; }
    }
    title("build-slot held=" . file_id($slot));
    my $kid;
    for my $sig (qw(INT TERM HUP)) { $SIG{$sig} = sub { kill $sig, $kid if $kid }; }
    $kid = fork // die "fork: $!";
    if (!$kid) {
      $SIG{$_} = "DEFAULT" for qw(INT TERM HUP);
      $ENV{AI_BACKBONE_BUILD_SLOT} = 1;
      exec { $real } $real, @ARGV or exit 126;
    }
    1 while waitpid($kid, 0) == -1 && $!{EINTR};
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
    SLOTPERL
    chmod 755 "$t"
    if cmp -s "$t" "$s/bin/cargo"; then rm -f "$t"; else mv -f "$t" "$s/bin/cargo"; fi
    if [ "$1" = hold ]; then exec "$s/bin/cargo" --build-slot-hold "$2"; fi
    printf '%s\n' "$s/bin"

# Before a heavy build, wait for one already running on this machine. The
# layer's heavy recipes start their build through it:
#     cd {{server_dir}} && env $(just _build-wait) cargo test --workspace
# Its sentences go to stderr, where the person reads them. Stdout carries only
# the cap, when there is one ("CARGO_BUILD_JOBS=7"), and `env` hands it to the
# build; with none, `env` runs the build as it is. A core too old to have this
# recipe prints nothing on stdout either, so the line still builds.
#
# Nothing running: back at once, nothing said. Something running: one line,
# a look every five seconds, and one line when it goes on. Builds that wait
# queue up and go one at a time, oldest first (below). After
# BUILD_WAIT_MINUTES (default 5) in all, in the queue and behind a running
# compiler together, it goes on anyway, with half the machine's cores, because
# memory at link time is what two builds at once run out of, not the order.
# Until spec 032 the queue and the compiler each had the whole limit, 20
# minutes, so one 40-minute build in one project held a small build elsewhere
# for 40, and agents switched the wait off.
# BUILD_WAIT_MINUTES=0 switches it off: a CI runner that builds alone, an agent
# that has already looked.
#
# The process list is POSIX `ps -o comm=`, the same on macOS, Linux and WSL:
# each program's own name, never its arguments. Arguments name the compiler in
# every shell line that starts one, this recipe's own caller among them, and in
# the search itself. Linux keeps the first 15 characters of a name, so a layer
# names short ones. Where `ps` cannot list processes (a minimal container, a
# shell that has another `ps`), there is no answer and no wait: a check that
# cannot see never holds anybody up.
_build-wait:
    #!/usr/bin/env bash
    set -u
    limit=$(awk -v m="${BUILD_WAIT_MINUTES:-5}" 'BEGIN { s = int(m * 60); print (s > 0 ? s : 0) }')
    [ "$limit" -gt 0 ] 2>/dev/null || exit 0
    names=""; jobs=""; dir=""
    while read -r k v; do
      case "$k" in names) names="$v" ;; jobs) jobs="$v" ;; dir) dir="$v" ;; esac
    done <<< "$(just _build-info 2>/dev/null || true)"
    [ -n "$names" ] || exit 0
    # The folder's least used pieces past its cap go in the background, at most once
    # an hour (spec 027). Every Rust build passes here, so nothing else has to
    # remember it; it never holds this build, and its words go to its log.
    if [ -n "$dir" ] && [ -d "$dir" ] && [ -z "${CI:-}" ]; then
      nc=""; command -v nice >/dev/null 2>&1 && nc="nice -n 19"
      ( $nc just _build-trim auto </dev/null >/dev/null 2>&1 & ) 2>/dev/null || true
    fi
    # 0: a build is running. 1: none is. 2: this machine cannot say.
    # This person's own programs, with their state: a build another user runs —
    # a container on a Linux host, a colleague on a shared server — never holds
    # this person's lock, and one stopped with Ctrl-Z in a forgotten terminal is
    # not running (spec 015 review). `stat` is not in POSIX's list, but BSD ps,
    # GNU procps and BusyBox all have it; where the narrower question is refused,
    # every program's name is read instead, as before.
    running() {
      local procs withstat=1 uid
      uid=$(id -u 2>/dev/null) || uid=""
      if [ -n "$uid" ] && procs=$(ps -u "$uid" -o stat= -o comm= 2>/dev/null) && [ -n "$procs" ]; then :
      elif procs=$(ps -A -o comm= 2>/dev/null) && [ -n "$procs" ]; then withstat=0
      else return 2; fi
      awk -v names="$names" -v withstat="$withstat" '
        BEGIN { n = split(names, w, " "); for (i = 1; i <= n; i++) want[w[i]] = 1 }
        { line = $0; sub(/^[ \t]+/, "", line)
          if (withstat) { st = line; sub(/[ \t].*/, "", st); sub(/^[^ \t]+[ \t]*/, "", line); if (st ~ /^T/) next }
          sub(/[ \t]+$/, "", line); sub(/.*\//, "", line); if (line in want) { found = 1; exit } }
        END { exit !found }' <<< "$procs"
    }
    # The queue (spec 027). Looking for a running compiler alone let every
    # waiter see the same build end, or the same limit pass, and go at once:
    # three saves waited twenty minutes each, then compiled together. So each
    # build takes a ticket, a file named by the second it arrived, and only the
    # oldest goes. A ticket that went holds the turn until its holder ends: the
    # recipe that asked, whose build follows this one, found as the nearest
    # process above whose parent is `just` (a caller that knows better names it
    # in BUILD_WAIT_HOLDER). A ticket whose holder is gone is thrown away, and
    # so is one still waiting whose waiter is gone (the pid in its name); one
    # whose holder is this caller or above it is this build's own; one that
    # went longer ago than the limit holds nobody. One that went more than
    # half a minute ago holds the turn only while a compiler runs: when two
    # looks in a row find none, its build is over, though its holder may live
    # on (a recipe that builds, then serves). Where ps cannot list parents (Git
    # Bash), the holder is this script, gone when it returns: waiters are still
    # served in order, and a build that went holds nothing. With no recipe
    # above (`just _build-wait` typed in a terminal), the same.
    q="${AI_BACKBONE_BUILD_QUEUE:-${XDG_CACHE_HOME:-$HOME/.cache}/ai-backbone/build-queue}"
    mkdir -p "$q" 2>/dev/null || q=""
    chain=$(ps -A -o pid= -o ppid= -o comm= 2>/dev/null | awk -v me=$$ '
      { pp[$1] = $2; c = $0; sub(/^[ \t]*[0-9]+[ \t]+[0-9]+[ \t]*/, "", c); sub(/.*\//, "", c); cm[$1] = c }
      END { p = me; n = 0; while ((p in pp) && p > 1 && n < 64) { print p, cm[p]; p = pp[p]; n++ } }' || true)
    ours=" $(awk '{ printf "%s ", $1 }' <<< "$chain")"
    holder="${BUILD_WAIT_HOLDER:-}"
    case "$holder" in ""|*[!0-9]*) holder=$(awk '{ pid[NR] = $1; c[NR] = $2 }
      END { for (i = 2; i <= NR; i++) if (c[i] != "just" && c[i + 1] == "just") { print pid[i]; exit } }' <<< "$chain") ;; esac
    case "$holder" in ""|*[!0-9]*) holder=$$ ;; esac
    me=""
    if [ -n "$q" ]; then
      me="$q/t-$(printf '%010d-%08d' "$(date +%s)" "$$")"
      printf '%s\n' "$holder" > "$q/.w-$$" && mv "$q/.w-$$" "$me" || me=""
    fi
    trap '[ -z "$me" ] || rm -f "$me"; exit 130' INT TERM HUP
    # Going: the ticket says when, and the project, and stays until its holder ends.
    go() { if [ -n "$me" ]; then trap - INT TERM HUP; printf '%s %s %s\n' "$holder" "$(date +%s)" "$(pwd -P)" > "$q/.w-$$" && mv "$q/.w-$$" "$me"; fi; }
    # Who holds the turn: the project of the oldest ticket ahead that went,
    # and for how long, in words ("shop, for 12 minutes"); nothing when none
    # says (a ticket written before 3.40.0 names no project).
    turn() {
      local t h w d now; now=$(date +%s)
      [ -n "$me" ] || return 0
      for t in "$q"/t-*; do
        [ -f "$t" ] && [ "$t" != "$me" ] && [[ "$t" < "$me" ]] || continue
        h=""; w=""; d=""; read -r h w d < "$t" 2>/dev/null || true
        case "$w" in ""|*[!0-9]*) continue ;; esac
        [ -n "$d" ] || continue
        echo "$(basename "$d"), for $(span $(( (now - w) / 60 * 60 )) | sed 's/^0 minutes$/under a minute/')"; return 0
      done
    }
    # Two numbers: the tickets ahead that hold the turn whatever runs (still
    # waiting, or gone in the last half minute, whose compiler may not show
    # yet), and those that went before that and hold it while a compiler runs.
    ahead() {
      local t h w p n=0 m=0 now; now=$(date +%s)
      [ -n "$me" ] || { echo "0 0"; return; }
      for t in "$q"/t-*; do
        [ -f "$t" ] && [ "$t" != "$me" ] || continue
        [[ "$t" < "$me" ]] || continue
        h=""; w=""; read -r h w _ < "$t" 2>/dev/null || true
        case "$h" in ""|*[!0-9]*) rm -f "$t"; continue ;; esac
        if ! kill -0 "$h" 2>/dev/null; then rm -f "$t"; continue; fi
        case "$ours" in *" $h "*) continue ;; esac
        case "$w" in
          ""|*[!0-9]*)
            p=${t##*-}; case "$p" in ""|*[!0-9]*) rm -f "$t"; continue ;; esac; p=$((10#$p))
            if ! kill -0 "$p" 2>/dev/null; then rm -f "$t"; continue; fi
            n=$((n + 1)) ;;
          *)
            [ $((now - w)) -lt "$limit" ] || continue
            # A docker build inside a VM does not show in ps, so "no compiler"
            # used to drop the turn after half a minute (spec 033).
            # BUILD_WAIT_HOLD=whole holds until the holder ends, still inside
            # the limit.
            if [ "${BUILD_WAIT_HOLD:-}" = whole ] || [ $((now - w)) -lt 30 ]; then n=$((n + 1)); else m=$((m + 1)); fi ;;
        esac
      done
      echo "$n $m"
    }
    # Whether to go on waiting for the tickets ahead; counts the looks that
    # found no compiler while only builds that went long ago were ahead.
    quiet=0
    behind() {
      local n m; read -r n m <<< "$(ahead)"
      if [ "$n" -gt 0 ]; then quiet=0; return 0; fi
      [ "$m" -gt 0 ] || return 1
      if running; then quiet=0; else quiet=$((quiet + 1)); fi
      [ "$quiet" -lt 2 ]
    }
    span() { if [ $(($1 % 60)) -eq 0 ]; then n=$(($1 / 60)) u=minute; else n=$1 u=second; fi
             if [ "$n" -eq 1 ]; then echo "1 $u"; else echo "$n ${u}s"; fi; }
    poll=5; [ "$limit" -ge "$poll" ] || poll=$limit
    # The limit counts the waiting, from here.
    t0=$(date +%s)
    elapsed() { echo $(( $(date +%s) - t0 )); }
    read -r n m <<< "$(ahead)"
    if [ $((n + m)) -gt 0 ] && behind; then
      who=$(turn)
      echo "$((n + m)) other build(s) on this machine came first${who:+ (the turn is ${who})}. This one waits its turn, up to $(span "$limit") (BUILD_WAIT_MINUTES; 0 switches this off)." >&2
      while behind; do [ "$(elapsed)" -lt "$limit" ] || break; sleep "$poll"; done
      if [ "$(elapsed)" -lt "$limit" ]; then
        running; r=$?
        if [ "$r" -ne 0 ]; then echo "Its turn: going on." >&2; go; exit 0; fi
      fi
    else
      running || { go; exit 0; }
    fi
    waited=$(elapsed)
    # Always name the other build first, even when the limit is already up: a
    # short BUILD_WAIT_MINUTES used to jump straight to "Going on anyway" and
    # the check that looks for
    # "Another build is running" failed while the rest of the wait was fine.
    if [ "$waited" -ge "$limit" ]; then
      echo "Another build is running on this machine ($(echo $names | sed 's/ /, /g'))." >&2
    else
      echo "Another build is running on this machine ($(echo $names | sed 's/ /, /g')). This one waits for it to finish, up to $(span $((limit - waited)))$([ "$waited" -eq 0 ] || echo " more") (BUILD_WAIT_MINUTES; 0 switches this off)." >&2
    fi
    while [ "$waited" -lt "$limit" ]; do
      sleep "$poll"; waited=$(elapsed)
      running; r=$?
      if [ "$r" -eq 1 ]; then echo "The other build has finished. Going on." >&2; go; exit 0; fi
      if [ "$r" -eq 2 ]; then echo "Going on: the process list can no longer be read." >&2; go; exit 0; fi
    done
    go
    cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 2)
    case "$cores" in ""|*[!0-9]*) cores=2 ;; esac
    half=$((cores / 2)); [ "$half" -ge 1 ] || half=1
    case "$jobs" in ""|[0-9]*|*[!A-Za-z0-9_]*) jobs="" ;; esac
    if [ -z "$jobs" ]; then
      echo "The other build is still running after $(span "$limit"). Going on anyway." >&2; exit 0
    fi
    # A cap the person set lower is theirs, and stays: in the environment, or
    # the machine's own (`ai-backbone.jobs`, read by `_heavy`).
    own="${!jobs:-}"
    case "$own" in ""|*[!0-9]*) own="" ;; esac
    mine=$(just _heavy | tr ' ' '\n' | sed -n "s/^$jobs=//p" | head -1)
    case "$mine" in ""|*[!0-9]*) ;; *) if [ -z "$own" ] || [ "$mine" -lt "$own" ]; then own="$mine"; fi ;; esac
    if [ -n "$own" ] && [ "$own" -le "$half" ]; then
      echo "The other build is still running after $(span "$limit"). Going on anyway, with your own $jobs=$own." >&2; exit 0
    fi
    echo "The other build is still running after $(span "$limit"). Going on anyway, with $half of this machine's $cores cores ($jobs=$half), so the two builds together use less memory." >&2
    printf '%s=%s\n' "$jobs" "$half"

# "yes" when this project has said it never goes to GitHub (spec 026):
#     git config ai-backbone.local-only true
# publish, publish-on-save and ci-init refuse, the hints that point at GitHub
# go quiet, and hooks-install adds a pre-push hook that refuses every push
# while the setting holds. Per project, never global: a machine has projects of
# both kinds. Nothing otherwise.
_local-only:
    #!/usr/bin/env bash
    [ "$(git config --get --bool ai-backbone.local-only 2>/dev/null || true)" = true ] && echo yes || true

# "no" when a backbone stays on this machine: [backbone] publish = false in its
# .ai-backbone/project.toml. Nothing in the backbone fetches from or pushes to
# GitHub then, and a note is written and committed in its own docs/backlog.md.
# "yes" otherwise, which is every project and every backbone until the line is
# added. Read with grep and awk, like _layout, so it needs no Python.
[positional-arguments]
_backbone-publish root:
    #!/usr/bin/env bash
    f="$1/.ai-backbone/project.toml"
    [ -f "$f" ] || { echo yes; exit 0; }
    v=$(awk '
      /^[[:space:]]*#/ { next }
      /^[[:space:]]*\[/ { s = $0; gsub(/[[:space:]]/, "", s); sec = s; next }
      sec == "[backbone]" && /^[[:space:]]*publish[[:space:]]*=/ {
        v = $0; sub(/^[^=]*=[[:space:]]*/, "", v); sub(/[[:space:]]*#.*$/, "", v)
        gsub(/[[:space:]"]/, "", v); print tolower(v); exit
      }
    ' "$f")
    case "$v" in false|no|off|0) echo no ;; *) echo yes ;; esac

# "yes" when this project has turned off the second copy of brain/ (spec 026):
#     git config ai-backbone.vault-copy off
# The machine's place (`--global`) holds for every other project. A path set
# in the project instead is the place for this one. Nothing otherwise.
_vault-off:
    #!/usr/bin/env bash
    case "$(git config --local --get ai-backbone.vault-copy 2>/dev/null | tr 'A-Z' 'a-z')" in off|false|no|none) echo yes ;; esac

# After a merge, put back what union got wrong in docs/backlog.md (spec 026).
# `merge=union` keeps both sides of a hunk, and when a run removed one of the
# last lines (built) while a note landed after it, or edited one (blocked), the
# two changes were one hunk: the removed line came back, or the edited one got
# a twin with its old words. Read against the merge base, by id: a line the
# base had and either side removed stays removed, and of two lines with one id
# the one that differs from the base stays. Only when HEAD is a merge; the fix
# is committed on its own, docs/backlog.md and nothing else. Quiet otherwise.
_backlog-mend:
    #!/usr/bin/env bash
    set -uo pipefail
    f=docs/backlog.md
    [ -f "$f" ] && git rev-parse -q --verify HEAD^2 >/dev/null 2>&1 || exit 0
    base=$(git merge-base HEAD^1 HEAD^2 2>/dev/null) || exit 0
    t=$(mktemp -d) || exit 0
    git show "$base:$f" > "$t/base" 2>/dev/null || : > "$t/base"
    git show "HEAD^1:$f" > "$t/one" 2>/dev/null || : > "$t/one"
    git show "HEAD^2:$f" > "$t/two" 2>/dev/null || : > "$t/two"
    awk '
      function id(s) { if (match(s, /^- \[.\] [^,]*, n-[0-9a-f]+:/)) { s = substr(s, 1, RLENGTH - 1); sub(/.*, /, "", s); return s } return "" }
      FNR == 1 { part++ }
      part == 1 { if ((k = id($0)) != "") base[k] = $0; next }
      part == 2 { if ((k = id($0)) != "") one[k] = 1; next }
      part == 3 { if ((k = id($0)) != "") two[k] = 1; next }
      { n++; line[n] = $0; key[n] = id($0); if (key[n] != "") cnt[key[n]]++ }
      END {
        for (i = 1; i <= n; i++) {
          k = key[i]
          if (k == "") { print line[i]; continue }
          if ((k in base) && (!(k in one) || !(k in two))) continue
          if (cnt[k] > 1) {
            if (k in done) continue
            pick = line[i]
            for (j = 1; j <= n; j++) if (key[j] == k && (!(k in base) || line[j] != base[k])) { pick = line[j]; break }
            print pick; done[k] = 1; continue
          }
          print line[i]
        }
      }' "$t/base" "$t/one" "$t/two" "$f" > "$t/out"
    # An empty file reads as no part at all; the counts above need all four.
    if [ ! -s "$t/base" ] || [ ! -s "$t/one" ] || [ ! -s "$t/two" ] || [ ! -s "$f" ] || cmp -s "$t/out" "$f"; then rm -rf "$t"; exit 0; fi
    n=$(( $(grep -c '^- \[' "$f") - $(grep -c '^- \[' "$t/out") ))
    cat "$t/out" > "$f"; rm -rf "$t"
    git add -- "$f"
    if git commit -q -m "docs: backlog mended after a merge" -- "$f" >/dev/null 2>&1; then
      echo "docs/backlog.md: the merge had brought back or doubled $n line(s); mended and committed."
    else
      echo "docs/backlog.md: the merge had brought back or doubled $n line(s); mended, and the commit was refused. Save it: just save \"docs: backlog mended\""
    fi

# Notes another project left here since they were last shown (spec 026). The
# inbox is read whole at session-start, which also marks what it showed; a
# note that lands while a session is working was seen by nobody until the next
# one. `just save` and `just session-end` call this: only the open lines not
# shown before, and those are marked in turn. Quiet when there is nothing new.
# `--mark` marks and prints nothing (session-start, which shows them all).
[positional-arguments]
_notes-new *mark:
    #!/usr/bin/env bash
    f=brain/notes-from-projects.md
    [ -f "$f" ] || exit 0
    # The open lines already shown, kept whole: a count of lines went wrong
    # once somebody deleted the finished ones above a new note.
    seen=$(git rev-parse --git-path ai-backbone.notes-seen 2>/dev/null) || exit 0
    open=$(grep '^- \[ \]' "$f" || true)
    [ -f "$seen" ] || : > "$seen" 2>/dev/null || exit 0
    new=$(grep -Fxv -f "$seen" <<< "$open" | grep . || true)
    printf '%s\n' "$open" > "$seen" 2>/dev/null || true
    [ "${1:-}" = --mark ] && exit 0
    [ -n "$new" ] || exit 0
    echo; echo "=== A NOTE FROM ANOTHER PROJECT ARRIVED ($(grep -c . <<< "$new") new; brain/notes-from-projects.md) ==="
    head -5 <<< "$new" | perl -CS -pe 's/^(.{237}).+/$1.../'
    echo "  (when one is done: change its - [ ] to - [x] there)"

# Heavy work on a machine whose owner caps it (spec 026): one setting per
# machine, read here and nowhere else.
#     git config --global ai-backbone.nice 15     # 1 to 19: run builds and checks at that nice level
#     git config --global ai-backbone.jobs 8      # or "half": at most that many parallel jobs
# Prints a prefix a recipe puts in front of a heavy command, as `$(just _heavy)
# cargo test`: "nice -n 15 env CARGO_BUILD_JOBS=8 RUST_TEST_THREADS=8 ...", or
# nothing when neither is set, so the line runs as it is. A cap already lower in
# the environment (one `_build-wait` chose) stays. `just save` and `just release`
# run their commit under it, and so every check the hooks run (cargo, npm, a
# language's lint). Off until set: a build server wants every core.
_heavy:
    #!/usr/bin/env bash
    n=$(git config --get ai-backbone.nice 2>/dev/null || true)
    j=$(git config --get ai-backbone.jobs 2>/dev/null || true)
    out=""
    case "$n" in ""|*[!0-9]*) ;; *) if [ "$n" -ge 1 ] && [ "$n" -le 19 ] && command -v nice >/dev/null 2>&1; then out="nice -n $n"; fi ;; esac
    if [ "$j" = half ]; then
      cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 2)
      case "$cores" in ""|*[!0-9]*) cores=2 ;; esac
      j=$((cores / 2)); [ "$j" -ge 1 ] || j=1
    fi
    case "$j" in ""|*[!0-9]*) j="" ;; esac
    if [ -n "$j" ] && [ "$j" -ge 1 ]; then
      vars=""
      for v in CARGO_BUILD_JOBS RUST_TEST_THREADS CMAKE_BUILD_PARALLEL_LEVEL; do
        have="${!v:-}"; case "$have" in ""|*[!0-9]*) have="" ;; esac
        if [ -n "$have" ] && [ "$have" -lt "$j" ]; then vars="$vars $v=$have"; else vars="$vars $v=$j"; fi
      done
      # MAKEFLAGS carries other flags as well; one already set is left as it is.
      [ -n "${MAKEFLAGS:-}" ] || vars="$vars MAKEFLAGS=-j$j"
      out="${out:+$out }env$vars"
    fi
    printf '%s' "$out"

# Keep this project's build output under its cap now: what no build has used for longest goes first
[group('safety')]
trim-build:
    @just _build-trim now

# Every cargo folder this project has: the one the language layer names, and
# every folder under the project that holds cargo's own CACHEDIR.TAG, so a
# workspace below the root (src/<app>/target) is trimmed too (n-2a36ec). One
# folder a line, the named one first, no folder inside another. .git, .archive
# and .references are not searched: the last two are other people's trees,
# kept read-only where they stand.
_build-folders:
    #!/usr/bin/env bash
    set -uo pipefail
    named=""
    while read -r k v; do case "$k" in dir) named="$v" ;; esac; done <<< "$(just _build-info 2>/dev/null || true)"
    list=""
    put() {
      local d="$1" r e kept inside
      [ -d "$d" ] || return 0
      r=$(cd "$d" && pwd -P) || return 0
      case "$list" in *"$r"$'\n'*) return 0 ;; esac
      inside=0
      while IFS= read -r e; do
        [ -n "$e" ] || continue
        case "$r/" in "$e"/*) inside=1; break ;; esac
      done <<< "$list"
      [ "$inside" = 1 ] && return 0
      kept=""
      while IFS= read -r e; do
        [ -n "$e" ] || continue
        case "$e/" in "$r"/*) continue ;; esac
        kept="$kept$e"$'\n'
      done <<< "$list"
      list="$kept$r"$'\n'
    }
    [ -z "$named" ] || put "$named"
    while IFS= read -r tag; do
      [ -n "$tag" ] && put "$(dirname "$tag")"
    done < <(find . \( -name .git -o -name .archive -o -name .references \) -prune -o -name CACHEDIR.TAG -type f -print 2>/dev/null)
    printf '%s' "$list"

# The cap is 60 GB a project unless git says otherwise, per project or for the
# machine (`git config [--global] ai-backbone.build-cap 30`, in GB; `off` turns
# it off). Only a folder cargo made is touched, and only pieces the next build
# makes again, and nothing in a profile a running build or test uses (a build
# of another folder holds nothing back, 3.38.1); .ai-backbone/buildtrim.py says
# what is never removed. `auto` is the run _build-wait starts: never on CI, at
# most once an hour by the age of the folder's ai-backbone-trim.done, which a
# run that finished touches, and it waits for the builds using the folder to end.
[positional-arguments]
_build-trim mode="auto":
    #!/usr/bin/env bash
    set -u
    mode="${1:-auto}"
    cap=$(git config --get ai-backbone.build-cap 2>/dev/null || true)
    dirs=()
    while IFS= read -r d; do [ -z "$d" ] || dirs+=("$d"); done <<< "$(just _build-folders 2>/dev/null || true)"
    if [ "${#dirs[@]}" -eq 0 ]; then [ "$mode" != now ] || echo "This project has no build folder to trim: the language layer names none, and no folder under it holds cargo's CACHEDIR.TAG."; exit 0; fi
    py=$(just _py)
    if [ "$mode" = auto ]; then
      [ -z "${CI:-}" ] || exit 0
      for dir in "${dirs[@]}"; do
        [ -z "$(find "$dir/ai-backbone-trim.done" -mmin -60 2>/dev/null)" ] || continue
        "$py" .ai-backbone/buildtrim.py "$dir" "${cap:-60}" --wait
      done
      # One disk, many projects (spec 032): with less than 15% of it free, the
      # other projects' folders that no build has written in a week go too,
      # the one built longest ago first. Their folders are asked for only then:
      # each is a `cargo metadata`. A folder another setting chose is theirs to
      # say, so this project's own CARGO_TARGET_DIR does not go with the question.
      free=$(df -Pk "${dirs[0]}" 2>/dev/null | awk 'NR == 2 && $2 > 0 { print int($4 * 100 / $2) }')
      case "$free" in ""|*[!0-9]*) exit 0 ;; esac
      [ "$free" -lt 15 ] || exit 0
      folders=()
      while read -r d; do
        [ -n "$d" ] && [ "$d" != "$(pwd -P)" ] || continue
        found=""
        while IFS= read -r f; do
          [ -z "$f" ] || { folders+=("$f"); found=1; }
        done <<< "$(cd "$d" && env -u CARGO_TARGET_DIR -u CARGO_BUILD_TARGET_DIR just _build-folders 2>/dev/null || true)"
        # A project on a core from before _build-folders: its layer's own folder.
        if [ -z "$found" ]; then
          f=$(cd "$d" && env -u CARGO_TARGET_DIR -u CARGO_BUILD_TARGET_DIR just _build-info 2>/dev/null | sed -n 's/^dir //p' | head -1)
          [ -z "$f" ] || folders+=("$f")
        fi
      done <<< "$(just _rust-projects)"
      [ "${#folders[@]}" -eq 0 ] || exec "$py" .ai-backbone/buildtrim.py --machine --free "$free" "${dirs[@]}" "${folders[@]}"
      exit 0
    fi
    for dir in "${dirs[@]}"; do
      "$(just _py)" .ai-backbone/buildtrim.py "$dir" "${cap:-60}" --now
    done

# The Rust projects on this machine, this one among them, one folder a line:
# found the way project-note finds projects, next to the backbone, one and two
# folders down (AI_BACKBONE_PROJECTS names another place to look, the
# self-test's). A project is Rust when its stack.just names a build folder for
# cargo (spec 032).
_rust-projects:
    #!/usr/bin/env bash
    set -uo pipefail
    if [ -n "${AI_BACKBONE_PROJECTS:-}" ]; then base="$AI_BACKBONE_PROJECTS"
    else
      bb=$(just _backbone 2>/dev/null || true)
      if [ -n "$bb" ]; then base=$(dirname "$bb"); else base=$(cd .. && pwd -P); fi
    fi
    seen=" "
    consider() {
      local d="$1"
      d="${d%/}"; [ -f "$d/.ai-backbone/core.just" ] && [ -f "$d/stack.just" ] || return 0
      grep -q '^_build-info' "$d/stack.just" && grep -q 'cargo' "$d/stack.just" || return 0
      d=$(cd "$d" && pwd -P)
      case "$seen" in *" $d "*) return 0 ;; esac; seen="$seen$d "
      echo "$d"
    }
    for d in "$(pwd -P)/" "$base"/*/ "$base"/*/*/; do consider "$d"; done
    # Extra roots (spec 033). The suite sets AI_BACKBONE_PROJECTS and does not
    # read the real brain/ list; a test that wants roots sets
    # AI_BACKBONE_PROJECT_ROOTS. A real run reads the backbone's private list.
    roots_file=""
    if [ -n "${AI_BACKBONE_PROJECT_ROOTS:-}" ]; then roots_file="$AI_BACKBONE_PROJECT_ROOTS"
    elif [ -z "${AI_BACKBONE_PROJECTS:-}" ] && [ -n "${bb:-}" ]; then roots_file="$bb/brain/project-roots.txt"; fi
    if [ -n "$roots_file" ] && [ -f "$roots_file" ]; then
      while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ""|\#*) continue ;; esac
        [ -d "$line" ] || continue
        line=$(cd "$line" && pwd -P)
        consider "$line"
        for d in "$line"/*/ "$line"/*/*/; do consider "$d"; done
      done < "$roots_file"
    fi
    exit 0

# Print a folder's size as kilobytes and in words ("12345678 12 GB"), "timeout"
# when it could not be measured within the seconds given, or nothing when it
# cannot be measured at all. `du -sk` is the one size
# both BSD and GNU du give in the same unit. du reads every file, and a build
# folder of hundreds of gigabytes takes it minutes, so the caller says how long
# it may take: a du still going then is stopped, and says nothing. The watcher
# stops its own sleep too, and writes nowhere: a sleep left holding the
# caller's `$(...)` open would make every call as slow as the limit.
[positional-arguments]
_build-size dir secs="60":
    #!/usr/bin/env bash
    [ -d "$1" ] || exit 0
    secs="${2:-60}"; case "$secs" in ""|*[!0-9]*) secs=60 ;; esac
    out=$(mktemp 2>/dev/null) || exit 0
    # -H: a build folder that is a link (to another disk, often) is measured
    # where it points. Without it both BSD and GNU du measure the link, 0 KB.
    du -H -s -k "$1" > "$out" 2>/dev/null &
    du_pid=$!
    # The watcher sleeps the limit, then stops du. When du ends first, the sleep
    # is stopped by its own number, kept in a file. The .done file keeps a
    # finished du's number, which may be somebody else's by then, from being killed.
    ( sleep "$secs" & echo "$!" > "$out.sleep"; wait "$!"; [ -e "$out.done" ] || kill "$du_pid" 2>/dev/null ) >/dev/null 2>&1 &
    watch=$!
    wait "$du_pid" 2>/dev/null; rc=$?
    : > "$out.done"
    i=0; until [ -s "$out.sleep" ] || [ "$i" -ge 100 ]; do sleep 0.02; i=$((i + 1)); done
    kill "$(cat "$out.sleep" 2>/dev/null)" 2>/dev/null; wait "$watch" 2>/dev/null; rm -f "$out.sleep" "$out.done"
    # Stopped by the watcher: not "cannot be measured" but "too big to measure
    # in the time given", which is exactly the folder a person needs to hear
    # about. The caller says it in words.
    if [ "$rc" -gt 128 ]; then rm -f "$out"; echo "timeout"; exit 0; fi
    kb=$(awk 'NR == 1 { print $1 }' "$out"); rm -f "$out"
    case "$kb" in ""|*[!0-9]*) exit 0 ;; esac
    awk -v k="$kb" 'BEGIN { g = k / 1048576
      if (g >= 10) h = sprintf("%d GB", g + 0.5); else if (g >= 1) h = sprintf("%.1f GB", g)
      else if (k >= 1024) h = sprintf("%d MB", k / 1024 + 0.5); else h = sprintf("%d KB", k)
      print k, h }'

# Print "yes" when a build folder lies outside this project, where other
# projects can build into it too — whether any does, nothing here can know, so
# what is said about it says "can". Nothing otherwise. Physical paths on both sides:
# /tmp is /private/tmp on one system and not on another, and a target/ that is
# a link to somewhere else is somewhere else. A folder not built yet is read
# from its nearest parent that exists.
[positional-arguments]
_build-shared dir:
    #!/usr/bin/env bash
    d="$1"
    case "$d" in /*) ;; *) d="$PWD/$d" ;; esac
    rest=""
    while [ ! -d "$d" ] && [ "$d" != / ]; do rest="/$(basename "$d")$rest"; d=$(dirname "$d"); done
    d="$(cd "$d" 2>/dev/null && pwd -P)$rest"
    here=$(pwd -P)
    case "$d/" in "$here"/*) ;; *) echo yes ;; esac

# Seconds since a file was last written. Nothing when it is not there.
# GNU stat, then BSD stat: both are on the machines this runs on, and
# `date -r` is not the same flag on every one of them.
[positional-arguments]
_vault-seconds file:
    #!/usr/bin/env bash
    set -euo pipefail
    f="${1:-}"
    [ -f "$f" ] || exit 0
    if s=$(stat -c %Y "$f" 2>/dev/null); then :
    else s=$(stat -f %m "$f" 2>/dev/null || true); fi
    case "$s" in ""|*[!0-9]*) exit 0 ;; esac
    now=$(date +%s)
    if [ $(( now - s )) -lt 0 ]; then echo 0; else echo $(( now - s )); fi

# One line when this project's copy is older than 24 hours, naming the project
# and the age. Nothing when it is fresh, off, or not written yet. Reading the
# copy does not change about-this-copy.txt.
_vault-stale-here:
    #!/usr/bin/env bash
    set -euo pipefail
    [ -d brain ] || exit 0
    [ -z "$(just _vault-off)" ] || exit 0
    dest=$(just _vault-dest 2>/dev/null || true)
    [ -n "$dest" ] && [ -f "$dest/about-this-copy.txt" ] || exit 0
    secs=$(just _vault-seconds "$dest/about-this-copy.txt")
    case "$secs" in ""|*[!0-9]*) exit 0 ;; esac
    [ "$secs" -gt 86400 ] || exit 0
    days=$(( secs / 86400 ))
    [ "$days" -ge 1 ] || days=1
    name=$(basename "$(pwd -P)")
    just _doctor-msg copy-stale "$name" "$days" "$dest"

# The same line for every sibling project, not this folder. Quiet when none
# are stale. The suite points AI_BACKBONE_PROJECTS at a fixture.
_vault-warn-others:
    #!/usr/bin/env bash
    set -euo pipefail
    [ -f .ai-backbone/vault-sweep.sh ] || exit 0
    bash .ai-backbone/vault-sweep.sh warn-others || true

# Where this project's second copy lives: <place>/<project>. Nothing when this
# machine has no place yet.
#
# The place is asked for once per machine, not once per project, so it lives in
# git's own settings for the person (`git config --global ai-backbone.vault-copy
# "<folder>"`), which every project on the machine already reads and no project
# tracks. No recipe sets it: an agent does, after asking the person once.
# `--path` lets git read a leading ~/ the way a shell would (measured on git 2.55).
#
# One folder per project, named like the project's own folder would be: the
# project row of AGENTS.md section 0 through `_slug`. `adopt` fills that row
# with the folder's name from 3.24.1 on, but a project adopted before it still
# says "ai-backbone" there; two of those would share one folder, and their
# vaults would be laid over each other. Such a project is filed under its
# folder's name.
_vault-dest:
    #!/usr/bin/env bash
    [ -z "$(just _vault-off)" ] || exit 0
    # The project's own place, when it set one, before the machine's.
    place=$(git config --local --get --path ai-backbone.vault-copy 2>/dev/null || true)
    [ -n "$place" ] || place=$(git config --global --get --path ai-backbone.vault-copy 2>/dev/null || true)
    [ -n "$place" ] || exit 0
    project=$(grep -E '^\| *project *\|' AGENTS.md 2>/dev/null | head -1 | awk -F'|' '{print $3}' | sed 's/^ *//;s/ *$//')
    if [ "$project" = ai-backbone ] && [ -z "$(just _is-backbone)" ]; then project=""; fi
    name=$(just _slug "${project:-$(basename "$PWD")}")
    printf '%s/%s\n' "${place%/}" "${name:-$(basename "$PWD")}"

# Every file outside brain/ whose name says it is a secret: an .env of any kind
# but the example, an .envrc, and the endings keys and certificates come with.
# A link at the old path after `just secrets-to-brain` is listed too (spec 036),
# so doctor and the copy still see it. Build and dependency folders are not
# looked into, nor is .references/. One list, read twice: `_vault-copy` takes
# from it what git ignores, doctor names the keys in it.
_secret-files:
    #!/usr/bin/env bash
    find . \( -path ./brain -o -path ./.references -o -name .git -o -name node_modules -o -name target \
              -o -name build -o -name dist -o -name .venv -o -name Pods -o -name DerivedData \
              -o -name .dart_tool -o -name .gradle \) -prune \
      -o \( -type f -o -type l \) \( -name .env -o -name '.env.*' -o -name .envrc -o -name '*.pem' -o -name '*.key' \
              -o -name '*.p8' -o -name '*.p12' -o -name '*.pfx' -o -name '*.jks' -o -name '*.keystore' \
              -o -name '*.mobileprovision' \) ! -name .env.example -print 2>/dev/null | sed 's|^\./||' | sort

# The second copy of brain/, and of the secret files git does not hold.
#
# brain/ is ignored by git on purpose, so in every project it existed on one
# disk only. Measured on the maintainer's machine (2026-09-19): eight vaults,
# under 1 MB to about 90 MB, most of it large files that never change, and a
# journal that changes every session. A zip would be written and uploaded whole
# each time; a mirror moves only what changed, leaves exactly one folder per
# project, and rsync is on every Mac (`-a` and `--exclude` measured on openrsync,
# protocol 29, and on rsync 3.4.1).
#
# Never `--delete`: a file lost here by accident is still there. Never into a
# folder git saves: the secret files would be in the next commit of whatever
# project that is, which is how the place that holds the projects (the Desktop)
# is refused when a project's own folder has the name the copy would take.
# A git repository inside brain/ is copied without its .git: a synced folder is
# reported to damage one, and no vault here held one when this was written.
# Secrets in brain/secrets/ are copied as files with brain/. A secret still
# outside is copied to secrets/ as before (spec 036).
#
# The copy is written on this machine. Whether a cloud drive has uploaded it is
# the drive's business, so this says "copied" and nothing about a cloud. It
# never fails its caller, and it copies what is there when it runs: the journal
# entry session-end has just created is still empty, and one written earlier in
# the day is about to grow, which is why it always asks to be run once more.
# Session-start runs `quiet` (one line) and says when the copy is older than
# 24 hours. `hourly`, from Claude Code's hooks, runs at most once an hour and
# never while another copy holds the lock. Off stays off (n-a931f8).
[positional-arguments]
_vault-copy mode="":
    #!/usr/bin/env bash
    set -uo pipefail
    mode="${1:-}"
    case "$mode" in quiet|hourly) ;; *) mode="" ;; esac
    # Native Windows (spec 055): the copy needs rsync and Linux or macOS paths.
    # Said once by the plain run (session-end); session-start and the hooks stay silent.
    case "$(uname -s)" in
      MINGW*|MSYS*|CYGWIN*)
        [ -n "$mode" ] || echo "brain/ was not copied: the vault copy needs WSL2 on Windows (spec 055)."
        exit 0 ;;
    esac
    stamp=$(git rev-parse --git-path ai-backbone.vault-hourly 2>/dev/null || true)
    # The fresh stamp is the whole hourly check: a shell command pays for a
    # git read, not a copy. A refusal later in the hour is the same.
    if [ "$mode" = hourly ] && [ -n "$stamp" ] && [ -n "$(find "$stamp" -mmin -60 2>/dev/null || true)" ]; then exit 0; fi
    [ -d brain ] || exit 0
    # Hourly says nothing. quiet and the plain run say the one refusal.
    # Touching the stamp keeps the next shell command from asking again.
    skip() {
      if [ "$mode" = hourly ]; then
        [ -n "$stamp" ] && touch "$stamp" 2>/dev/null || true
        exit 0
      fi
      printf '%s\n' "$1"
      exit 0
    }
    if [ -n "$(just _vault-off)" ]; then
      if [ "$mode" = hourly ]; then skip ""; fi
      if [ "$mode" = quiet ]; then exit 0; fi
      echo "brain/ was not copied: this project keeps no second copy (git config ai-backbone.vault-copy off). Back on: git config --unset ai-backbone.vault-copy"; exit 0
    fi
    dest=$(just _vault-dest 2>/dev/null || true)
    if [ -z "$dest" ]; then
      skip "brain/ has no second copy: this machine has no place for one yet. An agent asks the person once for a folder (a cloud drive folder, a second disk), then: git config --global ai-backbone.vault-copy \"<folder>\""
    fi
    place=$(dirname "$dest")
    if [ ! -d "$place" ]; then
      skip "brain/ was not copied: $place is not there (a disk that is not plugged in, a drive that is not signed in?)."
    fi
    if ! command -v rsync >/dev/null 2>&1; then skip "brain/ was not copied: rsync is not on this machine."; fi
    inside="$place"; if [ -d "$dest" ]; then inside="$dest"; fi
    if [ "$(git -C "$inside" rev-parse --is-inside-work-tree 2>/dev/null || true)" = true ]; then
      skip "brain/ was not copied: $inside is inside a project that git saves, so the secret files would end up in a save. The place for second copies has to be a folder of its own."
    fi
    case "$(cd "$place" 2>/dev/null && pwd -P)/" in "$(pwd -P)"/*)
      skip "brain/ was not copied: $place is inside this project. The place for second copies has to be a folder of its own." ;;
    esac
    was=$(sed -n 's/^Written by just session-end, last on .*, from //p; s/^Written by just _vault-copy, last on .*, from //p' "$dest/about-this-copy.txt" 2>/dev/null || true)
    # A project that moved can leave a link at its old path: the marker names
    # that path and it is this very folder, so the two are compared as real
    # paths before the copy is refused (n-65acfc).
    if [ -n "$was" ] && [ "$was" != "$PWD" ] && [ -d "$was/brain" ] \
       && [ "$(cd "$was" 2>/dev/null && pwd -P)" != "$(pwd -P)" ]; then
      skip "brain/ was not copied: $dest holds the copy of the project in $was, and this folder has the same project name (a clone, a worktree, a duplicate). Nothing was written over it. If this folder is the real one, remove $dest/about-this-copy.txt and run just session-end again."
    fi
    # One copy at a time. A dead holder leaves the directory; a live one is left
    # to finish. Hourly does not wait and does not count the hour, so the next
    # command tries again.
    lock=$(git rev-parse --git-path ai-backbone.vault-lock 2>/dev/null || true)
    case "$lock" in *ai-backbone.vault-lock) ;; *) lock="" ;; esac
    if [ -n "$lock" ]; then
      took=0
      if mkdir "$lock" 2>/dev/null; then took=1
      else
        old=$(cat "$lock/pid" 2>/dev/null || true)
        live=0
        case "$old" in ""|*[!0-9]*) ;; *) if kill -0 "$old" 2>/dev/null; then live=1; fi ;; esac
        if [ "$live" -eq 0 ]; then rm -rf "$lock"; mkdir "$lock" 2>/dev/null && took=1; fi
      fi
      if [ "$took" -ne 1 ]; then
        if [ "$mode" = hourly ]; then exit 0; fi
        echo "brain/ was not copied: another copy is still running."; exit 0
      fi
      echo $$ > "$lock/pid"
      trap 'rm -rf "$lock"' EXIT
    fi
    [ -n "$stamp" ] && touch "$stamp" 2>/dev/null || true
    if ! mkdir -p "$dest/brain" 2>/dev/null || [ ! -w "$dest/brain" ]; then
      skip "brain/ was not copied: $dest cannot be written."
    fi
    full=1
    if ! rsync -a --exclude='.git' brain/ "$dest/brain/"; then
      full=0
      [ -n "$mode" ] || echo "brain/ was not copied in full to $dest/brain: what rsync said is above."
    fi
    repos=$(find brain -name .git -prune -print 2>/dev/null | tr '\n' ' ')
    n=0; names=""
    while IFS= read -r s; do
      [ -n "$s" ] || continue
      git check-ignore -q -- "$s" 2>/dev/null || continue
      # A link into brain/secrets/ is already in dest/brain/secrets/ as a file.
      if [ -L "$s" ]; then
        t=$(readlink "./$s"); t="${t#./}"
        case "$t" in brain/secrets/"$s"|*/brain/secrets/"$s") continue ;; esac
      fi
      mkdir -p "$dest/secrets/$(dirname "./$s")" && rsync -a "./$s" "$dest/secrets/$s" && { n=$((n+1)); names="$names $s"; }
    done < <(just _secret-files)
    project=$(grep -E '^\| *project *\|' AGENTS.md 2>/dev/null | head -1 | awk -F'|' '{print $3}' | sed 's/^ *//;s/ *$//')
    # Only a copy that landed rewrites the timestamp. A failed copy keeps the
    # old about-this-copy.txt, so a stale vault stays stale (n-a931f8).
    if [ "$full" -eq 1 ]; then
      {
        echo "${project:-$(basename "$PWD")}: the second copy of what git does not hold."
        echo "Written by just _vault-copy, last on $(date '+%Y-%m-%d %H:%M') on $(hostname 2>/dev/null || echo this machine), from $PWD"
        echo
        echo "brain/     the private vault as it was then. Secrets live in brain/secrets/."
        echo "           A file deleted in the project is still here."
        echo "secrets/   no longer written. A secret still outside brain/ is copied here as before."
        echo
        echo "On a new disk: get the project from GitHub, copy brain/ into it, then just secrets-to-brain"
        echo "(it leaves a link at each path). Put a file left in secrets/ back at the same path."
        echo "This file says when the copy was written."
        echo "Whether the folder has reached a cloud since is the drive's to say."
      } > "$dest/about-this-copy.txt"
    fi
    if [ "$mode" = hourly ]; then exit 0; fi
    if [ "$mode" = quiet ]; then
      if [ "$full" -eq 1 ]; then echo "brain/ copied to $dest/brain."
      else echo "brain/ was not copied in full to $dest/brain: what rsync said is above."; fi
      exit 0
    fi
    if [ "$full" -eq 1 ]; then echo "brain/ copied to $dest/brain as it is now. The copy is taken when this command runs: after writing today's entry, run just session-end once more."; fi
    if [ "$n" -gt 0 ]; then echo "Copied beside it, to secrets/, what git ignores and a lost disk would take:$names"; fi
    links=$(find brain -type l 2>/dev/null | while IFS= read -r l; do case "$(readlink "$l")" in (/*) printf '%s ' "$l" ;; esac; done)
    if [ -n "$links" ]; then echo "Copied as links only, not the files they point to outside brain/: $links(put the file itself in brain/ if the copy should hold it)."; fi
    if [ -n "$repos" ]; then echo "Left out: $repos(a synced folder is reported to damage a git repository, so its files were copied and its history was not)."; fi

# A line of `just doctor` that a person reads, in chat_lang (AGENTS.md section 0),
# the way `_msg` does it for save, undo and publish. The rows an agent acts on
# stay English; these are the ones that need the person: where the second copy
# is, a key in the wrong place, and how doctor ends.
[positional-arguments]
_doctor-msg key a="" b="" c="":
    #!/usr/bin/env bash
    lang=$(grep -E '^\| *chat_lang *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `'); lang="${lang:-en}"
    a="${2:-}"; b="${3:-}"; c="${4:-}"
    # Native Windows (spec 055): both moves below need WSL2, so say that and not the command.
    case "$(uname -s)" in
      MINGW*|MSYS*|CYGWIN*)
        case "$1" in
          key-where|secret-where)
            if [ "$lang" = tr ]; then echo "bu taşıma Windows'ta WSL2 ister (spec 055): projeyi WSL2 içinde aç"
            else echo "moving it needs WSL2 on Windows (spec 055): open the project inside WSL2"; fi
            exit 0 ;;
        esac ;;
    esac
    if [ "$lang" = tr ]; then
      case "$a" in 0) age="bir günden yeni" ;; *) age="$a günlük" ;; esac
      case "$1" in
        copy-none)        echo "brain/ klasörünün ikinci bir kopyası yok. Ajanına bir klasör söyle (bulut sürücüsünde bir klasör, ikinci bir disk); bu bilgisayar için bir kez sorulur."; exit 0 ;;
        copy-unreachable) echo "ikinci kopyaların yeri bulunamadı: $a  (takılı olmayan bir disk, oturumu kapalı bir sürücü?)"; exit 0 ;;
        copy-never)       echo "brain/ klasörünün ikinci kopyası henüz yazılmadı. just session-start ya da just session-end şuraya yazar: $a"; exit 0 ;;
        copy-age)         echo "brain/ klasörünün ikinci kopyası: $age, yeri $b"; exit 0 ;;
        copy-stale)       case "$b" in 1) age="1 günlük" ;; *) age="$b günlük" ;; esac; echo "$a: ikinci kopya $age, yeri $c"; exit 0 ;;
        key-outside)      echo "brain/ dışında bir anahtar ya da sertifika dosyası var:"; exit 0 ;;
        key-where)        echo "yeri brain/secrets/ (AGENTS.md bölüm 7); just secrets-to-brain taşır ve eski yerinde bir bağ bırakır"; exit 0 ;;
        key-missing)      echo "bir bağlantının dosyası yok:"; exit 0 ;;
        secret-file)      echo "gizli bir dosya hâlâ diskte:"; exit 0 ;;
        secret-where)     echo "just secrets-to-keystore işletim sisteminin anahtarlığına taşır"; exit 0 ;;
        settings-not-json)    echo ".claude/settings.json bozuk (bir yorum, sonda bir virgül?): Claude Code bu dosyayı okumaz, bu projenin oturum ayarları da onunla devre dışı kalır -> ajanın dosyayı düzeltir"; exit 0 ;;
        settings-not-object)  echo ".claude/settings.json JSON ama Claude Code'un beklediği biçimde değil ({ ile başlamalı): bu projenin oturum ayarları devre dışı kalır -> ajanın dosyayı düzeltir"; exit 0 ;;
        settings-attribution) echo '.claude/settings.json içindeki "attribution" ayarı yüzünden eski Claude Code sürümleri bu dosyayı hiç okumaz, bu projenin oturum ayarları da onunla devre dışı kalır -> ajanın onu şu biçime çevirir: "attribution": {"commit": "", "pr": "", "sessionUrl": false}'; exit 0 ;;
        completion-block) echo "$(printf '%s' "$a" | perl -pe 's{(^|, )}{$1~/}g'): bir Dart aracı (cli_completion) her yeni terminalde çalışan bir ## [Completion] bloğu ekledi. just doctor ona dokunmaz. İstenmediyse -> ajanın ## [Completion] ile ## [/Completion] arasını siler (hangi araç yazar: backbone-dev skill'i)"; exit 0 ;;
        end-ok)           echo "Gereken her şey kurulu."; exit 0 ;;
        end-missing)      echo "Eksik bir şey var. Yukarıdaki MISS satırlarını kur, ya da şunu çalıştır: sh .ai-backbone/setup.sh"; exit 0 ;;
        end-language)     echo "Omurganın kendi araçları tamam. Eksik olan, bu projenin dilinin istediği: Language başlığı altındaki MISS satırları her birinin nereden kurulacağını söylüyor. setup.sh bunları kurmaz; ajanın kurar."; exit 0 ;;
        end-both)         echo "setup.sh yalnızca omurganın kendi araçlarını kurar. Dilin istedikleri (Language altındaki MISS satırları) her satırın söylediği yerden kurulur."; exit 0 ;;
      esac
    fi
    case "$a" in 0) age="less than a day old" ;; 1) age="1 day old" ;; *) age="$a days old" ;; esac
    case "$1" in
      copy-none)        echo "brain/ has no second copy. Tell your agent a folder for it (a folder in a cloud drive, a second disk); it is asked once for this machine." ;;
      copy-unreachable) echo "the place for second copies is not there: $a  (a disk that is not plugged in, a drive that is not signed in?)" ;;
      copy-never)       echo "no second copy of brain/ written yet. just session-start or just session-end writes it to $a" ;;
      copy-age)         echo "second copy of brain/: $age, in $b" ;;
      copy-stale)       case "$b" in 1) age="1 day old" ;; *) age="$b days old" ;; esac; echo "$a: the second copy is $age, in $c" ;;
      key-outside)      echo "a key or certificate sits outside brain/:" ;;
      key-where)        echo "it belongs in brain/secrets/ (AGENTS.md section 7); just secrets-to-brain moves it and leaves a link at the old path" ;;
      key-missing)      echo "a link whose file is missing:" ;;
      secret-file)      echo "a secret file is still on disk:" ;;
      secret-where)     echo "just secrets-to-keystore moves it into the operating system's keystore" ;;
      settings-not-json)    echo ".claude/settings.json is broken (a comment, a trailing comma?): Claude Code does not read it, and this project's session settings are off with it -> your agent fixes the file" ;;
      settings-not-object)  echo ".claude/settings.json is JSON, but not the object Claude Code expects (it starts with {): this project's session settings are off -> your agent fixes the file" ;;
      settings-attribution) echo '.claude/settings.json sets "attribution" to true or false, so older Claude Code versions do not read the file at all, and this project'"'"'s session settings are off with it -> your agent changes it to: "attribution": {"commit": "", "pr": "", "sessionUrl": false}' ;;
      completion-block) echo "$(printf '%s' "$a" | perl -pe 's{(^|, )}{$1~/}g'): a Dart tool (cli_completion) added a ## [Completion] block that runs in every new terminal. just doctor leaves it alone. If nobody wanted it -> your agent deletes the lines from ## [Completion] to ## [/Completion] (which tool writes it: the backbone-dev skill)" ;;
      end-ok)           echo "Everything needed is installed." ;;
      end-missing)      echo "Something is missing. Install the MISS lines above, or run: sh .ai-backbone/setup.sh" ;;
      end-language)     echo "The backbone's own tools are all here. What is missing is what this project's language needs: the MISS lines under Language say where to get each one. setup.sh does not install those; your agent does." ;;
      end-both)         echo "setup.sh installs the backbone's own tools only. What the language needs (the MISS lines under Language) comes from where each line says." ;;
      *)                echo "$1" ;;
    esac

# The week's usage in full: the meter, this machine's tokens by day and model, the cap
[positional-arguments]
_budget *args:
    #!/usr/bin/env bash
    "$(just _py)" .ai-backbone/budget.py "$@"

# Raise this session's subagent cap after the person said yes: just _agent-cap 20 <the folder the refusal names>
[positional-arguments]
_agent-cap n dir:
    #!/usr/bin/env bash
    set -eu
    case "$1" in ""|*[!0-9]*) echo "The cap is a number: just _agent-cap 20 <folder>"; exit 1 ;; esac
    case "$2" in */ai-backbone-agents/*) ;; *) echo "Not a session folder: $2 (the refusal names it)"; exit 1 ;; esac
    mkdir -p "$2"; printf '%s\n' "$1" > "$2/cap"
    s=0; [ -f "$2/started" ] && s=$(wc -l < "$2/started" | tr -d ' ')
    echo "Subagent cap for this session: $1 ($s started so far). For every session on this machine: git config --global ai-backbone.agent-cap $1"

# Print "yes" when this repo is the backbone itself, nothing otherwise. Its
# README's title says so: "# AI Backbone", or "# ai-backbone" before 2026-12.
_is-backbone:
    @grep -qE '^# (ai-backbone|AI Backbone)' README.md 2>/dev/null && echo yes || true

# Print "yes" when this folder is the top of a git work tree, nothing otherwise.
#
# Asked of git, never of the folder. `[ -d .git ]` stood in nine places, and in a
# linked worktree `.git` is a file: `just save` sent an agent working in one away
# with "No git repo yet". And asked exactly: `git rev-parse --git-dir` also
# succeeds in a plain folder inside somebody else's repository, where the
# `git add -A` of a save would stage that whole repository (measured on git
# 2.55.0). `--show-cdup` prints nothing at the top of a work tree, linked or not,
# `../` below one, and fails outside.
_is-repo:
    @up=$(git rev-parse --show-cdup 2>/dev/null) && [ -z "$up" ] && echo yes || true

# Where the code lives (spec 047): "repo" when .ai-backbone/project.toml says
# layout = "shell", "." otherwise. A shell is a private folder with the public
# code in repo/, a git repository of its own the shell ignores. The language
# layers read the same line into their own code_dir variable (examples/
# stack-*.just), because a stack file must parse without this one; keep the
# two in step. A group recipe sets AI_BACKBONE_GROUP_NAME after validating it.
# Read with grep, not just's read(): that needs just 1.39.
_code-dir:
    @if [ "$(just _layout)" = group ] && [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then echo "repos/$AI_BACKBONE_GROUP_NAME"; elif grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"shell"' .ai-backbone/project.toml; then echo repo; else echo .; fi

# The private shell's shape; forks and group shells have many repos/<name>/.
_layout:
    @if grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"forks"' .ai-backbone/project.toml; then echo forks; elif grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"group"' .ai-backbone/project.toml; then echo group; elif grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"shell"' .ai-backbone/project.toml; then echo shell; else echo single; fi

# How this project numbers its versions (n-e7f8df): "semver" when the top of
# .ai-backbone/project.toml, above any [table], says versions = "semver";
# "calver" otherwise (spec 039). `just release` and doctor read it.
_versions:
    @if [ -f .ai-backbone/project.toml ]; then awk '/^[[:space:]]*\[/ { exit } /^[[:space:]]*versions[[:space:]]*=[[:space:]]*"semver"/ { f = 1 } END { print (f ? "semver" : "calver") }' .ai-backbone/project.toml; else echo calver; fi

_group-init:
    @if [ "$(just _layout)" = group ]; then "$(just _py)" .ai-backbone/groups.py init; fi

_group-names:
    @"$(just _py)" .ai-backbone/groups.py names

# Print the path of a local backbone: AI_BACKBONE, else a sibling ai-backbone up to three levels up. Exit 1 when none.
# On Windows the answer is C:/..., not /c/...: with MSYS_NO_PATHCONV=1 (Claude Code sets it) native git cannot open the second.
_backbone:
    #!/usr/bin/env bash
    src="${AI_BACKBONE:-}"
    if [ -z "$src" ]; then
      for up in .. ../.. ../../..; do
        if [ -f "$up/ai-backbone/.ai-backbone/manifest.txt" ]; then src="$up/ai-backbone"; break; fi
      done
    fi
    [ -n "$src" ] && [ -f "$src/.ai-backbone/manifest.txt" ] || exit 1
    cd -P "$src" && { pwd -W 2>/dev/null || pwd -P; }

# Bring the local backbone up to date with GitHub (a scheduled agent pushes there). Quiet unless something arrived or is in the way.
[positional-arguments]
_backbone-refresh src:
    #!/usr/bin/env bash
    just _backbone-level "$1" Backbone
    just _backbone-tag "$1"

# Bring a backbone clone level with GitHub: take what is new there, send the notes
# that never went out. There is one of these because there were three pulls, and
# each failed its own way: a clone one note ahead could never fast-forward again
# and said nothing, the backbone's session-start said "up to date" on top of a
# rebase it had left half done, and a refused push was called a dead network
# (all measured, 3.21.0). This one never leaves a rebase behind and never calls a
# clone current that it could not check. `who` is the voice: "GitHub" inside the
# backbone, which says everything; "Backbone" from a project, which is quiet
# when there is nothing to say. It never fails its caller.
[positional-arguments]
_backbone-level src who="Backbone":
    #!/usr/bin/env bash
    src="$1"; who="${2:-Backbone}"
    [ -z "${AI_BACKBONE_OFFLINE:-}" ] || exit 0
    g() { git -C "$src" "$@"; }
    g rev-parse --git-dir >/dev/null 2>&1 || exit 0
    g remote get-url origin >/dev/null 2>&1 || exit 0
    # [backbone] publish = false: the backbone never reads from or writes to
    # GitHub, so there is nothing to level.
    [ "$(just _backbone-publish "$src")" = no ] && exit 0
    if [ "$who" = GitHub ]; then loud=1; place="here"; stale=""
    else loud=""; place="in $src"; stale=" Until an agent clears it, what this project is compared with may be old."; fi
    gd=$(g rev-parse --git-dir 2>/dev/null); case "$gd" in /*|[A-Za-z]:*) ;; *) gd="$src/$gd" ;; esac
    # One at a time. Two sessions starting together (several agents of one
    # workflow each run session-start) rebased the same clone at once: measured,
    # that leaves a staged deletion of the newest note, or a note committed on a
    # detached HEAD, and the next note then removes a line on GitHub and says
    # "sent". The second one leaves quietly: the first is doing the work. A lock
    # older than ten minutes belongs to a run that died.
    lock="$gd/backbone-level.lock"
    if [ -z "${AI_BACKBONE_LOCK_HELD:-}" ]; then
      find "$lock" -maxdepth 0 -mmin +10 -exec rmdir {} \; 2>/dev/null || true
      mkdir "$lock" 2>/dev/null || exit 0
      trap 'rmdir "$lock" 2>/dev/null' EXIT
    fi
    # Notes kept here because GitHub could not be reached go out first (spec
    # 023): they are made in a side worktree and owe nothing to this checkout.
    o=$(just _notes-send "$src" 2>&1 || true); [ -z "$o" ] || printf '%s\n' "$o" | sed "s/^/$who: /"
    if [ -d "$gd/rebase-merge" ] || [ -d "$gd/rebase-apply" ] || [ -f "$gd/MERGE_HEAD" ]; then
      echo "$who: not brought up to date: a rebase or a merge was left half done $place. An agent finishes or aborts it before any other work.$stale"; exit 0
    fi
    if [ -n "$(g status --short)" ]; then
      echo "$who: not brought up to date: there is unsaved work $place. An agent saves it first (just save).$stale"; exit 0
    fi
    branch=$(g symbolic-ref -q --short HEAD 2>/dev/null || echo "no branch")
    # main first, as always. Then cloud, the branch the runs push to (spec 017),
    # tolerated when GitHub has none: an older remote, a project's stand-in.
    if ! g fetch -q origin +refs/heads/main:refs/remotes/origin/main 2>/dev/null; then
      if [ -n "$loud" ]; then echo "$who: not reachable right now."; fi
      exit 0
    fi
    g fetch -q origin +refs/heads/cloud:refs/remotes/origin/cloud 2>/dev/null || true
    has() { g merge-base --is-ancestor "$1" HEAD 2>/dev/null; }
    # Once cloud has been ahead of main for two days, every session hears it,
    # projects included: the one way a gate that stopped reaches a person's
    # agent. The oldest commit is measured, not the tip: the run merges main
    # into cloud daily, so the tip is never old while the same work waits.
    stuck() {
      local n oldest days
      g rev-parse -q --verify origin/cloud >/dev/null 2>&1 || return 0
      n=$(g rev-list --count origin/main..origin/cloud 2>/dev/null || echo 0)
      [ "${n:-0}" -gt 0 ] || return 0
      # The smallest date, not the last line: log order is the walk, not the clock.
      oldest=$(g log --no-merges --format=%ct origin/main..origin/cloud 2>/dev/null | awk 'NR == 1 || $1 < m { m = $1 } END { if (NR) print m }')
      [ -n "$oldest" ] || return 0
      days=$(( ( $(date +%s) - oldest ) / 86400 ))
      [ "$days" -ge 2 ] || return 0
      echo "$who: cloud is $n commit(s) ahead of main, the oldest $days days old, and the gate has not carried them: the last 'gate:' line in docs/routine-log.md on cloud says why."
    }
    # A scheduled run's checkout has no branch at all and is exactly what GitHub
    # has: main, or cloud with main merged in (step 4 of the brief). Telling an
    # agent nobody supervises, as its first fact of the day, that its tree is
    # not current would be untrue.
    if [ "$branch" = "no branch" ] && [ -n "$loud" ]; then
      if [ "$(g rev-parse HEAD 2>/dev/null)" = "$(g rev-parse -q --verify origin/main 2>/dev/null)" ] \
         || { has origin/main && g rev-parse -q --verify origin/cloud >/dev/null 2>&1 && has origin/cloud; }; then
        echo "$who: up to date (a checkout with no branch, as a scheduled run's is)."; stuck; exit 0
      fi
    fi
    # A clone on cloud is an attended session's: levelled with cloud by a merge
    # (a rebase would replay main's notes as twins) and never pushed from here,
    # because a push to cloud is a publish and the gate runs on it. From a
    # project it is left alone and named: what projects copy from it is
    # untested until it is back on main.
    if [ "$branch" = cloud ]; then
      if [ -z "$loud" ]; then
        echo "$who: not brought up to date: the backbone $place is on 'cloud', not on main, and what projects copy from it is untested until an agent there runs git checkout main.$stale"; stuck; exit 0
      fi
      if ! g rev-parse -q --verify origin/cloud >/dev/null 2>&1; then echo "$who: not brought up to date: GitHub has no cloud branch yet."; exit 0; fi
      target=origin/cloud; how=--no-rebase
    elif [ "$branch" != main ]; then
      echo "$who: not brought up to date: the backbone $place is on '$branch', not on main.$stale"; exit 0
    else
      target=origin/main; how=--rebase
    fi
    behind=$(g rev-list --count "HEAD..$target" 2>/dev/null || echo 0)
    ahead=$(g rev-list --count "$target..HEAD" 2>/dev/null || echo 0)
    # Note commits an older backbone left on main here (before spec 023 a note
    # was one) are lifted into the outbox and sent the new way: main is the
    # gate's to move, and a publish from main is refused. The tree is clean
    # (checked above), so nothing else is lost.
    if [ "$branch" = main ] && [ "${ahead:-0}" -gt 0 ] && [ "$(g log --format=%s "$target..HEAD" 2>/dev/null | grep -cv '^docs: backlog note' || true)" = 0 ]; then
      box=$(g rev-parse --git-path ai-backbone-notes-outbox 2>/dev/null); case "$box" in /*|[A-Za-z]:*) ;; *) box="$src/$box" ;; esac
      [ ! -s "$box" ] || [ -z "$(tail -c1 "$box")" ] || echo >> "$box"
      g diff "$target" HEAD -- docs/backlog.md 2>/dev/null | grep '^+- \[' | cut -c2- >> "$box"
      g reset -q --hard "$target"
      echo "$who: $ahead note commit(s) an older backbone left on main here were lifted into the outbox: notes travel on cloud now."
      o=$(just _notes-send "$src" 2>&1 || true); [ -z "$o" ] || printf '%s\n' "$o" | sed "s/^/$who: /"
      behind=$(g rev-list --count "HEAD..$target" 2>/dev/null || echo 0); ahead=0
    fi
    # Any commit that is ahead is somebody's saved, unpublished work (since spec
    # 023 a note is no longer a commit here): a project's session never rebases
    # that from outside. Whoever works there does, in their own.
    if [ "${behind:-0}" -gt 0 ] && [ "${ahead:-0}" -gt 0 ] && [ -z "$loud" ]; then
      echo "$who: $behind new commit(s) on GitHub, and $ahead saved but unpublished $place. Left as it is; the agent working there starts a session in it, which joins them.$stale"; exit 0
    fi
    if [ "${behind:-0}" -gt 0 ]; then
      old=$(g rev-parse HEAD)
      # git prints CONFLICT on stdout, so both streams go; the abort is what
      # keeps a failure from becoming the state the next session starts in.
      if g pull -q "$how" origin "${target#origin/}" >/dev/null 2>&1; then
        if [ -n "$loud" ]; then echo "$who: pulled $behind new commit(s) into the backbone:"; g log --format='  %h %s' -"$behind" "$target"
        else echo "$who: pulled $behind new commit(s) from GitHub into $src"; fi
        # The scheduled agent can edit its own brief and the files that hold it
        # back, and no hook looks at them. This machine is the first reader it
        # cannot reach, so this is where a change to them is said out loud.
        # A merge on cloud can bring back a backlog line union kept twice (spec 026).
        if [ "$how" = --no-rebase ]; then
          o=$(cd "$src" && just _backlog-mend 2>&1 || true); [ -z "$o" ] || printf '%s\n' "$o" | sed "s/^/$who: /"
        fi
        rails=$(g diff --name-only "$old" HEAD -- .ai-backbone/routine.md .ai-backbone/gate.sh .github/workflows .gitignore .claude/settings.json .pre-commit-config.yaml 2>/dev/null | tr '\n' ' ')
        if [ -n "$rails" ]; then echo "$who: what came in changed the scheduled agent's own guard rails: $rails-> an agent reads that change before anything is copied from it (just template-update)."; fi
      else
        g rebase --abort >/dev/null 2>&1 || true
        g merge --abort >/dev/null 2>&1 || true
        if [ -d "$gd/rebase-merge" ] || [ -d "$gd/rebase-apply" ] || [ -f "$gd/MERGE_HEAD" ]; then
          echo "$who: $behind new commit(s) on GitHub and $ahead $place do not fit together, and the rebase could not be taken back: it is half done $place. An agent finishes or aborts it before any other work.$stale"
        else
          echo "$who: $behind new commit(s) on GitHub and $ahead $place do not fit together. Nothing was changed; an agent joins them before any other work.$stale"
        fi
        exit 0
      fi
    fi
    ahead=$(g rev-list --count "$target..HEAD" 2>/dev/null || echo 0)
    if [ "${ahead:-0}" -gt 0 ]; then
      # Saved and not published, on purpose: a push is a public act, and it
      # stays the act of whoever works here (on cloud every push is that act:
      # the gate runs on it). Nothing is pushed from here: a note is no longer
      # a commit in this checkout (spec 023), and main is the gate's to move.
      if [ -n "$loud" ]; then echo "$who: $ahead commit(s) here are not on GitHub yet -> just publish"
      else echo "$who: $ahead commit(s) $place are saved but not published. The agent working there runs just publish."; fi
    elif [ "${behind:-0}" -eq 0 ] && [ -n "$loud" ]; then
      echo "$who: up to date."
    fi
    stuck
    exit 0

# What a backbone note may not carry, printed as the reason, or nothing (specs
# 023 and 024). Read from the letters alone, so it is small on purpose: a file
# under a project's numbered brain/ folders (brain/02-research/plan.md: a
# journal, a plan, a chat; brain/05-files by itself is the backbone's own word
# for the folder), an e-mail address (a last label of letters: uv@0.12.19 and
# actions/checkout@v7 are pins, git@github.com an address of a repository), a
# home folder (/Users/<name> is a name; /home/user, /home/runner and
# /home/ubuntu are the sandboxes the scheduled runs write from), and, given the
# backbone folder and the sender, the sender's own name and the name of any
# project next to the backbone on this machine (the folder, or the project row
# of its AGENTS.md: the backbone is public and knows no project). What is left
# must name a recipe (just <name>) or a file of the backbone, or a skill: the
# one shape of note the backbone can build from is "this should do that".
# Bytes are read as UTF-8, so a Turkish letter in a name is a letter.
# backbone-note runs it before anything is written; the suite runs it over the
# backlog itself.
[positional-arguments]
_note-check text src="" sender="":
    #!/usr/bin/env bash
    text="$1"; src="${2:-}"; sender="${3:-}"
    bad=$(printf '%s' "$text" | perl -CS -ne '
      if (m{brain[\\/]0\d[^\s\\/]*[\\/][^\s\\/]})                                     { print "a path into a project\x27s brain/ (a journal, a plan, a chat)"; exit }
      if (/(?<![\w.+-])(?!git@)[\w.+-]+@[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,}(?![\w-])/)  { print "an e-mail address"; exit }
      if (m{(?<![\w.-])(?:/Users|/home|[A-Za-z]:[\\/]Users)[\\/](?!(?:user|runner|runneradmin|ubuntu)(?![^\\/\s]))[^\\/\s]+}i) { print "a home folder"; exit }')
    if [ -n "$bad" ]; then printf '%s' "$bad"; exit 0; fi
    # A name, whole, in any case: "alpha" inside "alpha.dev" counts, inside
    # "alphabet" not.
    # The names come in as an argument (-CA decodes them as the text is
    # decoded; an environment variable would stay bytes), and both sides are
    # folded the same way first: İ and ı to i, then lower case, so a Turkish
    # capital in a name is the same letter in the note. A name is matched as
    # its letters with anything that is not a letter between them, so a
    # respelling (BlueKite, blue_kite, blue.kite) is the name too; a
    # look-alike letter from another alphabet is not caught.
    names_hit() { printf '%s' "$text" | perl -CSA -e 'use utf8; sub fold { my $x = shift; $x =~ s/İ/i/g; $x =~ s/ı/i/g; return lc $x } sub rx { my @c = grep { /[\p{L}\d]/ } split //, fold(shift); return join q{[^\p{L}\d]*}, map { quotemeta } @c } my @n = grep { length } split /\n/, $ARGV[0]; local $/; my $t = <STDIN>; $t =~ s{github\.com/[^/\s]+/ai-backbone(?:\.git)?}{ }gi; $t = fold($t); for my $n (@n) { my $r = rx($n); next unless length $r; if ($t =~ /(?<![\p{L}\d])$r(?![\p{L}\d])/) { print $n; exit } }' -- "$1"; }
    if [ -n "$sender" ] && [ -d "$sender" ]; then
      me=$(grep -m1 -E '^\| *project *\|' "$sender/AGENTS.md" 2>/dev/null | awk -F'|' '{print $3}' | sed 's/^ *//;s/ *$//')
      hit=$(names_hit "$(printf '%s\n%s\n' "$me" "$(basename "$sender")")")
      if [ -n "$hit" ]; then printf 'the name of this project (%s)' "$hit"; exit 0; fi
    fi
    if [ -n "$src" ] && [ -d "$src" ]; then
      hit=$(names_hit "$(just _sibling-names "$src")")
      if [ -n "$hit" ]; then printf 'the name of a project on this machine (%s)' "$hit"; exit 0; fi
      # The anchor: a recipe of the backbone as "just <name>", a file it
      # tracks (its path, its name, or a folder on its path), a skill as
      # "<name> skill", or the id of a backlog line (a decision: answers one).
      case "$text" in *n-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) exit 0 ;; esac
      tracked=$(if git -C "$src" rev-parse --git-dir >/dev/null 2>&1; then git -C "$src" ls-files; else sed 's/ -> .*//' "$src/.ai-backbone/manifest.txt" 2>/dev/null; fi)
      anchors=$( { [ -f "$src/.ai-backbone/core.just" ] && grep -oE '^_?[a-z][a-z0-9-]*( [^:]*)?:' "$src/.ai-backbone/core.just" | sed -E 's/^(_?[a-z][a-z0-9-]*).*/just \1/'
                   printf '%s\n' "$tracked"
                   printf '%s\n' "$tracked" | awk -F/ 'NF > 1 { p = ""; for (i = 1; i < NF; i++) { p = p (i > 1 ? "/" : "") $i; print p } }'
                   printf '%s\n' "$tracked" | awk -F/ '{print $NF}' | grep -E '\.'
                   ls "$src/.agents/skills" 2>/dev/null | sed 's/$/ skill/'; } | grep -v '^$' | sort -u)
      hit=$(names_hit "$anchors")
      if [ -z "$hit" ]; then printf 'no recipe (just <name>), file or skill of the backbone: say which one it is about'; exit 0; fi
    fi

# Who speaks in project-note, backbone-note and session-start: the folder the
# recipe runs in, or, in a group or forks shell (spec 048), the repository
# under repos/ the command was typed in (the argument, the invocation
# directory), or the one a group recipe or worker names in
# AI_BACKBONE_GROUP_NAME. In a shell the repository is the project; the shell
# is the umbrella folder that holds it, and its name is not the sender's.
[positional-arguments]
_note-sender inv="":
    #!/usr/bin/env bash
    here=$(pwd -P)
    if grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"(group|forks)"' .ai-backbone/project.toml; then
      inv=$(cd "${1:-.}" 2>/dev/null && pwd -P) || inv=""
      case "$inv/" in
        "$here"/repos/?*/*) r="${inv#"$here"/repos/}"; r="${r%%/*}"; [ -d "$here/repos/$r" ] && { printf '%s\n' "$here/repos/$r"; exit 0; } ;;
      esac
      g="${AI_BACKBONE_GROUP_NAME:-}"
      case "$g" in ""|.|..|*/*) ;; *) [ -d "$here/repos/$g" ] && { printf '%s\n' "$here/repos/$g"; exit 0; } ;; esac
    fi
    printf '%s\n' "$here"

# The backbone knows no project (spec 024): a commit in it may not name one of
# the projects next to it on this machine. The names are read from the machine
# by _sibling-names each time and stand nowhere in the backbone; on a machine
# with no projects next to it (the gate's runners, a scheduled run's sandbox)
# there is nothing to refuse. A project's own commits are not read: a project
# may name its neighbours. Run by the backbone's pre-commit hook on the added
# lines of the staged diff and on the names of the files it adds or renames,
# and by its commit-msg hook on the message (the file given as the argument).
# The backbone's own GitHub address is taken out of the text first: its owner
# is the maker, whom the backbone names (LICENSE), and a project on the
# machine may carry that name. The identity the gate commits as is not in the
# tree: it comes from the repository's Actions variables. The suite's own check over the
# tree matches names literally and whole; this matcher, blind to case and
# separators, is the stricter of the two and the one a commit meets.
[positional-arguments]
_no-project-names file="":
    #!/usr/bin/env bash
    [ -n "$(just _is-backbone)" ] || exit 0
    names=$(just _sibling-names "$PWD"); [ -n "$names" ] || exit 0
    if [ -n "${1:-}" ]; then what="message"; stream() { cat "$1"; }
    else what="commit"; stream() { git diff --cached --name-only -M --diff-filter=ACR -- . ':!LICENSE'; git diff --cached -U0 --text -- . ':!LICENSE' | grep '^+' | grep -v '^+++ [ab]/'; }; fi
    # A merge brings its other parent's lines and files along: against HEAD
    # alone, a merge of cloud into a pull request's branch that resolved a
    # conflict was refused for what cloud itself holds (n-c90b8e). With
    # MERGE_HEAD there, only a name or a line that no parent has is read.
    mh=$(git rev-parse --git-path MERGE_HEAD 2>/dev/null || true)
    if [ -z "${1:-}" ] && [ -n "$mh" ] && [ -s "$mh" ]; then
      added() {
        git diff --cached --name-only -M --diff-filter=ACR "$1" -- . ':!LICENSE' | sed 's/^/N	/'
        git diff --cached -U0 --text "$1" -- . ':!LICENSE' | perl -ne '
          if (/^diff --git /) { $h = 1; next }
          if ($h && /^\+\+\+ (?:b\/(.*)|\/dev\/null)$/) { $f = $1; next }
          if (/^@@/) { $h = 0; next }
          print "L\t$f\t$_" if !$h && /^\+/'
      }
      stream() {
        local d i=0 p; d=$(mktemp -d)
        for p in HEAD $(cat "$mh"); do added "$p" > "$d/$i"; i=$((i+1)); done
        perl -e '
          my ($first, @rest) = @ARGV; my @seen;
          for my $f (@rest) { my %c; open my $h, "<", $f or exit 1; $c{$_}++ while <$h>; push @seen, \%c }
          open my $h, "<", $first or exit 1;
          while (my $e = <$h>) {
            next if grep { !($_->{$e} && $_->{$e}--) } @seen;
            if ($e =~ /^N\t(.*)/s) { print $1 } elsif ($e =~ /^L\t[^\t]*\t(.*)/s) { print $1 }
          }' "$d"/*
        rm -rf "$d"
      }
    fi
    hit=$(stream "$@" | perl -CSA -ne '
      use utf8; sub fold { my $x = shift; $x =~ s/İ/i/g; $x =~ s/ı/i/g; return lc $x } sub rx { my @c = grep { /[\p{L}\d]/ } split //, fold(shift); return join q{[^\p{L}\d]*}, map { quotemeta } @c }
      BEGIN { @n = grep { length } split /\n/, $ARGV[0]; shift @ARGV }
      my $t = $_; $t =~ s{github\.com/[^/\s]+/ai-backbone(?:\.git)?}{ }gi; $t = fold($t);
      for my $n (@n) { my $r = rx($n); next unless length $r; if ($t =~ /(?<![\p{L}\d])$r(?![\p{L}\d])/) { $seen{$n}++ } }
      END { print join(", ", map { "$_ ($seen{$_} line(s))" } sort keys %seen) }' "$names")
    if [ -n "$hit" ]; then
      echo "Not committed: the backbone is public and knows no project, and this $what names a project next to it: $hit."
      echo "  Say 'a project', 'a Flutter project', 'the Rust project' instead (spec 024)."; exit 1
    fi

# Every project a backbone or a project can see on this machine, one line
# each: "<kind><TAB><folder>" (spec 022, 024, 048). kind is single (a project
# that carries .ai-backbone/core.just), shell (a group or forks shell: its
# .ai-backbone/project.toml says layout = "group" or "forks") or repo (one of a
# shell's repos/<name>/, the project itself: in a shell the repository is the
# project, and the shell only holds it). Looked for next to the anchor, one and
# two folders down, the way .ai-backbone/projects.sh looks; one folder higher,
# where a project made beside the umbrella folder sits (n-88393e); when the
# anchor sits in a shell's repos/, that shell and the folders beside it (the
# workspace, spec 048); and in the folders of brain/project-roots.txt. A
# shell's repositories come with it. The anchor itself and any backbone (its
# manifest and routine) are left out; a shell anchor's repositories are not.
# project-note and _sibling-names both read this; it is the one walker.
[positional-arguments]
_project-dirs anchor:
    #!/usr/bin/env bash
    a=$(cd "$1" 2>/dev/null && pwd -P) || exit 0
    base=$(dirname "$a"); up=$(dirname "$base")
    seen=$'\n'
    is_shell() { grep -qsE '^[[:space:]]*layout[[:space:]]*=[[:space:]]*"(group|forks)"' "$1/.ai-backbone/project.toml"; }
    is_bb() { [ -f "$1/.ai-backbone/manifest.txt" ] && [ -f "$1/.ai-backbone/routine.md" ]; }
    fresh() { case "$seen" in *$'\n'"$1"$'\n'*) return 1 ;; esac; seen="$seen$1"$'\n'; }
    one() {
      local d="${1%/}" r
      [ -f "$d/.ai-backbone/core.just" ] || return 0
      d=$(cd "$d" 2>/dev/null && pwd -P) || return 0
      fresh "$d" || return 0
      is_bb "$d" && return 0
      if is_shell "$d"; then
        [ "$d" = "$a" ] || printf 'shell\t%s\n' "$d"
        for r in "$d"/repos/*/; do
          [ -d "$r" ] || continue
          r=$(cd "$r" 2>/dev/null && pwd -P) || continue
          [ "$r" != "$a" ] && ! is_bb "$r" && fresh "$r" && printf 'repo\t%s\n' "$r"
        done
      elif [ "$d" != "$a" ]; then
        printf 'single\t%s\n' "$d"
      fi
    }
    one "$a"
    for d in "$base"/*/ "$base"/*/*/; do one "$d"; done
    if [ "$up" != "$base" ]; then
      for d in "$up"/*/; do one "$d"; done
      if is_shell "$up"; then one "$up"; ws=$(dirname "$up"); for d in "$ws"/*/; do one "$d"; done; fi
    fi
    # Extra roots stay on this machine (spec 033): brain/project-roots.txt,
    # one folder a line. The suite points AI_BACKBONE_PROJECT_ROOTS at a
    # fixture and does not read the real list.
    roots="${AI_BACKBONE_PROJECT_ROOTS:-$a/brain/project-roots.txt}"
    if [ -f "$roots" ]; then
      while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ""|\#*) continue ;; esac
        line="${line#"${line%%[![:space:]]*}"}"; line="${line%"${line##*[![:space:]]}"}"
        [ -d "$line" ] || continue
        line=$(cd "$line" && pwd -P)
        for d in "$line" "$line"/*/ "$line"/*/*/; do one "$d"; done
      done < "$roots"
    fi

# The projects next to a backbone folder, as _project-dirs finds them: the
# folder's name and the project row of its AGENTS.md, one per line, never the
# backbone's own name (an older adopt wrote it into projects' AGENTS.md rows).
# A group or forks shell's repositories are projects and named; the shell
# itself is the folder that holds them, a word like "forks" the backbone says
# all the time, and is not (spec 048). Read from the machine each time, kept
# nowhere (spec 024). A neighbour named with an everyday word makes that word
# unsayable in the backbone: name projects distinctly.
[positional-arguments]
_sibling-names src:
    #!/usr/bin/env bash
    # my-app is the guide's own example, and a newcomer's first project (spec 051).
    src=$(cd "$1" 2>/dev/null && pwd -P) || exit 0
    just _project-dirs "$src" | while IFS=$'\t' read -r kind d; do
      [ "$kind" = shell ] && continue
      basename "$d"
      grep -m1 -E '^\| *project *\|' "$d/AGENTS.md" 2>/dev/null | awk -F'|' '{print $3}' | sed 's/^ *//;s/ *$//'
    done | grep -v '^$' | grep -ivx -e ai-backbone -e my-app -e "$(basename "$src")" | LC_ALL=C sort -u   # one order on every machine: a Mac sorts by its locale
    # A clone that keeps a private list (brain/ is never committed) names what
    # it wants kept out too: a clone elsewhere on the machine has no projects
    # next to it, and the runners and the sandboxes have none at all.
    grep -v '^[[:space:]]*#' "$src/brain/private-names.txt" 2>/dev/null | grep -v '^$' || true

# Send the notes kept on this machine to GitHub's cloud (spec 023). One commit on
# top of what cloud has, made in a side worktree of the backbone folder: its own
# checkout is never touched, and main is never moved from a machine — the gate
# moves it, without the suite when cloud holds nothing else (gate.sh look). The
# hooks run on the commit as on any other, so a secret in a note is caught by
# gitleaks: a batch they refuse is sent one line per commit, and each line they
# refuse is set aside in .git/ai-backbone-notes-refused with their words in
# .git/ai-backbone-notes-refused.log, never to GitHub and never in the way of the
# next note. A clone with no hooks sends nothing, since nothing there would
# catch one. The kept notes are .git/ai-backbone-notes-outbox, one line each;
# the batch being sent is moved to a file of its own first, so a line another
# project appends meanwhile is never deleted with it (measured: a lock cleared
# as stale let two senders in, and the second's line was lost), and a line
# cloud already has (a push that landed while its answer was lost) is not sent
# twice. A push GitHub refuses because this account cannot write to the
# backbone's repository (a contributor's clone, issue #62) is said once, with
# the fork path, and marked in .git/ai-backbone-notes-no-access with the origin
# it was refused by: later sessions leave the box alone instead of saying "not
# sent" every time, until the mark is removed or origin changes. Quiet when
# nothing is kept; never fails its caller.
[positional-arguments]
_notes-send src:
    #!/usr/bin/env bash
    set -uo pipefail
    src="$1"
    g() { git -C "$src" "$@"; }
    g rev-parse --git-dir >/dev/null 2>&1 || exit 0
    gd=$(g rev-parse --git-dir 2>/dev/null); case "$gd" in /*|[A-Za-z]:*) ;; *) gd="$src/$gd" ;; esac
    box=$(g rev-parse --git-path ai-backbone-notes-outbox 2>/dev/null) || exit 0
    case "$box" in /*|[A-Za-z]:*) ;; *) box="$src/$box" ;; esac
    refused="${box%-outbox}-refused"
    noaccess="${box%-outbox}-no-access"
    # [backbone] publish = false: no note reaches GitHub, and nothing here
    # fetches or pushes. A note written now is already in docs/backlog.md;
    # one kept from before waits in the box until the setting changes.
    if [ "$(just _backbone-publish "$src")" = no ]; then
      [ -s "$box" ] && echo "kept local: $(grep -c '' "$box" | tr -d ' ') note(s) wait in $box; [backbone] publish = false keeps them on this machine."
      exit 0
    fi
    # A run killed mid-send left its batch behind: back into the box once it is
    # ten minutes old (a live sender's batch is left alone).
    for old in "$box".sending.*; do
      [ -f "$old" ] || continue
      if [ -n "$(find "$old" -mmin +10 2>/dev/null)" ]; then cat "$old" >> "$box"; rm -f "$old"; fi
    done
    g worktree prune >/dev/null 2>&1 || true
    [ -s "$box" ] || exit 0
    n=$(grep -c '' "$box" | tr -d ' ')
    kept="$n note(s) wait in $box; they go out with the next note or the next session."
    if [ -n "${AI_BACKBONE_OFFLINE:-}" ]; then echo "not sent: offline mode is on. $kept"; exit 0; fi
    url=$(g remote get-url origin 2>/dev/null) || exit 0
    # Refused once for want of access to this origin, and said then: no retry.
    if [ -f "$noaccess" ]; then
      [ "$(cat "$noaccess" 2>/dev/null)" = "$url" ] && exit 0
      rm -f "$noaccess"
    fi
    hooks=$(g rev-parse --git-path hooks 2>/dev/null); case "$hooks" in /*|[A-Za-z]:*) ;; *) hooks="$src/$hooks" ;; esac
    if [ ! -x "$hooks/pre-commit" ]; then echo "not sent: the backbone in $src has no git hooks, so nothing would catch a secret in a note before it reached GitHub (an agent there runs just hooks-install). $kept"; exit 0; fi
    if ! heads=$(g ls-remote --heads origin cloud 2>/dev/null); then echo "not sent: GitHub not reachable. $kept"; exit 0; fi
    if [ -z "$heads" ]; then echo "not sent: GitHub has no cloud branch, and notes travel on cloud (spec 017). $n note(s) wait in $box until it has one."; exit 0; fi
    lock="$gd/backbone-level.lock"
    sending="$box.sending.$$"
    mv "$box" "$sending" 2>/dev/null || exit 0
    wt=""
    drop() { [ -n "$wt" ] || return 0; g worktree remove --force "$wt" >/dev/null 2>&1 || rm -r "$wt" 2>/dev/null || true; rm -f "$wt.todo" "$wt.bad"; rmdir "$(dirname "$wt")" 2>/dev/null || true; g worktree prune >/dev/null 2>&1 || true; wt=""; }
    # What did not go out returns to the box, ahead of what came in meanwhile.
    back() { [ -f "$sending" ] || return 0; { cat "$sending"; if [ -f "$box" ]; then cat "$box"; fi; } > "$sending.new" && mv "$sending.new" "$box"; rm -f "$sending"; }
    trap 'drop; back' EXIT
    said=""
    # A hook may tidy the file on the first try; the second try takes the tidy file.
    commit2() { local t; for t in 1 2; do git -C "$wt" add docs/backlog.md; if said=$(git -C "$wt" commit -q -m "docs: backlog note" 2>&1); then return 0; fi; done; return 1; }
    for try in 1 2; do
      [ -d "$lock" ] && touch "$lock" 2>/dev/null
      if ! g fetch -q origin +refs/heads/cloud:refs/remotes/origin/cloud 2>/dev/null; then echo "not sent: GitHub not reachable. $kept"; exit 0; fi
      # Native git and bash must mean one folder: under MSYS_NO_PATHCONV=1 (Claude Code
      # on Windows) git reads /tmp/... as C:\tmp\..., and the note was called refused.
      wt=$(mktemp -d); wt="$(cygpath -m "$wt" 2>/dev/null || printf %s "$wt")/cloud"
      if ! g worktree add --detach "$wt" origin/cloud >/dev/null 2>&1; then echo "not sent: a side checkout of $src could not be made (git worktree add). $kept An agent in the backbone looks at why."; exit 0; fi
      f="$wt/docs/backlog.md"; mkdir -p "$wt/docs"
      [ -f "$f" ] || printf '# Backlog\n\nWhat the backbone should do next, one line each, from `just backbone-note` in\nany project and from the scheduled runs. Open lines only: a built line is\nremoved, and the CHANGELOG entry is its record. A line carries a date and an\nid (n-XXXXXX), never a project'"'"'s name: the backbone knows no project (spec 024).\n' > "$f"
      [ -z "$(tail -c1 "$f")" ] || echo >> "$f"
      todo="$wt.todo"; : > "$todo"
      while IFS= read -r l; do [ -n "$l" ] || continue; grep -qFx -- "$l" "$f" || printf '%s\n' "$l" >> "$todo"; done < "$sending"
      if [ ! -s "$todo" ]; then rm -f "$sending"; echo "sent    $n note(s) to GitHub, on cloud: they were there already, from a push whose answer was lost."; exit 0; fi
      sent=$(grep -c '' "$todo" | tr -d ' '); bad=0
      cat "$todo" >> "$f"
      if ! commit2; then
        # The hooks refused the batch: each line on its own, so that the one
        # they refuse stops no other. A refused line leaves the batch for good.
        git -C "$wt" checkout -q HEAD -- docs/backlog.md
        sent=0; : > "$wt.bad"
        while IFS= read -r l; do
          [ -z "$(tail -c1 "$f")" ] || echo >> "$f"; printf '%s\n' "$l" >> "$f"
          if commit2; then sent=$((sent+1))
          else git -C "$wt" checkout -q HEAD -- docs/backlog.md; printf '%s\n' "$l" >> "$wt.bad"; printf '%s\n' "$l" >> "$refused"; printf '%s\n' "$said" >> "$refused.log"; bad=$((bad+1)); fi
        done < "$todo"
        if [ "$bad" -gt 0 ]; then grep -Fxvf "$wt.bad" "$sending" > "$sending.new" 2>/dev/null || true; mv "$sending.new" "$sending"; fi
        if [ "$sent" -eq 0 ]; then
          rm -f "$sending"
          echo "not sent: the backbone's own checks refused every note. What they said:"
          printf '%s\n' "$said" | grep -v '^[[:space:]]*$' | tail -8 | sed 's/^/    /'
          echo "$bad note(s) are set aside in $refused and never go to GitHub (a secret never goes on a public file); their words are in $refused.log. To send one again after fixing it, move its line back into $box."
          exit 0
        fi
      fi
      [ -d "$lock" ] && touch "$lock" 2>/dev/null
      if pushed=$(git -C "$wt" push -q origin HEAD:refs/heads/cloud 2>&1); then
        rm -f "$sending"
        aside=""; [ "$bad" -gt 0 ] && aside=" $bad refused by the checks and set aside in $refused (their words: $refused.log), never to GitHub."
        echo "sent    $sent note(s) to GitHub, on cloud: the gate carries them to main with its next green run, and the backbone here takes them at a later session.$aside"
        exit 0
      fi
      # GitHub's words for a push this account may not make, over https or ssh.
      if printf '%s\n' "$pushed" | grep -qiE 'permission to .* denied|returned error: 403|write access to repository not granted'; then
        printf '%s\n' "$url" > "$noaccess"
        slug=$(printf '%s' "$url" | sed -E 's#^[a-z+]+://([^@/]*@)?[^/]+/##; s#^[^@:/]+@[^:]+:##; s#\.git$##')
        echo "not sent: GitHub refused the push: this account cannot write to $slug. $n note(s) wait in $box, and later notes and sessions leave them there instead of trying again."
        echo "  To send them, turn the box into an issue from your own fork, in a forks shell: just fork-draft <fork> issue $slug \"Backbone notes\" $box, then just fork-approve <fork> issue and just fork-post <fork> issue."
        echo "  Once this account can write there, remove $noaccess and the next note or session sends them."
        exit 0
      fi
      drop
    done
    echo "not sent: GitHub would not take it just now (cloud moved twice while this ran, or the push was refused). $kept"

# A scheduled agent can push commits but sometimes not tags. Tag the version in
# core.just on GitHub when it is not there yet. Best effort: it never fails its caller.
[positional-arguments]
_backbone-tag src:
    #!/usr/bin/env bash
    src="$1"
    [ -z "${AI_BACKBONE_OFFLINE:-}" ] || exit 0
    [ -d "$src/.git" ] || exit 0
    git -C "$src" remote get-url origin >/dev/null 2>&1 || exit 0
    # [backbone] publish = false: no tag is sent to GitHub.
    [ "$(just _backbone-publish "$src")" = no ] && exit 0
    # Both the version and the commit are what GitHub's main has, never this
    # folder's files or HEAD: a version bumped in unsaved work was tagged on the
    # commit before it, and a saved, unpublished one was uploaded under its tag
    # (both measured, 3.21.0). A tag on GitHub cannot be taken back by the person.
    # Since spec 017 the gate on GitHub tags at the carry, from the same line of
    # the same commit; this is the backstop for the days it is off, and whichever
    # of the two is first wins, the other finds the tag and leaves it.
    v=$( ( cd "$src" && MSYS_NO_PATHCONV=1 git show origin/main:.ai-backbone/core.just ) 2>/dev/null | grep -m1 -oE 'version [0-9]+\.[0-9]+\.[0-9]+' | awk '{print $2}')
    [ -n "$v" ] || exit 0
    # GitHub is what counts, not this machine. A tag that exists only here means
    # an earlier push was refused, so try it again instead of giving up for good.
    # No answer at all is not a refusal: say nothing and try at the next session.
    there=$(git -C "$src" ls-remote --tags origin "refs/tags/v$v" 2>/dev/null) || exit 0
    [ -z "$there" ] || exit 0
    git -C "$src" rev-parse -q --verify "refs/tags/v$v" >/dev/null 2>&1 || git -C "$src" tag "v$v" origin/main 2>/dev/null || exit 0
    if git -C "$src" push -q origin "v$v" 2>/dev/null; then
      echo "Backbone: tagged v$v on GitHub."
    else
      echo "Backbone: v$v is tagged here, but GitHub would not take the tag. Nothing is lost; it is tried again next time."
    fi
    exit 0

# Print "from<TAB>to" for every entry of one manifest section: project | seed | backbone
[positional-arguments]
_manifest file section:
    @awk -v s="[$2]" '/^\[/ {on=($0==s); next} on && !/^#/ && NF { n=split($0, a, / -> /); print a[1] "\t" (n>1 ? a[2] : a[1]) }' "$1"

# Native Windows (Git Bash) runs the daily commands; these recipes need WSL2
# (spec 055): a worker there would run with no sandbox, and the keystore, the
# fleet's dispatcher and the vault copy are written for Linux and macOS. One
# line and exit 2, before the recipe has changed a file.
[no-exit-message]
[positional-arguments]
_requires-wsl what:
    #!/usr/bin/env bash
    case "$(uname -s)" in
      MINGW*|MSYS*|CYGWIN*)
        echo "just $1 needs WSL2 on Windows: open the project inside WSL2 (Debian or Ubuntu, in the Linux file system) and run it there. (spec 055)" >&2
        exit 2 ;;
    esac

# Print the Python that runs upstream.py. It reads TOML with tomllib, which came
# in Python 3.11, and a Mac's own python3 is 3.9. uv already keeps a newer one for
# prek and graphify, and finds it without downloading anything. A cache directory
# that refuses its lock is not a missing interpreter: the same find is asked once
# more with no cache. After that python3, python and py -3 are asked, each answer
# run once to see its version (a Windows install has python and py, and python3 may
# be the Microsoft Store's stub, which exits 49). A drive-letter answer, uv's and
# py's on Windows, goes through cygpath -u where Git Bash has it, so the line is a
# path this shell can run. With no 3.11 anywhere the first Python 3 that runs
# answers, and with none the word python3. fleet.sh asks this recipe too (issue #18).
_py:
    @for min in 11 0; do \
      for src in uv python3 python py; do \
        case "$src" in \
          uv) { [ "$min" = 11 ] && command -v uv >/dev/null 2>&1; } || continue; \
              c=$(uv python find '>=3.11' --no-project --no-python-downloads 2>/dev/null || UV_NO_CACHE=1 uv python find '>=3.11' --no-project --no-python-downloads 2>/dev/null || true) ;; \
          py) command -v py >/dev/null 2>&1 || continue; \
              c=$(py -3 -c 'import sys; print(sys.executable)' 2>/dev/null || true) ;; \
          *) c=$(command -v "$src" 2>/dev/null || true) ;; \
        esac; \
        c=$(printf '%s' "$c" | tr -d '\r'); \
        [ -n "$c" ] || continue; \
        case "$c" in [A-Za-z]:*) if command -v cygpath >/dev/null 2>&1; then c=$(cygpath -u "$c"); fi ;; esac; \
        if "$c" -c "import sys; sys.exit(0 if sys.version_info >= (3, $min) else 1)" >/dev/null 2>&1; then echo "$c"; exit 0; fi; \
      done; \
    done; \
    echo python3

# The tools row of AGENTS.md section 0 (default: all)
_tools:
    @{ grep -E '^\| *tools *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `'; } | grep . || echo all

# A stable hash of one skill folder. Same bytes on every machine: relative
# paths with forward slashes, file contents, no timestamps (spec 033).
[positional-arguments]
_skill-sum dir:
    #!/usr/bin/env bash
    set -euo pipefail
    # cksum of "relative-path bytes", paths sorted, so every machine hashes the
    # same tree the same way.
    ( cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do
        printf '%s ' "${f#./}"
        cksum "$f"
      done ) | cksum | awk '{print $1}'

# Whether the disk under a folder ignores letter case ("yes", or nothing). Asked
# of the disk, not of the system's name: a macOS volume may be either, and so
# may a Windows folder. It makes a file with a lower-case name there and looks
# for it under the upper-case one. Spec 055 row F5. dir is relative to the
# project root (just runs a recipe in the justfile's folder, not where it was
# called from), so a caller passes "." or ".claude", never a path of its own.
[positional-arguments]
_fs-ci dir=".":
    #!/usr/bin/env bash
    d="${1:-.}"
    f=$(mktemp "$d/.casep.XXXXXX" 2>/dev/null) || exit 0
    trap 'rm -f "$f"' EXIT
    b=$(basename "$f"); alt=$(printf '%s' "$b" | tr 'a-z' 'A-Z')
    if [ "$alt" != "$b" ] && [ -e "$d/$alt" ]; then echo yes; fi

# "on" when the project's fleet config turns the desk skill on (DESK=on in
# .ai-backbone/fleet.conf, spec 050 task 6), else "off". Read as text, never
# sourced: the last DESK= line, its comment and quotes left out.
_desk:
    #!/usr/bin/env bash
    v=$(sed -n 's/^[[:space:]]*DESK=//p' .ai-backbone/fleet.conf 2>/dev/null | tail -1 | sed 's/[[:space:]]#.*//' | tr -d "\"' \t")
    if [ "$v" = on ]; then echo on; else echo off; fi

# Claude's skill copies, and the record of which ones this recipe wrote
# (.claude/skills/.ai-backbone-owned: "name hash" per line). A copy whose
# source is gone is removed only when it still matches that hash. A copy
# someone edited, or one this recipe never recorded, is named and left —
# except that a copy made before the record existed is adopted when it is a
# version of the source this project's own history holds, or when the save
# that last touched it is a backbone update (n-939129).
# Links are replaced by copies so every generated file stands on its own.
# mode=check prints what apply would change and exits 1 when a sync is due;
# a kept copy is named and is not a failure, because sync will not overwrite it.
[positional-arguments]
_sync-skill-copies mode="apply":
    #!/usr/bin/env bash
    set -euo pipefail
    mode="${1:-apply}"
    own=".claude/skills/.ai-backbone-owned"
    tools=$(just _tools)
    case ",$tools," in *,all,*|*,claude,*) on=1 ;; *) on=0 ;; esac
    sum() { just _skill-sum "$1"; }
    owned() { if [ -f "$own" ]; then awk -v n="$1" '$1==n {print $2; exit}' "$own"; fi; return 0; }
    bad=0
    new=$(mktemp)
    remember() { printf '%s %s\n' "$1" "$2" >> "$new"; }
    sources=" "
    if [ -d .agents/skills ]; then
      for d in .agents/skills/*/; do
        [ -d "$d" ] || continue
        sources="$sources$(basename "$d") "
      done
    fi
    is_src() { case "$sources" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
    # A disk that ignores letter case holds .claude/skills/team and
    # .claude/skills/Team as one folder. A skill folder renamed by case alone
    # is then still its own source, and its copy is moved to the new case, not
    # taken for one whose source is gone (which would delete it).
    ci=$(just _fs-ci .claude 2>/dev/null || true)
    [ -d .claude ] || ci=""
    same_src() {
      local n="$1" s lower; [ -n "$ci" ] || return 1
      lower=$(printf '%s' "$n" | tr 'A-Z' 'a-z')
      for s in $sources; do
        [ "$s" != "$n" ] && [ "$(printf '%s' "$s" | tr 'A-Z' 'a-z')" = "$lower" ] && { echo "$s"; return 0; }
      done
      return 1
    }
    rename_copy() {
      local old="$1" new="$2"
      mv ".claude/skills/$old" ".claude/skills/$old.case-tmp" && mv ".claude/skills/$old.case-tmp" ".claude/skills/$new"
      if [ -f "$own" ]; then
        awk -v o="$old" -v n="$new" '$1==o {$1=n} {print}' "$own" > "$own.tmp" && mv "$own.tmp" "$own"
      fi
      # git on such a disk does not see a rename by case alone (core.ignorecase)
      if [ -n "$(git ls-files -- ".claude/skills/$old" 2>/dev/null)" ]; then
        if ! { git rm -r -q --cached -- ".claude/skills/$old" 2>/dev/null && git add -- ".claude/skills/$new" 2>/dev/null; }; then
          echo "  warning: git could not move .claude/skills/$old to .claude/skills/$new in the index; git status still shows the old case"
        fi
      fi
      echo "  renamed .claude/skills/$old to .claude/skills/$new (the source folder changed case)"
    }
    # The desk skill is the fleet's (spec 050 task 6) and off unless the project
    # turns it on: with DESK=on missing from its fleet.conf it is no source, so no
    # copy is made, and a copy made while it was on is removed like one whose
    # source is gone.
    if [ "$(just _desk)" != on ]; then sources=${sources/ desk / }; fi
    # A copy made by an earlier version of sync-rules is not in the record, and
    # every one of those stayed frozen while .agents/skills moved on (n-939129).
    # It is adopted when it is exactly one version of the source this project's
    # own history holds — a version the backbone shipped — or when the save that
    # last touched it is a backbone update. Only a copy with nothing unsaved in
    # it: an edit nobody committed is a person's, and is never thrown away.
    tree_of() {
      git ls-tree -r "$1" -- "$2" 2>/dev/null | awk -v p="$2/" '
        BEGIN { FS = "\t" }
        NF >= 2 && index($2, p) == 1 { print $1, substr($2, length(p) + 1) }'
    }
    adoptable() {
      local n="$1" copy c
      git rev-parse -q --verify HEAD >/dev/null 2>&1 || return 1
      [ -z "$(git status --porcelain -- ".claude/skills/$n" 2>/dev/null)" ] || return 1
      case "$(git log -1 --format=%s -- ".claude/skills/$n" 2>/dev/null)" in
        "chore: backbone"*|"chore(backbone)"*) return 0 ;;
      esac
      copy=$(tree_of HEAD ".claude/skills/$n")
      [ -n "$copy" ] || return 1
      for c in $(git log -n 50 --format=%H -- ".agents/skills/$n" 2>/dev/null); do
        [ "$(tree_of "$c" ".agents/skills/$n")" = "$copy" ] && return 0
      done
      return 1
    }
    # One source skill: copy it, or keep a copy we did not write.
    one() {
      local n="$1" src=".agents/skills/$1" dest=".claude/skills/$1" prev cur
      if [ -L "$dest" ] || [ -f "$dest" ]; then
        if [ "$mode" = check ]; then echo ".claude/skills/$n is out of date. Run just sync-rules, then stage the result."; bad=1; return; fi
        rm -rf "$dest"
      fi
      if [ ! -d "$dest" ]; then
        if [ "$mode" = check ]; then echo ".claude/skills/$n is out of date. Run just sync-rules, then stage the result."; bad=1; return; fi
        mkdir -p .claude/skills
        cp -R "$src" "$dest"
        remember "$n" "$(sum "$dest")"
        echo "  copied .claude/skills/$n"
        return
      fi
      if diff -rq "$src" "$dest" >/dev/null 2>&1; then
        remember "$n" "$(sum "$dest")"
        return
      fi
      prev=$(owned "$n")
      cur=$(sum "$dest")
      if [ -n "$prev" ] && [ "$cur" = "$prev" ]; then
        if [ "$mode" = check ]; then echo ".claude/skills/$n is out of date. Run just sync-rules, then stage the result."; bad=1; return; fi
        rm -rf "$dest"
        cp -R "$src" "$dest"
        remember "$n" "$(sum "$dest")"
        echo "  copied .claude/skills/$n"
        return
      fi
      if [ -n "$prev" ]; then echo "  kept .claude/skills/$n (edited since it was generated)"; remember "$n" "$prev"
      elif adoptable "$n"; then
        if [ "$mode" = check ]; then echo ".claude/skills/$n is out of date. Run just sync-rules, then stage the result."; bad=1; return; fi
        rm -rf "$dest"
        cp -R "$src" "$dest"
        remember "$n" "$(sum "$dest")"
        echo "  copied .claude/skills/$n (an earlier version left it, adopted)"
      else echo "  kept .claude/skills/$n (not a recorded generated copy)"; fi
    }
    if [ "$on" = 1 ] && [ -n "$ci" ] && [ -d .claude/skills ]; then
      for d in .claude/skills/*/; do
        [ -d "$d" ] || continue
        n=$(basename "$d")
        if is_src "$n"; then continue; fi
        if m=$(same_src "$n"); then
          if [ "$mode" = check ]; then echo ".claude/skills/$n is out of date. Run just sync-rules, then stage the result."; bad=1; continue; fi
          rename_copy "$n" "$m"
        fi
      done
    fi
    if [ "$on" = 1 ]; then
      mkdir -p .claude/skills
      for d in .agents/skills/*/; do
        [ -d "$d" ] || continue
        is_src "$(basename "$d")" || continue
        one "$(basename "$d")"
      done
    fi
    if [ -d .claude/skills ]; then
      for d in .claude/skills/*/; do
        [ -d "$d" ] || continue
        n=$(basename "$d")
        if [ "$on" = 1 ] && is_src "$n"; then continue; fi
        if [ "$on" = 1 ] && [ "$mode" = check ] && same_src "$n" >/dev/null; then continue; fi
        prev=$(owned "$n")
        cur=$(sum "$d")
        if [ -n "$prev" ] && [ "$cur" = "$prev" ]; then
          if [ "$mode" = check ]; then echo ".claude/skills/$n is a generated copy whose source is gone. Run just sync-rules, then stage the result."; bad=1; continue; fi
          rm -rf "$d"
          echo "  removed .claude/skills/$n"
        elif [ -n "$prev" ]; then
          echo "  kept .claude/skills/$n (edited since it was generated)"
          remember "$n" "$prev"
        else
          echo "  kept .claude/skills/$n (not a recorded generated copy)"
        fi
      done
    fi
    if [ "$mode" = apply ]; then
      mkdir -p .claude/skills
      sort -k1,1 -u "$new" > "$own"
    fi
    rm -f "$new"
    [ "$mode" = check ] && exit "$bad" || true

# Exit 1 with a message when a rule copy or skill copy is out of date (used by the pre-commit hook)
_rules-check:
    #!/usr/bin/env bash
    tools=$(just _tools)
    has() { case ",$tools," in *,all,*|*,"$1",*) return 0 ;; *) return 1 ;; esac; }
    bad=0
    for pair in "copilot:.github/copilot-instructions.md" "junie:.junie/guidelines.md"; do
      t="${pair%%:*}"; f="${pair#*:}"
      if has "$t"; then
        if [ ! -f "$f" ] || ! tail -n +5 "$f" | diff -q - AGENTS.md >/dev/null 2>&1; then
          echo "$f is out of date. Run just sync-rules, then stage the result."; bad=1
        fi
      fi
    done
    if ! just _sync-skill-copies check; then bad=1; fi
    exit $bad

# A limit accepted on purpose, so that a close reading does not report it as a
# bug. "English" is tested as "no letter outside ASCII", because that is what a
# line of shell can test: a language cannot be told from its letters. Turkish
# typed without its own letters ("fix: kayit ekrani duzeltildi") passes, an
# English word that carries one ("naïve") is refused, and arrows and other signs
# are not letters and pass (all three measured 2026-09-19). The check is here for
# one slip: an agent that talks Turkish with the maintainer writes the commit
# message in Turkish out of habit, and that arrives with ç ğ ı ş in it. The rule
# itself is AGENTS.md section 2, which the agent reads. Telling languages apart
# would take a word list or a detector: a dependency, for a rule already written.
# One way through, for a proper noun (spec 022): a name in quotes — '…', "…",
# `…`, ‘…’ or “…”, forty characters at most, opened after a space and closed
# before one or a sign — is not read, so "feat: add the 'Kırmızı Balık' game"
# passes. The scope in brackets is read like the rest. What is left after a
# quote must still hold two letters in a row, so a Turkish sentence put in
# quotes whole ("fix: 'oyun açılmıyor'") is refused, and so is one without
# quotes. That is a guess, not a reading: a sentence in quotes with one English
# word beside it passes, and AGENTS.md is what forbids it. An apostrophe inside
# a word (don't) opens nothing.
#
# Used by the commit-msg hook: the first line is English and starts with its kind
[positional-arguments]
_commit-msg-check file:
    #!/usr/bin/env bash
    m=$(head -1 "$1")
    case "$m" in Merge\ *|Revert\ *|fixup!*|squash!*) exit 0 ;; esac
    if ! printf '%s' "$m" | grep -qE '^(feat|fix|docs|chore|test|refactor|style|perf|build|ci|revert)(\([^)]*\))?!?: '; then
      echo "Start the commit message with its kind: feat: fix: docs: chore: test: refactor: style:"
      echo "  (just save adds 'chore: ' for you when you leave it out)"; exit 1
    fi
    if ! printf '%s' "$m" | perl -CS -ne '
        s/^[a-z]+(?:\(([^)]*)\))?!?: //;
        exit 1 if ($1 // "") =~ /(?=[^\x00-\x7F])\p{L}/;
        my $q = qr/\x27[^\x27\n]{1,40}\x27|\x22[^\x22\n]{1,40}\x22|\x60[^\x60\n]{1,40}\x60|\x{2018}[^\x{2019}\n]{1,40}\x{2019}|\x{201C}[^\x{201D}\n]{1,40}\x{201D}/;
        my $n = s/(?<![^\s(\[])(?:$q)(?![^\s).,;:!?\]])/ /g;
        exit 1 if /(?=[^\x00-\x7F])\p{L}/;
        exit 1 if $n && !/[A-Za-z]{2}/;'; then
      echo "Commit messages are English (code_lang in AGENTS.md). This one has letters like ç ğ ı ş."
      echo "  Write what changed in English. Only a proper name (a game, a person, a place) keeps its letters, in quotes: feat: add the 'Kırmızı Balık' game"
      echo "  Quotes are for a name, never for a sentence."; exit 1
    fi

# Used by the backbone's own commit-msg hook (spec 051, n-da1ad2): a commit
# here carries one name, its author's. A line that credits someone or
# something else (Co-Authored-By, Co-developed-by, Signed-off-by, Assisted-by,
# Generated-by, Helped-by, or the "Generated with [...]" line a coding agent
# appends) is refused, in any case and anywhere in the message, since a
# repository that is made one commit again must hold none. Lines git strips
# (starting with #) are not read. A conventional-commit footer such as
# BREAKING CHANGE: or Refs: is not a credit and passes. The seed config does
# not run this: a project chooses its own authorship rule.
[positional-arguments]
_trailer-check file:
    #!/usr/bin/env bash
    set -uo pipefail
    [ -r "${1:-}" ] || { echo "Not committed: the commit message file ${1:-(none)} cannot be read."; exit 1; }
    hits=$(grep -inE '^[[:space:]]*((co-authored-by|co-developed-by|signed-off-by|assisted-by|ai-assisted-by|generated-by|helped-by)[[:space:]]*:|[^[:alnum:][:space:]]*[[:space:]]*generated (with|by) \[)' "$1" | grep -vE '^[0-9]+:[[:space:]]*#' || true)
    [ -z "$hits" ] && exit 0
    echo "A commit in this repository carries one name, its author's (spec 051). Take out:"
    while IFS= read -r h; do
      n=${h%%:*}; line=${h#*:}; key=${line%%:*}
      case "$(printf '%s' "$line" | tr '[:upper:]' '[:lower:]')" in
        *generated\ with\ \[*|*generated\ by\ \[*) key="a \"Generated with [...]\" line" ;;
        *) key=$(printf '%s' "$key" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//') ;;
      esac
      printf '  line %s: %s\n' "$n" "$key"
    done <<<"$hits"
    echo "  Nothing was committed. Write the message again without that line."
    exit 1

# Every Cargo.lock in the project, saved or new, one per line; never one in
# .archive/ or .references/, which are not this project's (spec 029).
_cargo-locks:
    #!/usr/bin/env bash
    if [ -z "$(just _is-repo)" ]; then [ -f Cargo.lock ] && echo Cargo.lock; exit 0; fi
    git ls-files --cached --others --exclude-standard -- Cargo.lock '*/Cargo.lock' 2>/dev/null | grep -vE '^(\.archive|\.references)/' || true

# Used by the lint hook: run `just lint` when the project has one.
# A project without a language layer has no lint recipe, and that is not a
# failure; the hook stays quiet until `just stack <lang>` gives it one.
_lint-if-any:
    #!/usr/bin/env bash
    set -uo pipefail
    if ! just --summary 2>/dev/null | tr ' ' '\n' | grep -qx lint; then exit 0; fi
    # A group or forks shell's own commit (`just save shell`) names no project.
    # The shell holds no product code, so the hook lints the shell itself: its
    # own lint when it has one, nothing when `lint` is only the route to a
    # repository, which would refuse with "name the project". Each repository
    # is linted by its own save, which names it.
    if [ "$(just _shell-hook-skip lint)" = yes ]; then exit 0; fi
    # A hook runs with git's own variables (GIT_INDEX_FILE, GIT_DIR, the
    # commit's author ...). Any git the lint runs would read them: Flutter's
    # version check reported 0.0.0-unknown (n-a6915e). The lint runs without
    # them, from this directory, as the suite does (196fd91).
    unset $(git rev-parse --local-env-vars 2>/dev/null) GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_AUTHOR_DATE GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_COMMITTER_DATE GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_PREFIX GIT_EDITOR 2>/dev/null || true
    just lint

# Used by the pre-push hook: run `just test` when the project has one. The same
# answer as `_lint-if-any`, for the same reason: a project with no language
# layer yet has no test recipe, and a hook that ran `just test` there refused
# every push with "justfile does not contain recipe" (spec 015 review).
_test-if-any:
    #!/usr/bin/env bash
    set -uo pipefail
    if ! just --summary 2>/dev/null | tr ' ' '\n' | grep -qx test; then exit 0; fi
    if [ "$(just _shell-hook-skip test)" = yes ]; then exit 0; fi
    # Without git's hook variables, as `_lint-if-any` (n-a6915e).
    unset $(git rev-parse --local-env-vars 2>/dev/null) GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_AUTHOR_DATE GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_COMMITTER_DATE GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_PREFIX GIT_EDITOR 2>/dev/null || true
    just test

# Print yes when a hook in a group or forks shell, with no project named,
# would reach only the shell's route to a repository (the group route's
# `groups.py run`, a stack recipe's `groups.py resolve-run`), which refuses
# with "name the project". A named save or push prints no.
[positional-arguments]
_shell-hook-skip recipe:
    #!/usr/bin/env bash
    set -uo pipefail
    recipe="$1"
    layout=$(just _layout)
    if [ "$layout" != group ] && [ "$layout" != forks ]; then echo no; exit 0; fi
    if [ -n "${AI_BACKBONE_GROUP_NAME:-}" ]; then echo no; exit 0; fi
    if just --show "$recipe" 2>/dev/null | grep -qE 'groups\.py (run|resolve-run) '; then echo yes; else echo no; fi

# Put the lint hook in .pre-commit-config.yaml unless it is already there.
# Called by new-project, adopt and stack. The config belongs to the project,
# so this only ever appends, and it undoes the append if prek cannot read the
# result.
_hook-lint:
    #!/usr/bin/env bash
    set -euo pipefail
    f=.pre-commit-config.yaml
    if [ ! -f "$f" ]; then exit 0; fi
    if grep -q '_lint-if-any' "$f"; then exit 0; fi
    backup=$(mktemp); cp "$f" "$backup"
    printf '%s\n' \
      '' \
      '  # Whatever `just lint` runs in this project, before the commit. Without' \
      '  # it a save can leave behind code the language layer rejects, and CI or' \
      '  # the next agent finds it instead. Quiet until stack.just has a lint.' \
      '  - repo: local' \
      '    hooks:' \
      '      - id: lint' \
      '        name: just lint' \
      '        entry: just _lint-if-any' \
      '        language: system' \
      '        pass_filenames: false' \
      '        stages: [pre-commit]' \
      '        exclude: '"'"'(\.md$|^docs/)'"'"'' \
      >> "$f"
    if command -v prek >/dev/null 2>&1 && ! prek validate-config "$f" >/dev/null 2>&1; then
      cp "$backup" "$f"; rm -f "$backup"
      echo "Could not add the lint hook: $f did not survive the change. Nothing was written."
      exit 0
    fi
    rm -f "$backup"
    echo "Added the lint hook to $f: 'just lint' now runs before every commit."

# Put the workflow hook in .pre-commit-config.yaml unless it is already there.
# Called by ci-init. The config belongs to the project, so this only ever
# appends, and it undoes the append if prek cannot read the result.
_hook-ci:
    #!/usr/bin/env bash
    set -euo pipefail
    f=.pre-commit-config.yaml
    if [ ! -f "$f" ]; then exit 0; fi
    if grep -q 'id: ci-check' "$f"; then exit 0; fi
    backup=$(mktemp); cp "$f" "$backup"
    printf '%s\n' \
      '' \
      '  # The lessons in .github/workflows/ cost a day of red builds once. A' \
      '  # file that has dropped one says so here, on the commit, instead of on' \
      '  # a runner next month. Waive one in the workflow itself; just ci-check' \
      '  # prints the line to write.' \
      '  - repo: local' \
      '    hooks:' \
      '      - id: ci-check' \
      '        name: the checks still carry their lessons' \
      '        entry: just ci-check' \
      '        language: system' \
      '        pass_filenames: false' \
      '        stages: [pre-commit]' \
      '        files: '"'"'^\.github/workflows/.*\.(yml|yaml)$'"'"'' \
      >> "$f"
    if command -v prek >/dev/null 2>&1 && ! prek validate-config "$f" >/dev/null 2>&1; then
      cp "$backup" "$f"; rm -f "$backup"
      echo "Could not add the workflow hook: $f did not survive the change. Nothing was written."
      exit 0
    fi
    rm -f "$backup"
    echo "Added the workflow hook to $f: 'just ci-check' now runs before a commit that touches .github/workflows/."

# Print "yes" when .pre-commit-config.yaml has a hook for the pre-push stage,
# nothing otherwise. Comments are dropped first, so the commented example in the
# seed config does not count until somebody uncomments it. Read without a pipe
# into `grep -q`: grep leaves at the first match, and under pipefail the writer's
# SIGPIPE turns a yes into a no.
_push-stage:
    #!/usr/bin/env bash
    set -uo pipefail
    f=.pre-commit-config.yaml
    [ -f "$f" ] || exit 0
    body=$(sed -e 's/^[[:space:]]*#.*$//' -e 's/[[:space:]]#.*$//' "$f")
    if grep -qE '^[[:space:]]*(-[[:space:]]+)?(stages|default_stages|default_install_hook_types):.*pre-push|^[[:space:]]*-[[:space:]]+["'"'"']?pre-push["'"'"']?[[:space:]]*$' <<<"$body"; then echo yes; fi

# The readable part of a failed job's log, read from stdin. Its own recipe so
# that the self-test can feed it a real log and check what comes out: it is the
# one piece of `just ci` that can rot silently, because every format it takes
# apart is GitHub's to change.
_ci-lines:
    #!/usr/bin/env bash
    set -uo pipefail
    clean=$(mktemp); trap 'rm -f "$clean"' EXIT
    # gh hands back three tab-separated columns — job, step, line — and the line
    # itself begins with an ISO timestamp. The first line of a log carries a
    # byte-order mark. Colour arrives as the two literal characters ^ and [ ,
    # because gh sanitises escapes when its output is not a terminal, and no
    # terminal renders them: 1940 of one real job's 2667 lines carried one.
    LC_ALL=C sed 's/\r$//' | cut -f3- \
      | LC_ALL=C sed -E -e $'1s/^\xEF\xBB\xBF//' \
            -e 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z ?//' \
            -e 's/\^\[\[[0-9;]*m//g' \
            -e 's/^##\[(group|endgroup)\]//' \
      | cat -s > "$clean"
    # GitHub marks the failure itself with ##[error]; everything after it is the
    # runner tidying up, so the last fifteen lines of a failed job are `git
    # version` and `Cleaning up orphan processes` and say nothing about why it
    # failed. A job that was cancelled, timed out or killed while setting up
    # leaves no marker, and then the end of the log is the best there is.
    n=$(grep -n '##\[error\]' "$clean" | tail -1 | cut -d: -f1)
    if [ -n "$n" ]; then
      start=$((n-18)); [ "$start" -lt 1 ] && start=1
      sed -n "${start},${n}p" "$clean"
    else
      tail -20 "$clean"
    fi

# Why a failed job with no step and no log never started, read from stdin: the
# answer of GitHub's check-run annotations, of which the first `failure` one
# carries the reason. Its first sentence is printed; the rest tells the reader
# where to click. Its own recipe for the reason `_ci-lines` is one: the format
# is GitHub's to change, and the self-test feeds it a real answer. Any python3
# will do, a Mac's own 3.9 too — json only. Nothing to read, nothing that
# parses, no python3 at all: silent and exit 0, and `just ci` falls back to the
# line it always printed.
_ci-why:
    #!/usr/bin/env bash
    set -uo pipefail
    python3 -c 'import json, sys
    for a in json.load(sys.stdin):
        if a.get("annotation_level") == "failure":
            print(a.get("message", "").split(". ")[0]); break' 2>/dev/null || true

# Print "yes" when the repo holds program code worth a map, nothing otherwise.
# The list is the languages an app is written in, and on purpose not graphify's
# own: that one (CODE_EXTENSIONS in its detect.py, 102 entries on 0.9.64) counts
# .json and .sh, and every new project has both on the day it is made.
# Dart joined with spec 013. graphify reads it (measured on 0.9.64: a Flutter project's
# three Dart files give 6 nodes, and 6 more for what they import), and a Flutter
# project was told "yes" only because of the Swift and Kotlin runner shims
# `flutter create` writes.
# A static site or a schema-only repo has no code to map, and that is normal.
# The reasons, measured on 0.9.64 because the old comment had one of them
# wrong: HTML is a document to graphify and `--code-only` skips it, CSS is not
# read at all, and .sql is on the list but its parser is an extra
# (graphifyy[sql]) that `uv tool install graphifyy` does not bring, so a tree of
# SQL alone ends in "graph is empty" and exit 1.
# `.ai-backbone/` is left out with brain/ and the rest: its upstream.py is the
# backbone's own plumbing, and counting it told every brand-new project, on the
# day it was made, that it had code and no map of it.
_has-code:
    #!/usr/bin/env bash
    find . -type f \
      \( -name '*.rs' -o -name '*.swift' -o -name '*.kt' -o -name '*.dart' -o -name '*.ts' -o -name '*.tsx' \
         -o -name '*.mts' -o -name '*.cts' -o -name '*.js' -o -name '*.jsx' -o -name '*.mjs' \
         -o -name '*.cjs' -o -name '*.py' -o -name '*.pyi' -o -name '*.go' -o -name '*.java' \
         -o -name '*.scala' -o -name '*.rb' -o -name '*.rake' -o -name '*.php' -o -name '*.lua' \
         -o -name '*.cs' -o -name '*.c' -o -name '*.h' -o -name '*.cpp' -o -name '*.cc' \
         -o -name '*.cxx' -o -name '*.hpp' -o -name '*.hh' -o -name '*.hxx' -o -name '*.m' \
         -o -name '*.mm' -o -name '*.metal' -o -name '*.cu' -o -name '*.cuh' \) \
      -not -path './brain/*' -not -path './.references/*' -not -path './.archive/*' \
      -not -path './.ai-backbone/*' -not -path './.git/*' -print -quit 2>/dev/null | grep -q . && echo yes || true

# Turn a name into a file-safe slug: "Yapılacaklar Listesi" -> yapilacaklar-listesi
[positional-arguments]
_slug text:
    @printf '%s' "$1" | perl -CS -Mutf8 -pe 'tr/çğıöşüÇĞİÖŞÜ/cgiosucgiosu/; $_=lc; s/[^a-z0-9]+/-/g; s/^-+|-+$//g'

# Replace BRAIN_LANG in a file with brain_lang from AGENTS.md section 0 (default: en)
[positional-arguments]
_stamp-brain-lang file:
    #!/usr/bin/env bash
    set -euo pipefail
    lang=$(grep -E '^\| *brain_lang *\|' AGENTS.md 2>/dev/null | awk -F'|' '{print $3}' | tr -d ' `' || true)
    lang="${lang:-en}"
    if [ -f "$1" ] && grep -q BRAIN_LANG "$1"; then
      tmp=$(mktemp); sed "s/BRAIN_LANG/$lang/g" "$1" > "$tmp"; mv "$tmp" "$1"
    fi
