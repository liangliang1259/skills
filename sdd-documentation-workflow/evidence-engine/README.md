# 证据引擎（Evidence Engine）

<!-- [AI-2026-03-06] 新增：主张验证完成后需执行主文档主张剥离 -->

> 说明：自 2026-03-16 起，SDD 主流程的阶段四默认改为 **AI 直接通读工作稿并提取证据/主张**，不再默认依赖本目录脚本做抽取。  
> 本目录中的脚本仍保留，主要用于历史文档、局部排查或手工辅助，不再是主流程默认路径。

## 概述

证据引擎是 SDD 文档梳理工具的核心组件，确保所有文档结论都有可审计的代码证据支撑，避免"AI 写作文"问题。

## 核心理念

**所有结论必须有证据，所有证据必须可审计**

- ✅ **可追溯**：每个结论都能追溯到具体的代码位置
- ✅ **可验证**：证据格式统一，便于自动化验证
- ✅ **可审计**：支持人工审查和自动化检查

---

## 证据格式规范

### 标准证据格式

证据采用统一的 Markdown 格式，包含以下要素：

```markdown
<!-- [证据-类型] 证据描述 -->
**证据位置**：`文件路径:行号-行号`
**证据代码**：
```语言
代码片段（3-5行上下文）
```
**证据说明**：这段代码说明了什么
```

### 证据类型

| 类型 | 标识 | 说明 | 示例 |
|------|------|------|------|
| **业务起点（接口）** | `[证据-起点]` | HTTP接口类型的业务起点，如 Controller 类 | `OrderController.buy`、`BolekaController.enableCard` |
| **业务起点（Handler）** | `[证据-起点]` | MQ消息处理器类型的业务起点，如 MessageHandler、Consumer、Listener 类 | `TcBolekaSuperCardActiveHandler.handle` |
| **业务起点（Job）** | `[证据-起点]` | 定时任务类型的业务起点，如 JobHandler、Scheduled 类 | `ScheduledTaskHandler.execute` |
| **业务起点（状态流转）** | `[证据-起点]` | 状态流转类型的业务起点，触发状态变更的Handler、Job或接口 | `OrderStatusChangeHandler.handle`（认证通过消息触发状态变更）、`TimeoutCloseOrderJob.execute`（超时关单） |
| **业务起点（其他）** | `[证据-起点]` | 其他类型的业务起点 | 事件驱动、外部系统回调等 |
| 接口定义 | `[证据-接口]` | Controller、Service 接口定义 | `ProductGuidanceController.java:25-30` |
| 方法实现 | `[证据-实现]` | 具体方法实现逻辑 | `ProductService.getProductList():45-67` |
| 调用关系 | `[证据-调用]` | 方法调用链 | `Controller → Service → SCF` |
| 数据流转 | `[证据-数据]` | 数据库操作、缓存使用 | `Mapper.selectById():12-15` |
| 配置定义 | `[证据-配置]` | 常量、枚举、配置 | `TcConstant.PRODUCT_TYPE:10` |
| 异常处理 | `[证据-异常]` | try-catch、异常处理 | `catch (Exception e):89-95` |

**重要说明**：
- **业务起点类证据**（`[证据-起点]`）必须包含在证据清单中，证据类型标注为 `起点（接口）`、`起点（Handler）`、`起点（Job）`、`起点（状态流转）` 等
- 这些证据用于后续做「业务起点完整性」核对与回归，确保所有业务起点都被正确识别和记录

### 证据位置格式

**新格式（推荐）**：`工程名.类名.方法名` 或 `工程名/类名.方法名`

**示例**：
- `example_web_service.OrderController.buy`
- `example_scf_service/OrderService.buyProcess`
- `zp-wf-customerapp-api.BolekaController.enableCard`

**格式说明**：
- **工程名**：代码所在的工程目录名（如 `example_web_service`、`example_scf_service`）
- **类名**：完整的类名（如 `OrderController`、`BolekaTcService`）
- **方法名**：方法名（如 `buy`、`active`、`buyProcess`）
- **分隔符**：使用 `.` 或 `/` 分隔工程名和类名，使用 `.` 分隔类名和方法名

**旧格式（兼容）**：`文件路径:起始行号-结束行号`

**示例**：
- `example_web_service/src/main/java/com/example/myapp/web/myapp/right/controllers/OrderController.java:184-210`
- `OrderController.java:184-210`（简化格式，需在文档开头说明根路径）

