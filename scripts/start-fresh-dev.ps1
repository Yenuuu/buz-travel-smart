param(
  [int]$BackendPort = 3000,
  [switch]$StartFlutter
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$BackendDir = Join-Path $RepoRoot 'buz-backend'
$AppDir = Join-Path $RepoRoot 'buz-app'

function Stop-ProcessIds {
  param([int[]]$ProcessIds, [string]$Reason)

  foreach ($processId in ($ProcessIds | Sort-Object -Unique)) {
    if ($processId -eq $PID) { continue }
    try {
      $process = Get-Process -Id $processId -ErrorAction Stop
      Write-Host "Stopping $($process.ProcessName) [$processId] - $Reason"
      Stop-Process -Id $processId -Force
    } catch {
      Write-Warning "Could not stop process ${processId}: $($_.Exception.Message)"
    }
  }
}

$portProcesses = @()
try {
  $portProcesses = Get-NetTCPConnection -LocalPort $BackendPort -State Listen -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty OwningProcess
} catch {
  Write-Warning "Could not inspect port ${BackendPort}: $($_.Exception.Message)"
}

Stop-ProcessIds -ProcessIds $portProcesses -Reason "listening on backend port $BackendPort"

try {
  $escapedRepo = [Regex]::Escape($RepoRoot)
  $repoDartProcesses = Get-CimInstance Win32_Process |
    Where-Object {
      $_.ProcessId -ne $PID -and
      $_.Name -match '^(dart|flutter)\.exe$' -and
      $_.CommandLine -match $escapedRepo
    } |
    Select-Object -ExpandProperty ProcessId

  Stop-ProcessIds -ProcessIds $repoDartProcesses -Reason "stale Flutter/Dart process for this repo"
} catch {
  Write-Warning "Could not inspect Flutter/Dart command lines: $($_.Exception.Message)"
}

Write-Host "Starting backend on port $BackendPort..."
Start-Process powershell.exe -WorkingDirectory $BackendDir -ArgumentList @(
  '-NoExit',
  '-Command',
  "`$env:PORT='$BackendPort'; npm run dev"
)

if ($StartFlutter) {
  Write-Host "Starting Flutter app..."
  Start-Process powershell.exe -WorkingDirectory $AppDir -ArgumentList @(
    '-NoExit',
    '-Command',
    'flutter run'
  )
} else {
  Write-Host "Backend started. Run with -StartFlutter if you want this script to launch Flutter too."
}
