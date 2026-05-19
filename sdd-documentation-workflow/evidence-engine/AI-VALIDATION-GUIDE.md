# AI 辅助证据与主张正确性验证指南

<!-- [AI-2026-03-06] 新增：主张验证完成后清理主文档中的主张章节 -->

> 说明：本指南中的脚本命令保留供历史兼容与手工辅助使用。自 2026-03-16 起，SDD 主流程阶段四默认由 AI 直接通读工作稿、手动提取证据与主张并生成验证文档。

## 概述

`validate-evidence-correctness.sh` 与 `validate-claims-correctness.sh` 脚本用于提取 SDD 文档中的证据与主张，生成结构化 prompt 文件，供 Cursor AI 分析证据/主张是否成立。

## 工作原理

### 1. 提取证据信息

脚本会从 SDD 文档中提取：
- 证据类型（接口/实现/调用/数据/配置/异常）
- 证据描述
- 证据位置（文件路径+行号）
- 证据代码片段
- 证据说明

### 2. 生成 Prompt 文件

生成一个结构化的 Markdown 文件，包含：
- 任务说明
- 验证标准
- 所有证据的详细信息
- 供 AI 填写的验证结果

### 3. AI 分析

在 Cursor 中打开生成的 prompt 文件，让 AI 分析每个证据是否正确。

---

## 使用方法

### 步骤一：生成 Prompt 文件

**方式一：从 skill 目录运行**（推荐，适用于 skill 安装在 `.cursor/skills/` 的情况）

```bash
# 确定 skill 目录位置
SKILL_DIR="~/.cursor/skills/sdd-documentation-workflow"  # 或个人 skill 路径
# 或
SKILL_DIR=".cursor/skills/sdd-documentation-workflow"      # 或项目 skill 路径
# 或
SKILL_DIR="tools/sdd-documentation-workflow"              # 或项目工具目录

# 分析单个文档（不指定 --output，自动放在文档同一目录）
"$SKILL_DIR/evidence-engine/scripts/validate-evidence-correctness.sh" \
  --doc "docs/domains/newthreecate/README.md" \
  --root "$(pwd)" \
  --format prompt

# 分析所有文档
"$SKILL_DIR/evidence-engine/scripts/validate-evidence-correctness.sh" \
  --all \
  --root "$(pwd)"
```

**方式二：从项目目录运行**（适用于 skill 在项目 `tools/` 目录的情况）

```bash
cd tools/sdd-documentation-workflow/evidence-engine

# 分析单个文档
./scripts/validate-evidence-correctness.sh \
  --doc "docs/domains/newthreecate/README.md" \
  --root "$(cd ../.. && pwd)" \
  --format prompt

# 分析所有文档
./scripts/validate-evidence-correctness.sh --all
```

**输出**：
- **默认**：文件保存在**文档同一目录**：`docs/domains/{业务名称}/{文档名}_evidence_validation.md`
- **指定 --output**：文件保存在指定目录
- 文件名：`{文档名}_evidence_validation.md`
- 如果脚本仅提取到 `0/1` 条证据，或生成 `.ai_extract_needed` / `.ai_review_needed`，AI 必须回看源文档并按需重写输出文件

### 步骤二：AI 分析

1. **在 Cursor 中打开生成的 prompt 文件**

2. **告诉 AI**：
   ```
   请分析这个文件中的证据是否正确。
   对每个证据，判断：
   1. 代码是否真的在指定位置
   2. 代码是否真的能证明结论
   3. 证据是否完整
   
   请填写验证结果、理由和建议。
   ```

3. **AI 会逐一分析每个证据**，填写：
   - ✅ **正确**：证据准确且能证明结论
   - ⚠️ **部分正确**：证据准确但不够完整
   - ❌ **错误**：证据不准确或无法证明结论
   - **理由**：判断理由
   - **建议**：改进建议

### 步骤三：修复问题

