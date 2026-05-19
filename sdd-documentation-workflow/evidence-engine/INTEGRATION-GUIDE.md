# 证据引擎集成指南

> 说明：本指南描述的脚本集成方式仍可用于历史兼容场景。SDD 主流程当前默认不再依赖脚本抽取证据/主张，而是由 AI 在阶段四直接完成提取与验证。

## 概述

本文档说明如何将证据引擎集成到 SDD 文档梳理工作流程中，确保所有结论都有可审计的代码证据支撑。

---

## 集成点

### 1. 阶段二：AI代码探索、断点处理与业务起点完善

**必须执行**：

1. **查找代码时记录证据**：
   - 使用 `grep` 或 `codebase_search` 查找代码
   - **必须使用 `read_file` 读取代码文件，并指定行号范围**
   - 记录文件路径和行号

2. **生成证据标记**：
   - 每个关键代码位置都要生成证据标记
   - 使用标准证据格式（见 [证据格式规范](README.md#证据格式规范)）

3. **证据收集脚本**（可选）：
   - 可以使用 `scripts/collect-evidence.sh` 自动收集证据
   - 或手动生成证据标记

**示例**：

```markdown
### 关键节点1：蜂巢推荐获取

**调用链路径**：
```
ProductGuidanceController.priceList()
  ↓
ProductGuidanceService.guide(req)
  ↓
BeeHiveApiBLL.getActionRecommend(userId, infoId, actionId)
```

<!-- [证据-调用] Controller 调用 Service -->
**证据位置**：`ProductGuidanceController.java:32`
**证据代码**：
```java
ProductGuidanceResp resp = productGuidanceService.guide(req, userId, appId);
```
**证据说明**：Controller 层调用 Service 层获取商品列表

<!-- [证据-调用] Service 调用 BLL -->
**证据位置**：`ProductGuidanceService.java:52-58`
**证据代码**：
```java
List<Long> packageIds = beeHiveApiBLL
    .getActionRecommend(userId, infoId, actionId);
```
**证据说明**：Service 层调用 BLL 层获取蜂巢推荐的商品包ID列表
```

---

### 2. 阶段三：AI文档生成

**必须执行**：

1. **使用模板时填充证据**：
   - 读取选定的模板文件
   - 将所有 `{{证据-*}}` 占位符替换为实际证据
   - 确保每个关键结论都有证据支撑

2. **生成证据清单**：
   - 在文档末尾生成证据汇总表
   - 列出所有证据的位置和验证状态

3. **验证证据**（可选）：
   - 使用 `scripts/validate-evidence.sh` 验证证据有效性
   - 修复验证失败的证据

**示例**：

```markdown
## 六、证据清单

| 结论 | 证据类型 | 证据位置 | 验证状态 |
|------|---------|---------|---------|
| 接口路径为 /productGuide/priceList | 接口定义 | ProductGuidanceController.java:25-30 | ✅ 已验证 |
| Controller 调用 Service | 调用关系 | ProductGuidanceController.java:32 | ✅ 已验证 |
| Service 调用蜂巢 SCF | 调用关系 | ProductGuidanceService.java:52-58 | ✅ 已验证 |
| 查询商品包表 | 数据流转 | ProductPackageMapper.xml:12-18 | ✅ 已验证 |
```

---

## 证据收集最佳实践

### 1. 代码读取时记录行号

**正确做法**：
```python
# AI 应该这样做：
read_file("ProductGuidanceController.java", offset=25, limit=10)
# 记录：文件路径 + 行号范围（25-35）
```

**错误做法**：
```python
# ❌ 不要这样做：
# 只记录文件名，不记录行号
# 或凭记忆写行号
```

### 2. 证据代码片段要有上下文

**正确做法**：
```markdown
**证据代码**：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    Long userId = UserContext.getUserId();
    Long appId = UserContext.getAppId();
    // ...
}
```
```

**错误做法**：
```markdown
**证据代码**：
```java
priceList(req);
```
# ❌ 代码片段太短，缺少上下文
```

### 3. 关键结论必须有证据

**必须提供证据的结论**：
- ✅ 接口路径和方法签名
- ✅ 方法调用关系
- ✅ 数据库查询和更新
- ✅ 外部系统调用
- ✅ 异常处理逻辑
- ✅ 关键业务判断

**可以省略证据的结论**：
- ⚠️ 业务概述（基于人工输入）
- ⚠️ 边缘场景说明（如果代码中未找到）

---

## 更新提示词文件

### 更新阶段二提示词

在 `prompts/02_阶段二_AI代码探索、断点处理与业务起点完善.md` 中，添加证据收集要求：

```markdown
## 证据收集要求

**核心原则**：所有代码位置必须记录文件路径和行号，所有关键结论必须有证据支撑。

### 必须执行

1. **使用 read_file 读取代码时，必须指定行号范围**：
   ```
   read_file("文件路径", offset=起始行, limit=行数)
   ```

2. **记录证据时，必须包含**：
   - 文件路径（相对于项目根目录）
   - 行号范围（起始行-结束行）
   - 代码片段（3-5行，包含上下文）

3. **生成证据标记**：
   - 使用标准证据格式（见 evidence-engine/README.md）
   - 每个关键节点都要有证据

### 禁止

- ❌ 凭记忆写代码位置
- ❌ 不提供行号的模糊引用（如"在 Service 层"）
- ❌ 编造不存在的代码片段
```

### 更新阶段三提示词

在 `prompts/03_阶段三_AI文档生成.md` 中，添加证据填充要求：

```markdown
## 证据填充要求

**核心原则**：模板中的所有 `{{证据-*}}` 占位符都必须替换为实际证据，不能留空。

### 必须执行

1. **读取模板文件**：
   - 根据业务复杂度选择模板（见 templates/README.md）
   - 读取模板内容

2. **填充证据占位符**：
   - 将 `{{证据-接口-定义}}` 替换为实际证据标记
   - 确保每个占位符都有对应的证据

3. **生成证据清单**：
   - 在文档末尾生成证据汇总表
   - 列出所有证据的位置和验证状态

### 禁止

- ❌ 留空证据占位符
- ❌ 使用模糊的代码引用
- ❌ 生成没有证据支撑的结论
```

---

## 验证流程

### 文档生成后验证

1. **运行验证脚本**：
   ```bash
   cd tools/sdd-documentation-workflow/evidence-engine
   ./scripts/validate-evidence.sh --doc "docs/domains/业务名/README.md"
   ```

2. **修复验证失败**：
   - 检查文件路径是否正确
   - 检查行号是否在文件范围内
   - 更新代码片段

3. **重新验证**：
   - 修复后重新运行验证脚本
   - 确保所有证据都通过验证

---

## 示例

### 完整的证据集成示例

参见：[示例文档](../docs/examples/evidence-example.md)

---

**证据引擎确保文档的可信度和可维护性！** 🔍
