#!/bin/bash

# 证据正确性验证脚本（AI 辅助）
# 用途：提取证据和结论，生成结构化 prompt，供 AI 分析证据是否正确

set -e

# 确保输出为 UTF-8，避免生成的中文验证文件乱码（README_evidence_validation.md）
export LANG="${LANG:-en_US.UTF-8}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"
# 默认输出目录：如果未指定，将在处理文档时使用文档所在目录
OUTPUT_DIR="${OUTPUT_DIR:-}"

usage() {
    cat << EOF
用法: $0 [选项]

选项:
    --doc FILE           分析单个文档（相对于 --root 的路径）
    --all                分析所有文档（在 docs/domains/ 目录下）
    --root ROOT          项目根目录（默认：当前目录）
    --output DIR         输出目录（默认：与文档同一目录，方便人工检查）
    --format FORMAT      输出格式：prompt|json|markdown（默认：prompt）
    -h, --help           显示帮助信息

示例:
    # 生成 prompt 文件，供 Cursor AI 分析（输出文件在文档同一目录）
    $0 --doc "docs/domains/newthreecate/README.md" --root "$(pwd)" --format prompt
    
    # 指定输出目录
    $0 --doc "docs/domains/newthreecate/README.md" --root "$(pwd)" --output "custom/output/dir"
    
    # 生成 JSON 文件，供其他工具处理
    $0 --doc "docs/domains/newthreecate/README.md" --root "$(pwd)" --format json
    
    # 分析所有文档（每个文档的输出文件在其所在目录）
    $0 --all --root "$(pwd)"
EOF
    exit 1
}

DOC_FILE=""
VALIDATE_ALL=false
OUTPUT_FORMAT="prompt"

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
        --output)
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --format)
            OUTPUT_FORMAT="$2"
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

# 创建输出目录（如果指定了 OUTPUT_DIR）
if [[ -n "$OUTPUT_DIR" ]]; then
    mkdir -p "$OUTPUT_DIR"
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

# 粗略统计源文档中的证据信号，用于识别“脚本没报错但结果明显偏少”的场景
count_evidence_source_signals() {
    local doc_file="$1"
    local marker_count=0
    local location_count=0

    marker_count=$(grep -cE '^<!-- \[证据-' "$doc_file" 2>/dev/null || true)
    if [ -n "$marker_count" ] && [ "$marker_count" -gt 0 ]; then
        echo "$marker_count"
        return
    fi

    location_count=$(grep -cE '\*\*证据位置\*\*|^[[:space:]]*-[[:space:]]*\*{0,2}证据位置\*{0,2}[：:]' "$doc_file" 2>/dev/null || true)
    if [ -n "$location_count" ]; then
        echo "$location_count"
    else
        echo "0"
    fi
}

has_suspicious_evidence_prompt() {
    local output_file="$1"

    if grep -q '？？' "$output_file" 2>/dev/null; then
        return 0
    fi
    if grep -qE '^\*\*证据位置\*\*：`?(证据位置|文件路径|位置|行号)`?$' "$output_file" 2>/dev/null; then
        return 0
    fi
    if grep -qE '^\*\*证据说明\*\*：[[:space:]]*$' "$output_file" 2>/dev/null; then
        return 0
    fi

    return 1
}

