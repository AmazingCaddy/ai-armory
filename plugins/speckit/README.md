# speckit (`speckit@ai-armory`)

跨端 **Spec Kit 插件**（归属于 [ai-armory](../../README.md) Marketplace），将 [GitHub Spec Kit](https://github.com/github/spec-kit)（v1.4.5）的核心技能、PowerShell 辅助脚本、默认模板以及官方扩展（`git`、`bug`、`assess`）打包为一个可插拔插件，解决微服务多仓库架构下每个 repo 重复提交大量脚手架文件的问题。

## 包含内容

- **22 个 Agent Skills**（位于 `skills/`）：
  - **核心流程（9 个）**：`speckit-constitution`、`speckit-specify`、`speckit-clarify`、`speckit-plan`、`speckit-tasks`、`speckit-checklist`、`speckit-analyze`、`speckit-implement`、`speckit-converge`
  - **Git 扩展（5 个）**：`speckit-git-feature`、`speckit-git-commit`、`speckit-git-initialize`、`speckit-git-remote`、`speckit-git-validate`
  - **Bug 扩展（3 个）**：`speckit-bug-assess`、`speckit-bug-fix`、`speckit-bug-test`
  - **Assess 扩展（5 个）**：`speckit-assess-intake`、`speckit-assess-research`、`speckit-assess-shape`、`speckit-assess-decide`、`speckit-assess-define`
- **共享 PowerShell 核心脚本**（`scripts/powershell/`）：已改造为安全解析目标仓库根目录（支持当前工作目录或 `SPECIFY_INIT_DIR`，不会误识别插件目录），并支持“项目覆写优先 + 插件内置默认模板兜底”。
- **共享默认模板**（`templates/`）：`spec-template.md`、`plan-template.md`、`tasks-template.md`、`checklist-template.md`、`constitution-template.md`。
- **Git 扩展脚本与默认配置**（`extensions/git/`）：已改造为从目标仓库而非脚本自身目录定位项目根路径，支持项目内 `.specify/extensions/git/git-config.yml` 覆写与插件内置默认配置兜底。
- **最小化微服务初始化脚本**（`scripts/init-min-repo.ps1`）：在任意业务仓库只生成 4 个轻量状态文件，不再复制 skills/scripts/templates。

## 安装前准备

### 清理旧的手动用户级 Skills（如曾手动拷贝）

以 GitHub Copilot 为例，技能加载优先级为：项目 `.github/skills/` > 个人 `~/.copilot/skills/` > 插件 `skills/`。
如果你之前手动把 `speckit-*` 拷贝过到 `%USERPROFILE%\.copilot\skills\`，安装插件前请先移除，避免个人目录旧版本遮蔽插件：

```powershell
Get-ChildItem "$env:USERPROFILE\.copilot\skills" -Directory -Filter "speckit-*" | Remove-Item -Recurse -Force
```

> 插件安装与更新请参见仓库根目录 [README.md](../../README.md) 中的 Copilot / Claude Code / Codex 三端安装说明（插件标识：`speckit@ai-armory`）。

## 微服务仓库接入（极简模式）

每个微服务仓库**无需**运行完整的 `specify init`，也不再需要提交 `.github/skills/`、`.specify/scripts/` 或 `.specify/templates/`。只需在目标仓库生成最小 `.specify/` 状态目录：

```powershell
# 在目标微服务仓库中初始化最小 .specify/ 状态（默认 -Agent copilot，仅 4 个文件）
pwsh -File <path-to-ai-armory>\plugins\speckit\scripts\init-min-repo.ps1 -TargetDir D:\repos\your-service-repo

# 指定目标 Agent（支持 copilot / claude / codex，默认 copilot）
pwsh -File <path-to-ai-armory>\plugins\speckit\scripts\init-min-repo.ps1 -TargetDir D:\repos\your-service-repo -Agent claude

# 如需启用 git 扩展 hooks（before_specify 自动建分支 / after_* 自动提交确认）
pwsh -File <path-to-ai-armory>\plugins\speckit\scripts\init-min-repo.ps1 -TargetDir D:\repos\your-service-repo -WithGitHooks
```

目标仓库中仅保留以下项目专属文件：

```text
your-service-repo/
├── .specify/
│   ├── .gitignore                 # 忽略 feature.json
│   ├── init-options.json          # 编号模式、Agent 集成等项目配置
│   ├── integration.json           # 标记由插件托管的集成状态
│   ├── memory/
│   │   └── constitution.md        # 本服务的架构宪章
│   └── templates/overrides/       # （可选）仅在需要覆盖某模板时创建
└── specs/                         # 业务需求与设计文档（spec/plan/tasks）
```

## 多仓库工作区使用方式

- **方式 A（推荐）**：在目标微服务仓库目录下使用 Agent，直接输入 `/speckit-constitution`、`/speckit-specify`、`/speckit-plan`、`/speckit-tasks`、`/speckit-implement` 等技能。
- **方式 B（父目录多仓工作区）**：如果工作区打开在多个微服务的上层目录，执行前告知 Agent 目标仓库，或设置环境变量 `$env:SPECIFY_INIT_DIR = "D:\repos\your-service-repo"`，所有脚本会自动定位到目标微服务而非上层目录。

## 项目级自定义覆盖优先级

即使使用共享插件，单个微服务依然随时可以做个性化覆盖，优先级如下：

1. **脚本覆写**：若目标仓库存在 `.specify/scripts/powershell/<script>.ps1`，技能会优先执行项目内脚本。
2. **模板覆写**：`common.ps1` 保持 Spec Kit 原生优先级：`.specify/templates/overrides/` → `presets/` → `extensions/` → `.specify/templates/` → **插件内置 `templates/`**。
3. **Git 扩展配置覆写**：优先读取项目内 `.specify/extensions/git/git-config.yml`，不存在时回退至插件内置默认值。

## 插件目录结构

```text
plugins/speckit/
├── plugin.json                    # Agent Plugins 1.0 清单
├── .claude-plugin/
│   └── plugin.json                # Claude Code 插件清单
├── README.md
├── scripts/
│   ├── init-min-repo.ps1
│   └── powershell/
│       ├── common.ps1
│       ├── check-prerequisites.ps1
│       ├── create-new-feature.ps1
│       ├── markdown_sections.py
│       ├── resolve-template.ps1
│       ├── setup-plan.ps1
│       └── setup-tasks.ps1
├── templates/
│   ├── checklist-template.md
│   ├── constitution-template.md
│   ├── plan-template.md
│   ├── spec-template.md
│   └── tasks-template.md
├── extensions/
│   └── git/
│       ├── git-config.yml
│       ├── config-template.yml
│       └── scripts/powershell/
│           ├── auto-commit.ps1
│           ├── create-new-feature-branch.ps1
│           ├── git-common.ps1
│           └── initialize-repo.ps1
└── skills/                        # 22 个 speckit-* skills
```
