#!/bin/bash

# 证据验证脚本
# 用途：验证 SDD 文档中的证据有效性

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"

usage() {
    cat << EOF
用法: $0 [选项]

选项:
    --doc FILE           验证单个文档
    --all               验证所有文档（在 docs/domains/ 目录下）
    --root ROOT          项目根目录（默认：当前目录）
    -h, --help       显示帮助信息

示例:
    $0 --doc "docs/domains/newthreecate/README.md"
    $0 --all
EOF
    exit 1
}

DOC_FILE=""
VALIDATE_ALL=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --doc)
            DOC_FILE="$2"
            shift 2
            ;;
        --all)
            VALIDATE_ALL=true
            shift
            ;;
        --root)
            PROJECT_ROOT="$2"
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

if [[ -z "$DOC_FILE" && "$VALIDATE_ALL" == false ]]; then
    echo -e "${RED}错误：必须指定 --doc 或 --all${NC}"
    usage
fi

# 规范化证据位置字符串：去掉「证据位置：」前缀，多段时只保留第一段符合「工程名.类名.方法名」或「路径:行号」的条目
normalize_evidence_location() {
    local raw="$1"
    [ -z "$raw" ] && return
    raw=$(echo "$raw" | sed 's/^\*\*证据位置\*\*[：:][[:space:]]*//;s/^证据位置[：:][[:space:]]*//;s/^[[:space:]]*//;s/[[:space:]]*$//')
    if echo "$raw" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
        echo "$raw"
        return
    fi
    if echo "$raw" | grep -qE '\.(java|kt):[0-9]'; then
        echo "$raw" | grep -oE '[a-zA-Z0-9_/\.-]+\.(java|kt):[0-9]+[-0-9,]*' | head -1
        return
    fi
    local first_seg
    first_seg=$(echo "$raw" | sed 's/[；;、].*//;s/^[[:space:]]*//;s/[[:space:]]*$//')
    if echo "$first_seg" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
        echo "$first_seg"
        return
    fi
    if echo "$first_seg" | grep -qE '\.(java|kt):[0-9]'; then
        echo "$first_seg" | grep -oE '[a-zA-Z0-9_/\.-]+\.(java|kt):[0-9]+[-0-9,]*' | head -1
        return
    fi
    echo "$first_seg"
}

# 提取证据
# 支持两种格式：
# 1. 完整格式：<!-- [证据-类型] 描述 --> + **证据位置**：`工程名.类名.方法名` 或 `文件路径:行号`
# 2. 简化格式：只有 **证据位置**：`工程名.类名.方法名` 或 `文件路径:行号` 或 - 证据位置：`...`
# 排除「证据清单」章节内的表格/表头，避免将表头或说明行当证据
extract_evidence() {
    local doc_file="$1"
    local line_num=0
    local in_evidence_list_section=false
    
    while IFS= read -r line || [ -n "$line" ]; do
        ((line_num++))
        
        # 识别「证据清单」章节：本节内不把表格/表头当证据
        if echo "$line" | grep -qE '^## [^#]*证据清单'; then
            in_evidence_list_section=true
        elif echo "$line" | grep -qE '^## '; then
            in_evidence_list_section=false
        fi
        
        # 检测完整格式：<!-- [证据-类型] 描述 -->
        if echo "$line" | grep -qE '<!-- \[证据-'; then
            echo "$line"
            continue
        fi
        
        # 检测简化格式：**证据位置**：`...` 或 - 证据位置：`...`
        if echo "$line" | grep -qiE '(证据位置|证据位置)'; then
            [ "$in_evidence_list_section" = true ] && continue
            local location=""
            
            # 方法1: 尝试提取新格式（工程名.类名.方法名 或 工程名/类名.方法名）
            # 匹配模式：工程名（字母数字下划线） + . 或 / + 类名（字母数字下划线） + . + 方法名（字母数字下划线）
            location=$(echo "$line" | sed -n 's/.*证据位置[：:]\{0,1\}[^`]*`\([a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\)`.*/\1/p')
            
            # 方法2: 如果没有提取到新格式，尝试提取旧格式（文件路径:行号）
            if [ -z "$location" ]; then
                # 尝试提取文件路径和行号（使用更健壮的正则）
                location=$(echo "$line" | sed -n 's/.*证据位置[：:]\{0,1\}[^`]*`\([^`]*:[0-9][^`]*\)`.*/\1/p')
            fi
            
            # 方法3: 如果没有提取到，尝试使用 Perl 兼容的正则（如果可用）
            if [ -z "$location" ] && command -v perl >/dev/null 2>&1; then
                # 先尝试新格式
                location=$(echo "$line" | perl -pe 's/.*证据位置[：:]?\s*`([a-zA-Z0-9_][a-zA-Z0-9_\/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*)`.*/\1/' 2>/dev/null || echo "")
                # 如果新格式没匹配到，尝试旧格式
                if [ -z "$location" ]; then
                    location=$(echo "$line" | perl -pe 's/.*证据位置[：:]?\s*`([^`]+:[0-9][^`]*)`.*/\1/' 2>/dev/null || echo "")
                fi
            fi
            
            # 方法4: 如果没有提取到，尝试提取不带反引号的格式（支持相对路径）
            if [ -z "$location" ]; then
                # 先尝试新格式（不带反引号）
                location=$(echo "$line" | grep -oE '[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*' | head -1)
                # 如果新格式没匹配到，尝试旧格式
                if [ -z "$location" ]; then
                    location=$(echo "$line" | grep -oE '[a-zA-Z0-9_/\.-]+\.java:[0-9]+[-0-9,]*' | head -1)
                fi
            fi
            
            # 方法5: 最后尝试：匹配任何包含 :数字 的模式（仅旧格式）
            if [ -z "$location" ]; then
                location=$(echo "$line" | grep -oE '[^：:]*:[0-9]+[-0-9,]*' | grep -E '\.java:' | head -1)
            fi
            
            # 如果找到了证据位置，规范化后输出
            if [ -n "$location" ]; then
                location=$(normalize_evidence_location "$location")
                [ -n "$location" ] && {
                    echo "<!-- [证据-未知] 简化格式证据（行号：$line_num） -->"
                    echo "**证据位置**：\`${location}\`"
                }
            fi
        fi
    done < "$doc_file"
}

