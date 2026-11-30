# arch-like-windows: receiving the wallpaper colors (dot-source in a resident script; needs palette.cs loaded).
# Source of the colors: %LOCALAPPDATA%\arch-like-windows\colors.json (wallpaper-sync) when it exists,
# otherwise a palette built from the Windows accent color.

function Get-AlwColors {
  $path = Join-Path $env:LOCALAPPDATA 'arch-like-windows\colors.json'
  if (Test-Path -LiteralPath $path) {
    for ($i = 0; $i -lt 5; $i++) {
      try {
        $doc = [IO.File]::ReadAllText($path) | ConvertFrom-Json
        $c = [ordered]@{}
        foreach ($n in [ArchLike.Palette]::Names) { $c[$n] = [string]$doc.colors.$n }
        return @{ source = "colors.json $($doc.source)"; colors = $c }
      } catch { Start-Sleep -Milliseconds 200 }   # being replaced
    }
  }
  $p = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name AccentPalette -ErrorAction Stop).AccentPalette
  $d = [ArchLike.Palette]::FromSeed($p[12], $p[13], $p[14])
  $c = [ordered]@{}
  foreach ($n in [ArchLike.Palette]::Names) { $c[$n] = $d[$n] }
  return @{ source = 'accent'; colors = $c }
}

function ConvertTo-AlwRgb([string]$hex) { (([ArchLike.Palette]::ParseHex($hex)) -join ', ') }

function Watch-AlwColors {
  # Calls OnChange with the colors at start and whenever they change (event from wallpaper-sync, or a check every
  # TickMs). OnTick runs every TickMs too. Returns when Local\arch-like-windows-<Name>-stop is set.
  # If OnChange throws, the same colors are tried again on the next tick.
  param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][scriptblock]$OnChange, [scriptblock]$OnTick, [int]$TickMs = 10000, [scriptblock]$Log = { param($m) Write-Verbose $m })
  $colorsEvent = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'Local\arch-like-windows-colors-changed')
  $stopEvent = New-Object Threading.EventWaitHandle($false, 'ManualReset', "Local\arch-like-windows-$Name-stop")
  $waits = [Threading.WaitHandle[]]@($stopEvent, $colorsEvent)
  $last = ''; $lastErr = ''
  while ($true) {
    try {
      $r = Get-AlwColors
      $sig = ($r.colors.Values -join ',')
      if ($sig -ne $last) { & $OnChange $r; $last = $sig; $lastErr = ''; & $Log "colors: $($r.source) primary=$($r.colors.primary)" }
    } catch {
      $msg = $_.Exception.Message
      if ($msg -ne $lastErr) { & $Log "colors: not applied yet, will retry: $msg"; $lastErr = $msg }   # log each reason once
    }
    if ($OnTick) { try { & $OnTick } catch { & $Log "tick failed: $($_.Exception.Message)" } }
    $i = [Threading.WaitHandle]::WaitAny($waits, $TickMs)
    if ($i -eq 0) { & $Log 'stopped'; return }
    if ($i -eq 1) { Start-Sleep -Milliseconds 700 }   # let the event reset before waiting again
  }
}

function New-AlwLogger([string]$Name) {
  $dir = Join-Path $env:LOCALAPPDATA 'arch-like-windows\logs'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $path = Join-Path $dir "$Name.log"
  return {
    param($m)
    try {
      if ((Test-Path $path) -and (Get-Item $path).Length -gt 1MB) { Move-Item $path "$path.1" -Force }
      Add-Content -Path $path -Value ('{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) -Encoding UTF8
    } catch { Write-Verbose "log failed: $_" }
  }.GetNewClosure()
}