write_ai_review_marker() {
    local marker_file="$1"
    local doc_file="$2"
    local output_file="$3"
    local review_reason="$4"
    local evidence_count="$5"
    local source_signal_count="$6"

    cat > "$marker_file" << EOF
# AI 证据复核标记文件

此文件表示脚本虽然生成了验证 prompt，但提取结果存在异常信号，需要 AI 介入复核并按需重建输出文件。

## 文档信息
- 文档路径：$doc_file
- 输出文件：$output_file
- 生成时间：$(date '+%Y-%m-%d %H:%M:%S')

## 异常原因
- $review_reason
- 当前提取证据数：$evidence_count
- 源文档粗略证据信号数：$source_signal_count

## AI 复核要求
1. 快速扫描源文档中的证据标记、证据位置和关键证据块
2. 判断当前 \`$output_file\` 是否存在漏提、错提、表头污染、空字段或占位符
3. 如当前输出不可信，直接由 AI 重写 \`$output_file\`
4. 复核完成后删除本标记文件，避免后续阶段重复误判
EOF
}

# 提取证据块（包含证据标记和后续的代码块）
# 支持两种格式：
# 1. 完整格式：<!-- [证据-类型] 描述 --> + **证据位置** + **证据代码** + **证据说明**
# 2. 简化格式：只有 **证据位置**（从文件路径中提取）
# 排除「证据清单」章节内的表格/表头，避免将表头或说明行当证据
extract_evidence_blocks() {
    local doc_file="$1"
    local in_evidence=false
    local evidence_type=""
    local evidence_desc=""
    local evidence_location=""
    local evidence_code=""
    local evidence_explanation=""
    local code_block=""
    local in_code_block=false
    local code_lang=""
    local simplified_format=false
    local line_num=0
    local in_evidence_list_section=false
    
    while IFS= read -r line || [ -n "$line" ]; do
        ((line_num++))
        
        # 识别「证据清单」章节：本节内不把表格/表头当证据（排除误提证据 22、23）
        if echo "$line" | grep -qE '^## [^#]*证据清单'; then
            in_evidence_list_section=true
        elif echo "$line" | grep -qE '^## '; then
            in_evidence_list_section=false
        fi
        
        # 检测完整格式的证据标记开始
        if echo "$line" | grep -qE '^<!-- \[证据-'; then
            in_evidence=true
            simplified_format=false
            evidence_type=$(echo "$line" | sed -n 's/^<!-- \[证据-\([^]]*\)\] .* -->/\1/p')
            evidence_desc=$(echo "$line" | sed -n 's/^<!-- \[证据-[^]]*\] \(.*\) -->/\1/p')
            continue
        fi
        
        # 检测简化格式：支持多种格式的证据位置
        # 格式1: **证据位置**：`工程名.类名.方法名` 或 `文件路径:行号`
        # 格式2: - 证据位置：`工程名.类名.方法名` 或 `文件路径:行号`
        # 格式3: - **证据位置**：`工程名.类名.方法名` 或 `文件路径:行号`
        # 格式4: 证据位置：`工程名.类名.方法名` 或 `文件路径:行号`（在表格或其他格式中）
        if echo "$line" | grep -qiE '(证据位置|证据位置)'; then
            # 证据清单章节内的表格/表头不当作证据，避免误提
            if [ "$in_evidence_list_section" = true ]; then
                continue
            fi
            local has_location=false
            local temp_location=""
            
            # 方法1: 尝试提取新格式（工程名.类名.方法名 或 工程名/类名.方法名）
            # 匹配模式：工程名（字母数字下划线） + . 或 / + 类名（字母数字下划线） + . + 方法名（字母数字下划线）
            temp_location=$(echo "$line" | sed -n 's/.*证据位置[：:]\{0,1\}[^`]*`\([a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\)`.*/\1/p')
            
            # 方法2: 如果没有提取到新格式，尝试提取旧格式（文件路径:行号）
            if [ -z "$temp_location" ]; then
                # 尝试提取带反引号的完整路径格式（使用更健壮的正则）
                # 注意：使用单引号避免反引号被 bash 解释为命令替换
                temp_location=$(echo "$line" | sed -n 's/.*证据位置[：:]\{0,1\}[^`]*`\([^`]*:[0-9][^`]*\)`.*/\1/p')
            fi
            
            # 方法3: 如果没有提取到，尝试使用 Perl 兼容的正则（如果可用）
            if [ -z "$temp_location" ] && command -v perl >/dev/null 2>&1; then
                # 先尝试新格式
                temp_location=$(echo "$line" | perl -pe 's/.*证据位置[：:]?\s*`([a-zA-Z0-9_][a-zA-Z0-9_\/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*)`.*/\1/' 2>/dev/null || echo "")
                # 如果新格式没匹配到，尝试旧格式
                if [ -z "$temp_location" ]; then
                    temp_location=$(echo "$line" | perl -pe 's/.*证据位置[：:]?\s*`([^`]+:[0-9][^`]*)`.*/\1/' 2>/dev/null || echo "")
                fi
            fi
            
            # 方法4: 如果没有提取到，尝试提取不带反引号的格式
            if [ -z "$temp_location" ]; then
                # 先尝试新格式（不带反引号）
                temp_location=$(echo "$line" | grep -oE '[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*' | head -1)
                # 如果新格式没匹配到，尝试旧格式（如：文件路径:66-70）
                if [ -z "$temp_location" ]; then
                    temp_location=$(echo "$line" | grep -oE '[a-zA-Z0-9_/\.-]+\.java:[0-9]+[-0-9,]*' | head -1)
                fi
            fi
            
            # 方法5: 如果还是没有，尝试提取更宽松的格式（包含路径和行号，支持相对路径）
            if [ -z "$temp_location" ]; then
                # 支持相对路径（如 OrderController.java:373-417）
                temp_location=$(echo "$line" | grep -oE '[a-zA-Z0-9_/\.-]+\.java:[0-9]+[-0-9,]*' | head -1)
            fi
            
            # 方法6: 最后尝试：匹配任何包含 :数字 的模式（作为最后的备选，仅旧格式）
            if [ -z "$temp_location" ]; then
                temp_location=$(echo "$line" | grep -oE '[^：:]*:[0-9]+[-0-9,]*' | grep -E '\.java:' | head -1)
            fi
            
            # 如果找到了证据位置
            if [ -n "$temp_location" ]; then
                temp_location=$(normalize_evidence_location "$temp_location")
                [ -z "$temp_location" ] && continue
                # 如果之前没有检测到完整格式的证据标记，则认为是简化格式
                if [ "$in_evidence" = false ]; then
                    in_evidence=true
                    simplified_format=true
                    evidence_type="未知"  # 简化格式没有类型信息
                    evidence_desc="代码位置证据"  # 默认描述
                fi
                evidence_location="$temp_location"
                
                # 如果简化格式，立即输出（因为没有代码块和说明）
                if [ "$simplified_format" = true ] && [ -n "$evidence_location" ]; then
                    echo "EVIDENCE_BLOCK_START"
                    echo "TYPE:$evidence_type"
                    echo "DESC:$evidence_desc"
                    echo "LOCATION:$evidence_location"
                    echo "CODE_LANG:"
                    echo "CODE_START"
                    echo "CODE_END"
                    echo "EXPLANATION:简化格式证据，仅包含位置信息"
                    echo "EVIDENCE_BLOCK_END"
                    # 重置状态
                    in_evidence=false
                    evidence_type=""
                    evidence_desc=""
                    evidence_location=""
                    evidence_code=""
                    evidence_explanation=""
                    code_block=""
                    code_lang=""
                    simplified_format=false
                fi
                continue
            fi
        fi
        
        # 检测完整格式的证据位置（支持新格式和旧格式）
        if [ "$in_evidence" = true ] && [ "$simplified_format" = false ] && echo "$line" | grep -qE '\*\*证据位置\*\*'; then
            # 先尝试提取新格式（工程名.类名.方法名）
            evidence_location=$(echo "$line" | sed -n 's/.*\*\*证据位置\*\*[：:]\{0,1\}`\([a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\)`.*/\1/p')
            # 如果新格式没匹配到，尝试旧格式（文件路径:行号）
            if [ -z "$evidence_location" ]; then
                evidence_location=$(echo "$line" | sed -n 's/.*\*\*证据位置\*\*[：:]\{0,1\}`\([^`]*\)`.*/\1/p')
            fi
            [ -n "$evidence_location" ] && evidence_location=$(normalize_evidence_location "$evidence_location")
            continue
        fi
        
        # 检测代码块结束
        if [ "$in_code_block" = true ] && [ "$line" = '```' ]; then
            in_code_block=false
            evidence_code="$code_block"
            continue
        fi

        # 检测代码块开始
        # 重要：必须放在“代码块结束”判断之后，否则结束符 ``` 会被误判为新的代码块开始，
        # 导致证据说明无法落盘，最终只输出最后一个被污染的证据块。
        if [ "$in_evidence" = true ] && [ "$simplified_format" = false ] && [ "$in_code_block" = false ] && echo "$line" | grep -qE '^```[a-zA-Z]*'; then
            in_code_block=true
            code_lang=$(echo "$line" | sed -n 's/^```\([a-zA-Z]*\)/\1/p')
            code_block=""
            continue
        fi
        
        # 收集代码块内容
        if [ "$in_code_block" = true ]; then
            code_block="${code_block}${line}\n"
            continue
        fi
        
        # 检测证据说明
        if [ "$in_evidence" = true ] && [ "$simplified_format" = false ] && echo "$line" | grep -qE '\*\*证据说明\*\*'; then
            evidence_explanation=$(echo "$line" | sed -n 's/.*\*\*证据说明\*\*[：:]\{0,1\}\(.*\)/\1/p')
            # 输出完整的证据块
            echo "EVIDENCE_BLOCK_START"
            echo "TYPE:$evidence_type"
            echo "DESC:$evidence_desc"
            echo "LOCATION:$evidence_location"
            echo "CODE_LANG:$code_lang"
            echo "CODE_START"
            printf "%b" "$code_block"
            echo "CODE_END"
            echo "EXPLANATION:$evidence_explanation"
            echo "EVIDENCE_BLOCK_END"
            # 重置状态
            in_evidence=false
            evidence_type=""
            evidence_desc=""
            evidence_location=""
            evidence_code=""
            evidence_explanation=""
            code_block=""
            code_lang=""
            simplified_format=false
            continue
        fi
        
        # 如果遇到新的章节，可能表示证据块结束
        if [ "$in_evidence" = true ] && echo "$line" | grep -qE '^##'; then
            # 如果是完整格式但还没有输出，尝试输出（可能缺少证据说明）
            if [ "$simplified_format" = false ] && [ -n "$evidence_location" ]; then
                echo "EVIDENCE_BLOCK_START"
                echo "TYPE:$evidence_type"
                echo "DESC:$evidence_desc"
                echo "LOCATION:$evidence_location"
                echo "CODE_LANG:$code_lang"
                echo "CODE_START"
                printf "%b" "$code_block"
                echo "CODE_END"
                echo "EXPLANATION:${evidence_explanation:-未提供说明}"
                echo "EVIDENCE_BLOCK_END"
            fi
            in_evidence=false
            in_code_block=false
            simplified_format=false
        fi
    done < "$doc_file"
    
    # 处理文档末尾可能未完成的证据块
    if [ "$in_evidence" = true ] && [ "$simplified_format" = false ] && [ -n "$evidence_location" ]; then
        echo "EVIDENCE_BLOCK_START"
        echo "TYPE:$evidence_type"
        echo "DESC:$evidence_desc"
        echo "LOCATION:$evidence_location"
        echo "CODE_LANG:$code_lang"
        echo "CODE_START"
        printf "%b" "$code_block"
        echo "CODE_END"
        echo "EXPLANATION:${evidence_explanation:-未提供说明}"
        echo "EVIDENCE_BLOCK_END"
    fi
}

