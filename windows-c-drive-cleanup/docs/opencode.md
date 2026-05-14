# 在 opencode 中使用本 Skill

[opencode](https://opencode.ai) 通过项目根目录的 `AGENTS.md` 与 `opencode.json` 加载自定义命令、规则和工具。

---

## 一、安装

### 1. 拷贝 skill

```powershell
# 项目级
mkdir .opencode\skills -Force
Copy-Item -Recurse windows-c-drive-cleanup .opencode\skills\

# 全局级
mkdir $env:USERPROFILE\.config\opencode\skills -Force
Copy-Item -Recurse windows-c-drive-cleanup $env:USERPROFILE\.config\opencode\skills\
```

### 2. 注册到 `AGENTS.md`

```markdown
## Skills

- `windows-c-drive-cleanup` — 见 `.opencode/skills/windows-c-drive-cleanup/SKILL.md`。
  当用户请求清理 Windows C 盘时遵循 SKILL.md 描述的"分析→标准→深度"三步流程。
  所有写盘操作必须确认；首次执行必须 -DryRun。
```

### 3. （可选）注册为自定义命令

在 `.opencode/commands/clean-c.md` 写入：

```markdown
---
description: 一键清理 Windows C 盘（先分析，再确认）
---

请执行 `windows-c-drive-cleanup` skill：
1. 运行 scripts/analyze.ps1
2. 把结果展示给我
3. 等我确认后跑 scripts/cleanup.ps1 -DryRun
4. 再次确认后跑 -Standard
5. 询问是否深度清理
```

之后在 opencode 里输入 `/clean-c` 即可。

### 4. 权限白名单（`opencode.json`）

```json
{
  "permissions": {
    "bash": {
      "powershell -ExecutionPolicy Bypass -File*analyze.ps1*": "allow",
      "powershell -ExecutionPolicy Bypass -File*cleanup.ps1*-DryRun*": "allow",
      "powershell -ExecutionPolicy Bypass -File*cleanup.ps1*": "ask",
      "powershell -ExecutionPolicy Bypass -File*deep-clean.ps1*": "ask"
    }
  }
}
```

---

## 二、典型对话

```
> /clean-c
opencode: 已运行 analyze.ps1。预计可释放约 6.4 GB。明细：……
          是否继续执行 cleanup.ps1 -DryRun？(y/N)
> y
opencode: 干跑通过。是否真正清理？(y/N)
> y
opencode: 实际释放 6.1 GB。是否进入深度清理？(y/N)
> n
opencode: 已结束。建议重启系统让某些缓存重建生效。
```

---

## 三、跨平台说明

opencode 自身是跨平台的，但本 skill 的脚本**只能**在 Windows 10/11 上工作。如果你在 macOS/Linux 中触发它，opencode 会报错"PowerShell 未找到"。建议在 `SKILL.md` 顶层加判断或仅在 Windows 项目中启用此 skill。
