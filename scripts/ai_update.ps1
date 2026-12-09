# AI系のCLIとアプリを最新にする（Windows 用・会社の 3090 機 nsk3090 で作成）。定期実行 ai-apps-daily-update-win から呼ばれる。手でも叩ける。
#   powershell -NoProfile -ExecutionPolicy Bypass -File ~/claude-dotfiles/scripts/ai_update.ps1              … CLI更新＋更新待ちのアプリを再起動
#   powershell -NoProfile -ExecutionPolicy Bypass -File ~/claude-dotfiles/scripts/ai_update.ps1 -NoRestart   … CLI更新だけ。アプリは「更新待ち」を報告するだけ
# Mac 版は ai_update.sh。決まりは同じ（2026-11-12 深石さんと決めた）:
#   ・agent-browser は 0.34.0 固定運用なので更新しない
#   ・アプリを再起動するのは「起動中」かつ「更新待ち」のものだけ（無駄に落とさない）。起動していないアプリも更新を入れるが、起動はしない（Antigravity・Grok Bot・Cursor）（2026-12-09〜）
#   ・Claude デスクトップは定期実行そのものが中で動くので再起動しない
#   ・claude remote-control は再起動しない（旧版のままなら報告するだけ）
#   ・失敗した更新を別の方法でやり直さない
# 出力: 1行1件。先頭の語で種別が分かる（更新 / 変化なし / 再起動 / 更新待ち / 注意 / 失敗）。終了コードは常に 0。
#
# ⚠️ Claude デスクトップ（MSIX）の中から動かすと、%LOCALAPPDATA% などへの書き込みがアプリ専用フォルダ
#   （%LOCALAPPDATA%\Packages\<アプリ>\LocalCache\）に振り替えられ、Start-Process で起動した子プロセスも同じ囲いの中で動く
#   （2026-11-12 nsk3090 で試験ファイルにより実測）。WMI（Win32_Process.Create）で起動したプロセスは囲いの外で動き、
#   画面のあるセッションにウィンドウも出る（同日実測）。そこでこのスクリプトは、囲いの中で呼ばれたと分かったら
#   自分自身を WMI で起動し直し、終わるのを待って結果を表示する（-Inner が付いた方が本体）。
#   アプリの更新待ちの見分け方（同日 nsk3090 で確認した置き場所）:
#     Antigravity … %LOCALAPPDATA%\antigravity-updater\ のインストーラの版 > 入っている版（閉じても入らない→スクリプトが pending を実行する）
#     Grok Bot    … %LOCALAPPDATA%\sand-updater\ のインストーラの版 > 入っている版（同上）
#     Cursor      … %TEMP%\vscode-stable-user-x64-*\CodeSetup-stable-<版>.exe の版、または更新サーバーの最新版 > 入っている版（2026-12-09〜 スクリプトが落として入れる）
#     ChatGPT（Codex アプリ・Store）と Claude デスクトップは見分ける方法が無い → 前回の版と比べて「更新」だけ報告する

param(
  [switch]$NoRestart,
  [switch]$Inner,
  [string]$LogPath
)

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$LA = $env:LOCALAPPDATA
$WorkDir = Join-Path $env:USERPROFILE '.ai_update'   # ログと前回の版（ユーザーフォルダは振り替えられない）
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

# ---------------- 外側: 囲いの中なら WMI で起動し直す ----------------
function Test-InPackage {
  $name = "_ai_update_probe_$([guid]::NewGuid().ToString('N')).txt"
  $probe = Join-Path $LA $name
  try { Set-Content -Path $probe -Value 'x' -ErrorAction Stop } catch { return $false }
  $redirected = @(Get-ChildItem -Path (Join-Path $LA 'Packages') -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName "LocalCache\Local\$name") }).Count -gt 0
  Remove-Item $probe -ErrorAction SilentlyContinue
  return $redirected
}