# 提取结论（证据附近的文档内容）
extract_conclusion() {
    local doc_file="$1"
    local evidence_line_num="$2"
    
    # 提取证据前后各 5 行的内容作为上下文
    local start_line=$((evidence_line_num - 5))
    local end_line=$((evidence_line_num + 20))
    
    if [ $start_line -lt 1 ]; then
        start_line=1
    fi
    
    sed -n "${start_line},${end_line}p" "$doc_file" | grep -v "^<!--" | grep -v '^```' | head -10
}

# 生成 Prompt 格式
generate_prompt() {
    local doc_file="$1"
    local output_file="$2"
    
    echo -e "${BLUE}正在提取证据和结论...${NC}" >&2
    
    local evidence_count=0
    
    # 调试：检查文件是否存在和可读
    if [ ! -f "$doc_file" ]; then
        echo -e "${RED}错误：文档文件不存在：$doc_file${NC}" >&2
        return 1
    fi
    
    if [ ! -r "$doc_file" ]; then
        echo -e "${RED}错误：文档文件不可读：$doc_file${NC}" >&2
        return 1
    fi
    
    cat > "$output_file" << 'PROMPT_HEADER'
# 证据正确性验证任务

## 任务说明

请分析以下 SDD 文档中的证据，判断每个证据是否正确支持对应的结论。

## 验证标准

1. **代码位置准确性**：证据中的代码是否真的在指定位置
2. **代码语义匹配**：代码是否真的能证明文档中的结论
3. **证据完整性**：证据是否足够支撑结论，是否需要补充

## 验证结果格式

对每个证据，请提供：
- ✅ **正确**：证据准确且能证明结论
- ⚠️ **部分正确**：证据准确但不够完整，需要补充
- ❌ **错误**：证据不准确或无法证明结论
- **理由**：说明判断理由
- **建议**：如有问题，提供改进建议

---

## 证据列表

PROMPT_HEADER

    # 提取证据块
    local evidence_blocks=$(extract_evidence_blocks "$doc_file")
    local current_block=""
    local block_type=""
    local block_desc=""
    local block_location=""
    local block_code=""
    local block_code_lang=""
    local block_explanation=""
    
    while IFS= read -r line; do
        case "$line" in
            "EVIDENCE_BLOCK_START")
                current_block=""
                ;;
            "EVIDENCE_BLOCK_END")
                ((evidence_count++))
                block_location=$(normalize_evidence_location "$block_location")
                {
                    echo ""
                    echo "### 证据 ${evidence_count}"
                    echo ""
                    echo "**证据类型**：${block_type}"
                    echo "**证据描述**：${block_desc}"
                    echo "**证据位置**：\`${block_location}\`"
                    echo "**证据说明**：${block_explanation}"
                    echo ""
                    # 判断是新格式还是旧格式，给出不同的验证提示
                    if echo "$block_location" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
                        # 新格式：工程名.类名.方法名
                        echo "**证据格式**：新格式（工程名.类名.方法名）"
                        echo ""
                        echo "**证据代码**（${block_code_lang}）："
                        echo "\`\`\`${block_code_lang}"
                        printf "%b" "${block_code}"
                        echo "\`\`\`"
                        echo ""
                        echo "**请验证**："
                        echo "1. 类 \`${block_location}\` 中的方法是否存在？"
                        echo "2. 这段代码是否真的能证明\"${block_desc}\"这个结论？"
                        echo "3. 证据是否完整，是否需要补充？"
                    else
                        # 旧格式：文件路径:行号
                        echo "**证据格式**：旧格式（文件路径:行号）"
                        echo ""
                        echo "**证据代码**（${block_code_lang}）："
                        echo "\`\`\`${block_code_lang}"
                        printf "%b" "${block_code}"
                        echo "\`\`\`"
                        echo ""
                        echo "**请验证**："
                        echo "1. 代码是否真的在 \`${block_location}\` 位置？"
                        echo "2. 这段代码是否真的能证明\"${block_desc}\"这个结论？"
                        echo "3. 证据是否完整，是否需要补充？"
                    fi
                    echo ""
                    echo "**验证结果**：[请填写：✅ 正确 / ⚠️ 部分正确 / ❌ 错误]"
                    echo "**理由**：[请说明判断理由]"
                    echo "**建议**：[如有问题，提供改进建议]"
                    echo ""
                    echo "---"
                } >> "$output_file"
                ;;
            "TYPE:"*)
                block_type="${line#TYPE:}"
                ;;
            "DESC:"*)
                block_desc="${line#DESC:}"
                ;;
            "LOCATION:"*)
                block_location="${line#LOCATION:}"
                ;;
            "CODE_LANG:"*)
                block_code_lang="${line#CODE_LANG:}"
                ;;
            "EXPLANATION:"*)
                block_explanation="${line#EXPLANATION:}"
                ;;
            "CODE_START")
                block_code=""
                ;;
            "CODE_END")
                ;;
            *)
                if [[ -n "$block_code_lang" && "$line" != "EVIDENCE_BLOCK_START" && "$line" != "EVIDENCE_BLOCK_END" ]]; then
                    block_code="${block_code}${line}\n"
                fi
                ;;
        esac
    done <<< "$evidence_blocks"
    
    echo "" >> "$output_file"
    echo "## 总结" >> "$output_file"
    echo "" >> "$output_file"
    echo "共提取 ${evidence_count} 个证据，请逐一验证。" >> "$output_file"

    local source_signal_count=0
    source_signal_count=$(count_evidence_source_signals "$doc_file")
    local ai_review_marker="${output_file}.ai_review_needed"
    rm -f "$ai_review_marker"
    
    # 如果证据数为 0，输出警告信息到标准错误输出（方便用户看到）
    if [ "$evidence_count" -eq 0 ]; then
        echo -e "${YELLOW}⚠️ 警告：脚本未提取到任何证据。${NC}" >&2
        echo -e "${YELLOW}将生成 AI 提取标记文件，请使用 AI 能力提取证据。${NC}" >&2
        echo -e "${YELLOW}可能的原因：${NC}" >&2
        echo -e "${YELLOW}1. 文档中未使用证据标记格式${NC}" >&2
        echo -e "${YELLOW}2. 证据格式不符合预期（支持完整格式和简化格式）${NC}" >&2
        echo -e "${YELLOW}3. 文件编码或格式问题${NC}" >&2
        
        # 生成 AI 提取标记文件
        local ai_extract_marker="${output_file}.ai_extract_needed"
        cat > "$ai_extract_marker" << EOF
