# 贡献与迭代规范

## Skill 目录结构约定

每个 skill 必须包含以下文件：

```
{skill-name}/
├── skill.yaml          # 必须 — skill 元信息
├── SKILL.md            # 必须 — skill 定义与触发规则
├── README.md           # 必须 — 详细使用说明
└── prompts/            # 必须 — 提示词模板目录
```

### skill.yaml 必须字段

```yaml
name: skill-name            # 唯一标识，kebab-case
version: x.y.z              # 语义化版本
author: your-name           # 作者
updated_at: YYYY-MM-DD      # 最后更新日期
description: 一句话描述      # 简要说明
```

## 版本号规则

采用 [语义化版本 2.0.0](https://semver.org/lang/zh-CN/)：

- **MAJOR（主版本号）**：不兼容的流程/接口变更（如阶段合并、删除、重命名）
- **MINOR（次版本号）**：向后兼容的功能新增（如新增可选工具、新增提纯选项）
- **PATCH（修订号）**：向后兼容的问题修复（如提示词措辞修正、脚本 bug 修复）

每次发版需同步更新：
1. `skill.yaml` 中的 `version` 和 `updated_at`
2. `CHANGELOG.md` 中新增对应版本条目
3. 根级 `README.md` 索引表中的版本号

## Git 提交规范

采用 [Conventional Commits](https://www.conventionalcommits.org/) 格式：

```
<type>(<scope>): <description>
```

### type

| type     | 说明                           |
|----------|-------------------------------|
| feat     | 新功能、新阶段、新工具          |
| fix      | 修复提示词、脚本、模板问题      |
| docs     | 仅文档变更                     |
| refactor | 重构提示词结构，不改变行为      |
| chore    | 构建、CI、项目配置等杂项        |
| test     | 新增或修改验证脚本              |

### scope

使用 skill 缩写：

| scope   | 对应 Skill                     |
|---------|-------------------------------|
| sdd     | sdd-documentation-workflow     |
| ai-dev  | ai-development-workflow        |
| root    | 根级项目文件                    |

### 示例

```bash
git commit -m "feat(sdd): 新增阶段六文档提纯的三个提纯选项"
git commit -m "fix(ai-dev): 修复阶段五回跳阶段四时状态未重置的问题"
git commit -m "docs(root): 更新 README skill 索引表版本号"
git commit -m "chore(root): 添加 .gitignore"
```

## 新增 Skill 流程

1. 在根目录下创建新的 skill 目录（kebab-case 命名）
2. 按目录结构约定创建必要文件
3. 在根级 `README.md` 索引表中添加新 skill
4. 在 `CHANGELOG.md` 中记录
5. 提交并推送

## 迭代检查清单

每次提交前确认：

- [ ] `skill.yaml` 的 `version` 和 `updated_at` 已更新
- [ ] `CHANGELOG.md` 已补充对应条目
- [ ] 根级 `README.md` 索引表版本号一致
- [ ] 提示词中的阶段编号、文件路径引用正确
- [ ] 提交信息符合 Conventional Commits 格式