根据 AI 的分析结果，修复证据问题：
- 更新错误的文件路径或行号
- 补充缺失的证据
- 修正不准确的证据说明

### 补充：生成主张验证 Prompt（推荐）

```bash
# 生成主张验证 prompt 文件
"$SKILL_DIR/evidence-engine/scripts/validate-claims-correctness.sh" \
  --doc "docs/domains/newthreecate/README.md" \
  --root "$(pwd)" \
  --format prompt
```

**输出**：
- 文件保存在文档同一目录：`docs/domains/{业务名称}/{文档名}_claim_validation.md`
- 主张字段包括：主张ID、触发边界、机制选择、放弃项、失败判据、证据位置、反证搜索结果、评分、状态
- 如果脚本仅提取到 `0/1` 条主张，或生成 `.ai_extract_needed` / `.ai_review_needed`，AI 必须回看源文档并按需重写输出文件

### 补充：主张验证完成后安全清理主文档

```bash
# 1. 清理主文档中的主张章节，保留 claim_validation 报告，并自动生成备份
"$SKILL_DIR/evidence-engine/scripts/remove-claim-sections.sh" \
  --doc "docs/domains/newthreecate/README.md" \
  --backup "docs/domains/newthreecate/README_before_claim_cleanup.md" \
  --in-place

# 2. 扫描残留主张关键词
"$SKILL_DIR/evidence-engine/scripts/scan-claim-residue.sh" \
  --doc "docs/domains/newthreecate/README.md"
```

**要求**：
- 最终 README 不得保留“可证伪主张组”标题、说明文字和主张表格
- 主张分析仅保留在 `*_claim_validation.md`
- 必须结合 AI 通读备份文件与清理后文档，确认没有删漏或删多

---

## 输出格式示例

生成的 prompt 文件格式：

```markdown
# 证据正确性验证任务

## 任务说明

请分析以下 SDD 文档中的证据，判断每个证据是否正确支持对应的结论。

## 验证标准

1. **代码位置准确性**：证据中的代码是否真的在指定位置
2. **代码语义匹配**：代码是否真的能证明文档中的结论
3. **证据完整性**：证据是否足够支撑结论，是否需要补充

---

## 证据列表

### 证据 1

**证据类型**：接口
**证据描述**：ProductGuidanceController.priceList 方法定义
**证据位置**：`ProductGuidanceController.java:25-30`
**证据说明**：定义了商品推荐接口的路径、请求参数类型和响应类型

**证据代码**（java）：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    // ...
}
```

**请验证**：
1. 代码是否真的在 `ProductGuidanceController.java:25-30` 位置？
2. 这段代码是否真的能证明"ProductGuidanceController.priceList 方法定义"这个结论？
3. 证据是否完整，是否需要补充？

**验证结果**：[请填写：✅ 正确 / ⚠️ 部分正确 / ❌ 错误]
**理由**：[请说明判断理由]
**建议**：[如有问题，提供改进建议]

---
```

---

## 验证标准详解

### 1. 代码位置准确性

**检查项**：
- 文件路径是否正确（相对路径 vs 绝对路径）
- 行号是否在文件范围内
- 代码片段是否真的在指定行号

**判断标准**：
- ✅ 文件存在且行号范围内的代码与证据代码匹配
- ❌ 文件不存在、行号超出范围、或代码不匹配

### 2. 代码语义匹配

**检查项**：
- 代码的功能是否与证据描述一致
- 代码是否能证明文档中的结论
- 代码的上下文是否支持结论

**判断标准**：
- ✅ 代码语义与结论完全匹配
- ⚠️ 代码语义部分匹配，但需要更多上下文
- ❌ 代码语义与结论不匹配

### 3. 证据完整性

**检查项**：
- 证据是否足够支撑结论
- 是否需要补充更多代码或上下文
- 是否需要补充其他相关证据

**判断标准**：
- ✅ 证据完整，足以支撑结论
- ⚠️ 证据基本完整，但可以补充更多上下文
- ❌ 证据不完整，需要补充

---

## 与其他脚本的配合

### 完整验证流程

```bash
# 确定 skill 目录位置
SKILL_DIR="~/.cursor/skills/sdd-documentation-workflow"  # 或个人 skill 路径
PROJECT_ROOT="$(pwd)"  # 项目根目录

