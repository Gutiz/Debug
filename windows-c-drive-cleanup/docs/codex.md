# 在 OpenAI Codex CLI 中使用本 Skill

Codex CLI（`codex`）支持通过 `AGENTS.md` + 项目工具的形式提供"自定义 skill"。本 skill 在 Codex 下当作"项目内常驻指令 + 本地脚本工具"使用。

---

## 一、安装

### 1. 拷贝 skill 到目标位置

```powershell
# 项目级（仅当前仓库）
mkdir .codex\skills -Force
Copy-Item -Recurse windows-c-drive-cleanup .codex\skills\

# 用户级（所有项目）
mkdir $env:USERPROFILE\.codex\skills -Force
Copy-Item -Recurse windows-c-drive-cleanup $env:USERPROFILE\.codex\skills\
```

### 2. 在 `AGENTS.md` 注册

在项目根目录创建或编辑 `AGENTS.md`：

```markdown
# Agents

## Skills

### windows-c-drive-cleanup

清理 Windows C 盘。详细规范在
`.codex/skills/windows-c-drive-cleanup/SKILL.md`。

触发关键词：
- "清理 C 盘"
- "Windows 磁盘空间不足"
- "winsxs 太大"

执行约束：
1. 先运行 analyze.ps1（只读）
2. 标准清理用 cleanup.ps1，深度清理用 deep-clean.ps1
3. 任何写盘操作前必须征得用户确认
4. 第一次跑必须加 -DryRun
```

### 3. 配置允许的命令（`~/.codex/config.toml`）

```toml
[approval]
# 只读分析自动放行
auto_approve = [
    "powershell -ExecutionPolicy Bypass -File*analyze.ps1*",
    "powershell -ExecutionPolicy Bypass -File*cleanup.ps1*-DryRun*",
]

# 写盘操作必须人工确认
require_approval = [
    "powershell -ExecutionPolicy Bypass -File*cleanup.ps1*",
    "powershell -ExecutionPolicy Bypass -File*deep-clean.ps1*",
]
```

> Codex CLI 的配置文件结构以官方版本为准，上面的字段名根据你实际使用的 codex 版本可能略有不同。核心思路是"分析自动允许，清理需要确认"。

---

## 二、使用流程

```bash
codex
```

进入交互后：

```
> C 盘空间不足，按 windows-c-drive-cleanup 流程清理
```

Codex 会：

1. 读 `.codex/skills/windows-c-drive-cleanup/SKILL.md`
2. 跑 `analyze.ps1` 给出预估
3. 询问是否进入 `cleanup.ps1 -DryRun`
4. 干跑通过后再 `cleanup.ps1 -Standard`
5. 是否进一步深度清理（逐项确认）

---

## 三、脚本模式（无对话直接调用）

如果你只是想把脚本当工具用，不依赖任何 LLM：

```powershell
# 进入 skill 目录
cd .codex\skills\windows-c-drive-cleanup\scripts

# 1. 分析
powershell -ExecutionPolicy Bypass -File analyze.ps1

# 2. 标准清理（先干跑）
powershell -ExecutionPolicy Bypass -File cleanup.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File cleanup.ps1 -Standard

# 3. 深度清理（按需）
powershell -ExecutionPolicy Bypass -File deep-clean.ps1 -ComponentCleanup
powershell -ExecutionPolicy Bypass -File deep-clean.ps1 -RemoveWindowsOld
```

---

## 注意

- Codex CLI 默认仅 Linux/macOS 支持沙箱执行；Windows 上请确保 Codex 以**管理员**身份启动，否则系统级目录无法清理。
- 把 `AGENTS.md` 提交到仓库即可让团队成员共享同一份 skill 行为规范。
