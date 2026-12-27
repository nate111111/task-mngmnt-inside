# Installs the task app, its Claude Code connectors and skills. No admin rights, no internet.
# Run from the cloned repo folder:  .\install.ps1
param(
  [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'TaskApp'),
  [string]$Username = 'analyst',
  [string]$Password = '',
  [int]$Port = 3456,
  [switch]$SkipOutlook,
  [switch]$SkipVerify,
  [switch]$SkipClaude
)
$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$base = "http://127.0.0.1:$Port"

function Say($m) { Write-Host "== $m" }
function Test-PortBusy($p) {
  $c = New-Object Net.Sockets.TcpClient
  try { $c.Connect('127.0.0.1', $p); $true } catch { $false } finally { $c.Close() }
}

if (-not $SkipVerify) {
  Say 'Checking files'
  & (Join-Path $repo 'verify.ps1')
}

if (Test-PortBusy $Port) { throw "Port $Port is already in use. Stop that program or run with -Port 3457." }

Say "Copying to $InstallDir"
foreach ($d in 'vikunja','node','data','data\files') { New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir $d) | Out-Null }
$vk = Join-Path $InstallDir 'vikunja\vikunja.exe'
Copy-Item (Join-Path $repo 'vikunja\vikunja-v2.9.1-windows-4.0-amd64.exe') $vk -Force
$node = Join-Path $InstallDir 'node\node.exe'
Copy-Item (Join-Path $repo 'node\node.exe') $node -Force
$mcpDir = Join-Path $InstallDir 'vikunja-mcp'
if (Test-Path $mcpDir) { Remove-Item $mcpDir -Recurse -Force }
Copy-Item (Join-Path $repo 'connectors\vikunja-mcp') $mcpDir -Recurse
$mcpJs = Join-Path $mcpDir 'node_modules\@aimbitgmbh\vikunja-mcp\dist\index.js'

$py = $null
if (-not $SkipOutlook) {
  Say 'Installing Python for the Outlook connector'
  tar -xzf (Join-Path $repo 'python\cpython-3.12.16-windows-x64.tar.gz') -C $InstallDir
  if ($LASTEXITCODE -ne 0) { throw 'Could not unpack Python' }
  $py = Join-Path $InstallDir 'python\python.exe'
  $wheels = @(Get-ChildItem (Join-Path $repo 'wheels') -Filter *.whl | ForEach-Object { $_.FullName })
  & $py -m pip install --no-index --no-deps --disable-pip-version-check --quiet $wheels
  if ($LASTEXITCODE -ne 0) { throw 'Python packages did not install' }
  $site = Join-Path $InstallDir 'python\Lib\site-packages'
  $dst = Join-Path $site 'outlook_readonly_mcp'
  if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
  Copy-Item (Join-Path $repo 'connectors\outlook-mcp-readonly\src\outlook_readonly_mcp') $dst -Recurse
  & $py -c "import outlook_readonly_mcp.server"
  if ($LASTEXITCODE -ne 0) { throw 'The Outlook connector does not load' }
}

