#!/bin/bash

# 证据收集脚本
# 用途：自动收集代码证据（文件路径+行号+代码片段）

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 默认值
PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"
EVIDENCE_TYPE="实现"
OUTPUT_FORMAT="markdown"

# 帮助信息
usage() {
    cat << EOF
用法: $0 [选项]

选项:
    --file FILE              代码文件路径（相对于项目根目录）
    --method METHOD         方法名（可选）
    --lines LINES         行号范围，格式：起始行-结束行（如：25-30）
    --type TYPE           证据类型：起点|接口|实现|调用|数据|配置|异常（默认：实现）
    --root ROOT           项目根目录（默认：当前目录）
    --output FORMAT       输出格式：markdown|json（默认：markdown）
    --call-chain CHAIN    调用链，格式：Class1.method1 → Class2.method2
    -h, --help          显示帮助信息

示例:
    # 收集单个方法的证据
    $0 --file "src/main/java/.../Controller.java" --method "priceList" --lines "25-67"
    
    # 收集调用链证据
    $0 --call-chain "Controller.priceList → Service.getProducts → SCF.getRecommendation"
    # 收集接口定义证据
    $0 --file "Controller.java" --lines "25-30" --type "接口"
    
    # 收集业务起点证据（HTTP接口）
    $0 --file "Controller.java" --lines "25-30" --type "起点"
    
    # 收集业务起点证据（MQ消息处理器）
    $0 --file "MessageHandler.java" --lines "45-80" --type "起点"
    
    # 收集业务起点证据（定时任务）
    $0 --file "JobHandler.java" --lines "30-50" --type "起点"
EOF
    exit 1
}

# 解析参数
FILE=""
METHOD=""
LINES=""
CALL_CHAIN=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --file)
            FILE="$2"
            shift 2
            ;;
        --method)
            METHOD="$2"
            shift 2
            ;;
        --lines)
            LINES="$2"
            shift 2
            ;;
        --type)
            EVIDENCE_TYPE="$2"
            shift 2
            ;;
        --root)
            PROJECT_ROOT="$2"
            shift 2
            ;;
        --output)
            OUTPUT_FORMAT="$2"
            shift 2
            ;;
        --call-chain)
            CALL_CHAIN="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo -e "${RED}错误：未知参数 $1${NC}"
            usage
            ;;
    esac
done

# 验证参数
if [[ -z "$FILE" && -z "$CALL_CHAIN" ]]; then
    echo -e "${RED}错误：必须指定 --file 或 --call-chain${NC}"
    usage
fi

# 查找文件（支持相对路径和文件名）
find_file() {
    local file_path="$1"
    local found=""
    
    # 如果是绝对路径或相对路径，直接检查
    if [[ -f "$PROJECT_ROOT/$file_path" ]]; then
        echo "$PROJECT_ROOT/$file_path"
        return
    fi
    
    # 如果只是文件名，搜索项目
    if [[ ! "$file_path" =~ / ]]; then
        found=$(find "$PROJECT_ROOT" -name "$file_path" -type f 2>/dev/null | head -1)
        if [[ -n "$found" ]]; then
            echo "$found"
            return
        fi
    fi
    
    echo ""
}

# 提取代码片段
extract_code() {
    local file_path="$1"
    local start_line="$2"
    local end_line="$3"
    
    if [[ ! -f "$file_path" ]]; then
        echo -e "${RED}错误：文件不存在：$file_path${NC}" >&2
        return 1
    fi
    
    # 验证行号
    local total_lines=$(wc -l < "$file_path")
    if [[ $start_line -gt $total_lines ]]; then
        echo -e "${YELLOW}警告：起始行号 $start_line 超出文件范围（共 $total_lines 行）${NC}" >&2
    fi
    
    # 提取代码（使用 sed，兼容性更好）
    sed -n "${start_line},${end_line}p" "$file_path"
}

# 生成 Markdown 格式证据
generate_markdown() {
    local file_path="$1"
    local lines="$2"
    local method="$3"
    local evidence_type="$4"
    
    # 计算相对路径
    local rel_path="${file_path#$PROJECT_ROOT/}"
    
    # 解析行号
    local start_line="${lines%-*}"
    local end_line="${lines#*-}"
    
    # 提取代码
    local code_snippet=$(extract_code "$file_path" "$start_line" "$end_line")
    
    # 生成证据描述
    local desc=""
    if [[ -n "$method" ]]; then
        desc="$method 方法"
    else
        desc="代码片段"
    fi
    
    cat << EOF
<!-- [证据-${evidence_type}] ${desc} -->
**证据位置**：\`${rel_path}:${lines}\`
**证据代码**：
\`\`\`java
${code_snippet}
\`\`\`
**证据说明**：[请补充说明这段代码的作用]
EOF
}

# 生成 JSON 格式证据
generate_json() {
    local file_path="$1"
    local lines="$2"
    local method="$3"
    local evidence_type="$4"
    
    local rel_path="${file_path#$PROJECT_ROOT/}"
    local start_line="${lines%-*}"
    local end_line="${lines#*-}"
    local code_snippet=$(extract_code "$file_path" "$start_line" "$end_line")
    
    # 转义 JSON
    code_snippet=$(echo "$code_snippet" | sed 's/\\/\\\\/g' | sed 's/"/\\"/g')
    
    cat << EOF
{
  "type": "${evidence_type}",
  "file": "${rel_path}",
  "lines": "${lines}",
  "method": "${method:-null}",
  "code": "${code_snippet}",
  "description": "[请补充说明]"
}
EOF
}

# 处理调用链
process_call_chain() {
    local chain="$1"
    echo -e "${GREEN}处理调用链：${chain}${NC}" >&2
    echo -e "${YELLOW}提示：调用链证据需要手动收集每个节点的证据${NC}" >&2
    echo ""
    echo "<!-- [证据-调用] 调用链：${chain} -->"
    echo "**调用链**：\`${chain}\`"
    echo "**证据说明**：需要为每个节点收集具体证据"
    echo ""
    echo "**节点清单**："
    IFS='→' read -ra NODES <<< "$chain"
    local index=1
    for node in "${NODES[@]}"; do
        node=$(echo "$node" | xargs) # 去除空格
        echo "${index}. \`${node}\`"
        ((index++))
    done
}

# 主逻辑
main() {
    if [[ -n "$CALL_CHAIN" ]]; then
        process_call_chain "$CALL_CHAIN"
        exit 0
    fi
    
    # 查找文件
    local full_path=$(find_file "$FILE")
    if [[ -z "$full_path" ]]; then
        echo -e "${RED}错误：找不到文件 $FILE${NC}" >&2
        exit 1
    fi
    
    # 验证行号
    if [[ -z "$LINES" ]]; then
        echo -e "${RED}错误：必须指定 --lines 参数${NC}" >&2
        exit 1
    fi
    
    # 生成证据
    if [[ "$OUTPUT_FORMAT" == "json" ]]; then
        generate_json "$full_path" "$LINES" "$METHOD" "$EVIDENCE_TYPE"
    else
        generate_markdown "$full_path" "$LINES" "$METHOD" "$EVIDENCE_TYPE"
    fi
}

main "$@"
