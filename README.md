# Skills

AI 驱动开发工作流 Skill 集合，提供半自动化工作流程，覆盖 SDD 文档梳理和 AI 驱动需求开发。

## Skill 索引

| Skill | 版本 | 说明 |
|-------|------|------|
| [sdd-documentation-workflow](./sdd-documentation-workflow/) | 1.0.30 | SDD 文档半自动化梳理工作流程：人工梳理业务流程 → AI 代码探索 → 文档生成 → 证据与主张验证 → 人工纠偏 → 文档提纯 |
| [general-ai-development-workflow](./general-ai-development-workflow/) | 1.0.0 | 基于 SDD 文档的 AI 开发需求驱动工作流程（通用版）：PRD 获取 → 需求分析 → 技术方案 → 人工校验 → 执行开发 → 结果验证 |
| [autodoc-workflow](./autodoc-workflow/) | — | 自动化文档生成工作流程 |

## 目录结构

```
skills/
├── README.md                              # 本文件 — 项目入口
├── CHANGELOG.md                           # 变更日志
├── CONTRIBUTING.md                        # 迭代与贡献规范
├── .gitignore
├── general-ai-development-workflow/       # Skill：AI 开发需求驱动工作流程（通用版）
│   ├── skill.yaml
│   ├── SKILL.md
│   ├── prompts/
│   ├── references/
│   ├── scripts/
│   └── templates/
├── sdd-documentation-workflow/            # Skill：SDD 文档半自动化梳理
│   ├── skill.yaml
│   ├── SKILL.md
│   ├── README.md
│   ├── prompts/
│   ├── evidence-engine/
│   └── templates/
└── autodoc-workflow/                      # Skill：自动化文档生成
    ├── skill.yaml
    ├── SKILL.md
    ├── README.md
    ├── prompts/
    ├── evidence-engine/
    └── templates/
```

## 安装与使用

### 安装为个人 Skill（推荐）

```bash
# 将整个目录复制到 Cursor 个人 skills 目录
cp -r ai-development-workflow ~/.cursor/skills/
cp -r sdd-documentation-workflow ~/.cursor/skills/
```

> **重要**：安装后必须重启 Cursor，确保 skill 被正确加载。

### 项目内使用

将本仓库克隆到项目的 `tools/` 或 `.cursor/skills/` 目录下即可。

## 触发方式

在 Cursor 中使用以下触发词：

- **SDD 文档梳理**：`执行SDD文档梳理工作流程` / `梳理业务SDD文档` / `SDD文档梳理`
- **AI 开发需求**：`执行AI开发需求工作流程` / `基于SDD文档开发需求` / `AI开发需求`
- **可选工具**：`业务术语梳理` / `提交反馈` / `上报SDD缺口清单` / `执行AI自动CR` 等

详细触发词和使用说明请参阅各 skill 的 `SKILL.md`。

## 迭代规范

请参阅 [CONTRIBUTING.md](./CONTRIBUTING.md)。