# 1. 基础验证（文件存在性、行号有效性）
"$SKILL_DIR/evidence-engine/scripts/validate-evidence.sh" \
  --doc "docs/domains/xxx/README.md" \
  --root "$PROJECT_ROOT"

# 2. AI 正确性验证（代码语义、证据完整性）
# 不指定 --output，自动放在文档同一目录
"$SKILL_DIR/evidence-engine/scripts/validate-evidence-correctness.sh" \
  --doc "docs/domains/xxx/README.md" \
  --root "$PROJECT_ROOT" \
  --format prompt

# 3. 主张正确性验证（可证伪主张）
"$SKILL_DIR/evidence-engine/scripts/validate-claims-correctness.sh" \
  --doc "docs/domains/xxx/README.md" \
  --root "$PROJECT_ROOT" \
  --format prompt

# 输出文件位置：
# - docs/domains/xxx/README_evidence_validation.md
# - docs/domains/xxx/README_claim_validation.md
# （与文档在同一目录，方便人工检查）

# 4. 在 Cursor 中让 AI 分析两个 prompt 文件
# 5. 根据 AI 的分析结果修复问题
```

---

## 注意事项

1. **脚本依赖**：
   - 需要 bash 环境
   - 需要 sed、grep 等基础工具

2. **文档格式要求**：
   - 文档必须使用标准的证据格式（见 `README.md`）
   - 证据标记格式：`<!-- [证据-类型] 描述 -->`
   - 证据位置格式：`文件路径:行号-行号`

3. **AI 分析质量**：
   - AI 的分析结果需要人工审查
   - 对于复杂业务逻辑，可能需要人工判断
   - AI 可能无法理解某些业务特定的代码逻辑

4. **性能考虑**：
   - 大型文档可能生成很长的 prompt 文件
   - 建议分批验证，或只验证关键证据

---

## 示例场景

### 场景一：验证接口定义证据

**证据**：
```markdown
<!-- [证据-接口] ProductGuidanceController.priceList 方法定义 -->
**证据位置**：`ProductGuidanceController.java:25-30`
**证据代码**：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    // ...
}
```
```

**AI 验证**：
1. 检查文件 `ProductGuidanceController.java` 是否存在
2. 检查第 25-30 行是否包含这段代码
3. 判断这段代码是否真的定义了接口路径和方法签名

### 场景二：验证调用关系证据

**证据**：
```markdown
<!-- [证据-调用] Controller 调用 Service -->
**证据位置**：`ProductGuidanceController.java:32`
**证据代码**：
```java
ProductGuidanceResp resp = productGuidanceService.guide(req);
```
```

**AI 验证**：
1. 检查第 32 行是否包含这段调用代码
2. 判断 `productGuidanceService.guide()` 是否真的调用了 Service 层
3. 检查调用关系是否与文档描述一致

---

## 常见问题

### Q1: 生成的 prompt 文件太长怎么办？

**A**: 
- 可以分批验证，只验证关键证据
- 或者使用 `--format json` 生成 JSON 格式，用其他工具处理

### Q2: AI 分析结果不准确怎么办？

**A**:
- AI 分析结果需要人工审查
- 对于复杂业务逻辑，建议人工判断
- 可以多次运行，对比分析结果

### Q3: 如何自动化整个验证流程？

**A**:
- 可以编写脚本，依次运行：
  1. `validate-evidence.sh`（基础验证）
  2. `validate-evidence-correctness.sh`（生成 prompt）
  3. `validate-claims-correctness.sh`（生成主张 prompt）
  4. 调用 AI API 分析（需要额外开发）

---

**AI 辅助验证让证据质量更有保障！** 🤖
