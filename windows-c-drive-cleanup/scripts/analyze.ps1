<#
.SYNOPSIS
  分析 Windows C 盘空间占用，输出可清理项预估大小。
.DESCRIPTION
  只读，不会修改任何文件。在执行 cleanup.ps1 / deep-clean.ps1 之前先跑此脚本。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File analyze.ps1
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference   = 'SilentlyContinue'

function Format-Size {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}

function Get-FolderSize {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    try {
        return (Get-ChildItem -LiteralPath $Path -Recurse -Force -File `
                -ErrorAction SilentlyContinue |
                Measure-Object -Property Length -Sum).Sum
    } catch { return 0 }
}

Write-Host '==============================================' -ForegroundColor Cyan
Write-Host '  Windows C 盘占用分析'                          -ForegroundColor Cyan
Write-Host '==============================================' -ForegroundColor Cyan

# 1. 系统盘整体情况
$drive = Get-PSDrive -Name C
$used  = $drive.Used
$free  = $drive.Free
$total = $used + $free
Write-Host ''
Write-Host "[C 盘整体]" -ForegroundColor Yellow
Write-Host ("  总容量 : {0}" -f (Format-Size $total))
Write-Host ("  已使用 : {0} ({1:P1})" -f (Format-Size $used), ($used / $total))
Write-Host ("  剩余   : {0} ({1:P1})" -f (Format-Size $free), ($free / $total))

# 2. 顶层大目录
Write-Host ''
Write-Host '[C:\ 顶层目录占用]' -ForegroundColor Yellow
$top = Get-ChildItem -LiteralPath 'C:\' -Directory -Force -ErrorAction SilentlyContinue |
       Where-Object { $_.Name -notin @('$Recycle.Bin','System Volume Information') }
$rows = foreach ($d in $top) {
    [pscustomobject]@{
        Path = $d.FullName
        Size = Get-FolderSize $d.FullName
    }
}
$rows | Sort-Object Size -Descending | Select-Object -First 12 | ForEach-Object {
    Write-Host ('  {0,-40}  {1}' -f $_.Path, (Format-Size $_.Size))
}

# 3. 可清理项预估
Write-Host ''
Write-Host '[可清理项预估]' -ForegroundColor Yellow

$targets = [ordered]@{
    '用户 TEMP (%TEMP%)'                = $env:TEMP
    '系统 TEMP (C:\Windows\Temp)'       = 'C:\Windows\Temp'
    'Windows Update 缓存'               = 'C:\Windows\SoftwareDistribution\Download'
    'Delivery Optimization'             = 'C:\Windows\SoftwareDistribution\DeliveryOptimization'
    'Prefetch'                          = 'C:\Windows\Prefetch'
    'Minidump'                          = 'C:\Windows\Minidump'
    'Windows.old'                       = 'C:\Windows.old'
    'Edge 缓存'                         = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache"
    'Chrome 缓存'                       = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache"
    'Firefox 缓存(根目录)'              = "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles"
    'npm 缓存'                          = "$env:APPDATA\npm-cache"
    'pip 缓存'                          = "$env:LOCALAPPDATA\pip\Cache"
    'yarn 缓存'                         = "$env:LOCALAPPDATA\Yarn\Cache"
    'pnpm 缓存'                         = "$env:LOCALAPPDATA\pnpm-cache"
    'NuGet 缓存'                        = "$env:USERPROFILE\.nuget\packages"
    'Gradle 缓存'                       = "$env:USERPROFILE\.gradle\caches"
    'Cargo 缓存'                        = "$env:USERPROFILE\.cargo\registry"
    'Docker Desktop 数据'               = "$env:LOCALAPPDATA\Docker\wsl"
}

$total_cleanable = 0
foreach ($name in $targets.Keys) {
    $size = Get-FolderSize $targets[$name]
    if ($size -gt 0) {
        Write-Host ('  {0,-32}  {1}' -f $name, (Format-Size $size))
        $total_cleanable += $size
    }
}

# 4. 特殊文件
Write-Host ''
Write-Host '[特殊系统文件]' -ForegroundColor Yellow
$pf = Get-Item 'C:\pagefile.sys' -Force -ErrorAction SilentlyContinue
if ($pf) { Write-Host ('  pagefile.sys     {0}' -f (Format-Size $pf.Length)) }
$hf = Get-Item 'C:\hiberfil.sys' -Force -ErrorAction SilentlyContinue
if ($hf) { Write-Host ('  hiberfil.sys     {0}' -f (Format-Size $hf.Length)) }
$sw = Get-Item 'C:\swapfile.sys' -Force -ErrorAction SilentlyContinue
if ($sw) { Write-Host ('  swapfile.sys     {0}' -f (Format-Size $sw.Length)) }
$dm = Get-Item 'C:\Windows\MEMORY.DMP' -Force -ErrorAction SilentlyContinue
if ($dm) { Write-Host ('  MEMORY.DMP       {0}' -f (Format-Size $dm.Length)) }

# 5. 回收站
$shell = New-Object -ComObject Shell.Application
$bin   = $shell.Namespace(10)
$binSize = 0
if ($bin) {
    foreach ($i in $bin.Items()) { $binSize += $i.Size }
}
Write-Host ('  回收站          {0}' -f (Format-Size $binSize))
$total_cleanable += $binSize

Write-Host ''
Write-Host ('[预计可释放]  约 {0}（不含深度清理项）' -f (Format-Size $total_cleanable)) -ForegroundColor Green
Write-Host ''
Write-Host '下一步：'
Write-Host '  · 标准清理：powershell -ExecutionPolicy Bypass -File cleanup.ps1 -DryRun'
Write-Host '  · 深度清理：powershell -ExecutionPolicy Bypass -File deep-clean.ps1 -DryRun'