**行号规则**（仅旧格式）：
- 单行：`文件:25` 或 `文件:25-25`
- 多行：`文件:25-30`（包含起始和结束行）
- 跨文件：分别标注每个文件

**格式选择建议**：
- ✅ **优先使用新格式**（工程名.类名.方法名），因为行号会随代码变更而变化
- ⚠️ **兼容旧格式**（文件路径:行号），用于已生成的文档或需要精确定位到具体行号的情况

---

## 证据收集机制

### 自动收集流程

1. **代码探索阶段**（阶段二）：
   - AI 使用 `grep`、`codebase_search` 查找代码
   - 自动记录每个代码位置的文件路径和行号
   - 提取关键代码片段（3-5行上下文）

2. **证据提取**：
   - 使用 `read_file` 工具读取代码文件
   - 提取指定行号范围的代码
   - 自动生成证据标记

3. **证据验证**：
   - 验证文件路径是否存在
   - 验证行号是否在文件范围内
   - 验证代码片段是否匹配

### 证据收集脚本

使用 `scripts/collect-evidence.sh` 脚本自动收集证据：

```bash
# 收集单个方法的证据
./scripts/collect-evidence.sh \
  --file "ProductGuidanceController.java" \
  --method "priceList" \
  --lines "25-67"

# 收集调用链证据
./scripts/collect-evidence.sh \
  --call-chain "Controller.priceList → Service.getProducts → SCF.getRecommendation"
```

---

## 证据展示规范

### 在文档中的使用

#### 方式一：行内证据（简洁）

```markdown
**接口路径**：`/productGuide/priceList` <!-- [证据-接口] ProductGuidanceController.java:25 -->
```

#### 方式二：块级证据（详细）

```markdown
### 2.1 接口信息

**接口路径**：`/productGuide/priceList`

<!-- [证据-接口] ProductGuidanceController.priceList 方法定义 -->
**证据位置**：`ProductGuidanceController.java:25-30`
**证据代码**：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    // 方法实现
}
```
**证据说明**：定义了商品推荐接口的路径和请求响应类型
```

#### 方式三：证据汇总表（批量）

```markdown
## 证据清单

| 结论 | 证据类型 | 证据位置 | 验证状态 |
|------|---------|---------|---------|
| 业务起点：HTTP接口 | 起点（接口） | ProductGuidanceController.priceList | ✅ 已验证 |
| 业务起点：MQ消息触发 | 起点（Handler） | TcBolekaSuperCardActiveHandler.handle | ✅ 已验证 |
| 业务起点：定时任务 | 起点（Job） | ScheduledTaskHandler.execute | ✅ 已验证 |
| 业务起点：状态流转（认证通过） | 起点（状态流转） | OrderStatusChangeHandler.handle | ✅ 已验证 |
| 业务起点：状态流转（超时关单） | 起点（状态流转） | TimeoutCloseOrderJob.execute | ✅ 已验证 |
| 接口路径为 /productGuide/priceList | 接口定义 | ProductGuidanceController.java:25 | ✅ 已验证 |
| 调用蜂巢获取推荐 | 调用关系 | ProductService.getRecommendation():45 | ✅ 已验证 |
| 使用 Redis 缓存结果 | 数据流转 | CacheService.get():78 | ⚠️ 待验证 |
```

**重要**：证据清单中必须包含**业务起点类证据**（如某某 Handler、某某 Controller、某某 JobHandler），便于后续做「业务起点完整性」核对与回归。

---

## 证据验证规则

### 验证检查项

1. **文件存在性**：证据中的文件路径是否存在
2. **行号有效性**：行号是否在文件范围内
3. **代码匹配性**：证据代码片段是否与实际代码匹配
4. **证据完整性**：关键结论是否都有证据支撑

### 验证脚本

#### 1. 基础验证（文件存在性、行号有效性）

使用 `scripts/validate-evidence.sh` 验证文档中的证据：

```bash
# 验证单个文档
./scripts/validate-evidence.sh --doc "docs/domains/newthreecate/README.md"

# 验证所有文档
./scripts/validate-evidence.sh --all
```

**验证内容**：
- ✅ 文件是否存在
- ✅ 行号是否在文件范围内

**验证报告格式**：

```markdown
## 证据验证报告

### ✅ 通过项（15个）
- ProductGuidanceController.java:25-30 ✅
- ProductService.getRecommendation():45-67 ✅
...

### ⚠️ 警告项（2个）
- CacheService.get():78 ⚠️ 文件路径不完整，建议使用完整路径
- ConfigService.getConfig():12 ⚠️ 行号超出文件范围

