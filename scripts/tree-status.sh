#!/usr/bin/env bash
# tree-status.sh — Display the .fractalplan/ tree with status indicators
# Usage: bash tree-status.sh [plan-dir]
#   plan-dir: path to the .fractalplan directory (default: .fractalplan)

set -e

PLAN_DIR="${1:-.fractalplan}"

if [ ! -d "$PLAN_DIR" ]; then
    echo "No plan found at $PLAN_DIR"
    exit 1
fi

if [ ! -f "${PLAN_DIR}/index.md" ]; then
    echo "No plan root found at ${PLAN_DIR}/index.md"
    exit 1
fi

# Status indicators
status_icon() {
    case "$1" in
        draft)       echo "○" ;;
        reviewed)    echo "◐" ;;
        approved)    echo "◑" ;;
        decomposed)  echo "◒" ;;
        ready)       echo "●" ;;
        complete)    echo "✓" ;;
        *)           echo "?" ;;
    esac
}

# Extract frontmatter field from a .md file
get_field() {
    local file="$1" field="$2"
    local result
    result=$(sed -n '/^---$/,/^---$/p' "$file" 2>/dev/null | grep "^${field}:" | head -1 | sed "s/^${field}:[[:space:]]*//" | tr -d '"') || true
    echo "$result"
}

# Counters
total=0
count_draft=0
count_reviewed=0
count_approved=0
count_decomposed=0
count_ready=0
count_complete=0
total_effort=""

# Print a node with indentation
print_node() {
    local file="$1" indent="$2"

    local title status type effort
    title=$(get_field "$file" "title")
    status=$(get_field "$file" "status")
    type=$(get_field "$file" "type")
    effort=$(get_field "$file" "estimated-effort")

    [ -z "$title" ] && title="(untitled)"
    [ -z "$status" ] && status="draft"
    [ -z "$type" ] && type="unknown"

    local icon
    icon=$(status_icon "$status")

    local suffix=""
    if [ "$type" = "leaf" ] && [ -n "$effort" ]; then
        suffix=" [$effort]"
    fi

    echo "${indent}${icon} ${title}${suffix}"

    # Update counters
    total=$((total + 1))
    case "$status" in
        draft)       count_draft=$((count_draft + 1)) ;;
        reviewed)    count_reviewed=$((count_reviewed + 1)) ;;
        approved)    count_approved=$((count_approved + 1)) ;;
        decomposed)  count_decomposed=$((count_decomposed + 1)) ;;
        ready)       count_ready=$((count_ready + 1)) ;;
        complete)    count_complete=$((count_complete + 1)) ;;
    esac
}

# Recursively walk the tree
walk_tree() {
    local dir="$1" indent="$2"

    # Print the index.md if it exists (this directory's node)
    if [ -f "${dir}/index.md" ]; then
        print_node "${dir}/index.md" "$indent"
    fi

    # Collect and sort children
    local children=()

    # Leaf .md files (not index.md, and only plan nodes with a type field)
    for f in "${dir}"/*.md; do
        [ -f "$f" ] || continue
        [ "$(basename "$f")" = "index.md" ] && continue
        local ftype
        ftype=$(get_field "$f" "type")
        [ -z "$ftype" ] && continue
        children+=("file:$f")
    done

    # Subdirectories with index.md
    for d in "${dir}"/*/; do
        [ -d "$d" ] || continue
        [ -f "${d}index.md" ] || continue
        children+=("dir:$d")
    done

    # If no children, return early
    if [ ${#children[@]} -eq 0 ]; then
        return
    fi

    # Sort children by name (numeric prefix ensures correct order)
    IFS=$'\n' sorted=($(printf '%s\n' "${children[@]}" | sort -t: -k2)); unset IFS

    local child_indent="${indent}  "

    for child in "${sorted[@]}"; do
        local ctype="${child%%:*}"
        local cpath="${child#*:}"

        if [ "$ctype" = "file" ]; then
            print_node "$cpath" "$child_indent"
        elif [ "$ctype" = "dir" ]; then
            walk_tree "${cpath%/}" "$child_indent"
        fi
    done
}

# Header
echo ""
echo "Fractalplan Tree"
echo "================"
echo ""

# Walk the tree starting from the plan directory
walk_tree "$PLAN_DIR" ""

# Summary
echo ""
echo "────────────────────────"
echo "Total nodes: ${total}"
echo "  ○ Draft:       ${count_draft}"
echo "  ◐ Reviewed:    ${count_reviewed}"
echo "  ◑ Approved:    ${count_approved}"
echo "  ◒ Decomposed:  ${count_decomposed}"
echo "  ● Ready:       ${count_ready}"
echo "  ✓ Complete:    ${count_complete}"
echo ""
echo "Legend: ○=draft ◐=reviewed ◑=approved ◒=decomposed ●=ready ✓=complete"
