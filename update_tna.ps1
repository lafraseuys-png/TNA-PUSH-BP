# ============================================================================
# update_tna.ps1 - pull the newest TNA build on a client server and restart it, safely (Jarod 2 Dec 2026:
# "I want it to automatically do it in the build we pull on client server").
# ----------------------------------------------------------------------------
# Run it with ONE line (always runs the newest copy of this script from the cloud, so it never has to be updated by hand):
#   cd C:\Apps\<app>; git fetch -q origin; git show origin/main:update_tna.ps1 | Set-Content "$env:TEMP\update_tna.ps1"; powershell -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\update_tna.ps1" -App C:\Apps\<app>
#
# What it does, in order - it STOPS with nothing changed at the first problem:
#   1. finds how the app runs: a Windows service (TNA-Service package, 25 Dec 2026) or its pm2 process (never starts a second
#      pm2; refuses the wrong window)
#   2. git fetch; already on the newest version = nothing to do
#   3. refuses: files changed by hand on this server, commits made on this server, an older cloud version, phone files or
#      server-only files (secrets.env, web.config, ...) in the change, new npm packages that are not installed, a new server.js
#      that does not parse
#   4. backs up secrets.env / .env / web.config / ecosystem.config.js / config.js / database.js / firebase key / logos to
#      C:\Apps\_config_backups\<app>_<time>_pull (outside git), with hashes; untracked files that the new version adds are moved there
#   5. git reset --hard <the exact new version>; config files compared with the backup - any changed file is put back at once
#   6. Restart-Service <service> or pm2 restart <app>, then health check (new process online, not crashing, holds the same port(s), answers HTTP) for ~2 min
#   7. not healthy = goes back to the old version by itself (code + config files), restarts it and says so
# -CheckOnly = steps 1-3 only (shows what would come in, changes nothing).
# Every run writes update_log.txt into its backup folder (or %TEMP%\update_tna_last.log when it stopped before the backup).
# ============================================================================
param(
    [string]$App = '',
    [string]$Pm2Name = '',
    [switch]$CheckOnly,
    [int]$HealthSeconds = 150
)

$ErrorActionPreference = 'Continue'
$env:GIT_TERMINAL_PROMPT = '0'
$script:Log = New-Object System.Collections.Generic.List[string]
$script:Bk = $null

function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c; $script:Log.Add($m) }
function Save-Log {
    $f = if ($script:Bk) { Join-Path $script:Bk 'update_log.txt' } else { Join-Path $env:TEMP 'update_tna_last.log' }
    try { $script:Log | Set-Content -Path $f -Encoding UTF8; Write-Host "Log: $f" -ForegroundColor DarkGray } catch { }
}
function Stop-Here([string]$m) {
    Say ''
    Say "STOPPED - $m" 'Red'
    Say 'Nothing was changed by this step.' 'Red'
    Save-Log
    exit 1
}
function G {
    $out = & git -c safe.directory=* -C $App @args 2>&1 | ForEach-Object { "$_" }
    $script:GitOk = ($LASTEXITCODE -eq 0)
    return $out
}

