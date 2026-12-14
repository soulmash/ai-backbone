---
status: approved
approved: 2026-12-14 (the owner, fork-internal implementation; upstream waits for the maintainer's approval of spec 061, PR #51)
date: 2026-12-15
---

# 062 — The keystore on native Windows (Credential Manager)

## What

`.ai-backbone/keystore.sh` gets a third backend, next to `security` (macOS)
and `secret-tool` (Linux): the Windows Credential Manager. On native Windows
(Git Bash, no WSL2) `just secrets-to-keystore` and `just secrets-to-brain`
run instead of saying "needs WSL2". This is the "later spec" of spec 055
("Not doing", keystore line) and point 3 of spec 061 (keystore row).

## Why

Spec 041 moved token files into the operating system's keystore; spec 055
left native Windows out. Spec 061 lists the two recipes as ported, so the
mechanism needs its own decisions written down before code.

## Design

- **Mechanism.** One PowerShell helper (`powershell.exe -NoProfile
  -NonInteractive`) calls advapi32 `CredWriteW`, `CredReadW`, `CredDeleteW`
  and `CredFree` through `Add-Type`. `cmdkey` is not used: it cannot read a
  value back and takes the password as an argument (spec 061).
- **Target name.** `ai-backbone:<account>`, generic credential (type 1),
  persistence `CRED_PERSIST_LOCAL_MACHINE` (2), user name `ai-backbone`.
- **Secret path.** The value travels on standard input (put) and standard
  output (get) only. The account travels in an environment variable. No
  secret and no account is ever in a command line or a log line, so neither
  shows in the process list.
- **Execution policy.** `powershell.exe` refuses a script file under the
  default policy, so the helper runs with `-ExecutionPolicy Bypass` for that
  one process only. The helper is a 0600 temp file, removed afterwards; no
  machine or user policy changes.
- **Size limit.** A credential blob holds at most 2560 bytes
  (`CRED_MAX_CREDENTIAL_BLOB_SIZE`). A larger secret is refused before any
  write, with the one line `<account>: too large for Credential Manager
  (<n> bytes, limit 2560)` and exit 1, never "absent". Nothing is stored, and
  an existing entry stays. `secrets-to-keystore` leaves that file in place
  and says so. An ssh private key stays a file anyway (AGENTS.md section 7).
- **Helper exit codes.** 0 ok, 1 absent (Win32 error 1168), 2 other failure,
  3 too large. `get` of a missing entry says "absent"; any other failure says
  "unavailable", so the two are never confused.
- **`secrets-to-brain` without symlinks.** Git Bash makes `ln -s` copy the
  file unless Developer Mode or `MSYS=winsymlinks:nativestrict` is set. When
  the link cannot be a real link the recipe keeps the moved file in
  `brain/secrets/` and writes nothing at the old path, and says so in one
  line, instead of leaving a stale copy.
- **Not doing.** DPAPI files, `SecretManagement`, the vault of other users,
  Windows on ARM, roaming credentials.

## Tasks

1. `keystore.sh`: `windows` in `os_kind`, `windows_get/put/delete`, the
   too-large line and exit codes above.
2. `core.just`: drop `_requires-wsl` from `secrets-to-brain` and
   `secrets-to-keystore`; remove the doctor's WSL2 wording for the two moves.
3. `self-test.sh`: the WSL2 expectations lose these two recipes; the check
   names say what they check.
4. `CHANGELOG.md` (`[Unreleased]`), AGENTS.md and docs: the two moves are no
   longer WSL2-only, in the same commit.

## Acceptance

- [ ] On Windows 11: put, get, same-value check, delete round-trip; `cmdkey
      /list` shows `ai-backbone:<account>`; the value is in no log.
- [ ] A 2561-byte secret gives the "too large" line and exit 1; 2560 bytes
      round-trip.
- [ ] A missing account says "absent"; a failing helper does not.
- [ ] `just secrets-to-keystore` in a temp project moves a token file and the
      value reads back.
- [ ] `_requires-wsl` no longer names the two recipes; self-test names match.
