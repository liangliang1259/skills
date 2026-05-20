# Changelog

所有重要变更记录在此文件中。格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

---

## [Unreleased]

---

## 🧹 [v1.0.31 / v1.0.1 / v1.1.1] — 2026-05-20

### 🔄 Changed

- **sdd-documentation-workflow** `1.0.30 → 1.0.31`：反馈工具从内部 API 调用改为本地 Markdown 文件留档；去除 skill 名称中的公司标识，统一为 `sdd-documentation-workflow`；`skill.yaml` 描述扩充为完整说明
- **general-ai-development-workflow** `1.0.0 → 1.0.1`：文档美化，补充 shields.io 徽章、emoji 图标、ASCII 流程图、`[!NOTE]` callout
- **autodoc-workflow** `1.1.0 → 1.1.1`：文档美化，同上；`author` 字段统一为 `community`
- 根级 `README.md`：补充徽章、快速触发表格、修复安装命令中的旧路径引用
- 全局：移除所有公司特定信息（内部 API 端点、内部框架引用、公司包名示例）

---

## ⚡ [autodoc-workflow v1.1.0] — 2026-04-03

### ➕ Added

- **前置阶段：项目知识库生成**（可选）——当用户没有现成知识库时，AI 可先扫描项目代码自动生成结构化知识库（代码规范 + 架构文档 + 领域知识），减少用户在阶段一中的输入负担
- 新增提示词文件：`prompts/00-1_前置阶段_项目知识库生成.md`
- 新增触发词：`生成项目知识库`、`扫描项目代码结构`
- 阶段一新增规则：若前置阶段已生成知识库，必须主动引用
- 阶段二重要规则扩展：若知识库存在，必须读取 `architecture/` 和 `domain-knowledge/` 加速代码定位

### 🔄 Changed

- 工作流程概览更新为「前置阶段（可选）+ 六阶段」
- `SKILL.md` / `CLAUDE.md` / `README.md` / `00_工作流程先导提示词.md` 同步更新
- `skill.yaml` 版本升至 `1.1.0`

---

## 🚀 [general-ai-development-workflow v1.0.0] — 2026-04-22

### ➕ Added

- 新增通用版 AI 需求开发工作流 `general-ai-development-workflow`，不绑定特定公司或技术栈
- 内置通用框架使用说明：Spring MVC、MyBatis-Plus、Redis、消息队列、Dubbo、gRPC、Thrift
- 支持通过 `references/company-frameworks/index.yaml` 扩展公司内部框架说明
- 反馈、SDD 缺口清单、测试 Bug 分析均改为本地文件留档，移除内部 API 依赖

---

## 📄 [1.0.0] — 2026-04-02

项目初始化，将既有 skills 纳入统一管理。

### 包含的 Skills

- **sdd-documentation-workflow** `v1.0.30` — SDD 文档半自动化梳理工作流程

### ➕ Added

- 根级 `README.md`：项目入口与 skill 索引
- 根级 `.gitignore`：忽略 IDE、OS、Python 临时文件
- `CHANGELOG.md`：变更日志（本文件）
- `CONTRIBUTING.md`：迭代与贡献规范
- Git 仓库初始化
