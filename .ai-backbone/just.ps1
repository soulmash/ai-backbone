# Run just from PowerShell. just turns a recipe's `#!/usr/bin/env bash` into a
# Windows path with cygpath, which lives in Git for Windows' usr\bin, a folder
# PowerShell's PATH usually lacks. Without it just stops before any recipe runs:
#   error: could not find `cygpath` executable to translate recipe ... shebang
# Use:  .\.ai-backbone\just.ps1 doctor
if (-not (Get-Command cygpath -ErrorAction SilentlyContinue)) {
    $dirs = @()
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) { $dirs += Join-Path (Split-Path (Split-Path $git.Source)) 'usr\bin' }
    $dirs += 'C:\Program Files\Git\usr\bin'
    $found = $dirs | Where-Object { Test-Path (Join-Path $_ 'cygpath.exe') } | Select-Object -First 1
    if (-not $found) {
        Write-Error 'cygpath not found: add C:\Program Files\Git\usr\bin to PATH (winget install Git.Git).'
        exit 1
    }
    $env:PATH = "$found;$env:PATH"
}
& just @args
exit $LASTEXITCODE