### ❌ 失败项（1个）
- OldService.method():100 ❌ 文件不存在
```

#### 2. AI 辅助正确性验证（代码语义、证据完整性）

使用 `scripts/validate-evidence-correctness.sh` 生成 prompt，供 AI 分析证据正确性：

```bash
# 生成 prompt 文件
./scripts/validate-evidence-correctness.sh \
  --doc "docs/domains/newthreecate/README.md" \
  --format prompt

# 在 Cursor 中打开生成的 prompt 文件，让 AI 分析
```

**验证内容**：
- ✅ 代码是否真的在指定位置
- ✅ 代码是否真的能证明结论
- ✅ 证据是否完整

**详细说明**：参见 [AI 验证指南](AI-VALIDATION-GUIDE.md)

#### 3. 主张正确性验证（可证伪主张）

使用 `scripts/validate-claims-correctness.sh` 生成 prompt，供 AI 分析主张是否成立：

```bash
# 生成主张验证 prompt 文件
./scripts/validate-claims-correctness.sh \
  --doc "docs/domains/newthreecate/README.md" \
  --format prompt
```

**验证内容**：
- ✅ 主张触发边界是否真实存在
- ✅ 主张机制是否与代码一致
- ✅ 失败判据是否可观测
- ✅ 评分与状态是否一致（评分>=8 才可标记为已验证）

#### 4. 主文档主张剥离（最终交付前必须执行）

主张验证完成后，主文档中的主张内容必须被移除，避免最终 README 保留低价值、强主观性的中间分析材料。推荐流程是“备份 -> 结构化剥离 -> 残留扫描 -> AI 复核”：

```bash
# 1. 原地清理主文档中的主张章节，并自动生成备份
./scripts/remove-claim-sections.sh \
  --doc "docs/domains/newthreecate/README.md" \
  --backup "docs/domains/newthreecate/README_before_claim_cleanup.md" \
  --in-place

# 2. 扫描是否还有主张残留
./scripts/scan-claim-residue.sh \
  --doc "docs/domains/newthreecate/README.md"
```

**清理结果**：
- ✅ 删除所有“可证伪主张组”标题
- ✅ 删除主张说明文字与主张表格
- ✅ 主张验证结果仅保留在 `*_claim_validation.md`
- ✅ AI 可基于备份文件做通读复核，避免删多或删漏

---

## AI 使用指南

### 在代码探索阶段（阶段二）

**必须执行**：
1. 使用 `grep` 或 `codebase_search` 查找代码
2. 使用 `read_file` 读取代码文件，**必须指定行号范围**
3. 提取代码片段时，**必须记录文件路径和行号**
4. 生成证据标记，格式遵循规范

**禁止**：
- ❌ 凭记忆写代码位置
- ❌ 不提供行号的模糊引用
- ❌ 编造不存在的代码片段

### 在验证阶段（阶段四）

**必须执行**：
1. 每个关键结论都要附上证据
2. 使用标准证据格式
3. 生成证据汇总表
4. 运行证据验证脚本检查证据有效性
5. 运行主张验证脚本检查主张正确性
6. 在主张验证完成后先备份主文档，再运行主张剥离脚本
7. 运行主张残留扫描，并由 AI 对比备份与清理结果做复核
8. 如果验证脚本仅提取到 `0/1` 条结果，或生成 `.ai_extract_needed` / `.ai_review_needed`，AI 必须介入复核并按需重写验证文件

**禁止**：
- ❌ 生成没有证据支撑的结论
- ❌ 使用模糊的代码引用（如"在 Service 层"）
- ❌ 编造代码示例

---

## 证据示例

### 示例一：业务起点证据（HTTP接口）

```markdown
### 2.1 起点1：商品推荐接口 - HTTP接口

**起点类型**：HTTP接口
**接口路径**：`/productGuide/priceList`

<!-- [证据-起点] ProductGuidanceController.priceList 业务起点（HTTP接口） -->
**证据位置**：`example_web_service.ProductGuidanceController.priceList`（新格式，推荐）或 `example_web_service/src/main/java/com/example/myapp/web/myapp/right/guidance/controllers/ProductGuidanceController.java:25-30`（旧格式）
**证据代码**：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    Long userId = UserContext.getUserId();
    Long appId = UserContext.getAppId();
    // ...
}
```
**证据说明**：定义了商品推荐接口的路径、请求参数类型和响应类型，是用户获取商品推荐列表的业务起点
```

### 示例二：业务起点证据（MQ消息触发）