# 验证单个证据
validate_single() {
    local evidence_location="$1"
    
    # 判断是新格式（工程名.类名.方法名）还是旧格式（文件路径:行号）
    if echo "$evidence_location" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
        # 新格式：工程名.类名.方法名
        # 对于新格式，我们只验证格式是否正确，不验证文件是否存在（因为行号会变化）
        # 格式验证：工程名.类名.方法名
        if echo "$evidence_location" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
            echo "✅ 验证通过（新格式：工程名.类名.方法名）"
            return 0
        else
            echo "⚠️ 格式不正确（新格式应为：工程名.类名.方法名）"
            return 2
        fi
    elif echo "$evidence_location" | grep -qE ':[0-9]'; then
        # 旧格式：文件路径:行号
        local file_path="${evidence_location%%:*}"
        local lines="${evidence_location#*:}"
        
        # 检查文件是否存在
        if [[ ! -f "$PROJECT_ROOT/$file_path" ]]; then
            echo "❌ 文件不存在"
            return 1
        fi
        
        # 检查行号
        local start_line="${lines%-*}"
        local end_line="${lines#*-}"
        local total_lines=$(wc -l < "$PROJECT_ROOT/$file_path" 2>/dev/null || echo "0")
        
        if [[ $start_line -gt $total_lines ]]; then
            echo "⚠️ 行号超出范围（文件共 $total_lines 行）"
            return 2
        fi
        
        echo "✅ 验证通过（旧格式：文件路径:行号）"
        return 0
    else
        echo "⚠️ 无法识别证据格式（应为：工程名.类名.方法名 或 文件路径:行号）"
        return 2
    fi
}

