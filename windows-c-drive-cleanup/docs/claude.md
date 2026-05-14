# 在 Claude 中使用本 Skill

支持 **Claude Code（CLI / IDE / Web）** 与 **Claude.ai（Projects + Skills）**。

---

## 一、Claude Code（推荐）

### 1. 项目级安装（仅当前仓库可用）

```bash
# 在你的项目根目录
mkdir -p .claude/skills
cp -r windows-c-drive-cleanup .claude/skills/
```

目录结构：

```
你的项目/
└── .claude/
    └── skills/
        └── windows-c-drive-cleanup/
            ├── SKILL.md
            ├── scripts/
            └── docs/
```

### 2. 用户级安装（所有项目共用）

```bash
# Windows PowerShell
mkdir $env:USERPROFILE\.claude\skills -Force
Copy-Item -Recurse windows-c-drive-cleanup $env:USERPROFILE\.claude\skills\

# macOS / Linux 上的 Claude Code
mkdir -p ~/.claude/skills
cp -r windows-c-drive-cleanup ~/.claude/skills/
```

### 3. 触发方式

打开 Claude Code 后任意自然语言触发，例如：

- "C 盘满了帮我清理一下"
- "用 windows-c-drive-cleanup 这个 skill 分析一下我的磁盘"
- "Windows 系统盘瘦身"

Claude Code 会自动读 `SKILL.md`，按"分析 → 标准清理 → 深度清理"流程执行。

### 4. 权限设置（可选，避免每次确认）

在 `.claude/settings.json` 中：

```json
{
  "permissions": {
    "allow": [
      "Bash(powershell -ExecutionPolicy Bypass -File*analyze.ps1*)",
      "Bash(powershell -ExecutionPolicy Bypass -File*cleanup.ps1*-DryRun*)"
    ],
    "ask": [
      "Bash(powershell -ExecutionPolicy Bypass -File*cleanup.ps1*)",
      "Bash(powershell -ExecutionPolicy Bypass -File*deep-clean.ps1*)"
    ]
  }
}
```

只让分析和干跑自动放行；真正写盘的操作仍走确认弹窗。

---

## 二、Claude.ai（网页版 Projects）

1. 打开 https://claude.ai/projects，新建或选择一个 Project。
2. 进入 **Project Knowledge → Skills**。
3. 把 `SKILL.md`、`scripts/*.ps1` 全部上传。
4. 在对话里说："使用 windows-c-drive-cleanup 帮我清理 C 盘"。
5. Claude 会输出脚本执行步骤；你需要自己在本地 PowerShell 里粘贴运行（Claude.ai 没有本地执行权限）。

---

## 三、首次使用建议流程

```text
你：    "C 盘只剩 5 GB 了，帮我清理"
Claude：建议先分析。我将执行：
        powershell -ExecutionPolicy Bypass -File .claude/skills/windows-c-drive-cleanup/scripts/analyze.ps1
你：    [允许]
Claude：分析结果如下：……（列各项大小）。
        建议先标准清理，预计释放 X GB。是否执行？
你：    "先干跑看看"
Claude：cleanup.ps1 -DryRun 显示将释放 X GB。是否真删？
你：    "执行"
Claude：cleanup.ps1 -Standard 执行完毕，实际释放 X GB。
        如需进一步深度清理（DISM/休眠/Windows.old），请告诉我。
```

---

## 常见问题

**Q：脚本被组策略拦截？**
A：管理员 PowerShell 中执行 `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`，或始终用 `-ExecutionPolicy Bypass` 单次启动。

**Q：Claude 没有自动触发 skill？**
A：确认 `SKILL.md` 顶部 frontmatter 完整，路径在 `.claude/skills/<skill-name>/SKILL.md`。也可显式说 "use the windows-c-drive-cleanup skill"。

**Q：能在 Linux/macOS 用吗？**
A：脚本调用了 Windows 专属 API（DISM、powercfg、Shell.Application），仅 Windows 10/11。
