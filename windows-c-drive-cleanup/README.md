# windows-c-drive-cleanup

> 一个面向 Windows 10 / 11 的 **C 盘清理 Skill**，同时支持
> [Claude Code / Claude.ai](docs/claude.md)、
> [OpenAI Codex CLI](docs/codex.md)、
> [opencode](docs/opencode.md)。

不依赖任何第三方软件，纯 PowerShell。所有破坏性操作都需用户**显式确认**，
所有清理路径走**白名单**，杜绝误删用户数据。

---

## 功能一览

| 阶段 | 脚本 | 风险 | 典型释放 |
|------|------|------|---------|
| 1. 分析 | `scripts/analyze.ps1` | 只读，零风险 | — |
| 2. 标准清理 | `scripts/cleanup.ps1` | 低（仅缓存/临时/回收站） | 1 ~ 20 GB |
| 3. 深度清理 | `scripts/deep-clean.ps1` | 高（DISM、Windows.old、休眠等） | 2 ~ 40 GB |

清理覆盖：

- 用户与系统 TEMP、INetCache、Prefetch、缩略图/图标缓存
- Windows Update 下载缓存、Delivery Optimization
- Minidump 与 MEMORY.DMP
- Edge / Chrome / Firefox 浏览器缓存（不动书签 / 历史 / 密码）
- 开发缓存：npm / pnpm / yarn / pip / Cargo / Go-build / Gradle / NuGet / Docker
- 回收站
- WinSxS（DISM `/StartComponentCleanup /ResetBase`）
- Windows.old
- 休眠文件 `hiberfil.sys`
- 页面文件 `pagefile.sys`（缩小）
- 老旧系统还原点

---

## 快速开始（三条命令）

在管理员 PowerShell 中：

```powershell
cd <skill 解压路径>\scripts

# ① 看一眼现状（只读）
powershell -ExecutionPolicy Bypass -File .\analyze.ps1

# ② 标准清理（先干跑）
powershell -ExecutionPolicy Bypass -File .\cleanup.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File .\cleanup.ps1 -Standard

# ③ 需要再放更多空间时
powershell -ExecutionPolicy Bypass -File .\deep-clean.ps1 -ComponentCleanup
```

---

## 在各 AI Agent 中接入

| Agent | 接入文档 |
|-------|---------|
| Claude Code / Claude.ai | [docs/claude.md](docs/claude.md) |
| OpenAI Codex CLI | [docs/codex.md](docs/codex.md) |
| opencode | [docs/opencode.md](docs/opencode.md) |

三者通用做法：

1. 把整个 `windows-c-drive-cleanup/` 目录复制进对应 agent 的 skills 路径。
2. 让 agent 通过 `SKILL.md` 加载本 skill 的执行约束。
3. 在 agent 配置里把"分析/干跑"列入自动放行，"实际清理"保留人工确认。

---

## 安全设计

1. **白名单清理**：`cleanup.ps1` 内的 `$Allowed` 列表硬编码了允许操作的目录前缀。任何不在白名单内的路径都会被拒绝，杜绝把用户文档误当缓存清掉。
2. **强制干跑**：所有脚本都支持 `-DryRun`，第一次跑必须先看看会改什么。
3. **逐项二次确认**：`deep-clean.ps1` 每个高风险动作都要求输入大写 `YES` 才执行。
4. **管理员检测**：非管理员只跑用户级，系统级目录直接跳过并告知。
5. **不卸载软件、不动注册表、不动启动项**：本 skill 只清空间，不改系统行为。

---

## 系统要求

- Windows 10 (1809+) 或 Windows 11
- PowerShell 5.1+（Windows 自带）
- 大部分功能需要管理员权限
- 至少 1 GB 可用空间用于运行 DISM 组件清理

---

## 常见问题

**Q：脚本被 `Set-ExecutionPolicy` 限制？**
始终用 `-ExecutionPolicy Bypass` 启动；或管理员执行
`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`。

**Q：清理浏览器缓存提示文件被占用？**
关闭对应浏览器（含后台 Edge 进程：`taskkill /F /IM msedge.exe`）后重试。

**Q：DISM 卡很久？**
属正常现象，组件清理在老机器上可能 30 分钟以上。请勿强制结束。

**Q：删了 `Windows.old` 后能恢复吗？**
不能。删除后将永久失去回退到旧版本 Windows 的能力。

**Q：能在 Windows Server 上用吗？**
脚本本身能跑，但部分路径（如 Edge / Chrome 个人缓存）在 Server 上不存在；
DISM 和 powercfg 行为可能不同，请按需调整。

---

## 目录结构

```
windows-c-drive-cleanup/
├── SKILL.md                  # 给 AI agent 的权威指令文件
├── README.md                 # 本文件（给人看的）
├── scripts/
│   ├── analyze.ps1           # 分析（只读）
│   ├── cleanup.ps1           # 标准清理
│   └── deep-clean.ps1        # 深度清理（高风险）
└── docs/
    ├── claude.md             # 接入 Claude
    ├── codex.md              # 接入 Codex CLI
    └── opencode.md           # 接入 opencode
```

---

## 许可

MIT。脚本按"AS IS"提供，使用前请确保你已理解每一项操作的影响，
并对重要数据做好备份。作者不对数据丢失承担责任。
