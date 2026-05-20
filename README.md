# Skills

[![Cursor Skill](https://img.shields.io/badge/Cursor-Skill-blue?logo=cursor&logoColor=white)](https://cursor.sh)
[![Claude Code](https://img.shields.io/badge/Claude_Code-Skill-orange?logo=anthropic&logoColor=white)](https://claude.ai/code)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?logo=opensourceinitiative&logoColor=white)](./LICENSE)

> AI 驱动开发工作流 Skill 集合，提供半自动化工作流程，覆盖代码文档梳理与 AI 驱动需求开发。

---

## 🗂 Skill 索引

| Skill | 版本 | 工具支持 | 说明 |
|-------|------|---------|------|
| 📄 [sdd-documentation-workflow](./sdd-documentation-workflow/) | `1.0.30` | Cursor | SDD 文档半自动化梳理：业务流程 → 代码探索 → 文档生成 → 证据验证 → 人工纠偏 → 文档提纯 |
| 🚀 [general-ai-development-workflow](./general-ai-development-workflow/) | `1.0.0` | Cursor | 基于 SDD 文档的 AI 需求开发工作流（通用版）：PRD → 需求分析 → 技术方案 → 人工校验 → 执行开发 → 结果验证 |
| ⚡ [autodoc-workflow](./autodoc-workflow/) | `1.1.0` | Cursor / Claude Code | 通用代码文档生成工作流：知识库生成 → 信息收集 → 代码探索 → 文档生成 → 证据验证 → 纠偏 → 提纯 |

---

## 📁 目录结构

```
skills/
├── README.md                              # 本文件 — 项目入口
├── CHANGELOG.md                           # 变更日志
├── CONTRIBUTING.md                        # 迭代与贡献规范
├── .gitignore
├── general-ai-development-workflow/       # Skill：AI 需求开发工作流（通用版）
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
└── autodoc-workflow/                      # Skill：通用代码文档生成
    ├── skill.yaml
    ├── SKILL.md
    ├── CLAUDE.md
    ├── README.md
    ├── prompts/
    ├── evidence-engine/
    └── templates/
```

---

## ⚙️ 安装与使用

### 方式一：安装为个人 Skill（推荐）

```bash
# Cursor — 复制到个人 skills 目录
cp -r sdd-documentation-workflow ~/.cursor/skills/
cp -r general-ai-development-workflow ~/.cursor/skills/
cp -r autodoc-workflow ~/.cursor/skills/

# Claude Code — 复制 CLAUDE.md 到项目根目录（仅 autodoc-workflow 支持）
cp autodoc-workflow/CLAUDE.md /path/to/your/project/
```

> [!NOTE]
> **重启提示**：Cursor 安装后必须完全重启，确保 skill 被正确加载。

### 方式二：项目内使用

```bash
git clone https://github.com/liangliang1259/skills.git tools/skills
# 或
git submodule add https://github.com/liangliang1259/skills.git .cursor/skills
```

---

## 🎯 快速触发

在 AI 对话中说出以下关键词即可启动对应工作流：

| 工作流 | 触发词 |
|--------|--------|
| 📄 **SDD 文档梳理** | `执行SDD文档梳理工作流程` · `梳理业务SDD文档` · `SDD文档梳理` |
| 🚀 **AI 需求开发** | `执行AI开发需求工作流程` · `基于SDD文档开发需求` · `AI开发需求` |
| ⚡ **代码文档生成** | `执行代码文档梳理` · `生成技术文档` · `创建SDD文档` |

详细触发词与使用说明见各 skill 的 `README.md` 和 `SKILL.md`。

---

## 📖 迭代规范

请参阅 [CONTRIBUTING.md](./CONTRIBUTING.md)。