Say 'Writing start-tasks.ps1'
$secretFile = Join-Path $InstallDir 'data\secret.txt'
if (-not (Test-Path $secretFile)) {
  $b = New-Object byte[] 32
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  Set-Content -Path $secretFile -Value (($b | ForEach-Object { $_.ToString('x2') }) -join '') -Encoding ASCII
}
$start = Join-Path $InstallDir 'start-tasks.ps1'
@"
# Starts the task app on this PC only: $base
`$d = `$PSScriptRoot
`$env:VIKUNJA_SERVICE_INTERFACE = '127.0.0.1:$Port'
`$env:VIKUNJA_SERVICE_PUBLICURL = '$base/'
`$env:VIKUNJA_SERVICE_SECRET = (Get-Content (Join-Path `$d 'data\secret.txt')).Trim()
`$env:VIKUNJA_SERVICE_ENABLEREGISTRATION = 'false'
`$env:VIKUNJA_DATABASE_TYPE = 'sqlite'
`$env:VIKUNJA_DATABASE_PATH = Join-Path `$d 'data\vikunja.db'
`$env:VIKUNJA_FILES_BASEPATH = Join-Path `$d 'data\files'
Set-Location (Join-Path `$d 'data')
& (Join-Path `$d 'vikunja\vikunja.exe') `$args
"@ | Set-Content -Path $start -Encoding ASCII

Say 'Starting the task app'
$shell = (Get-Process -Id $PID).Path
$proc = Start-Process -FilePath $shell -ArgumentList @('-NoProfile','-File',"`"$start`"",'web') -PassThru -WindowStyle Hidden
[System.Net.WebRequest]::DefaultWebProxy = $null
$up = $false
foreach ($i in 1..60) {
  try { Invoke-RestMethod "$base/api/v1/info" | Out-Null; $up = $true; break } catch { Start-Sleep 1 }
}
if (-not $up) { throw "The task app did not start. Run `"$start web`" to see why." }

if (-not $Password) {
  $sec = Read-Host "Choose a password for the task app user '$Username' (8 characters or more)" -AsSecureString
  $Password = (New-Object Net.NetworkCredential('', $sec)).Password
}
Say "Creating the user '$Username'"
& $shell -NoProfile -File $start user create -u $Username -e "$Username@local.test" -p $Password | Out-Null

function Api($method, $path, $body, $token) {
  $h = @{}; if ($token) { $h['Authorization'] = "Bearer $token" }
  $a = @{ Method = $method; Uri = "$base$path"; Headers = $h }
  if ($body) { $a['Body'] = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 6)); $a['ContentType'] = 'application/json' }
  Invoke-RestMethod @a
}
try { $jwt = (Api 'Post' '/api/v1/login' @{ username = $Username; password = $Password }).token }
catch { throw "Could not sign in as '$Username'. If the user already exists, use its password." }

Say 'Creating a token for Claude Code'
$routes = Api 'Get' '/api/v1/routes' $null $jwt
$groups = 'projects','projects_views','projects_views_tasks','tasks','tasks_comments','tasks_labels','tasks_relations','tasks_assignees','labels','filters','notifications','other'
$perms = @{}
foreach ($g in $groups) { if ($routes.$g) { $perms[$g] = @($routes.$g.PSObject.Properties.Name) } }
$token = (Api 'Put' '/api/v1/tokens' @{ title = "claude-code-$(Get-Date -Format yyyyMMdd-HHmmss)"; permissions = $perms; expires_at = (Get-Date).AddYears(5).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } $jwt).token

$servers = @{ vikunja = @{ command = $node; args = @($mcpJs); env = @{ VIKUNJA_URL = $base; VIKUNJA_API_TOKEN = $token } } }
if ($py) { $servers['outlook'] = @{ command = $py; args = @('-m','outlook_readonly_mcp.server') } }
$mcpFile = Join-Path $InstallDir 'mcp-servers.json'
@{ mcpServers = $servers } | ConvertTo-Json -Depth 6 | Set-Content -Path $mcpFile -Encoding ASCII

$claude = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($claude -and -not $SkipClaude) {
  Say 'Registering the connectors in Claude Code'
  $ErrorActionPreference = 'Continue'
  & $claude.Source mcp remove vikunja --scope user 2>&1 | Out-Null
  & $claude.Source mcp add vikunja --scope user -e "VIKUNJA_URL=$base" -e "VIKUNJA_API_TOKEN=$token" '--' $node $mcpJs
  if ($LASTEXITCODE -ne 0) { Write-Warning "Claude Code did not accept the vikunja connector. Its settings are in $mcpFile" }
  if ($py) {
    & $claude.Source mcp remove outlook --scope user 2>&1 | Out-Null
    & $claude.Source mcp add outlook --scope user '--' $py -m outlook_readonly_mcp.server
    if ($LASTEXITCODE -ne 0) { Write-Warning "Claude Code did not accept the outlook connector. Its settings are in $mcpFile" }
  }
  $ErrorActionPreference = 'Stop'
} else {
  Write-Host "Claude Code was not registered. The connector settings are in $mcpFile"
}

Say 'Copying skills (existing ones are left as they are)'
$skillsDir = Join-Path $HOME '.claude\skills'
New-Item -ItemType Directory -Force -Path $skillsDir | Out-Null
function Add-Skill($src, $name) {
  if (-not (Test-Path $src)) { return }
  $dst = Join-Path $skillsDir $name
  if (Test-Path $dst) { Write-Host "  kept your existing $name" } else { Copy-Item $src $dst -Recurse }
}
foreach ($n in 'mail-to-tasks','daily-review','vikunja-tasks') { Add-Skill (Join-Path $repo "skills\$n") $n }
$tp = Join-Path $repo 'third_party_skills'
Add-Skill (Join-Path $tp 'zpankz-obsidian-skills\tasks') 'obsidian-tasks'
foreach ($d in Get-ChildItem (Join-Path $tp 'ballred-obsidian-claude-pkm\skills') -Directory) {
  if ($d.Name -ne 'push' -and $d.Name -ne 'upgrade') { Add-Skill $d.FullName "pkm-$($d.Name)" }
}
foreach ($n in 'tasknotes','weekly-review','ideas') { Add-Skill (Join-Path $tp "talent-factory-obsidian\obsidian\skills\$n") "tf-$n" }

Say 'Blocking the one connector tool that writes files (save_attachment)'
$settings = Join-Path $HOME '.claude\settings.json'
$rule = 'mcp__outlook__save_attachment'
try {
  if (Test-Path $settings) {
    Copy-Item $settings "$settings.before-taskapp" -Force
    $j = Get-Content $settings -Raw -Encoding UTF8 | ConvertFrom-Json
  } else { $j = New-Object PSObject }
  if (-not $j.permissions) { $j | Add-Member -NotePropertyName permissions -NotePropertyValue (New-Object PSObject) -Force }
  $deny = @($j.permissions.deny | Where-Object { $_ })
  if ($deny -notcontains $rule) { $deny += $rule }
  $j.permissions | Add-Member -NotePropertyName deny -NotePropertyValue $deny -Force
  $json = $j | ConvertTo-Json -Depth 20
  [IO.File]::WriteAllText($settings, $json, (New-Object Text.UTF8Encoding($false)))
} catch {
  Write-Warning "Could not edit $settings. Add `"$rule`" to permissions.deny yourself."
}

Write-Host ''
Write-Host "Done. The task app is running at $base (user: $Username)."
Write-Host "After a restart, start it again with: $start web"
