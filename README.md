# ai-armory

跨端 **AI Agent 插件市场（Marketplace）**，统一托管可复用的 Skills、工作流脚本与 MCP 插件，同时兼容 **GitHub Copilot**（App & CLI）、**Claude Code** 与 **Codex**。

仓库遵循 [Agent Plugins 1.0](https://agent-plugins.org/) 与多端 Marketplace 清单规范：
- 根级双清单同步：`.claude-plugin/marketplace.json`（Claude Code / Copilot / Codex 通用）与 `.github/plugin/marketplace.json`（GitHub Copilot 原生优先路径）。
- 插件级双清单同步：`plugins/<name>/plugin.json`（严格遵守 Agent Plugins 1.0 closed schema）与 `plugins/<name>/.claude-plugin/plugin.json`（Claude Code 兼容清单）。

## 插件目录

| 插件 | 安装标识 | 版本 | 类型 | 说明 | 文档 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `speckit` | `speckit@ai-armory` | `1.0.0` | Skills + Scripts + Templates | 打包 GitHub Spec Kit（v1.4.5）核心 SDD 工作流、PowerShell 脚本、默认模板及 `git` / `bug` / `assess` 官方扩展（共 22 个 Skills），面向多仓库微服务开发 | [README](./plugins/speckit/README.md) |

## 安装与更新

### GitHub Copilot（App UI & CLI）

#### 方式一：GitHub Copilot App UI
1. 打开 **Customize → Plugins / Marketplaces → Add marketplace**。
2. 填入 `AmazingCaddy/ai-armory`（本地开发调试可填本机克隆路径，例如 `<path-to-ai-armory>`）。
3. 在市场列表中一键安装 `speckit`（`speckit@ai-armory`）。

#### 方式二：GitHub Copilot CLI
```powershell
# 注册插件市场
copilot plugin marketplace add AmazingCaddy/ai-armory

# 浏览并安装插件
copilot plugin marketplace browse ai-armory
copilot plugin install speckit@ai-armory

# 查看、更新与卸载
copilot plugin list
copilot plugin update speckit@ai-armory
copilot plugin uninstall speckit@ai-armory
```

> 本地开发调试时可用 `copilot plugin marketplace add <path-to-ai-armory>`，通过本地市场安装的插件修改后重启会话即可生效。

### Claude Code

在 Claude Code 会话中运行：

```text
# 注册插件市场
/plugin marketplace add AmazingCaddy/ai-armory

# 安装插件
/plugin install speckit@ai-armory

# 更新与卸载
/plugin marketplace update ai-armory
/plugin uninstall speckit@ai-armory
```

### Codex

Codex 可通过仓库根级 `.claude-plugin/marketplace.json` 与标准 Agent Skills 目录（`plugins/<name>/skills/`）复用本市场插件：

```powershell
# 克隆仓库到本地
git clone https://github.com/AmazingCaddy/ai-armory.git <path-to-ai-armory>

# 方式 A：通过 Codex 插件市场配置引用 <path-to-ai-armory>（读取 .claude-plugin/marketplace.json）
# 方式 B：将所需插件的 skills 目录软链接/同步至个人 Codex skills 目录（例如 ~/.codex/skills/）
```

> 如需在目标微服务仓库初始化 `.specify/` 状态，请参见 [plugins/speckit/README.md](./plugins/speckit/README.md)。

## 新增 Skill / MCP 插件指南

仓库采用多插件 Monorepo 结构，新增插件时请遵守以下目录约定：

```text
ai-armory/
├── .claude-plugin/
│   └── marketplace.json            # 通用 Marketplace 清单（与 .github/plugin/marketplace.json 保持完全一致）
├── .github/
│   └── plugin/
│       └── marketplace.json        # GitHub Copilot 原生优先 Marketplace 清单
├── scripts/
│   └── validate-marketplace.ps1    # 仓库结构、清单与 Skill frontmatter 校验脚本
├── plugins/
│   ├── speckit/                    # 已有 Spec Kit 插件
│   └── <your-plugin>/              # 新插件目录（kebab-case）
│       ├── plugin.json             # Agent Plugins 1.0 closed schema（禁止添加非 1.0 的 skills 字段）
│       ├── .claude-plugin/
│       │   └── plugin.json         # Claude Code 插件清单（可声明 skills / mcpServers 等）
│       ├── .mcp.json               # （可选）MCP Server 插件配置
│       ├── README.md               # 插件独立使用说明
│       └── skills/                 # （可选）自动发现的 Skills 目录
│           └── <skill-name>/       # kebab-case，须与 SKILL.md frontmatter 中的 name 一致
│               └── SKILL.md
├── LICENSE
└── README.md
```

### 新增插件步骤

1. 在 `plugins/<your-plugin>/` 下创建插件目录与内容（Skill 插件放入 `skills/<skill-name>/SKILL.md`，MCP 插件添加 `.mcp.json`）。
2. 编写 `plugins/<your-plugin>/plugin.json`：
   - 必须声明 `"$schema": "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json"`。
   - 仅使用 Agent Plugins 1.0 允许字段：`name`、`version`、`description`、`author`、`homepage`、`repository`、`license`、`keywords`。
3. 编写 `plugins/<your-plugin>/.claude-plugin/plugin.json`（`name` 需与 `plugin.json` 及 `marketplace.json` 完全一致；如有 Skills，可声明 `"skills": "./skills/"`）。
4. 在 `.claude-plugin/marketplace.json` 与 `.github/plugin/marketplace.json` 中同步注册该插件（`source` 为 `./plugins/<your-plugin>`），并确保两份文件内容完全一致。
5. 运行校验脚本确认全部检查通过：

```powershell
pwsh -File scripts/validate-marketplace.ps1
```

## 校验脚本

执行以下命令验证 Marketplace 清单一致性、Agent Plugins 1.0 schema、Skill frontmatter 规范及敏感信息脱敏：

```powershell
pwsh -File scripts/validate-marketplace.ps1
```

## License

[MIT](./LICENSE) © 2026 AmazingCaddy
