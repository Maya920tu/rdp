$statusFile = "C:\setup_status.txt"

function Write-Status($component, $state) {
  "[$([DateTime]::Now.ToString('HH:mm:ss'))] $state`: $component" | Out-File $statusFile -Append -Encoding UTF8
}

function Send-Notify($title, $msg) {
  try { msg * "$title`: $msg" 2>$null } catch {}
}

function Install-Or-Update {
  param(
    [string]$Id,
    [string]$Name,
    [switch]$MachineScope,
    [switch]$SkipUpgrade
  )
  $scopeArg = if ($MachineScope) { "--scope", "machine" } else { @() }
  $installed = winget list --id $Id --accept-source-agreements 2>&1 |
      Where-Object { $_ -notmatch '^\s*[-\\|/]\s*$' -and $_ -notmatch '^\s*$' } |
      Select-String -Pattern ([regex]::Escape($Id)) -Quiet
  if ($installed) {
    if (-not $SkipUpgrade) {
      Write-Host "$Name already installed, checking for updates..."
      winget upgrade --id $Id --silent --accept-package-agreements --accept-source-agreements 2>&1 |
          Where-Object { $_ -notmatch '^\s*[-\\|/]\s*$' -and $_ -notmatch 'Waiting for another' } |
          ForEach-Object { Write-Host $_ }
      if ($LASTEXITCODE -eq 0) { Write-Host "$Name is now up-to-date." }
      else { Write-Host "$Name already at latest version." }
      $script:lastWingetCode = $LASTEXITCODE
    } else {
      Write-Host "$Name already installed, skipping."
      $script:lastWingetCode = 0
    }
  } else {
    Write-Host "Installing $Name..."
    winget install -e --id $Id --silent --accept-package-agreements --accept-source-agreements @scopeArg 2>&1 |
        Where-Object { $_ -notmatch '^\s*[-\\|/]\s*$' -and $_ -notmatch 'Waiting for another' } |
        ForEach-Object { Write-Host $_ }
    $script:lastWingetCode = $LASTEXITCODE
  }
}