# ---- 0. the app folder -------------------------------------------------------
if (-not $App) { $App = (Get-Location).Path }
$App = (Resolve-Path $App -ErrorAction SilentlyContinue).Path
if (-not $App -or -not (Test-Path (Join-Path $App '.git')) -or -not (Test-Path (Join-Path $App 'server.js'))) {
    Stop-Here "App folder not found or not a TNA app with git: '$App'. Use -App C:\Apps\<app>."
}
$App = $App.TrimEnd('\')
$leaf = Split-Path $App -Leaf
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Say ''
Say "TNA update - $App   ($(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), window: $(if ($isAdmin) { 'administrator' } else { 'normal' }))" 'Cyan'
Say '--------------------------------------------------------------------------' 'Cyan'

# ---- 1. how does it run: Windows service or pm2 ------------------------------
$svcName = $null
foreach ($k in @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction SilentlyContinue)) {
    $pp = Get-ItemProperty "$($k.PSPath)\Parameters" -ErrorAction SilentlyContinue
    if ($pp -and $pp.AppDirectory -and "$($pp.AppDirectory)".TrimEnd('\') -ieq $App -and "$($pp.AppParameters)" -match 'server\.js') {
        $sv = Get-Service $k.PSChildName -ErrorAction SilentlyContinue
        if ($sv) { $svcName = $k.PSChildName; $svcLog = $pp.AppStdout; $svcState = "$($sv.Status)"; break }
    }
}
$script:pidSeen = 0; $script:pidMoves = 0
if ($svcName) {
    $name = $svcName
    if (-not $isAdmin) { Stop-Here "This app runs as the Windows service $svcName. Open PowerShell with ""Run as administrator"" and run the line again." }
    if ($svcState -ne 'Running') { Stop-Here "The Windows service $svcName is '$svcState' right now, not running. Look at it first (Get-Service $svcName; log: $svcLog)." }
}
# Limbe's pm2 runs in a NORMAL window: an administrator window starts a second pm2 that steals it (app gone).
if (-not $svcName -and $isAdmin -and $leaf -eq 'Production') { Stop-Here 'This server (C:\Apps\Production, Limbe) must be updated from a NORMAL window, not "Run as administrator".' }
$pm2 = $null
if (-not $svcName) {
$cmd = Get-Command pm2.cmd -ErrorAction SilentlyContinue
if ($cmd) { $pm2 = $cmd.Source } elseif (Test-Path "$env:APPDATA\npm\pm2.cmd") { $pm2 = "$env:APPDATA\npm\pm2.cmd" }
if (-not $pm2) { Stop-Here 'pm2 was not found for this Windows user. Restart the app by hand, or run this as the user that runs pm2.' }
$daemons = @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'pm2[\\/]lib[\\/]Daemon\.js' })
if ($daemons.Count -eq 0) { Stop-Here 'pm2 is not running (no pm2 daemon). This script never starts pm2 by itself - start the app the normal way first.' }
# Left-over pm2 daemons from wrong windows sit idle (no apps under them) - they are ignored. The one that RUNS apps is the real pm2.
$nodeKids = @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue)
$busy = @($daemons | Where-Object { $dpid = $_.ProcessId; @($nodeKids | Where-Object { $_.ParentProcessId -eq $dpid }).Count -gt 0 })
if ($busy.Count -eq 0) { Stop-Here "No pm2 daemon is running any app ($($daemons.Count) idle). Start the app the normal way first." }
if ($busy.Count -gt 1) {
    $busy | ForEach-Object { $dpid = $_.ProcessId; Say ("   pm2 daemon pid $dpid started $($_.CreationDate) runs " + @($nodeKids | Where-Object { $_.ParentProcessId -eq $dpid }).Count + ' app process(es)') 'Yellow' }
    Stop-Here "$($busy.Count) pm2 daemons are each running apps (a wrong window started a second pm2). Fix that first - ask Claude."
}
$daemon = $busy[0]
if ($daemons.Count -gt 1) { Say "pm2: daemon pid $($daemon.ProcessId) runs the apps; $($daemons.Count - 1) idle left-over daemon(s) ignored" 'DarkGray' }
if (-not $isAdmin) {
    $dp = Get-Process -Id $daemon.ProcessId -ErrorAction SilentlyContinue
    if ($dp -and -not $dp.Path) { Stop-Here 'pm2 on this server runs as administrator. Open PowerShell with "Run as administrator" and run the line again.' }
}
}
# small node helpers live in temp files (Windows PowerShell 5.1 strips double quotes from inline node -e code)
$jsDir = Join-Path $env:TEMP 'update_tna_js'; New-Item -ItemType Directory -Force $jsDir | Out-Null
$jsJ = Join-Path $jsDir 'pm2list.js'
$jsP = Join-Path $jsDir 'pkgnew.js'
Set-Content $jsP -Encoding ASCII -Value 'const fs=require("fs"),path=require("path");const rd=f=>{try{return JSON.parse(fs.readFileSync(f,"utf8").trim()).dependencies||{}}catch(e){return {}}};const o=rd(process.argv[2]),n=rd(process.argv[3]);Object.keys(n).filter(k=>o[k]!==n[k]&&!fs.existsSync(path.join(process.argv[4],"node_modules",k,"package.json"))).forEach(k=>console.log(k+"@"+n[k]))'
Set-Content $jsJ -Encoding ASCII -Value 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{let a;try{a=JSON.parse(s.slice(s.indexOf("[")))}catch(e){console.log("ERR "+e.message);return}a.forEach(p=>{const e=p.pm2_env||{};console.log([p.name,e.pm_cwd||"",p.pid||0,e.status||"",e.restart_time||0].join("\t"))})})'
function Get-Pm2List { $raw = & $pm2 jlist 2>$null; ($raw -join "`n") | node $jsJ }
# name, pid, status and restarts of the app(s) - the same shape for pm2 and for the Windows service
function Get-AppStates {
    if ($svcName) {
        $s = Get-CimInstance Win32_Service -Filter "Name='$svcName'" -ErrorAction SilentlyContinue
        $kid = if ($s -and $s.ProcessId) { Get-CimInstance Win32_Process -Filter "ParentProcessId=$($s.ProcessId) AND Name='node.exe'" -ErrorAction SilentlyContinue | Select-Object -First 1 }
        $id = if ($kid) { [int]$kid.ProcessId } else { 0 }
        if ($id -and $id -ne $script:pidSeen) { if ($script:pidSeen) { $script:pidMoves++ }; $script:pidSeen = $id }
        return [pscustomobject]@{ Name = $svcName; Cwd = $App; Pid = $id; Status = $(if ($id -and $s.State -eq 'Running') { 'online' } else { "$($s.State), no app process" }); Restarts = $script:pidMoves }
    }
    Get-Pm2List | Where-Object { $_ -and $_ -notlike 'ERR *' } | ForEach-Object { $p = $_ -split "`t"; [pscustomobject]@{ Name = $p[0]; Cwd = $p[1].TrimEnd('\'); Pid = [int]$p[2]; Status = $p[3]; Restarts = [int]$p[4] } }
}
function Restart-App { if ($svcName) { Restart-Service $svcName -Force -WarningAction SilentlyContinue -ErrorAction SilentlyContinue } else { & $pm2 restart $name 2>&1 | Out-Null } }
function Show-AppLog {
    if ($svcName) { if ($svcLog -and (Test-Path $svcLog)) { Get-Content $svcLog -Tail 20 -Encoding UTF8 | ForEach-Object { Say "   $_" 'DarkGray' } } }
    else { & $pm2 logs $name --lines 20 --nostream 2>&1 | ForEach-Object { Say "   $_" 'DarkGray' } }
}
$restartHint = if ($svcName) { "Restart-Service $svcName" } else { "pm2 restart" }
if ($svcName) {
    $p0 = Get-AppStates
    Say "Windows service: $name   $svcState, app pid $($p0.Pid)"
    if ($p0.Status -ne 'online') { Stop-Here "The service $svcName runs, but the app under it does not. Look at it first (log: $svcLog)." }
} else {
$lines = @(Get-Pm2List)
if ($lines.Count -and $lines[0] -like 'ERR *') { Stop-Here "Could not read the pm2 list ($($lines[0]))." }
$procs = @($lines | Where-Object { $_ } | ForEach-Object { $p = $_ -split "`t"; [pscustomobject]@{ Name = $p[0]; Cwd = $p[1].TrimEnd('\'); Pid = [int]$p[2]; Status = $p[3]; Restarts = [int]$p[4] } })
$mine = @(if ($Pm2Name) { $procs | Where-Object { $_.Name -eq $Pm2Name } } else { $procs | Where-Object { $_.Cwd -ieq $App } })
if ($mine.Count -ne 1) {
    Say ('pm2 apps: ' + (($procs | ForEach-Object { "$($_.Name) [$($_.Cwd)]" }) -join ', '))
    Stop-Here "Found $($mine.Count) pm2 app(s) for $App. Run again with -Pm2Name <name>."
}
$p0 = $mine[0]; $name = $p0.Name
Say "pm2 app: $name   status $($p0.Status), pid $($p0.Pid)"
if ($p0.Status -ne 'online') { Stop-Here "$name is '$($p0.Status)' right now, not online. Look at it first (pm2 logs $name)." }
$appParent = (Get-CimInstance Win32_Process -Filter "ProcessId=$($p0.Pid)" -ErrorAction SilentlyContinue).ParentProcessId
if ($appParent -ne $daemon.ProcessId) { Stop-Here "$name (pid $($p0.Pid)) is not run by the pm2 daemon this window talks to (pid $($daemon.ProcessId)). Wrong window? Ask Claude." }
$restartHint = "pm2 restart $name"
}
$oldPorts = @(Get-NetTCPConnection -State Listen -OwningProcess $p0.Pid -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort -Unique | Sort-Object)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
function Get-HttpCode([int]$port) {
    # http first, then https (self-signed is fine here - it is this server talking to itself)
    foreach ($scheme in 'http', 'https') {
        $code = 0
        if ($scheme -eq 'https') { [Net.ServicePointManager]::ServerCertificateValidationCallback = { $true } }
        try { $r = Invoke-WebRequest -Uri "${scheme}://127.0.0.1:$port/Login.html" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop; $code = [int]$r.StatusCode }
        catch { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } }
        finally { if ($scheme -eq 'https') { [Net.ServicePointManager]::ServerCertificateValidationCallback = $null } }
        if ($code -gt 0) { return $code }
    }
    return 0
}
# the app's web port = the one that answers a web page now (others, e.g. device ports, only have to be open again afterwards)
$webPort = 0
foreach ($port in $oldPorts) { $c = Get-HttpCode $port; if ($c -gt 0 -and $c -lt 500) { $webPort = $port; break } }
Say ('Listening on port(s): ' + $(if ($oldPorts.Count) { $oldPorts -join ', ' } else { 'none found' }) + $(if ($webPort) { "   web port $webPort answers" } else { '   (no port answers a web page - health check uses pm2 + ports only)' }))

# ---- 2. what is new ----------------------------------------------------------
$lockF = Join-Path $App '.git\index.lock'
if ((Test-Path $lockF) -and -not (Get-Process git -ErrorAction SilentlyContinue)) { Remove-Item $lockF -Force -ErrorAction SilentlyContinue }
$null = G fetch -q origin
if (-not $script:GitOk) { Stop-Here 'git fetch failed (network / access to the cloud repository).' }
$old = (G rev-parse HEAD | Select-Object -First 1).Trim()
$new = (G rev-parse origin/main | Select-Object -First 1).Trim()
$oldTxt = (G log -1 --format="%h %ad %s" --date=short $old | Select-Object -First 1)
$newTxt = (G log -1 --format="%h %ad %s" --date=short $new | Select-Object -First 1)
Say "This server:  $oldTxt"
Say "Cloud:        $newTxt"
if ($old -eq $new) { Say ''; Say "Already on the newest version. Nothing to do." 'Green'; Save-Log; exit 0 }
$null = G merge-base --is-ancestor $old $new
if (-not $script:GitOk) { Stop-Here 'The cloud version is not newer than this server (older version, or commits were made on this server).' }

# ---- 3. checks ---------------------------------------------------------------
$status = @(G status --porcelain | Where-Object { $_ })
$hand = @($status | Where-Object { $_ -notlike '`?`? *' })
if ($hand.Count) { Say 'Files changed by hand on this server:' 'Yellow'; $hand | ForEach-Object { Say "   $_" 'Yellow' }; Stop-Here 'An update would throw these hand changes away. Bring them into QC first (or ask Claude), then run again.' }
$changed = @(G diff --name-only $old $new | Where-Object { $_ })
$added = @(G diff --name-only --diff-filter=A $old $new | Where-Object { $_ })
$untracked = @(G ls-files --others --exclude-standard | Where-Object { $_ })
$clash = @($untracked | Where-Object { $added -contains $_ })
$phone = @($changed | Where-Object { $_ -match '^(android/|www/)|\.(apk|aab|jks|keystore|p12)$' })
if ($phone.Count) { Stop-Here ('Phone files are in this update - they must never come to a server: ' + ($phone -join ', ')) }
$srvOnly = @($changed | Where-Object { $_ -match '^(secrets\.env|\.env|web\.config|ecosystem\.config\.js|config\.js|database\.js|config/database\.js|\.gitignore|public/release/|uploads/|private_exports/|public/logo\.|public/Background\.)|(firebase[^/]*\.json|serviceaccount[^/]*\.json)$' })
if ($srvOnly.Count) { Stop-Here ('This update would change files that belong to this server only: ' + ($srvOnly -join ', ')) }
# npm packages the new version needs that are not installed here
if ($changed -contains 'package.json') {
    $tmpO = Join-Path $env:TEMP 'upd_pkg_old.json'; $tmpN = Join-Path $env:TEMP 'upd_pkg_new.json'
    G show "${old}:package.json" | Set-Content $tmpO -Encoding UTF8
    G show "${new}:package.json" | Set-Content $tmpN -Encoding UTF8
    $missing = @(node $jsP $tmpO $tmpN $App | Where-Object { $_ })
    if ($LASTEXITCODE -ne 0) { Stop-Here "Could not compare the npm packages of the two versions." }
    if ($missing.Count) { Stop-Here ('The new version needs npm package(s) that are not installed here: ' + ($missing -join ', ') + '. Install them first (ask Claude for the exact command).') }
}
# the new server.js must at least parse
$tmpS = Join-Path $env:TEMP 'upd_server_new.js'
G show "${new}:server.js" | Set-Content $tmpS -Encoding UTF8
$null = node --check $tmpS 2>&1
if ($LASTEXITCODE -ne 0) { Stop-Here 'The new server.js does not parse - this build is broken. Tell Claude.' }
if (-not (Test-Path (Join-Path $App 'secrets.env')) -and -not (Test-Path (Join-Path $App '.env'))) { Stop-Here 'No secrets.env (or .env) in the app folder - something is already wrong here. Not updating.' }

$commits = @(G log --format="%h %ad %s" --date=short "$old..$new")
Say ''
Say "Coming in: $($commits.Count) version(s), $($changed.Count) file(s)" 'Cyan'
$commits | Select-Object -First 15 | ForEach-Object { Say "   $_" }
if ($clash.Count) { Say "Untracked file(s) in the way, will be moved to the backup: $($clash -join ', ')" 'Yellow' }
if ($CheckOnly) { Say ''; Say 'Check only - all checks passed, nothing was changed. Run without -CheckOnly to update.' 'Green'; Save-Log; exit 0 }

# ---- 4. backup ---------------------------------------------------------------
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$script:Bk = (New-Item -ItemType Directory -Force "C:\Apps\_config_backups\${leaf}_${stamp}_pull").FullName
"HEAD before: $oldTxt" | Set-Content (Join-Path $script:Bk 'head.txt')
"$old" | Set-Content (Join-Path $script:Bk 'head_full.txt')
$status | Set-Content (Join-Path $script:Bk 'status.txt')
G stash list | Set-Content (Join-Path $script:Bk 'stash.txt')
$keep = @('secrets.env', '.env', 'web.config', 'ecosystem.config.js', 'config.js', 'database.js', 'config\database.js',
    'public\logo.png', 'public\logo.jpg', 'public\logo.svg', 'public\Background.jpeg', 'public\Background.jpg', 'public\Background.png')
$keep += @(Get-ChildItem $App -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(firebase.*|serviceaccount.*)\.json$' } | ForEach-Object { $_.Name })
$hashes = @()
foreach ($f in $keep) {
    $src = Join-Path $App $f
    if (Test-Path $src -PathType Leaf) {
        $dst = Join-Path $script:Bk $f
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Copy-Item $src $dst -Force
        $hashes += [pscustomobject]@{ Rel = $f; Hash = (Get-FileHash $src).Hash }
    }
}
$hashes | ForEach-Object { "$($_.Hash)  $($_.Rel)" } | Set-Content (Join-Path $script:Bk 'hashes.txt')
foreach ($u in $clash) {
    $dst = Join-Path $script:Bk ('untracked_moved\' + ($u -replace '/', '\'))
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    Move-Item (Join-Path $App ($u -replace '/', '\')) $dst -Force
}
Say ''
Say "Backup: $($script:Bk)  ($($hashes.Count) config file(s))" 'Green'

function Restore-Config {
    $n = 0
    foreach ($h in $hashes) {
        $p = Join-Path $App $h.Rel
        $now = if (Test-Path $p) { (Get-FileHash $p).Hash } else { 'MISSING' }
        if ($now -ne $h.Hash) { Copy-Item (Join-Path $script:Bk $h.Rel) $p -Force; Say "   $($h.Rel): CHANGED - put back from the backup" 'Yellow'; $n++ }
    }
    return $n
}

# ---- 5. update ---------------------------------------------------------------
$null = G reset -q --hard $new
if (-not $script:GitOk) {
    $null = G reset -q --hard $old
    Stop-Here 'git could not move to the new version (a file in use?). The server is back on the old version.'
}
Say ('Code now: ' + (G log -1 --format="%h %ad %s" --date=short | Select-Object -First 1)) 'Green'
$put = Restore-Config
if ($put -eq 0) { Say 'Config files: all SAME' 'Green' }

# ---- 6. restart + health -----------------------------------------------------
function Test-Healthy([int]$prevPid, [int]$seconds) {
    $deadline = (Get-Date).AddSeconds($seconds); $good = 0; $first = $null; $why = 'not checked yet'
    Start-Sleep -Seconds 8
    while ((Get-Date) -lt $deadline) {
        $q = @(Get-AppStates | Where-Object { $_.Name -eq $name })
        $ok = $false
        if ($q.Count -ne 1) { $why = 'the app is not in the list' }
        elseif ($q[0].Status -ne 'online' -or $q[0].Pid -le 0) { $why = "status '$($q[0].Status)'" }
        elseif ($q[0].Pid -eq $prevPid) { $why = 'the old process is still running' }
        else {
            if ($null -eq $first) { $first = $q[0].Restarts }
            if ($q[0].Restarts -gt $first + 1) { $why = "it keeps crashing (restarted $($q[0].Restarts - $first) times)"; $good = 0; break }
            $ok = $true
            if ($webPort) {
                $owner = @(Get-NetTCPConnection -State Listen -LocalPort $webPort -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique)
                if (-not ($owner -contains $q[0].Pid)) { $ok = $false; $why = $(if ($owner.Count) { "web port $webPort is held by another process (pid $($owner -join ',')) - an old copy still running?" } else { "nothing listens on web port $webPort yet" }) }
                else { $code = Get-HttpCode $webPort; if ($code -eq 0 -or $code -ge 500) { $ok = $false; $why = "web port $webPort answers HTTP $code" } }
            }
        }
        if ($ok) { $good++; if ($good -ge 3) { return @{ Ok = $true; Why = 'healthy' } } } else { $good = 0 }
        Start-Sleep -Seconds 5
    }
    return @{ Ok = $false; Why = $why }
}

Say ''
Say "Restarting $name ..." 'Cyan'
Restart-App
$h = Test-Healthy $p0.Pid $HealthSeconds
if ($h.Ok) {
    $pn = @(Get-AppStates | Where-Object { $_.Name -eq $name })[0]
    Say "Healthy: $name online, pid $($pn.Pid)$(if ($webPort) { ", web port $webPort answers" })" 'Green'
    foreach ($port in ($oldPorts | Where-Object { $_ -ne $webPort })) {
        $owner = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique)
        if ($owner -contains [int]$pn.Pid) { Say "   port $port open again" 'Green' } else { Say "   WARNING: port $port is not open again yet (was open before) - check it in a minute" 'Yellow' }
    }
    Say ''
    Say "DONE - updated $leaf to $newTxt" 'Green'
    Say "To undo by hand: git -C $App reset --hard $($old.Substring(0,8)) and $restartHint (config backup: $($script:Bk))" 'DarkGray'
    Save-Log
    exit 0
}

# ---- 7. not healthy = back to the old version --------------------------------
Say "NOT HEALTHY: $($h.Why)" 'Red'
Say '--- last log lines ---' 'DarkGray'
Show-AppLog
Say "Going back to the old version ($oldTxt) ..." 'Yellow'
$null = G reset -q --hard $old
$null = Restore-Config
foreach ($u in $clash) { $src = Join-Path $script:Bk ('untracked_moved\' + ($u -replace '/', '\')); if (Test-Path $src) { Copy-Item $src (Join-Path $App ($u -replace '/', '\')) -Force; Say "   $u put back" } }
Restart-App
$h2 = Test-Healthy -1 $HealthSeconds
if ($h2.Ok) { Say "ROLLED BACK - $leaf is back on $oldTxt and healthy. The update did NOT go in. Send this log to Claude." 'Yellow' }
else { Say "ROLLED BACK, but the old version is not healthy either ($($h2.Why)). Look at it now: $(if ($svcName) { $svcLog } else { "pm2 logs $name" })" 'Red' }
Save-Log
exit 2