if (-not $Inner -and (Test-InPackage)) {
  $log = Join-Path $WorkDir ("run_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
  $self = $MyInvocation.MyCommand.Path
  $cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$self`" -Inner -LogPath `"$log`""
  if ($NoRestart) { $cmd += ' -NoRestart' }
  try {
    $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd } -ErrorAction Stop
  } catch { Write-Output "失敗: 囲いの外での起動（WMI）ができなかった: $($_.Exception.Message)"; exit 0 }
  if ($r.ReturnValue -ne 0) { Write-Output "失敗: 囲いの外での起動（WMI）ができなかった（戻り値 $($r.ReturnValue)）"; exit 0 }
  $deadline = (Get-Date).AddMinutes(30)
  while ((Get-Process -Id $r.ProcessId -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 3 }
  if (Get-Process -Id $r.ProcessId -ErrorAction SilentlyContinue) { Write-Output "失敗: 30分たっても終わらなかった（途中までのログ: $log）" }
  if (Test-Path $log) { Get-Content -Path $log -Encoding UTF8 } else { Write-Output "失敗: 結果のログが無い（$log）" }
  exit 0
}

# ---------------- 本体 ----------------
if (-not $LogPath) { $LogPath = Join-Path $WorkDir ("run_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss')) }
function Say([string]$line) {
  Write-Output $line
  Add-Content -Path $LogPath -Value $line -Encoding UTF8
}
# 古いログは30日で消す
Get-ChildItem $WorkDir -Filter 'run_*.log' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -ErrorAction SilentlyContinue

function Get-Ver([string]$text) {  # 文字列の中の最初の 数字.数字… を返す
  if ($text -match '\d+(\.\d+)+') { return $Matches[0] } else { return $null }
}
function To-Version([string]$v) {  # 比較用（4つまで）
  if (-not $v) { return $null }
  $parts = @($v.Split('.') | Select-Object -First 4)
  while ($parts.Count -lt 4) { $parts += '0' }   # 2.31.2 と 2.31.2.0 を同じ版として比べる
  try { return [version]($parts -join '.') } catch { return $null }
}
function Short([string]$s) { $t = ($s -replace '\s+', ' ').Trim(); if ($t.Length -gt 200) { $t.Substring($t.Length - 200) } else { $t } }

# ---- CLI ----
# $isInstalled: コマンド本体があるか。$getVer: 起動して版を読む（起動できなければ空）
# 2026-11-19: 11-18 に npm の更新で Codex CLI の部品（@openai/codex-win32-x64）が入らず起動できなくなったのに
#   「更新: 0.169.0 → （空）」と出て気づけず、翌日は「入っていない」と出た。どちらも「失敗:」にする。
function Update-Cli([string]$name, [scriptblock]$isInstalled, [scriptblock]$getVer, [scriptblock]$doUpdate) {
  if (-not (& $isInstalled)) { Say "注意: $name は入っていない（飛ばした）"; return }
  $before = & $getVer
  if (-not $before) { Say "失敗: $name は入っているが起動できない（版が読めない・更新しなかった。入れ直しが必要）"; return }
  $out = & $doUpdate 2>&1 | Out-String
  $code = $LASTEXITCODE
  $after = & $getVer
  if ($code -ne 0) { Say "失敗: $name の更新（$before のまま・終了コード $code）: $(Short $out)"; return }
  if (-not $after) { Say "失敗: $name の更新後に起動できない（$before から・版が読めない。入れ直しが必要）: $(Short $out)"; return }
  if ($before -ne $after) { Say "更新: $name $before → $after" } else { Say "変化なし: $name $before" }
}

$ClaudeExe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
Say '== CLI =='
Update-Cli 'Claude Code' { Test-Path $ClaudeExe } { Get-Ver ((& $ClaudeExe --version 2>$null) -join ' ') } { & $ClaudeExe update }
Update-Cli 'Codex CLI' { [bool](Get-Command codex.cmd -ErrorAction SilentlyContinue) } { Get-Ver ((& codex.cmd --version 2>$null) -join ' ') } { & npm.cmd i -g '@openai/codex@latest' }

# remote-control が旧版のまま動いていないか（起動時刻が Claude Code の入れ替えより前なら旧版）
$verDir = Join-Path $env:USERPROFILE '.local\share\claude\versions'
$newest = Get-ChildItem $verDir -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($newest) {
  Get-CimInstance Win32_Process -Filter "Name='claude.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'remote-control' } | ForEach-Object {
      if ($_.CreationDate -lt $newest.LastWriteTime) {
        Say ("注意: claude remote-control（pid {0}・{1} 起動）は旧版のまま。再起動していない" -f $_.ProcessId, $_.CreationDate.ToString('MM/dd HH:mm'))
      }
    }
}

# ---- アプリ ----
Say '== アプリ =='
$StatePath = Join-Path $WorkDir 'state.json'
$State = @{}
if (Test-Path $StatePath) { try { (Get-Content $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $State[$_.Name] = $_.Value } } catch {} }

function Get-ExeVer([string]$exe) { if (Test-Path $exe) { (Get-Ver (Get-Item $exe).VersionInfo.ProductVersion) -replace '^(\d+\.\d+\.\d+)\.0$', '$1' } }
function Get-Running([string]$exe) { @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }) }
function Get-MaxVer([string[]]$vers) {
  $best = $null
  foreach ($v in $vers) { if ($v -and ((-not $best) -or (To-Version $v) -gt (To-Version $best))) { $best = $v } }
  return $best
}
function Pending-Electron([string]$dir) {  # electron-builder の更新用インストーラの版
  Get-MaxVer @(Get-ChildItem -Path (Join-Path $dir 'installer.exe'), (Join-Path $dir 'pending\*.exe') -ErrorAction SilentlyContinue |
    ForEach-Object { Get-Ver $_.VersionInfo.ProductVersion })
}
# 2026-12-09: Cursor は起動している間しか更新を落とさないため、起動しない日が続くと 3.33.23 のまま
#   （最新 3.33.34）なのに毎朝「更新待ちなし」と出ていた。Cursor 自身が使う更新の問い合わせ先
#   （api2.cursor.sh・ログの updateURL）に最新版を聞き、新しければ公式の配布元（downloads.cursor.com）から
#   インストーラを ~/.ai_update/cursor/ に落とし、署名（Anysphere, Inc.）を確かめて無言で入れる（深石さん了承済み）。
$script:CursorLatest = $null
function Get-CursorLatest {  # @{ Version; Url } か $null
  if ($script:CursorLatest) { return $script:CursorLatest }
  try {
    $prod = Get-Content (Join-Path $LA 'Programs\cursor\resources\app\product.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop `
      -Uri "https://api2.cursor.sh/updates/api/update/win32-x64-user/cursor/$($prod.version)/$($prod.commit)/stable"
    if ($r.StatusCode -ne 200 -or -not $r.Content) { return $null }   # 新しい版が無い時は 204
    $j = $r.Content | ConvertFrom-Json
    if ($j.version -and $j.url -like 'https://downloads.cursor.com/*') { $script:CursorLatest = @{ Version = [string]$j.version; Url = [string]$j.url } }
  } catch {}
  return $script:CursorLatest
}
function Pending-Cursor {
  $vers = @(Get-ChildItem -Path (Join-Path $env:TEMP 'vscode-stable-user-x64-*\CodeSetup-stable-*.exe') -ErrorAction SilentlyContinue |
    ForEach-Object { Get-Ver $_.Name })
  $latest = Get-CursorLatest
  if ($latest) { $vers += $latest.Version }
  Get-MaxVer $vers
}
function Get-CursorInstaller {  # 戻り値: @{ Path; Args; Error }
  $latest = Get-CursorLatest
  if (-not $latest) { return @{ Error = '最新版を問い合わせられなかった（api2.cursor.sh）' } }
  $dir = Join-Path $WorkDir 'cursor'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $exe = Join-Path $dir ("CursorUserSetup-x64-{0}.exe" -f $latest.Version)
  Get-ChildItem $dir -Filter 'CursorUserSetup-*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $exe } | Remove-Item -ErrorAction SilentlyContinue
  if (-not (Test-Path $exe)) {
    $tmp = "$exe.part"
    try {
      $ProgressPreference = 'SilentlyContinue'
      Invoke-WebRequest -UseBasicParsing -TimeoutSec 600 -Uri $latest.Url -OutFile $tmp -ErrorAction Stop
      Move-Item -Force $tmp $exe
    } catch { Remove-Item $tmp -ErrorAction SilentlyContinue; return @{ Error = "ダウンロードできなかった: $($_.Exception.Message)" } }
  }
  $sig = Get-AuthenticodeSignature $exe
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notlike '*O="Anysphere, Inc."*') {
    Remove-Item $exe -ErrorAction SilentlyContinue
    return @{ Error = "署名が確かめられない（$($sig.Status)・$($sig.SignerCertificate.Subject)）" }
  }
  return @{ Path = $exe; Args = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/MERGETASKS=!runcode') }
}

# 2026-11-19: Antigravity が 2.31.2 → 2.33.0 とアプリ自身の更新で上がっていたのに、毎回「変化なし」としか出なかった。
#   前回の実行の版を state.json に残し、変わっていれば「更新:」と出す（Report-Only と同じ考え方）。
function Handle-App([string]$name, [string]$exe, [scriptblock]$getPending, [scriptblock]$getInstaller) {
  if (-not (Test-Path $exe)) { return }
  $prev = $State[$name]
  $now = Get-ExeVer $exe
  $selfUpdated = [bool]($prev -and $now -and ($prev -ne $now))
  if ($selfUpdated) { Say "更新: $name $prev → $now（アプリ自身が入れた・前回の実行から）" }
  Restart-IfPending $name $exe $getPending $selfUpdated $getInstaller
  $v = Get-ExeVer $exe
  if ($v) { $State[$name] = $v }
}

# 2026-12-09: Antigravity は「ウィンドウを閉じる」だけでは更新が入らないと分かった（main.log。入るのはアプリの
#   「再起動して更新」＝quitAndInstall の時だけで、pending\Antigravity-x64.exe を --updated 付きで実行していた）。
#   そのため 12-09 は閉じて開き直しても 2.38.0 のまま、11-26〜12-05 は起動していないので 2.35.1 が10日入らなかった。
#   electron-builder のアプリ（Antigravity・Grok Bot）は、アプリが自分で落とした pending のインストーラを
#   署名（発行元）と update-info.json の sha512 を確かめてから、アプリと同じ引数＋無言（/S）で実行する。
#   起動していなかったアプリは、入れるだけで起動しない。
function Get-ElectronInstaller([string]$dir, [string]$signer) {  # 戻り値: @{ Path; Error }
  $info = Join-Path $dir 'pending\update-info.json'
  if (-not (Test-Path $info)) { return @{ Error = 'pending\update-info.json が無い' } }
  try { $j = Get-Content $info -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return @{ Error = 'update-info.json が読めない' } }
  if ($j.isAdminRightsRequired) { return @{ Error = '管理者権限が要る更新' } }
  $exe = Join-Path $dir ('pending\' + $j.fileName)
  if (-not (Test-Path $exe)) { return @{ Error = "インストーラが無い（$($j.fileName)）" } }
  $sig = Get-AuthenticodeSignature $exe
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notlike "*O=$signer*") { return @{ Error = "署名が確かめられない（$($sig.Status)・$($sig.SignerCertificate.Subject)）" } }
  $sha = [IO.File]::OpenRead($exe)
  try { $hash = [Convert]::ToBase64String([Security.Cryptography.SHA512]::Create().ComputeHash($sha)) } finally { $sha.Dispose() }
  if ($hash -ne $j.sha512) { return @{ Error = 'sha512 が update-info.json と合わない（ダウンロード途中の可能性）' } }
  return @{ Path = $exe; Args = @('--updated', '/S') }
}

function Close-App([string]$exe) {  # ウィンドウを閉じて終了させる（強制終了はしない）。終わったら $true
  for ($i = 0; $i -lt 40; $i++) {
    $procs = Get-Running $exe
    if ($procs.Count -eq 0) { return $true }
    $procs | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { [void]$_.CloseMainWindow() }
    Start-Sleep -Seconds 3
  }
  return ((Get-Running $exe).Count -eq 0)
}

function Restart-IfPending([string]$name, [string]$exe, [scriptblock]$getPending, [bool]$selfUpdated, [scriptblock]$getInstaller) {
  $before = Get-ExeVer $exe
  $pending = & $getPending
  if (-not $pending -or (To-Version $pending) -le (To-Version $before)) {
    if (-not $selfUpdated) { Say "変化なし: $name $before（更新待ちなし）" }
    return
  }
  if ($NoRestart) { Say "更新待ち: $name $before → $pending（再起動していない）"; return }
  $wasRunning = (Get-Running $exe).Count -gt 0

  if ($getInstaller) {
    # ---- Antigravity・Grok Bot・Cursor: 自分でインストーラを実行する ----
    $inst = & $getInstaller
    if (-not $inst.Path) { Say "失敗: $name $before → $pending を入れられなかった（$($inst.Error)）"; return }
    if ($wasRunning -and -not (Close-App $exe)) { Say "失敗: $name が終了しなかった（$before のまま・保存の確認画面かトレイ常駐の可能性）"; return }
    Start-Sleep -Seconds 3
    try {
      $p = Start-Process -FilePath $inst.Path -ArgumentList $inst.Args -PassThru -ErrorAction Stop
      if (-not $p.WaitForExit(300000)) { Say "失敗: $name のインストーラが5分たっても終わらなかった"; return }
      $code = $p.ExitCode
    } catch { Say "失敗: $name のインストーラを実行できなかった: $($_.Exception.Message)"; return }
    Start-Sleep -Seconds 3
    $after = Get-ExeVer $exe
    if ($wasRunning) {
      try { Start-Process -FilePath $exe -ErrorAction Stop } catch { Say "失敗: $name を起動し直せなかった（版は $after）: $($_.Exception.Message)"; return }
      Start-Sleep -Seconds 10
      if ((Get-Running $exe).Count -eq 0) { Say "失敗: $name を起動し直せなかった（版は $after）"; return }
    }
    if ((To-Version $after) -lt (To-Version $pending)) { Say "失敗: $name の更新が入らなかった（$before のまま・インストーラの終了コード $code）"; return }
    if ($wasRunning) { Say "再起動: $name $before → $after（更新を入れて起動し直した）" }
    else { Say "更新: $name $before → $after（更新待ちを入れた・起動していなかったので起動はしていない）" }
    return
  }

  # ---- Cursor: 終了すると自分で更新を入れる ----
  if (-not $wasRunning) { Say "更新待ち: $name $before → $pending（起動していないので触っていない）"; return }
  if (-not (Close-App $exe)) { Say "失敗: $name が終了しなかった（$before のまま・保存の確認画面かトレイ常駐の可能性）"; return }
  # 更新の適用を待つ（最長180秒）
  for ($i = 0; $i -lt 60; $i++) {
    if ((To-Version (Get-ExeVer $exe)) -ge (To-Version $pending)) { break }
    Start-Sleep -Seconds 3
  }
  Start-Sleep -Seconds 5
  try { Start-Process -FilePath $exe -ErrorAction Stop } catch { Say "失敗: $name を起動し直せなかった: $($_.Exception.Message)"; return }
  Start-Sleep -Seconds 10
  $after = Get-ExeVer $exe
  if ((Get-Running $exe).Count -eq 0) { Say "失敗: $name を起動し直せなかった（版は $after）"; return }
  if ($before -ne $after) { Say "再起動: $name $before → $after" } else { Say "再起動: $name $before のまま（更新は入らなかった）" }
}

function Report-Only([string]$name, [string]$key, [string]$ver, [string]$note) {  # 更新待ちを見分けられないアプリ
  if (-not $ver) { return }
  $prev = $State[$key]
  if ($prev -and $prev -ne $ver) { Say "更新: $name $prev → $ver（アプリ自身・Store が入れた）" }
  else { Say "変化なし: $name $ver（$note）" }
  $State[$key] = $ver
}

Handle-App 'Antigravity' (Join-Path $LA 'Programs\antigravity\Antigravity.exe') { Pending-Electron (Join-Path $LA 'antigravity-updater') } { Get-ElectronInstaller (Join-Path $LA 'antigravity-updater') 'Google LLC' }
Handle-App 'Grok Bot'    (Join-Path $LA 'Programs\Grok Bot\Grok Bot.exe')       { Pending-Electron (Join-Path $LA 'sand-updater') } { Get-ElectronInstaller (Join-Path $LA 'sand-updater') '"Anysphere, Inc."' }
Handle-App 'Cursor'      (Join-Path $LA 'Programs\cursor\Cursor.exe')           { Pending-Cursor } { Get-CursorInstaller }

$chatgpt = Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($chatgpt) { Report-Only 'ChatGPT（Codex アプリ）' 'OpenAI.Codex' ([string]$chatgpt.Version) 'Store が更新・更新待ちは見分けられない' }
$claudeApp = Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($claudeApp) { Report-Only 'Claude デスクトップ' 'Claude' ([string]$claudeApp.Version) '再起動しない・更新待ちは見分けられない' }

try { $State | ConvertTo-Json | Set-Content -Path $StatePath -Encoding UTF8 } catch { Say "注意: 前回の版の記録を保存できなかった: $($_.Exception.Message)" }
exit 0