# AI 证据提取标记文件

此文件表示脚本未能自动提取到证据，需要使用 AI 能力进行提取。

## 文档信息
- 文档路径：$doc_file
- 输出文件：$output_file
- 生成时间：$(date '+%Y-%m-%d %H:%M:%S')

## 下一步操作
请使用 AI 能力读取文档并提取所有证据，然后生成与脚本相同格式的验证 prompt 文件。

## 证据提取要求
1. 扫描整个文档，查找所有提到代码位置、文件路径、行号的地方
2. 提取证据类型、描述、位置、代码片段、说明
3. 生成与脚本相同格式的验证 prompt 文件
EOF
        echo -e "${BLUE}已生成 AI 提取标记文件：$ai_extract_marker${NC}" >&2
        
        # 同时在输出文件中记录
        echo "" >> "$output_file"
        echo "⚠️ **警告**：脚本未提取到任何证据。" >> "$output_file"
        echo "" >> "$output_file"
        echo "已生成 AI 提取标记文件，请使用 AI 能力提取证据。" >> "$output_file"
        echo "" >> "$output_file"
        echo "可能的原因：" >> "$output_file"
        echo "1. 文档中未使用证据标记格式" >> "$output_file"
        echo "2. 证据格式不符合预期（支持完整格式和简化格式）" >> "$output_file"
        echo "3. 文件编码或格式问题" >> "$output_file"
        echo "" >> "$output_file"
        echo "支持的证据格式：" >> "$output_file"
        echo "- 完整格式：\`<!-- [证据-类型] 描述 -->\` + \`**证据位置**：\`工程名.类名.方法名\`\` 或 \`文件路径:行号\`\`" >> "$output_file"
        echo "- 简化格式：\`**证据位置**：\`工程名.类名.方法名\`\` 或 \`文件路径:行号\`\` 或 \`- 证据位置：\`工程名.类名.方法名\`\` 或 \`文件路径:行号\`\`" >> "$output_file"
        echo "- 新格式（推荐）：\`工程名.类名.方法名\`（如：\`zhaopin_web_ganjicommerce.OrderController.buy\`）" >> "$output_file"
        echo "- 旧格式（兼容）：\`文件路径:行号\`（如：\`OrderController.java:184-210\`）" >> "$output_file"
        
        # 返回特殊退出码，表示需要 AI 提取
        return 2
    else
        echo -e "${GREEN}✅ 成功提取 ${evidence_count} 个证据${NC}" >&2
    fi

    if [ "$evidence_count" -le 1 ]; then
        echo -e "${YELLOW}⚠️ 警告：当前仅提取到 ${evidence_count} 个证据，需要 AI 复核输出是否可信。${NC}" >&2
        write_ai_review_marker "$ai_review_marker" "$doc_file" "$output_file" "脚本提取结果过少（证据数 <= 1）" "$evidence_count" "$source_signal_count"
        echo "" >> "$output_file"
        echo "⚠️ **复核提醒**：当前仅提取到 ${evidence_count} 个证据，AI 必须回看源文档确认是否存在漏提或误提。" >> "$output_file"
        echo "- 源文档粗略证据信号数：${source_signal_count}" >> "$output_file"
        echo "- 如发现当前输出与源文档不符，应由 AI 直接重写本文件。" >> "$output_file"
        return 3
    fi

    if has_suspicious_evidence_prompt "$output_file"; then
        echo -e "${YELLOW}⚠️ 警告：输出文件存在疑似异常字段或占位符，需要 AI 复核。${NC}" >&2
        write_ai_review_marker "$ai_review_marker" "$doc_file" "$output_file" "输出文件存在疑似异常字段、空字段或占位符" "$evidence_count" "$source_signal_count"
        echo "" >> "$output_file"
        echo "⚠️ **复核提醒**：当前输出存在疑似异常字段、空字段或占位符，AI 必须核对源文档并修正本文件。" >> "$output_file"
        return 3
    fi
    
    echo -e "${GREEN}已生成 Prompt 文件：$output_file${NC}" >&2
    echo -e "${YELLOW}提示：请在 Cursor 中打开此文件，让 AI 分析证据正确性${NC}" >&2
}

