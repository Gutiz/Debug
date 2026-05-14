---
name: windows-c-drive-cleanup
description: 在 Windows 10/11 系统上安全清理 C 盘空间。覆盖临时文件、Windows Update 缓存、回收站、浏览器缓存、WinSxS、休眠文件、内存转储、各类开发缓存（npm/pip/yarn/Docker/WSL）等。提供"分析 / 标准清理 / 深度清理"三档，所有破坏性操作均需用户确认。
allowed-tools: Bash, Read, Write
---

# Windows C 盘清理 Skill

## 何时使用此 Skill

当用户提出以下需求时启用：

- "C 盘满了 / 空间不足 / 怎么清理 C 盘"
- "Windows 系统盘瘦身"
- "清理临时文件 / 缓存 / Windows Update 残留"
- "WinSxS 太大 / Windows.old 怎么删"
- "如何释放磁盘空间"

**前置条件**：目标系统必须是 Windows 10 (1809+) 或 Windows 11；脚本依赖 PowerShell 5.1+ 与管理员权限。

## 工作流程

按顺序执行以下三步，**严禁跳过分析直接深度清理**：

### Step 1 — 先分析，再动手

运行 `scripts/analyze.ps1`，列出 C 盘各大目录占用、可清理项预估大小、当前页面文件 / 休眠文件大小。把结果展示给用户，等用户确认要清理哪些类别。

```powershell
powershell -ExecutionPolicy Bypass -File scripts\analyze.ps1
```

### Step 2 — 标准清理（低风险，可一键执行）

运行 `scripts/cleanup.ps1`。该脚本只清理"重启即恢复 / 用完即弃"的内容，不动用户数据：

- `%TEMP%`、`C:\Windows\Temp`
- Windows Update 下载缓存 (`SoftwareDistribution\Download`)
- 传递优化文件 (Delivery Optimization)
- 缩略图缓存 (`thumbcache_*.db`)
- DirectX Shader Cache、字体缓存
- Prefetch
- 内存转储 (`MEMORY.DMP`、`Minidump\*`)
- 回收站
- 各浏览器缓存（Chrome / Edge / Firefox，仅缓存，不动书签 / 历史 / 密码）
- 各开发缓存（按用户授权才执行）：npm、yarn、pnpm、pip、Cargo、Go build、Gradle、Maven、NuGet、Docker、WSL `vhdx` 收缩

```powershell
powershell -ExecutionPolicy Bypass -File scripts\cleanup.ps1 -Standard
```

执行完毕后回报释放出多少空间。

### Step 3 — 深度清理（高风险，逐项征得同意）

仅当用户明确要进一步释放空间时，才运行 `scripts/deep-clean.ps1`。该脚本里的每一项都必须**单独询问**用户：

| 操作 | 风险 | 释放量 |
|------|------|--------|
| `Dism /Online /Cleanup-Image /StartComponentCleanup /ResetBase` | 不可回滚到旧版本更新 | 2–10 GB |
| 删除 `C:\Windows.old`（升级残留） | 10 天内可回退旧系统，删除后无法回退 | 10–30 GB |
| 关闭休眠 `powercfg /h off` | 失去快速启动 / 休眠功能 | 等于内存大小 |
| 移动/缩小 `pagefile.sys` | 影响性能，需重启 | 视设置而定 |
| 清理系统还原点（保留最新 1 个） | 失去回滚到旧还原点的能力 | 1–10 GB |
| 卸载未使用的 Windows 可选功能 / 语言包 | 需要时要重新下载 | 视情况 |

**绝对不要**未经确认就执行上表任何一项。

## 安全准则（必须遵守）

1. **永远先备份重要数据**：清理前提醒用户检查桌面、下载、文档目录是否有需要保留的内容。
2. **拒绝越界**：不删 `C:\Users\<name>\Documents`、`Desktop`、`Pictures` 等用户目录里的任何文件，不删任何 `Program Files` 内容（卸载请走"应用与功能"）。
3. **清理浏览器前**：建议用户先关闭所有浏览器窗口，否则缓存文件被占用会跳过。
4. **管理员检查**：脚本启动时自检是否以管理员身份运行；非管理员则只执行用户级清理并提示需要提权的项目。
5. **干跑模式**：所有脚本都支持 `-WhatIf` 或 `-DryRun` 参数，先展示将要删除的内容、不实际删除。第一次跑请用干跑。
6. **拒绝输入路径**：用户传入的路径若不在白名单（`%TEMP%`、`C:\Windows\Temp`、缓存目录等）一律拒绝，防止误删。

## 多 Agent 适配

不同 CLI 启用此 skill 的方式见：

- Claude Code / Claude.ai：`docs/claude.md`
- OpenAI Codex CLI：`docs/codex.md`
- opencode：`docs/opencode.md`

核心约定：所有 agent 都应把 `SKILL.md` 作为唯一权威指令源，把 `scripts/` 作为可调用工具，把 `docs/` 作为各自的接入说明。

## 输出格式

每次执行后向用户汇报：

```
[清理报告]
- 释放空间合计：X.XX GB
- 各项明细：
  · Windows Update 缓存：XXX MB
  · 用户临时文件：XXX MB
  · 浏览器缓存（Edge/Chrome/Firefox）：XXX MB
  · 回收站：XXX MB
  ...
- 跳过的项目：
  · XXX（原因：被占用 / 权限不足 / 用户取消）
- 建议下一步：是否需要进入深度清理？
```
