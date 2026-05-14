<#
.SYNOPSIS
  深度清理：高风险操作，每一项都会单独询问确认。
.DESCRIPTION
  仅在用户充分理解风险后执行。可单项执行，避免一次性全部启用。
.PARAMETER DryRun
  仅显示将要做什么，不真正执行。
.PARAMETER ComponentCleanup
  执行 DISM 组件清理（不可回滚旧更新，释放 2-10 GB）。
.PARAMETER RemoveWindowsOld
  删除 C:\Windows.old（删除后不能回退到旧版本系统）。
.PARAMETER DisableHibernate
  关闭休眠 (powercfg /h off)，释放等同物理内存大小的空间。
.PARAMETER ShrinkPagefile
  把 pagefile.sys 改为系统托管 / 设定上限（需重启）。
.PARAMETER PurgeRestorePoints
  仅保留最新一个系统还原点。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File deep-clean.ps1 -DryRun -ComponentCleanup
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File deep-clean.ps1 -RemoveWindowsOld
#>

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$ComponentCleanup,
    [switch]$RemoveWindowsOld,
    [switch]$DisableHibernate,
    [switch]$ShrinkPagefile,
    [switch]$PurgeRestorePoints
)

$ErrorActionPreference = 'Stop'

function Format-Size {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    return "$Bytes B"
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    Write-Host '! 深度清理需要管理员权限。请以管理员身份打开 PowerShell。' -ForegroundColor Red
    exit 1
}

function Confirm-Step {
    param([string]$Title, [string]$Detail)
    Write-Host ''
    Write-Host '----------------------------------------------' -ForegroundColor Cyan
    Write-Host "[$Title]" -ForegroundColor Yellow
    Write-Host $Detail
    if ($DryRun) {
        Write-Host '  (DRY) 跳过实际执行。' -ForegroundColor DarkGray
        return $false
    }
    $ans = Read-Host '是否执行？输入大写 YES 继续，其它任意键跳过'
    return $ans -ceq 'YES'
}

Write-Host '==============================================' -ForegroundColor Cyan
Write-Host '  Windows C 盘深度清理（高风险）'                 -ForegroundColor Cyan
if ($DryRun) { Write-Host '  ** 干跑模式 **' -ForegroundColor Yellow }
Write-Host '==============================================' -ForegroundColor Cyan

# 1. DISM 组件清理
if ($ComponentCleanup) {
    $ok = Confirm-Step 'DISM 组件清理' @"
将运行：
  Dism.exe /Online /Cleanup-Image /StartComponentCleanup /ResetBase
作用：清理 WinSxS 中可移除的旧组件、累积更新备份。
后果：清理后无法卸载已安装的累积更新。
预计释放：2 ~ 10 GB，执行时间 5 ~ 30 分钟。
"@
    if ($ok) {
        Dism.exe /Online /Cleanup-Image /StartComponentCleanup /ResetBase
    }
}

# 2. 删除 Windows.old
if ($RemoveWindowsOld) {
    $path = 'C:\Windows.old'
    if (-not (Test-Path $path)) {
        Write-Host '! C:\Windows.old 不存在，跳过。' -ForegroundColor DarkGray
    } else {
        $size = (Get-ChildItem $path -Recurse -Force -ErrorAction SilentlyContinue |
                 Measure-Object Length -Sum).Sum
        $ok = Confirm-Step '删除 Windows.old' @"
路径：$path
当前占用：$(Format-Size $size)
后果：升级回退期内（默认 10 天）会丧失回退到旧版 Windows 的能力。
"@
        if ($ok) {
            takeown /F $path /R /D Y | Out-Null
            icacls  $path /grant administrators:F /T /Q | Out-Null
            Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path $path) {
                Write-Host '  ! 仍有文件未删除，建议改用磁盘清理(cleanmgr)以"以前的 Windows 安装"选项移除。' -ForegroundColor Yellow
            } else {
                Write-Host ('  [OK] 已删除 Windows.old，释放约 {0}' -f (Format-Size $size)) -ForegroundColor Green
            }
        }
    }
}

# 3. 关闭休眠
if ($DisableHibernate) {
    $hf = Get-Item 'C:\hiberfil.sys' -Force -ErrorAction SilentlyContinue
    $sz = if ($hf) { $hf.Length } else { 0 }
    $ok = Confirm-Step '关闭休眠 (powercfg /h off)' @"
当前 hiberfil.sys 大小：$(Format-Size $sz)
后果：失去"休眠"与"快速启动"功能；笔记本电脑请谨慎。
执行命令：powercfg /h off
"@
    if ($ok) {
        powercfg.exe /h off
        Write-Host ('  [OK] 休眠已关闭，释放约 {0}' -f (Format-Size $sz)) -ForegroundColor Green
    }
}

# 4. 调整 pagefile.sys
if ($ShrinkPagefile) {
    $pf = Get-Item 'C:\pagefile.sys' -Force -ErrorAction SilentlyContinue
    $sz = if ($pf) { $pf.Length } else { 0 }
    $ok = Confirm-Step '将 pagefile 改为系统托管' @"
当前 pagefile.sys：$(Format-Size $sz)
将执行：关闭自动管理 -> 设置上限 2048MB（初始 1024MB）。
后果：内存吃紧时可能频繁分页；如不确定请保持默认。需要重启生效。
"@
    if ($ok) {
        $cs = Get-WmiObject Win32_ComputerSystem -EnableAllPrivileges
        $cs.AutomaticManagedPagefile = $false
        $cs.Put() | Out-Null
        $pageFile = Get-WmiObject -Query "SELECT * FROM Win32_PageFileSetting WHERE Name='C:\\pagefile.sys'"
        if ($pageFile) {
            $pageFile.InitialSize = 1024
            $pageFile.MaximumSize = 2048
            $pageFile.Put() | Out-Null
        } else {
            Set-WmiInstance -Class Win32_PageFileSetting -Arguments @{
                Name = 'C:\pagefile.sys'; InitialSize = 1024; MaximumSize = 2048
            } | Out-Null
        }
        Write-Host '  [OK] pagefile 已设置为 1024-2048 MB，重启后生效。' -ForegroundColor Green
    }
}

# 5. 清理还原点（保留最新一个）
if ($PurgeRestorePoints) {
    $ok = Confirm-Step '清理系统还原点' @"
将运行：vssadmin delete shadows /for=C: /oldest（循环执行直至只剩 1 个）
后果：失去回滚到旧还原点的能力（保留最新一个）。
"@
    if ($ok) {
        do {
            $count = (Get-ComputerRestorePoint | Measure-Object).Count
            if ($count -le 1) { break }
            vssadmin delete shadows /for=C: /oldest /quiet | Out-Null
        } while ($true)
        Write-Host '  [OK] 仅保留最新一个还原点。' -ForegroundColor Green
    }
}

Write-Host ''
Write-Host '深度清理流程结束。建议重启后再次运行 analyze.ps1 查看效果。' -ForegroundColor Cyan