# 生成 JSON 格式
generate_json() {
    local doc_file="$1"
    local output_file="$2"
    
    echo -e "${BLUE}正在提取证据并生成 JSON...${NC}" >&2
    
    local json_array="["
    local first=true
    
    # 提取证据块并转换为 JSON
    extract_evidence_blocks "$doc_file" | while IFS= read -r line; do
        # 这里需要更复杂的解析逻辑
        # 简化版：生成基本结构
        if [[ "$line" == "EVIDENCE_BLOCK_START" ]]; then
            if [[ "$first" == false ]]; then
                json_array="${json_array},"
            fi
            json_array="${json_array}{"
            first=false
        fi
    done
    
    json_array="${json_array}]"
    
    echo "$json_array" > "$output_file"
    echo -e "${GREEN}已生成 JSON 文件：$output_file${NC}" >&2
}

# 处理单个文档
process_doc() {
    local doc_file="$1"
    local doc_name=$(basename "$doc_file" .md)
    local doc_dir=$(dirname "$doc_file")
    local doc_relative_path="${doc_file#$PROJECT_ROOT/}"
    
    echo -e "${GREEN}处理文档：$doc_relative_path${NC}" >&2
    
    # 如果 OUTPUT_DIR 未指定或为空，使用文档所在目录
    local actual_output_dir="${OUTPUT_DIR:-$doc_dir}"
    
    # 确保输出目录存在
    mkdir -p "$actual_output_dir"
    
    local output_file=""
    local extract_exit_code=0
    case "$OUTPUT_FORMAT" in
        "prompt")
            output_file="$actual_output_dir/${doc_name}_evidence_validation.md"
            generate_prompt "$doc_file" "$output_file"
            extract_exit_code=$?
            ;;
        "json")
            output_file="$actual_output_dir/${doc_name}_evidence_validation.json"
            generate_json "$doc_file" "$output_file"
            extract_exit_code=$?
            ;;
        "markdown")
            output_file="$actual_output_dir/${doc_name}_evidence_validation.md"
            generate_prompt "$doc_file" "$output_file"
            extract_exit_code=$?
            ;;
        *)
            echo -e "${RED}错误：不支持的格式 $OUTPUT_FORMAT${NC}" >&2
            exit 1
            ;;
    esac
    
    # 将输出文件路径写入标准输出（用于主函数获取）
    echo "$output_file" >&1
    
    # 返回退出码（用于主函数判断）
    if [ $extract_exit_code -eq 2 ] || [ $extract_exit_code -eq 3 ]; then
        return $extract_exit_code
    fi

    return 0
}

