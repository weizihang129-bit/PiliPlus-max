/// 「设置 → 从压缩包更新」的 Windows 更新器脚本（PowerShell 5.1 可直接执行）。
///
/// 运行方式：应用校验并解压新版本到临时目录后，把本脚本写到
/// `%TEMP%\PiliPlusUpdater\update_<ts>.ps1`，用独立进程启动，随后应用退出。
/// 脚本负责：等待旧进程退出 → 备份并替换安装目录 → 启动新版本 → 成功后清理备份，
/// 新版明确启动失败才回滚，未确认时保留备份。结果写入 result.json。
///
/// 注意：脚本以 UTF-8 带 BOM 写出（Windows PowerShell 5.1 读无 BOM 的 UTF-8 会把中文读乱）。
const String kZipUpdaterScript = r'''
param(
  [Parameter(Mandatory=$true)][int]$ParentPid,
  [Parameter(Mandatory=$true)][string]$InstallDir,
  [Parameter(Mandatory=$true)][string]$StageNewDir,
  [Parameter(Mandatory=$true)][string]$ExeName,
  [Parameter(Mandatory=$true)][string]$FromVersion,
  [Parameter(Mandatory=$true)][string]$ToVersion,
  [Parameter(Mandatory=$true)][string]$ResultFile,
  [Parameter(Mandatory=$true)][string]$LogFile
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Write-Log([string]$msg) {
  try {
    $line = ('[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg)
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
  } catch { }
}

function Write-Result([string]$status, [string]$stage, [string]$message) {
  try {
    $dir = Split-Path -Parent $ResultFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
      New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $obj = [ordered]@{
      status      = $status
      stage       = $stage
      message     = $message
      fromVersion = $FromVersion
      toVersion   = $ToVersion
      installDir  = $InstallDir
      time        = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    }
    $json = $obj | ConvertTo-Json -Compress
    [System.IO.File]::WriteAllText($ResultFile, $json, (New-Object System.Text.UTF8Encoding($false)))
  } catch { }
}

function Remove-StageRoot {
  try {
    $newDir = Split-Path -Parent $StageNewDir
    $rootDir = Split-Path -Parent $newDir
    if ((Split-Path -Leaf $StageNewDir) -ne 'PiliPlus_max' -or
        (Split-Path -Leaf $newDir) -ne 'new' -or
        (Split-Path -Leaf $rootDir) -notmatch '^\.piliplus_update_\d{13}$' -or
        (Split-Path -Parent $rootDir) -ne $parentDir) { return }
    if (Test-Path -LiteralPath $rootDir -PathType Container) {
      Remove-Item -LiteralPath $rootDir -Recurse -Force -ErrorAction SilentlyContinue
    }
  } catch { }
}

# 更新器进程的当前目录不能留在安装目录内：Windows 不允许重命名仍被任意进程作为
# 当前工作目录的文件夹（会报「正在使用中」）。这里先切到系统临时目录，双保险。
try {
  $workDir = [System.IO.Path]::GetTempPath()
  [Environment]::CurrentDirectory = $workDir
  Set-Location -LiteralPath $workDir
  Write-Log ('workdir: ' + [Environment]::CurrentDirectory)
} catch {
  Write-Log ('workdir switch failed: ' + $_.Exception.Message.Trim())
}

Write-Log ('start: parentPid={0} install={1} stage={2} from={3} to={4}' -f $ParentPid, $InstallDir, $StageNewDir, $FromVersion, $ToVersion)

# 1. 等待旧进程退出（最多 60 秒）
$exited = $false
$deadline = (Get-Date).AddSeconds(60)
while ((Get-Date) -lt $deadline) {
  $p = Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
  if ($null -eq $p) { $exited = $true; break }
  Start-Sleep -Milliseconds 200
}
if (-not $exited) {
  Write-Log 'parent exit timeout'
  Write-Result 'failed' 'wait' '等待旧版本退出超时，已取消更新，原程序未受影响'
  exit 0
}
Write-Log 'parent exited'
Start-Sleep -Milliseconds 400

$installLeaf = $InstallDir.TrimEnd('\')
$parentDir = Split-Path -Parent $installLeaf
$origLeaf = Split-Path -Leaf $installLeaf
$stageExe = Join-Path $StageNewDir $ExeName

# 2. 解压目录二次核对
if (-not (Test-Path -LiteralPath $stageExe -PathType Leaf)) {
  Write-Log ('stage exe missing: ' + $stageExe)
  Write-Result 'failed' 'stage' ('解压目录不完整（缺少 ' + $ExeName + '），更新已取消，原程序未受影响')
  Remove-StageRoot
  exit 0
}

$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$backupDir = Join-Path $parentDir ($origLeaf + '.pili_bak_' + $ts)
$movedOld = $false
$placedNew = $false

try {
  # 3. 旧目录改名备份（带重试，应对其它实例/杀毒软件短暂占用）
  $try = 0
  while ($true) {
    try {
      if (Test-Path -LiteralPath $backupDir) {
        throw '备份目录已存在，停止覆盖'
      }
      Move-Item -LiteralPath $installLeaf -Destination $backupDir -ErrorAction Stop
      break
    } catch {
      $try++
      if ($try -ge 40) {
        $msg = $_.Exception.Message.Trim()
        Write-Log ('backup rename failed after 20s: ' + $msg)
        Write-Result 'failed' 'backup' ('无法挪动当前程序目录（可能有其它 PiliPlus max 窗口仍在运行，或没有写入权限）：' + $msg)
        Remove-StageRoot
        exit 0
      }
      Start-Sleep -Milliseconds 500
    }
  }
  $movedOld = $true
  Write-Log ('backup ok: ' + $backupDir)

  # 4. 新版本目录就位（沿用原安装路径，快捷方式不失效）
  $try = 0
  while ($true) {
    try {
      Move-Item -LiteralPath $StageNewDir -Destination $installLeaf -ErrorAction Stop
      break
    } catch {
      $try++
      if ($try -ge 6) {
        throw ('新版本文件就位失败：' + $_.Exception.Message.Trim())
      }
      Start-Sleep -Milliseconds 500
    }
  }
  $placedNew = $true
  Write-Log ('new version placed: ' + $installLeaf)

  # 5. 错误弹窗也会维持进程存活，需收到本次启动的首帧确认。
  $newExe = Join-Path $installLeaf $ExeName
  $nonce = [Guid]::NewGuid().ToString('N')
  $ready = Join-Path (Split-Path -Parent $ResultFile) ('ready_' + $nonce + '.txt')
  $env:PILIPLUS_UPDATE_NONCE = $nonce
  try {
    $proc = Start-Process -FilePath $newExe -WorkingDirectory $installLeaf -PassThru
  } finally {
    $env:PILIPLUS_UPDATE_NONCE = $null
  }
  $confirmed = $false
  for ($i = 1; $i -le 60; $i++) {
    Start-Sleep -Milliseconds 250
    $proc.Refresh()
    if ($proc.HasExited) {
      throw ('新版本启动后立即退出了（退出码 ' + $proc.ExitCode + '）')
    }
    if ($i -lt 20) { continue }
    try {
      if ([IO.File]::Exists($ready) -and [IO.File]::ReadAllText($ready) -eq [string]$proc.Id) {
        $confirmed = $true
        break
      }
    } catch { }
  }
  if (-not $confirmed) {
    Write-Log ('startup unconfirmed; backup kept: ' + $backupDir)
    Write-Result 'pending' 'unconfirmed' ('未收到新版首帧确认。已保留原版本备份：' + $backupDir)
    Remove-StageRoot
    exit 0
  }
  Remove-Item -LiteralPath $ready -Force -ErrorAction SilentlyContinue
  Write-Log ('new version ready: pid=' + $proc.Id)

  # 6. 成功：回报结果并清理备份 / 临时解压目录
  Write-Result 'success' 'done' ('已从 ' + $FromVersion + ' 更新到 ' + $ToVersion)
  try {
    Remove-Item -LiteralPath $backupDir -Recurse -Force -ErrorAction Stop
    Write-Log 'backup removed'
  } catch {
    Write-Log ('backup cleanup deferred: ' + $_.Exception.Message.Trim())
  }
  Remove-StageRoot
  exit 0
} catch {
  $reason = $_.Exception.Message.Trim()
  Write-Log ('FAILED: ' + $reason)
  try {
    # 回滚：把启动失败的新目录移走，恢复备份
    if ($placedNew -and (Test-Path -LiteralPath $installLeaf)) {
      $failedDir = $installLeaf + '.pili_failed_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
      if (Test-Path -LiteralPath $failedDir) { throw '失败目录已存在' }
      Move-Item -LiteralPath $installLeaf -Destination $failedDir -ErrorAction Stop
    }
    if (-not $movedOld -or (Test-Path -LiteralPath $installLeaf) -or
        -not (Test-Path -LiteralPath (Join-Path $backupDir $ExeName) -PathType Leaf)) {
      throw '无法确认备份或原目录状态'
    }
    Move-Item -LiteralPath $backupDir -Destination $installLeaf -ErrorAction Stop
    $oldExe = Join-Path $installLeaf $ExeName
    if (-not (Test-Path -LiteralPath $oldExe -PathType Leaf)) { throw '未找到恢复后的程序' }
    Write-Log 'rollback restored old version'
    try {
      Start-Process -FilePath $oldExe -WorkingDirectory $installLeaf | Out-Null
      Write-Log 'old version restarted'
    } catch {
      Write-Log ('restart old failed: ' + $_.Exception.Message.Trim())
    }
    Remove-StageRoot
    Write-Result 'failed' 'apply' ($reason + '；已恢复旧版本 ' + $FromVersion)
  } catch {
    Write-Log ('ROLLBACK FAILED: ' + $_.Exception.Message.Trim())
    Write-Result 'failed' 'rollback' ($reason + '；回滚失败，备份目录：' + $backupDir)
  }
  exit 0
}
''';