```markdown
### 2.2 起点2：TC权益添加消息 - MQ消息触发

**起点类型**：MQ消息触发
**消息Topic**：`103497`
**消息SubId**：`27`
**消息处理器类**：`TcBolekaSuperCardActiveHandler`

<!-- [证据-起点] TcBolekaSuperCardActiveHandler.handle 业务起点（MQ消息触发） -->
**证据位置**：`zp_task_transactionFollowUp.TcBolekaSuperCardActiveHandler.handle`（新格式，推荐）或 `zp_task_transactionFollowUp/src/main/java/.../TcBolekaSuperCardActiveHandler.java:45-80`（旧格式）
**证据代码**：
```java
@WmbConsumer(topic = 103497, subId = 27)
public void handle(TcOpenRightsInfoDTO message) {
    // 处理TC系统发送的权益添加消息
    if (message.getProductCode() == 14302) {
        // 处理极速电话卡激活逻辑
    }
}
```
**证据说明**：定义了MQ消息处理器，接收TC系统发送的权益添加消息（Topic 103497, SubId 27），是极速电话卡激活的业务起点
```

### 示例三：接口定义证据

```markdown
### 2.1 接口信息

**接口路径**：`/productGuide/priceList`

<!-- [证据-接口] ProductGuidanceController.priceList 方法定义 -->
**证据位置**：`example_web_service/src/main/java/com/example/myapp/web/myapp/right/guidance/controllers/ProductGuidanceController.java:25-30`
**证据代码**：
```java
@Path("/productGuide/priceList")
public Result<ProductGuidanceResp> priceList(ProductGuidanceReq req) {
    Long userId = UserContext.getUserId();
    Long appId = UserContext.getAppId();
    // ...
}
```
**证据说明**：定义了商品推荐接口的路径、请求参数类型和响应类型
```

### 示例四：调用关系证据

```markdown
### 3.2 蜂巢推荐获取

**调用流程**：Controller → Service → SCF

<!-- [证据-调用] Controller 调用 Service -->
**证据位置**：`ProductGuidanceController.java:32`
**证据代码**：
```java
ProductGuidanceResp resp = productGuidanceService.getProductList(req, userId, appId);
```
**证据说明**：Controller 层调用 Service 层获取商品列表

<!-- [证据-调用] Service 调用 SCF -->
**证据位置**：`ProductGuidanceService.java:45-50`
**证据代码**：
```java
List<Long> packageIds = beeHiveRecommendationService
    .getRecommendation(req.getInfoId(), req.getActionId());
```
**证据说明**：Service 层调用蜂巢 SCF 服务获取推荐的商品包ID列表
```

### 示例五：数据流转证据

```markdown
### 4.1 数据库查询

**查询表**：`t_zpad_ocpt_package`

<!-- [证据-数据] 数据库查询实现 -->
**证据位置**：`ProductPackageMapper.xml:12-18`
**证据代码**：
```xml
<select id="selectByIds" resultType="ProductPackage">
    SELECT id, name, price, detail_type
    FROM t_zpad_ocpt_package
    WHERE id IN
    <foreach collection="ids" item="id" open="(" close=")" separator=",">
        #{id}
    </foreach>
</select>
```
**证据说明**：通过 Mapper 查询商品包信息，支持批量查询
```

---

## 相关工具

- [证据收集脚本](scripts/collect-evidence.sh)：自动收集代码证据
- [证据验证脚本](scripts/validate-evidence.sh)：验证证据有效性（文件存在性、行号有效性）
- [证据正确性验证脚本](scripts/validate-evidence-correctness.sh)：AI 辅助验证证据正确性（代码语义、证据完整性）
- [主张正确性验证脚本](scripts/validate-claims-correctness.sh)：AI 辅助验证可证伪主张（成立性、可反证性、评分与状态一致性）
- [主文档主张剥离脚本](scripts/remove-claim-sections.sh)：结构化删除主文档中的主张章节，支持清理前备份
- [主张残留扫描脚本](scripts/scan-claim-residue.sh)：扫描清理后文档中的主张残留关键词，辅助 AI 复核
- [AI 验证指南](AI-VALIDATION-GUIDE.md)：AI 辅助验证的详细使用说明

---

## 最佳实践

1. **证据先行**：先收集证据，再写结论
2. **证据完整**：关键结论都要有证据，边缘场景可省略
3. **证据准确**：定期验证证据有效性，代码变更后更新证据
4. **证据清晰**：证据代码要有上下文，便于理解

---

**证据引擎确保文档的可信度和可维护性！** 🔍
