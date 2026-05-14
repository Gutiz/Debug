<#
.SYNOPSIS
  标准清理：删除临时文件、Windows Update 缓存、浏览器缓存、各类开发缓存与回收站。
.DESCRIPTION
  低风险，不删除用户文件。可单独选择类别。建议先用 -DryRun 试跑。
.PARAMETER DryRun
  只列出将要删除的内容，不实际删除。
.PARAMETER Standard
  执行全部标准清理类别（默认行为）。
.PARAMETER SkipBrowser
  跳过浏览器缓存清理。
.PARAMETER SkipDev
  跳过开发环境缓存清理（npm/pip/yarn/...）。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File cleanup.ps1 -DryRun
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File cleanup.ps1 -Standard
#>

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Standard,
    [switch]$SkipBrowser,
    [switch]$SkipDev
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference   = 'SilentlyContinue'

# ---------- 工具函数 ----------
function Format-Size {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# 白名单：只允许清理这些路径前缀，防止误删用户数据
$Allowed = @(
    "$env:TEMP",
    "$env:LOCALAPPDATA\Temp",
    'C:\Windows\Temp',
    'C:\Windows\Prefetch',
    'C:\Windows\SoftwareDistribution\Download',
    'C:\Windows\SoftwareDistribution\DeliveryOptimization',
    'C:\Windows\Minidump',
    "$env:LOCALAPPDATA\Microsoft\Windows\Explorer",
    "$env:LOCALAPPDATA\Microsoft\Windows\INetCache",
    "$env:LOCALAPPDATA\Microsoft\Edge\User Data",
    "$env:LOCALAPPDATA\Google\Chrome\User Data",
    "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles",
    "$env:APPDATA\npm-cache",
    "$env:LOCALAPPDATA\npm-cache",
    "$env:LOCALAPPDATA\pip\Cache",
    "$env:LOCALAPPDATA\Yarn\Cache",
    "$env:LOCALAPPDATA\pnpm-cache",
    "$env:USERPROFILE\.nuget\packages",
    "$env:USERPROFILE\.gradle\caches",
    "$env:USERPROFILE\.m2\repository",
    "$env:USERPROFILE\.cargo\registry",
    "$env:LOCALAPPDATA\go-build",
    "$env:LOCALAPPDATA\Docker"
)

function Test-PathAllowed {
    param([string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    foreach ($a in $Allowed) {
        $aFull = [IO.Path]::GetFullPath($a)
        if ($full.StartsWith($aFull, [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

$script:Freed   = 0L
$script:Skipped = @()

function Remove-Target {
    param(
        [string]$Label,
        [string]$Path,
        [string]$Filter = '*'
    )
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if (-not (Test-PathAllowed $Path)) {
        $script:Skipped += "$Label (路径未在白名单)"
        return
    }
    $size = (Get-ChildItem -LiteralPath $Path -Recurse -Force -File `
             -ErrorAction SilentlyContinue |
             Measure-Object -Property Length -Sum).Sum
    if (-not $size) { return }

    if ($DryRun) {
        Write-Host ('  [DRY] {0,-32}  将释放 {1}' -f $Label, (Format-Size $size)) -ForegroundColor DarkGray
        $script:Freed += $size
        return
    }

    try {
        Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like $Filter } |
            ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Recurse -Force `
                    -ErrorAction SilentlyContinue
            }
        Write-Host ('  [OK]  {0,-32}  释放 {1}' -f $Label, (Format-Size $size)) -ForegroundColor Green
        $script:Freed += $size
    } catch {
        Write-Host ('  [FAIL] {0}：{1}' -f $Label, $_.Exception.Message) -ForegroundColor Red
        $script:Skipped += "$Label ($($_.Exception.Message))"
    }
}

# ---------- 入口 ----------
Write-Host '==============================================' -ForegroundColor Cyan
Write-Host '  Windows C 盘标准清理'                          -ForegroundColor Cyan
if ($DryRun) { Write-Host '  ** 干跑模式：不会实际删除 **' -ForegroundColor Yellow }
Write-Host '==============================================' -ForegroundColor Cyan

$isAdmin = Test-Admin
if (-not $isAdmin) {
    Write-Host '! 当前未以管理员身份运行，系统级项目将被跳过。' -ForegroundColor Yellow
}

# 1. 用户级临时文件
Write-Host ''
Write-Host '[用户级临时文件]' -ForegroundColor Yellow
Remove-Target -Label '用户 TEMP'              -Path $env:TEMP
Remove-Target -Label 'INetCache'              -Path "$env:LOCALAPPDATA\Microsoft\Windows\INetCache"
Remove-Target -Label 'Explorer 缩略图'        -Path "$env:LOCALAPPDATA\Microsoft\Windows\Explorer" -Filter 'thumbcache_*.db'
Remove-Target -Label 'Explorer 图标缓存'      -Path "$env:LOCALAPPDATA\Microsoft\Windows\Explorer" -Filter 'iconcache_*.db'

# 2. 系统级临时文件（需要管理员）
if ($isAdmin) {
    Write-Host ''
    Write-Host '[系统级临时文件]' -ForegroundColor Yellow
    Remove-Target -Label 'Windows TEMP'           -Path 'C:\Windows\Temp'
    Remove-Target -Label 'Prefetch'               -Path 'C:\Windows\Prefetch'
    Remove-Target -Label 'Windows Update 下载'    -Path 'C:\Windows\SoftwareDistribution\Download'
    Remove-Target -Label 'Delivery Optimization'  -Path 'C:\Windows\SoftwareDistribution\DeliveryOptimization'
    Remove-Target -Label 'Minidump'               -Path 'C:\Windows\Minidump'

    $memDmp = 'C:\Windows\MEMORY.DMP'
    if (Test-Path $memDmp) {
        $sz = (Get-Item $memDmp -Force).Length
        if ($DryRun) {
            Write-Host ('  [DRY] MEMORY.DMP                  将释放 {0}' -f (Format-Size $sz)) -ForegroundColor DarkGray
        } else {
            Remove-Item -LiteralPath $memDmp -Force -ErrorAction SilentlyContinue
            Write-Host ('  [OK]  MEMORY.DMP                  释放 {0}' -f (Format-Size $sz)) -ForegroundColor Green
        }
        $script:Freed += $sz
    }
} else {
    $script:Skipped += '系统级临时文件（需管理员）'
}

# 3. 浏览器缓存
if (-not $SkipBrowser) {
    Write-Host ''
    Write-Host '[浏览器缓存]（请先关闭浏览器）' -ForegroundColor Yellow
    Remove-Target -Label 'Edge Cache'      -Path "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache"
    Remove-Target -Label 'Edge Code Cache' -Path "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Code Cache"
    Remove-Target -Label 'Edge GPUCache'   -Path "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\GPUCache"
    Remove-Target -Label 'Chrome Cache'    -Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache"
    Remove-Target -Label 'Chrome Code Cache' -Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Code Cache"
    Remove-Target -Label 'Chrome GPUCache' -Path "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\GPUCache"

    $ffRoot = "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles"
    if (Test-Path $ffRoot) {
        Get-ChildItem -LiteralPath $ffRoot -Directory -ErrorAction SilentlyContinue |
            ForEach-Object {
                Remove-Target -Label "Firefox cache2 [$($_.Name)]" -Path "$($_.FullName)\cache2"
            }
    }
}

# 4. 开发环境缓存
if (-not $SkipDev) {
    Write-Host ''
    Write-Host '[开发环境缓存]' -ForegroundColor Yellow
    Remove-Target -Label 'npm cache'    -Path "$env:APPDATA\npm-cache"
    Remove-Target -Label 'npm _cacache' -Path "$env:LOCALAPPDATA\npm-cache"
    Remove-Target -Label 'pip cache'    -Path "$env:LOCALAPPDATA\pip\Cache"
    Remove-Target -Label 'yarn cache'   -Path "$env:LOCALAPPDATA\Yarn\Cache"
    Remove-Target -Label 'pnpm cache'   -Path "$env:LOCALAPPDATA\pnpm-cache"
    Remove-Target -Label 'Gradle caches'-Path "$env:USERPROFILE\.gradle\caches"
    Remove-Target -Label 'Cargo registry' -Path "$env:USERPROFILE\.cargo\registry"
    Remove-Target -Label 'Go build cache' -Path "$env:LOCALAPPDATA\go-build"
}

# 5. 回收站
Write-Host ''
Write-Host '[回收站]' -ForegroundColor Yellow
$shell = New-Object -ComObject Shell.Application
$bin   = $shell.Namespace(10)
$binSize = 0
if ($bin) {
    foreach ($i in $bin.Items()) { $binSize += $i.Size }
}
if ($binSize -gt 0) {
    if ($DryRun) {
        Write-Host ('  [DRY] 回收站                       将释放 {0}' -f (Format-Size $binSize)) -ForegroundColor DarkGray
    } else {
        Clear-RecycleBin -Force -ErrorAction SilentlyContinue
        Write-Host ('  [OK]  回收站                       释放 {0}' -f (Format-Size $binSize)) -ForegroundColor Green
    }
    $script:Freed += $binSize
} else {
    Write-Host '  回收站为空。'
}

# ---------- 总结 ----------
Write-Host ''
Write-Host '----------------------------------------------' -ForegroundColor Cyan
if ($DryRun) {
    Write-Host ('[预计可释放] {0}' -f (Format-Size $script:Freed)) -ForegroundColor Green
    Write-Host '加 -Standard 不加 -DryRun 即可实际执行。'
} else {
    Write-Host ('[实际释放] {0}' -f (Format-Size $script:Freed)) -ForegroundColor Green
}
if ($script:Skipped.Count -gt 0) {
    Write-Host ''
    Write-Host '[跳过]' -ForegroundColor Yellow
    $script:Skipped | ForEach-Object { Write-Host "  · $_" }
}
Write-Host ''
Write-Host '若还需进一步释放，运行 deep-clean.ps1（请先阅读其警告）。'
