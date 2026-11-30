# Static checks for the whole repository: PSScriptAnalyzer on every .ps1, and JSON / YAML files must parse.
# Usage: pwsh tools/dev/lint.ps1   (needs the PSScriptAnalyzer module; YAML needs python3 with PyYAML)
$ErrorActionPreference = 'Stop'
$root = git -C $PSScriptRoot rev-parse --show-toplevel
Set-Location $root
$files = @(git -c core.quotepath=off ls-files -co --exclude-standard) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
$bad = 0

# Write-Host is how install scripts talk to the user; ShouldProcess is not used by these scripts.
$exclude = 'PSAvoidUsingWriteHost', 'PSUseShouldProcessForStateChangingFunctions', 'PSUseSingularNouns', 'PSAvoidUsingPositionalParameters'
foreach ($f in $files | Where-Object { $_ -like '*.ps1' }) {
  $issues = @(Invoke-ScriptAnalyzer -Path $f -Severity Error, Warning -ExcludeRule $exclude)
  foreach ($i in $issues) { Write-Host ('{0}:{1}: {2} {3}' -f $f, $i.Line, $i.RuleName, $i.Message) -ForegroundColor Red; $bad++ }
}
foreach ($f in $files | Where-Object { $_ -like '*.json' }) {
  try { Get-Content -Raw -LiteralPath $f | ConvertFrom-Json | Out-Null } catch { Write-Host "${f}: invalid JSON: $($_.Exception.Message)" -ForegroundColor Red; $bad++ }
}
$yaml = @($files | Where-Object { $_ -like '*.yaml' -or $_ -like '*.yml' })
if ($yaml) {
  $out = & python3 -c 'import sys,yaml
bad=0
for p in sys.argv[1:]:
    try: yaml.safe_load(open(p,encoding="utf-8"))
    except Exception as e: print(f"{p}: invalid YAML: {e}"); bad+=1
sys.exit(1 if bad else 0)' @yaml
  if ($LASTEXITCODE) { $out | ForEach-Object { Write-Host $_ -ForegroundColor Red }; $bad++ }
}
if ($bad) { Write-Host "lint: $bad problem(s)" -ForegroundColor Red; exit 1 }
Write-Host "lint: OK ($(@($files).Count) files)"
exit 0
