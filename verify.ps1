# Checks every file against SHA256SUMS.
$ErrorActionPreference = 'Stop'
$bad = 0; $n = 0
foreach ($line in Get-Content (Join-Path $PSScriptRoot 'SHA256SUMS') -Encoding UTF8) {
  $hash, $rel = $line -split '  ', 2
  $f = Join-Path $PSScriptRoot $rel
  $n++
  if (-not (Test-Path -LiteralPath $f)) { Write-Host "MISSING $rel"; $bad++ }
  elseif ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $hash) { Write-Host "CHANGED $rel"; $bad++ }
}
if ($bad) { throw "$bad of $n files are wrong. Clone the repo again." }
Write-Host "All $n files are correct."
