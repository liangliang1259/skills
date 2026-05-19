#!/bin/bash

# [AI-2026-03-06] 剥离主文档中的主张章节，保留验证报告中的主张信息

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

usage() {
    cat << EOF
用法: $0 [选项]

选项:
    --doc FILE        需要清理的 Markdown 文档
    --output FILE     输出文件路径
    --backup FILE     清理前备份原文档
    --in-place        直接覆盖原文档
    -h, --help        显示帮助信息

示例:
    $0 --doc "docs/domains/demo/README.md" --backup "docs/domains/demo/README_before_claim_cleanup.md" --in-place
    $0 --doc "README.md" --output "README.cleaned.md"
EOF
    exit 1
}

DOC_FILE=""
OUTPUT_FILE=""
BACKUP_FILE=""
IN_PLACE=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --doc)
            DOC_FILE="$2"
            shift 2
            ;;
        --output)
            OUTPUT_FILE="$2"
            shift 2
            ;;
        --backup)
            BACKUP_FILE="$2"
            shift 2
            ;;
        --in-place)
            IN_PLACE=true
            shift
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

if [[ -z "$DOC_FILE" ]]; then
    echo -e "${RED}错误：必须指定 --doc${NC}"
    usage
fi

if [[ ! -f "$DOC_FILE" ]]; then
    echo -e "${RED}错误：文档不存在：$DOC_FILE${NC}"
    exit 1
fi

if [[ "$IN_PLACE" == false && -z "$OUTPUT_FILE" ]]; then
    echo -e "${RED}错误：必须指定 --output 或 --in-place${NC}"
    usage
fi

if [[ -n "$BACKUP_FILE" && "$BACKUP_FILE" == "$DOC_FILE" ]]; then
    echo -e "${RED}错误：--backup 不能与 --doc 指向同一文件${NC}"
    exit 1
fi

if [[ -n "$BACKUP_FILE" ]]; then
    mkdir -p "$(dirname "$BACKUP_FILE")"
    cp "$DOC_FILE" "$BACKUP_FILE"
fi

TARGET_FILE="$OUTPUT_FILE"
TMP_FILE=""

if [[ "$IN_PLACE" == true ]]; then
    TMP_FILE=$(mktemp)
    TARGET_FILE="$TMP_FILE"
else
    mkdir -p "$(dirname "$OUTPUT_FILE")"
fi

awk '
function heading_level(text,    level) {
    if (text !~ /^#{2,6} /) {
        return 0
    }
    match(text, /^#+/)
    level = RLENGTH
    return level
}

BEGIN {
    skip_claim = 0
    claim_heading_level = 0
    last_blank = 0
}
{
    line = $0
    current_heading_level = heading_level(line)

    if (skip_claim == 1) {
        if (current_heading_level > 0 && current_heading_level <= claim_heading_level) {
            skip_claim = 0
            claim_heading_level = 0
        } else {
            next
        }
    }

    if (line ~ /^<!-- .*可证伪主张组.* -->$/) {
        next
    }

    if (current_heading_level > 0 && line ~ /可证伪主张组/) {
        skip_claim = 1
        claim_heading_level = current_heading_level
        next
    }

    if (line ~ /^[[:space:]]*$/) {
        if (last_blank == 0) {
            print ""
            last_blank = 1
        }
        next
    }

    print line
    last_blank = 0
}
' "$DOC_FILE" > "$TARGET_FILE"

if [[ "$IN_PLACE" == true ]]; then
    mv "$TMP_FILE" "$DOC_FILE"
    echo -e "${GREEN}已清理主张章节：$DOC_FILE${NC}"
    if [[ -n "$BACKUP_FILE" ]]; then
        echo -e "${GREEN}已备份原文档：$BACKUP_FILE${NC}"
    fi
else
    echo -e "${GREEN}已生成清理后的文档：$OUTPUT_FILE${NC}"
    if [[ -n "$BACKUP_FILE" ]]; then
        echo -e "${GREEN}已备份原文档：$BACKUP_FILE${NC}"
    fi
fi