# 主逻辑
main() {
    if [[ "$VALIDATE_ALL" == true ]]; then
        echo -e "${BLUE}分析所有文档...${NC}" >&2
        find "$PROJECT_ROOT/docs/domains" -name "README.md" -type f | while read -r doc; do
            set +e
            process_doc "$doc" >/dev/null
            local exit_code=$?
            set -e
            if [ $exit_code -eq 2 ]; then
                echo -e "${YELLOW}⚠️ 文档需要 AI 提取证据：$doc${NC}" >&2
            elif [ $exit_code -eq 3 ]; then
                echo -e "${YELLOW}⚠️ 文档需要 AI 复核证据输出：$doc${NC}" >&2
            fi
        done
        if [[ -n "$OUTPUT_DIR" ]]; then
            echo -e "${GREEN}所有文档处理完成，输出文件在：$OUTPUT_DIR${NC}" >&2
        else
            echo -e "${GREEN}所有文档处理完成，输出文件在各自文档目录${NC}" >&2
        fi
    else
        local doc_path="$PROJECT_ROOT/$DOC_FILE"
        if [[ ! -f "$doc_path" ]]; then
            # 尝试直接使用 DOC_FILE（可能是绝对路径）
            doc_path="$DOC_FILE"
        fi
        
        # 调用 process_doc 并捕获退出码
        local output_file
        output_file=$(process_doc "$doc_path")
        local exit_code=$?
        
        echo ""
        if [ $exit_code -eq 2 ]; then
            echo -e "${YELLOW}⚠️ 脚本未能提取到证据，已生成 AI 提取标记文件${NC}"
            echo -e "${BLUE}输出文件：$output_file${NC}"
            if [ -f "${output_file}.ai_extract_needed" ]; then
                echo -e "${BLUE}AI 提取标记：${output_file}.ai_extract_needed${NC}"
            fi
            echo ""
            echo -e "${YELLOW}下一步：${NC}"
            echo "请使用 AI 能力读取文档并提取证据，生成验证 prompt 文件。"
            exit 2
        elif [ $exit_code -eq 3 ]; then
            echo -e "${YELLOW}⚠️ 脚本已生成证据验证文件，但结果存在异常信号，需要 AI 复核${NC}"
            echo -e "${BLUE}输出文件：$output_file${NC}"
            if [ -f "${output_file}.ai_review_needed" ]; then
                echo -e "${BLUE}AI 复核标记：${output_file}.ai_review_needed${NC}"
            fi
            echo ""
            echo -e "${YELLOW}下一步：${NC}"
            echo "请使用 AI 回看源文档，确认是否存在漏提、错提或表头污染，并按需重写验证 prompt 文件。"
            exit 3
        else
            echo -e "${GREEN}✅ 处理完成！${NC}"
            echo -e "${BLUE}输出文件：$output_file${NC}"
            echo ""
            echo -e "${YELLOW}下一步：${NC}"
            echo "1. 在 Cursor 中打开输出文件"
            echo "2. 告诉 AI：'请分析这个文件中的证据是否正确'"
            echo "3. AI 会逐一验证每个证据的正确性"
            exit 0
        fi
    fi
}

main "$@"
