#!/bin/bash

# [AI-2026-03-06] 扫描主文档中残留的主张痕迹，供阶段四净化后的 AI 复核使用

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

usage() {
    cat << EOF
用法: $0 [选项]

选项:
    --doc FILE        需要扫描的 Markdown 文档
    -h, --help        显示帮助信息

示例:
    $0 --doc "docs/domains/demo/README.md"
EOF
    exit 1
}

DOC_FILE=""
PATTERN='可证伪主张|主张ID|触发边界|机制选择|放弃项|失败判据|反证搜索结果'

while [[ $# -gt 0 ]]; do
    case $1 in
        --doc)
            DOC_FILE="$2"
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

if [[ -z "$DOC_FILE" ]]; then
    echo -e "${RED}错误：必须指定 --doc${NC}"
    usage
fi

if [[ ! -f "$DOC_FILE" ]]; then
    echo -e "${RED}错误：文档不存在：$DOC_FILE${NC}"
    exit 1
fi

if command -v rg >/dev/null 2>&1; then
    MATCHES=$(rg -n "$PATTERN" "$DOC_FILE" || true)
else
    MATCHES=$(grep -nE "$PATTERN" "$DOC_FILE" || true)
fi

if [[ -n "$MATCHES" ]]; then
    echo -e "${YELLOW}检测到疑似主张残留，请进行 AI 复核：${NC}"
    echo "$MATCHES"
    exit 2
fi

echo -e "${GREEN}未检测到主张残留关键词：$DOC_FILE${NC}"
