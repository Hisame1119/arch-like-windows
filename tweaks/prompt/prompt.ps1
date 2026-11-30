# Helpers for the prompt tweak. The profile is never replaced as a whole: only the marked block is added or removed.
$script:AlwPromptBegin = '# >>> arch-like-windows prompt >>>'
$script:AlwPromptEnd = '# <<< arch-like-windows prompt <<<'

function Get-AlwPromptPaths {
  $docs = [Environment]::GetFolderPath('MyDocuments')   # follows OneDrive folder redirection
  [pscustomobject]@{
    Profile = Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1'
    Theme   = Join-Path (Get-AlwDataRoot) 'prompt\arch-like.omp.json'
    State   = Join-Path (Get-AlwDataRoot) 'prompt\state.json'
  }
}

function Test-AlwBom {
  param([string]$Path)
  $b = [IO.File]::ReadAllBytes($Path)
  return ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
}

function Get-AlwPromptBlock {
  @(
    $script:AlwPromptBegin,
    '$alwTheme = Join-Path $env:LOCALAPPDATA ''arch-like-windows\prompt\arch-like.omp.json''',
    'if ((Get-Command oh-my-posh -ErrorAction SilentlyContinue) -and (Test-Path $alwTheme)) { oh-my-posh init pwsh --config $alwTheme | Invoke-Expression }',
    $script:AlwPromptEnd
  ) -join "`r`n"
}

function Add-AlwPromptBlock {
  # Returns the exact text appended (so uninstall removes exactly that), or $null when the block is already there.
  param([string]$ProfilePath)
  $text = if (Test-Path $ProfilePath) { [IO.File]::ReadAllText($ProfilePath) } else { '' }
  if ($text.Contains($script:AlwPromptBegin)) { return $null }
  $bom = (-not (Test-Path $ProfilePath)) -or (Test-AlwBom $ProfilePath)
  $sep = if ($text -and -not $text.EndsWith("`n")) { "`r`n" } else { '' }
  $added = $sep + (Get-AlwPromptBlock) + "`r`n"
  New-Item -ItemType Directory -Force (Split-Path $ProfilePath) | Out-Null
  [IO.File]::WriteAllText($ProfilePath, $text + $added, (New-Object Text.UTF8Encoding $bom))
  return $added
}

function Remove-AlwPromptBlock {
  param([string]$ProfilePath, [bool]$ProfileExisted, [string]$Added)
  if (-not (Test-Path $ProfilePath)) { return }
  $text = [IO.File]::ReadAllText($ProfilePath)
  if ($Added -and $text.Contains($Added)) {
    $new = $text.Remove($text.LastIndexOf($Added), $Added.Length)
  } else {
    # the block was edited by hand: remove from the begin marker to the end marker
    $pattern = [regex]::Escape($script:AlwPromptBegin) + '.*?' + [regex]::Escape($script:AlwPromptEnd) + '\r?\n?'
    $new = [regex]::Replace($text, $pattern, '', 'Singleline')
  }
  if (-not $ProfileExisted -and $new.Trim() -eq '') { Remove-Item $ProfilePath -Force; return }
  if ($new -ne $text) { [IO.File]::WriteAllText($ProfilePath, $new, (New-Object Text.UTF8Encoding (Test-AlwBom $ProfilePath))) }
}
