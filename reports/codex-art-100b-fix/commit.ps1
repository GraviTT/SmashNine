# Handoff only. Never stage raw generations or another unit's changes.
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$paths = @(
    'art/bakeoff/jupi/jupi-hurt-v1.png',
    'art/bakeoff/jupi/jupi-hurt-v1.json',
    'reports/codex-art-100b-fix/hurt-board-4x.png',
    'reports/codex-art-100b-fix/feet.json',
    'reports/codex-art-100b-fix/metrics.json',
    'reports/codex-art-100b-fix/prompts.txt',
    'reports/codex-art-100b-fix/README.md',
    'reports/codex-art-100b-fix/commit.ps1',
    'design/tasks/CODEX-ART-100b-fix.md'
)
foreach ($path in $paths) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $path) -PathType Leaf)) { throw "Missing $path" }
}
$staged = @(& git -C $root diff --cached --name-only)
if ($LASTEXITCODE -ne 0) { throw 'Unable to check the index.' }
if (@($staged | Where-Object { $_ -notin $paths }).Count -gt 0) { throw 'Other staged files found. Stopped.' }
& git -C $root add -- $paths
if ($LASTEXITCODE -ne 0) { throw 'Staging failed.' }
& git -C $root diff --cached --check -- $paths
if ($LASTEXITCODE -ne 0) { throw 'Staged diff check failed.' }
& git -C $root commit --only -m 'Add Jupi hurt candidate with planted boots' -m 'Co-Authored-By: Codex <noreply@openai.com>' -- $paths
if ($LASTEXITCODE -ne 0) { throw 'Commit failed.' }