# 验证文档
validate_doc() {
    local doc_file="$1"
    
    # 处理绝对路径和相对路径
    if [[ "$doc_file" = /* ]]; then
        # 绝对路径，直接使用
        local actual_doc_file="$doc_file"
    else
        # 相对路径，相对于 PROJECT_ROOT
        local actual_doc_file="$PROJECT_ROOT/$doc_file"
    fi
    
    # 检查文件是否存在
    if [[ ! -f "$actual_doc_file" ]]; then
        echo -e "${RED}错误：文档文件不存在：$actual_doc_file${NC}" >&2
        return 1
    fi
    
    echo -e "${GREEN}验证文档：$actual_doc_file${NC}"
    
    local passed=0
    local warnings=0
    local failed=0
    local total=0
    
    # 提取证据并验证
    while IFS= read -r evidence_line; do
        # 跳过注释行（<!-- [证据-类型] -->）
        if echo "$evidence_line" | grep -qE '^<!--'; then
            continue
        fi
        
        # 提取证据位置（支持新格式和旧格式）
        local evidence_location=""
        
        # 尝试从 **证据位置**：`...` 格式提取
        if echo "$evidence_line" | grep -qE '\*\*证据位置\*\*.*`'; then
            # 使用单引号避免反引号转义问题
            if [[ "$evidence_line" =~ \`([^\`]+)\` ]]; then
                evidence_location="${BASH_REMATCH[1]}"
            fi
        fi
        
        # 如果没有提取到，尝试从简化格式提取（不带反引号）
        if [ -z "$evidence_location" ]; then
            # 先尝试新格式（工程名.类名.方法名）
            evidence_location=$(echo "$evidence_line" | grep -oE '[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*' | head -1)
            # 如果新格式没匹配到，尝试旧格式（文件路径:行号）
            if [ -z "$evidence_location" ]; then
                if [[ "$evidence_line" =~ ([a-zA-Z0-9_/\.-]+\.java):([0-9]+[-0-9,]*) ]]; then
                    evidence_location="${BASH_REMATCH[1]}:${BASH_REMATCH[2]}"
                fi
            fi
        fi
        
        # 如果找到了证据位置，进行验证
        if [ -n "$evidence_location" ]; then
            ((total++))
            
            local result=$(validate_single "$evidence_location")
            local status=$?
            
            if [[ $status -eq 0 ]]; then
                ((passed++))
            elif [[ $status -eq 2 ]]; then
                ((warnings++))
            else
                ((failed++))
            fi
        fi
    done < <(extract_evidence "$actual_doc_file")
    
    echo ""
    echo "### 验证结果"
    echo "- 总计：$total 个证据"
    echo "- ✅ 通过：$passed"
    echo "- ⚠️ 警告：$warnings"
    echo "- ❌ 失败：$failed"
    
    # 如果证据数为 0，生成 AI 提取标记文件
    if [ $total -eq 0 ]; then
        local doc_dir=$(dirname "$actual_doc_file")
        local doc_name=$(basename "$actual_doc_file" .md)
        local marker_file="$doc_dir/${doc_name}_evidence_validation.md.ai_extract_needed"
        
        echo ""
        echo -e "${YELLOW}⚠️ 警告：脚本未提取到任何证据。${NC}"
        echo -e "${YELLOW}将生成 AI 提取标记文件，请使用 AI 能力提取证据。${NC}"
        
        # 确保目录存在
        mkdir -p "$doc_dir"
        
        # 生成 AI 提取标记文件
        cat > "$marker_file" << EOF
# AI 证据提取标记文件

此文件表示脚本未能自动提取到证据，需要使用 AI 能力进行提取。

## 文档信息
- 文档路径：$actual_doc_file
- 生成时间：$(date '+%Y-%m-%d %H:%M:%S')

## 下一步操作
请使用 AI 能力读取文档并提取所有证据，然后生成与脚本相同格式的验证 prompt 文件。

## 证据提取要求
1. 扫描整个文档，查找所有提到代码位置、文件路径、行号的地方
2. 提取证据类型、描述、位置、代码片段、说明
3. 生成与脚本相同格式的验证 prompt 文件
EOF
        echo -e "${BLUE}已生成 AI 提取标记文件：$marker_file${NC}"
        
        # 返回特殊退出码，表示需要 AI 提取
        return 2
    fi
    
    return 0
}

# 主逻辑
main() {
    local exit_code=0
    if [[ "$VALIDATE_ALL" == true ]]; then
        find "$PROJECT_ROOT/docs/domains" -name "README.md" -type f | while read -r doc; do
            validate_doc "$doc"
            if [ $? -eq 2 ]; then
                exit_code=2
            fi
        done
    else
        # 处理绝对路径和相对路径
        local doc_path="$DOC_FILE"
        if [[ ! "$DOC_FILE" = /* ]]; then
            # 相对路径，相对于 PROJECT_ROOT
            doc_path="$PROJECT_ROOT/$DOC_FILE"
        fi
        
        validate_doc "$doc_path"
        exit_code=$?
    fi
    
    # 如果任何文档需要 AI 提取，返回退出码 2
    if [ $exit_code -eq 2 ]; then
        exit 2
    fi
    
    exit 0
}

main "$@"
