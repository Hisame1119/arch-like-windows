# arch-like-windows komorebi-whkd: the resident part.
# - game guard: while a game from games.json runs, whkd is stopped (its hotkeys would reach the game); it is started
#   again when every game has ended
# - border colors: komorebi's focused border = primary, unfocused = outline, from the wallpaper colors
$ErrorActionPreference = 'Stop'
$mutex = New-Object Threading.Mutex($false, 'Local\arch-like-windows-komorebi-whkd')
if (-not $mutex.WaitOne(0)) { exit 0 }
Add-Type -Path (Join-Path $PSScriptRoot 'palette.cs')
. (Join-Path $PSScriptRoot 'colors-common.ps1')
$log = New-AlwLogger 'komorebi-whkd'

function Find-Exe([string]$name, [string]$fallback) {
  $c = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  $p = Join-Path $env:ProgramFiles $fallback
  if (Test-Path $p) { return $p } else { return $null }
}
$komorebic = Find-Exe 'komorebic.exe' 'komorebi\bin\komorebic.exe'
$whkd = Find-Exe 'whkd.exe' 'whkd\bin\whkd.exe'

$gamesPath = Join-Path $PSScriptRoot 'games.json'
$script:games = @(); $script:steamGames = $true; $script:gamesStamp = $null
function Update-GameList {
  $stamp = (Get-Item $gamesPath -ErrorAction SilentlyContinue).LastWriteTimeUtc
  if ($stamp -eq $script:gamesStamp) { return }
  $script:gamesStamp = $stamp
  try {
    $g = [IO.File]::ReadAllText($gamesPath) | ConvertFrom-Json
    $script:games = @($g.processes | ForEach-Object { ([string]$_) -replace '\.exe$', '' })
    $script:steamGames = [bool]$g.steamGames
    & $log "games: $($script:games -join ', '); steam games: $($script:steamGames)"
  } catch { & $log "games.json unreadable, keeping the previous list: $($_.Exception.Message)" }
}

function Get-RunningGame {
  if ($script:games.Count) {
    $p = Get-Process -Name $script:games -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { return $p.ProcessName }
  }
  if ($script:steamGames) {
    # only processes with a window: a few dozen, cheap enough every 2 s
    foreach ($w in Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }) {
      try { if ($w.Path -and $w.Path -like '*\steamapps\common\*') { return "steam:$($w.ProcessName)" } } catch { Write-Verbose 'no access' }
    }
  }
  return $null
}

$script:whkdStopped = $false   # true only while whkd is stopped by this script
$script:inGame = $false
function Update-GameGuard {
  Update-GameList
  $g = Get-RunningGame
  if ($g -and -not $script:inGame) {
    $script:inGame = $true
    $running = @(Get-Process whkd -ErrorAction SilentlyContinue)
    if ($running) {
      $running | Stop-Process -Force -ErrorAction SilentlyContinue
      $script:whkdStopped = $true
      & $log "game started ($g): whkd stopped"
    } else {
      & $log "game started ($g): whkd was not running, nothing to do"
    }
  } elseif (-not $g -and $script:inGame) {
    $script:inGame = $false
    if ($script:whkdStopped) {
      if ($whkd -and -not (Get-Process whkd -ErrorAction SilentlyContinue)) { Start-Process $whkd -WindowStyle Hidden }
      $script:whkdStopped = $false
      & $log 'game ended: whkd started'
    } else {
      & $log 'game ended'
    }
  }
}

function Set-KomorebiBorder($r) {
  if (-not $komorebic) { throw 'komorebic not found' }
  if (-not (Get-Process komorebi -ErrorAction SilentlyContinue)) { throw 'komorebi is not running' }
  $on = [ArchLike.Palette]::ParseHex($r.colors.primary); $off = [ArchLike.Palette]::ParseHex($r.colors.outline)
  foreach ($kind in 'single', 'stack', 'monocle', 'floating') {
    & $komorebic border-colour -w $kind $on[0] $on[1] $on[2] | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "komorebic border-colour $kind failed ($LASTEXITCODE)" }
  }
  foreach ($kind in 'unfocused', 'unfocused-locked') {
    & $komorebic border-colour -w $kind $off[0] $off[1] $off[2] | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "komorebic border-colour $kind failed ($LASTEXITCODE)" }
  }
}

& $log "started: komorebic=$komorebic whkd=$whkd"
# komorebi can be restarted at any time (its border colors then reset), so re-apply when its process changes.
$script:komorebiPid = $null
Watch-AlwColors -Name 'komorebi-whkd' -Log $log -TickMs 2000 -OnChange { param($r) Set-KomorebiBorder $r } -OnTick {
  Update-GameGuard
  $k = (Get-Process komorebi -ErrorAction SilentlyContinue | Select-Object -First 1).Id
  if ($k -and $k -ne $script:komorebiPid) {
    if ($script:komorebiPid) { & $log "komorebi restarted (pid $k): borders again" }
    $script:komorebiPid = $k
    try { Set-KomorebiBorder (Get-AlwColors) } catch { & $log "borders: $($_.Exception.Message)" }
  }
}
if ($script:whkdStopped -and $whkd -and -not (Get-Process whkd -ErrorAction SilentlyContinue)) { Start-Process $whkd -WindowStyle Hidden }   # never leave whkd stopped
$mutex.ReleaseMutex()
