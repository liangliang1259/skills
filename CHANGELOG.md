# Changelog

所有重要变更记录在此文件中。格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

## [autodoc-workflow v1.1.0] - 2026-04-03

### Added

- **前置阶段：项目知识库生成**（可选）——当用户没有现成知识库时，AI 可先扫描项目代码自动生成结构化知识库（代码规范 + 架构文档 + 领域知识），减少用户在阶段一中的输入负担
- 新增提示词文件：`prompts/00-1_前置阶段_项目知识库生成.md`
- 新增触发词：`生成项目知识库`、`扫描项目代码结构`
- 阶段一新增规则7：若前置阶段已生成知识库，必须主动引用
- 阶段一步骤1新增场景 A/B 分支：有知识库时展示摘要并引导补充，无知识库时走默认流程
- 阶段二重要规则2扩展：若知识库存在，必须读取 architecture/ 和 domain-knowledge/ 加速代码定位

### Changed

- 工作流程概览更新为"前置阶段（可选）+ 六阶段"
- SKILL.md / CLAUDE.md / README.md / 00_工作流程先导提示词.md 同步更新
- skill.yaml 版本升至 1.1.0

## [1.0.0] - 2026-04-02

项目初始化，将既有 skills 纳入统一管理。

### 包含的 Skills

- **sdd-documentation-workflow** v1.0.30 — SDD 文档半自动化梳理工作流程
- **ai-development-workflow** v1.1.28 — 基于 SDD 文档的 AI 开发需求驱动工作流程

### Added

- 根级 `README.md`：项目入口与 skill 索引
- 根级 `.gitignore`：忽略 IDE、OS、Python 临时文件
- `CHANGELOG.md`：变更日志（本文件）
- `CONTRIBUTING.md`：迭代与贡献规范
- Git 仓库初始化

