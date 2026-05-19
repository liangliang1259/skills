#!/bin/bash

# [AI-2026-03-05] 主张正确性验证脚本（AI 辅助）
# 用途：提取 SDD 文档中的可证伪主张，生成结构化 prompt，供 AI 分析主张是否成立

set -e

# 确保输出为 UTF-8，避免生成的中文验证文件乱码（README_claim_validation.md）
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
    # 生成主张验证 prompt（输出文件在文档同一目录）
    $0 --doc "docs/domains/newthreecate/README.md" --root "$(pwd)" --format prompt

    # 指定输出目录
    $0 --doc "docs/domains/newthreecate/README.md" --root "$(pwd)" --output "custom/output/dir"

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

trim_text() {
    local text="$1"
    echo "$text" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

strip_backticks() {
    local text
    text=$(trim_text "$1")
    text=$(echo "$text" | sed 's/^`//;s/`$//')
    echo "$text"
}

# 规范化证据位置字符串，支持「工程名.类名.方法名」和「路径:行号」
normalize_location() {
    local raw="$1"
    [ -z "$raw" ] && return
    raw=$(strip_backticks "$raw")
    raw=$(echo "$raw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')

    if echo "$raw" | grep -qE '^[a-zA-Z0-9_][a-zA-Z0-9_/\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*\.[a-zA-Z0-9_][a-zA-Z0-9_\.-]*$'; then
        echo "$raw"
        return
    fi

    if echo "$raw" | grep -qE '\.(java|kt):[0-9]'; then
        echo "$raw" | grep -oE '[a-zA-Z0-9_/\.-]+\.(java|kt):[0-9]+[-0-9,]*' | head -1
        return
    fi

    echo "$raw" | sed 's/[；;、].*//;s/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_table_separator() {
    local line
    line=$(echo "$1" | tr -d '[:space:]')
    echo "$line" | grep -qE '^\|?[-:|]+\|?$'
}

heading_level() {
    local line="$1"
    if [[ "$line" =~ ^(#{2,6})[[:space:]]+ ]]; then
        echo "${#BASH_REMATCH[1]}"
    else
        echo ""
    fi
}

match_claim_group_heading() {
    local line="$1"
    [[ "$line" =~ ^#{3,6}[[:space:]]+.*可证伪主张组 ]]
}

header_matches_any() {
    local header="$1"
    shift
    local pattern
    for pattern in "$@"; do
        if [[ "$header" =~ $pattern ]]; then
            return 0
        fi
    done
    return 1
}

# 粗略统计源文档中的主张信号，用于识别“脚本没报错但结果明显偏少”的场景
count_claim_source_signals() {
    local doc_file="$1"
    local row_count=0
    local heading_count=0

    row_count=$(grep -cE '^\|[[:space:]]*(ENTRY|FLOW)-' "$doc_file" 2>/dev/null || true)
    if [ -n "$row_count" ] && [ "$row_count" -gt 0 ]; then
        echo "$row_count"
        return
    fi

    heading_count=$(grep -cE '^#{3,6}[[:space:]]+.*可证伪主张组' "$doc_file" 2>/dev/null || true)
    if [ -n "$heading_count" ]; then
        echo "$heading_count"
    else
        echo "0"
    fi
}

has_suspicious_claim_prompt() {
    local output_file="$1"

    if grep -q '？？' "$output_file" 2>/dev/null; then
        return 0
    fi
    if grep -qE '^\*\*主张ID\*\*：[[:space:]]*$' "$output_file" 2>/dev/null; then
        return 0
    fi
    if grep -qE '^\*\*触发边界\*\*：[[:space:]]*$' "$output_file" 2>/dev/null; then
        return 0
    fi
    if grep -qE '^\*\*证据位置\*\*：`?(证据位置|证据|代码证据)`?$' "$output_file" 2>/dev/null; then
        return 0
    fi

    return 1
}

write_ai_review_marker() {
    local marker_file="$1"
    local doc_file="$2"
    local output_file="$3"
    local review_reason="$4"
    local claim_count="$5"
    local source_signal_count="$6"

    cat > "$marker_file" << EOF
# AI 主张复核标记文件

此文件表示脚本虽然生成了主张验证 prompt，但提取结果存在异常信号，需要 AI 介入复核并按需重建输出文件。

## 文档信息
- 文档路径：$doc_file
- 输出文件：$output_file
- 生成时间：$(date '+%Y-%m-%d %H:%M:%S')

## 异常原因
- $review_reason
- 当前提取主张数：$claim_count
- 源文档粗略主张信号数：$source_signal_count

## AI 复核要求
1. 快速扫描第二章、第三章中的“可证伪主张组”和主张表格
2. 判断当前 \`$output_file\` 是否存在漏提、错提、空字段、表头污染或占位符
3. 如当前输出不可信，直接由 AI 重写 \`$output_file\`
4. 复核完成后删除本标记文件，避免后续阶段重复误判
EOF
}

map_claim_table_header() {
    local line="$1"
    local row
    row=$(echo "$line" | sed 's/^[[:space:]]*|//;s/|[[:space:]]*$//')

    local -a cols
    IFS='|' read -r -a cols <<< "$row"

    local id_idx=-1
    local trigger_idx=-1
    local mechanism_idx=-1
    local tradeoff_idx=-1
    local failure_idx=-1
    local evidence_idx=-1
    local counterexample_idx=-1
    local score_idx=-1
    local status_idx=-1

    local i header
    for i in "${!cols[@]}"; do
        header=$(trim_text "${cols[$i]}")
        [ -z "$header" ] && continue

        if [ $id_idx -lt 0 ] && header_matches_any "$header" '^主张ID$' '^主张编号$' '^ClaimID$' '^ID$'; then
            id_idx=$i
            continue
        fi
        if [ $trigger_idx -lt 0 ] && header_matches_any "$header" '触发边界' '适用边界' '适用范围' '触发条件' '^边界$'; then
            trigger_idx=$i
            continue
        fi
        if [ $mechanism_idx -lt 0 ] && header_matches_any "$header" '机制选择' '设计选择' '实施机制' '机制/设计选择'; then
            mechanism_idx=$i
            continue
        fi
        if [ $tradeoff_idx -lt 0 ] && header_matches_any "$header" '放弃项' '放弃方案' '备选方案' '未采用方案'; then
            tradeoff_idx=$i
            continue
        fi
        if [ $failure_idx -lt 0 ] && header_matches_any "$header" '失败判据' '失效判据' '不成立判据' '反证条件'; then
            failure_idx=$i
            continue
        fi
        if [ $evidence_idx -lt 0 ] && header_matches_any "$header" '^证据位置$' '^证据$' '代码证据' '关键证据'; then
            evidence_idx=$i
            continue
        fi
        if [ $counterexample_idx -lt 0 ] && header_matches_any "$header" '反证搜索结果' '反证结果' '反证搜索' '反例搜索结果'; then
            counterexample_idx=$i
            continue
        fi
        if [ $score_idx -lt 0 ] && header_matches_any "$header" '^评分$' '主张评分' '质量评分'; then
            score_idx=$i
            continue
        fi
        if [ $status_idx -lt 0 ] && header_matches_any "$header" '^状态$' '当前状态' '建议状态'; then
            status_idx=$i
            continue
        fi
    done

    if [ $id_idx -lt 0 ] || [ $trigger_idx -lt 0 ] || [ $mechanism_idx -lt 0 ] || [ $failure_idx -lt 0 ] || [ $evidence_idx -lt 0 ] || [ $score_idx -lt 0 ] || [ $status_idx -lt 0 ]; then
        return 1
    fi

    echo "${id_idx}|${trigger_idx}|${mechanism_idx}|${tradeoff_idx}|${failure_idx}|${evidence_idx}|${counterexample_idx}|${score_idx}|${status_idx}"
}

# 提取主张块：仅提取「可证伪主张组」下的表格行
extract_claim_blocks() {
    local doc_file="$1"
    local current_group=""
    local in_claim_group=false
    local in_claim_table=false
    local claim_group_level=""
    local header_mapping=""
    local -a header_indexes

    while IFS= read -r line || [ -n "$line" ]; do
        # 识别主张组标题
        if match_claim_group_heading "$line"; then
            current_group=$(echo "$line" | sed -E 's/^#{3,6}[[:space:]]*//')
            in_claim_group=true
            in_claim_table=false
            claim_group_level=$(heading_level "$line")
            header_mapping=""
            continue
        fi

        # 遇到同级或更高级标题，结束当前主张组
        if [ "$in_claim_group" = true ]; then
            local current_heading_level
            current_heading_level=$(heading_level "$line")
            if [ -n "$current_heading_level" ] && [ -n "$claim_group_level" ] && [ "$current_heading_level" -le "$claim_group_level" ]; then
                in_claim_group=false
                in_claim_table=false
                header_mapping=""
            fi
        fi

        if [ "$in_claim_group" = false ]; then
            continue
        fi

        # 识别主张表头
        if echo "$line" | grep -qE '^\|'; then
            header_mapping=$(map_claim_table_header "$line" || true)
            if [ -n "$header_mapping" ]; then
                in_claim_table=true
                IFS='|' read -r -a header_indexes <<< "$header_mapping"
                continue
            fi
        fi

        if [ "$in_claim_table" = false ]; then
            continue
        fi

        # 跳过分隔线
        if is_table_separator "$line"; then
            continue
        fi

        # 非表格行视为表格结束
        if ! echo "$line" | grep -qE '^\|'; then
            in_claim_table=false
            continue
        fi

        local row
        row=$(echo "$line" | sed 's/^[[:space:]]*|//;s/|[[:space:]]*$//')

        local -a cells
        IFS='|' read -r -a cells <<< "$row"

        get_cell() {
            local idx="$1"
            if [ -z "$idx" ] || [ "$idx" -lt 0 ] || [ "$idx" -ge "${#cells[@]}" ]; then
                echo ""
            else
                trim_text "${cells[$idx]}"
            fi
        }

        local claim_id trigger mechanism tradeoff failure evidence counterexample score status
        claim_id=$(get_cell "${header_indexes[0]}")
        trigger=$(get_cell "${header_indexes[1]}")
        mechanism=$(get_cell "${header_indexes[2]}")
        tradeoff=$(get_cell "${header_indexes[3]}")
        failure=$(get_cell "${header_indexes[4]}")
        evidence=$(normalize_location "$(get_cell "${header_indexes[5]}")")
        counterexample=$(get_cell "${header_indexes[6]}")
        score=$(get_cell "${header_indexes[7]}")
        status=$(get_cell "${header_indexes[8]}")

        # 跳过空行、表头重复行、无效主张ID
        if [ -z "$claim_id" ] || header_matches_any "$claim_id" '^主张ID$' '^主张编号$' '^ClaimID$' '^ID$'; then
            continue
        fi
        if echo "$claim_id" | grep -qE '^[-:]+$'; then
            continue
        fi

        echo "CLAIM_BLOCK_START"
        echo "GROUP:$current_group"
        echo "ID:$claim_id"
        echo "TRIGGER:$trigger"
        echo "MECHANISM:$mechanism"
        echo "TRADEOFF:$tradeoff"
        echo "FAILURE:$failure"
        echo "EVIDENCE:$evidence"
        echo "COUNTEREXAMPLE:$counterexample"
        echo "SCORE:$score"
        echo "STATUS:$status"
        echo "CLAIM_BLOCK_END"
    done < "$doc_file"
}

# 生成 Prompt 格式
generate_prompt() {
    local doc_file="$1"
    local output_file="$2"

    echo -e "${BLUE}正在提取主张并生成验证 Prompt...${NC}" >&2

    if [ ! -f "$doc_file" ]; then
        echo -e "${RED}错误：文档文件不存在：$doc_file${NC}" >&2
        return 1
    fi

    if [ ! -r "$doc_file" ]; then
        echo -e "${RED}错误：文档文件不可读：$doc_file${NC}" >&2
        return 1
    fi

    cat > "$output_file" << 'PROMPT_HEADER'
# 可证伪主张正确性验证任务

## 任务说明

请基于以下主张信息与代码证据，判断每条主张是否成立，并识别可反证点。

## 验证标准

1. **触发边界真实性**：主张中的触发边界是否在代码中真实存在
2. **机制一致性**：机制选择是否与代码实现一致
3. **失败判据可观测性**：失败判据是否可在日志/状态/分支中观察到
4. **反证充分性**：是否真正做过反证搜索，是否遗漏关键反例
5. **评分与状态一致性**：评分与状态是否匹配（`评分>=8` 才能标记为已验证）

## 验证结果格式

对每条主张，请提供：
- ✅ **成立** / ⚠️ **部分成立** / ❌ **不成立**
- **理由**：说明判断依据
- **反证点**：指出潜在反例或冲突代码
- **修正建议**：建议如何改写主张或补充证据
- **建议状态**：`已验证/待确认/已否决`

---

## 主张列表

PROMPT_HEADER

    local claim_count=0
    local current_group=""
    local claim_id=""
    local trigger=""
    local mechanism=""
    local tradeoff=""
    local failure=""
    local evidence=""
    local counterexample=""
    local score=""
    local status=""

    while IFS= read -r line; do
        case "$line" in
            "CLAIM_BLOCK_START")
                current_group=""
                claim_id=""
                trigger=""
                mechanism=""
                tradeoff=""
                failure=""
                evidence=""
                counterexample=""
                score=""
                status=""
                ;;
            "CLAIM_BLOCK_END")
                claim_count=$((claim_count + 1))
                {
                    echo ""
                    echo "### 主张 ${claim_count}"
                    echo ""
                    echo "**主张组**：${current_group}"
                    echo "**主张ID**：${claim_id}"
                    echo "**触发边界**：${trigger}"
                    echo "**机制选择**：${mechanism}"
                    echo "**放弃项**：${tradeoff}"
                    echo "**失败判据**：${failure}"
                    echo "**证据位置**：\`${evidence}\`"
                    echo "**反证搜索结果**：${counterexample}"
                    echo "**评分**：${score}"
                    echo "**当前状态**：${status}"
                    echo ""
                    echo "**请验证**："
                    echo "1. 该主张是否被代码证据支撑？"
                    echo "2. 失败判据是否具备可观测性（日志、分支、状态变化）？"
                    echo "3. 是否存在反例使该主张失效？"
                    echo "4. 评分与状态是否一致（评分>=8 才能为已验证）？"
                    echo ""
                    echo "**验证结论**：[请填写：✅ 成立 / ⚠️ 部分成立 / ❌ 不成立]"
                    echo "**理由**：[请说明判断依据]"
                    echo "**反证点**：[请给出冲突证据或缺失点]"
                    echo "**修正建议**：[请给出可执行修改建议]"
                    echo "**建议状态**：[已验证/待确认/已否决]"
                    echo ""
                    echo "---"
                } >> "$output_file"
                ;;
            "GROUP:"*)
                current_group="${line#GROUP:}"
                ;;
            "ID:"*)
                claim_id="${line#ID:}"
                ;;
            "TRIGGER:"*)
                trigger="${line#TRIGGER:}"
                ;;
            "MECHANISM:"*)
                mechanism="${line#MECHANISM:}"
                ;;
            "TRADEOFF:"*)
                tradeoff="${line#TRADEOFF:}"
                ;;
            "FAILURE:"*)
                failure="${line#FAILURE:}"
                ;;
            "EVIDENCE:"*)
                evidence="${line#EVIDENCE:}"
                ;;
            "COUNTEREXAMPLE:"*)
                counterexample="${line#COUNTEREXAMPLE:}"
                ;;
            "SCORE:"*)
                score="${line#SCORE:}"
                ;;
            "STATUS:"*)
                status="${line#STATUS:}"
                ;;
        esac
    done < <(extract_claim_blocks "$doc_file")

    echo "" >> "$output_file"
    echo "## 总结" >> "$output_file"
    echo "" >> "$output_file"
    echo "共提取 ${claim_count} 条主张，请逐一验证。" >> "$output_file"

    local source_signal_count=0
    source_signal_count=$(count_claim_source_signals "$doc_file")
    local ai_review_marker="${output_file}.ai_review_needed"
    rm -f "$ai_review_marker"

    if [ "$claim_count" -eq 0 ]; then
        echo -e "${YELLOW}⚠️ 警告：脚本未提取到任何主张。${NC}" >&2
        echo -e "${YELLOW}将生成 AI 提取标记文件，请使用 AI 能力提取主张。${NC}" >&2

        local ai_extract_marker="${output_file}.ai_extract_needed"
        cat > "$ai_extract_marker" << EOF
# AI 主张提取标记文件

此文件表示脚本未能自动提取到可证伪主张，需要使用 AI 能力进行提取。

## 文档信息
- 文档路径：$doc_file
- 输出文件：$output_file
- 生成时间：$(date '+%Y-%m-%d %H:%M:%S')

## 下一步操作
请使用 AI 能力读取文档，提取第二章和第三章中的所有可证伪主张组，并生成与脚本相同格式的主张验证 prompt 文件。

## 主张提取要求
1. 优先扫描标题含“可证伪主张组”的章节
2. 提取每条主张的：主张ID、触发边界、机制选择、放弃项、失败判据、证据位置、反证搜索结果、评分、状态
3. 生成结构化 prompt，供 AI 执行主张正确性验证
EOF
        echo -e "${BLUE}已生成 AI 提取标记文件：$ai_extract_marker${NC}" >&2

        echo "" >> "$output_file"
        echo "⚠️ **警告**：脚本未提取到任何可证伪主张。" >> "$output_file"
        echo "" >> "$output_file"
        echo "已生成 AI 提取标记文件，请使用 AI 能力提取主张。" >> "$output_file"
        echo "" >> "$output_file"
        echo "可能原因：" >> "$output_file"
        echo "1. 文档缺少“可证伪主张组”章节" >> "$output_file"
        echo "2. 主张表格列顺序或格式与模板差异较大" >> "$output_file"
        echo "3. 表格未使用标准 Markdown 管道格式" >> "$output_file"

        return 2
    else
        echo -e "${GREEN}✅ 成功提取 ${claim_count} 条主张${NC}" >&2
    fi

    if [ "$claim_count" -le 1 ]; then
        echo -e "${YELLOW}⚠️ 警告：当前仅提取到 ${claim_count} 条主张，需要 AI 复核输出是否可信。${NC}" >&2
        write_ai_review_marker "$ai_review_marker" "$doc_file" "$output_file" "脚本提取结果过少（主张数 <= 1）" "$claim_count" "$source_signal_count"
        echo "" >> "$output_file"
        echo "⚠️ **复核提醒**：当前仅提取到 ${claim_count} 条主张，AI 必须回看源文档确认是否存在漏提或误提。" >> "$output_file"
        echo "- 源文档粗略主张信号数：${source_signal_count}" >> "$output_file"
        echo "- 如发现当前输出与源文档不符，应由 AI 直接重写本文件。" >> "$output_file"
        return 3
    fi

    if has_suspicious_claim_prompt "$output_file"; then
        echo -e "${YELLOW}⚠️ 警告：输出文件存在疑似异常字段或占位符，需要 AI 复核。${NC}" >&2
        write_ai_review_marker "$ai_review_marker" "$doc_file" "$output_file" "输出文件存在疑似异常字段、空字段或占位符" "$claim_count" "$source_signal_count"
        echo "" >> "$output_file"
        echo "⚠️ **复核提醒**：当前输出存在疑似异常字段、空字段或占位符，AI 必须核对源文档并修正本文件。" >> "$output_file"
        return 3
    fi

    echo -e "${GREEN}已生成 Prompt 文件：$output_file${NC}" >&2
    echo -e "${YELLOW}提示：请在 Cursor 中打开此文件，让 AI 分析主张正确性${NC}" >&2
}

# 生成 JSON 格式（占位实现）
generate_json() {
    local output_file="$1"
    echo "[]" > "$output_file"
    echo -e "${GREEN}已生成 JSON 文件：$output_file${NC}" >&2
}

# 处理单个文档
process_doc() {
    local doc_file="$1"
    local doc_name
    doc_name=$(basename "$doc_file" .md)
    local doc_dir
    doc_dir=$(dirname "$doc_file")
    local doc_relative_path="${doc_file#$PROJECT_ROOT/}"

    echo -e "${GREEN}处理文档：$doc_relative_path${NC}" >&2

    # 如果 OUTPUT_DIR 未指定或为空，使用文档所在目录
    local actual_output_dir="${OUTPUT_DIR:-$doc_dir}"
    mkdir -p "$actual_output_dir"

    local output_file=""
    local extract_exit_code=0

    case "$OUTPUT_FORMAT" in
        "prompt"|"markdown")
            output_file="$actual_output_dir/${doc_name}_claim_validation.md"
            set +e
            generate_prompt "$doc_file" "$output_file"
            extract_exit_code=$?
            set -e
            ;;
        "json")
            output_file="$actual_output_dir/${doc_name}_claim_validation.json"
            generate_json "$output_file"
            extract_exit_code=0
            ;;
        *)
            echo -e "${RED}错误：不支持的格式 $OUTPUT_FORMAT${NC}" >&2
            return 1
            ;;
    esac

    # 将输出文件路径写入标准输出（供主函数读取）
    echo "$output_file" >&1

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
                echo -e "${YELLOW}⚠️ 文档需要 AI 提取主张：$doc${NC}" >&2
            elif [ $exit_code -eq 3 ]; then
                echo -e "${YELLOW}⚠️ 文档需要 AI 复核主张输出：$doc${NC}" >&2
            fi
        done
        if [[ -n "$OUTPUT_DIR" ]]; then
            echo -e "${GREEN}所有文档处理完成，输出文件在：$OUTPUT_DIR${NC}" >&2
        else
            echo -e "${GREEN}所有文档处理完成，输出文件在各自文档目录${NC}" >&2
        fi
        exit 0
    fi

    local doc_path="$PROJECT_ROOT/$DOC_FILE"
    if [[ ! -f "$doc_path" ]]; then
        # 可能传入了绝对路径
        doc_path="$DOC_FILE"
    fi

    set +e
    local output_file
    output_file=$(process_doc "$doc_path")
    local exit_code=$?
    set -e

    echo ""
    if [ $exit_code -eq 2 ]; then
        echo -e "${YELLOW}⚠️ 脚本未能提取到主张，已生成 AI 提取标记文件${NC}"
        echo -e "${BLUE}输出文件：$output_file${NC}"
        if [ -f "${output_file}.ai_extract_needed" ]; then
            echo -e "${BLUE}AI 提取标记：${output_file}.ai_extract_needed${NC}"
        fi
        echo ""
        echo -e "${YELLOW}下一步：${NC}"
        echo "请使用 AI 能力读取文档并提取主张，生成验证 prompt 文件。"
        exit 2
    elif [ $exit_code -eq 3 ]; then
        echo -e "${YELLOW}⚠️ 脚本已生成主张验证文件，但结果存在异常信号，需要 AI 复核${NC}"
        echo -e "${BLUE}输出文件：$output_file${NC}"
        if [ -f "${output_file}.ai_review_needed" ]; then
            echo -e "${BLUE}AI 复核标记：${output_file}.ai_review_needed${NC}"
        fi
        echo ""
        echo -e "${YELLOW}下一步：${NC}"
        echo "请使用 AI 回看源文档，确认是否存在漏提、错提、空字段或表头污染，并按需重写验证 prompt 文件。"
        exit 3
    elif [ $exit_code -ne 0 ]; then
        exit $exit_code
    else
        echo -e "${GREEN}✅ 处理完成！${NC}"
        echo -e "${BLUE}输出文件：$output_file${NC}"
        echo ""
        echo -e "${YELLOW}下一步：${NC}"
        echo "1. 在 Cursor 中打开输出文件"
        echo "2. 告诉 AI：'请分析这个文件中的主张是否成立'"
        echo "3. AI 会逐一验证每条主张"
        exit 0
    fi
}

main "$@"
