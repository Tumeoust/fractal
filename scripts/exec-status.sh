#!/usr/bin/env bash
# exec-status.sh — Display the .fractalplan/ tree with execution progress
# Usage: bash exec-status.sh [plan-dir]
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

# Status indicators — execution-focused view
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

# Color codes for terminal output
color_for_status() {
    case "$1" in
        complete)    echo "\033[32m" ;;   # green
        ready)       echo "\033[33m" ;;   # yellow — next to execute
        draft|reviewed|approved) echo "\033[90m" ;;  # dim — not yet ready
        decomposed)  echo "\033[90m" ;;   # dim — branch node
        *)           echo "\033[31m" ;;   # red — unknown
    esac
}

RESET="\033[0m"

# Extract frontmatter field from a .md file
get_field() {
    local file="$1" field="$2"
    local result
    result=$(sed -n '/^---$/,/^---$/p' "$file" 2>/dev/null | grep "^${field}:" | head -1 | sed "s/^${field}:[[:space:]]*//" | tr -d '"') || true
    echo "$result"
}

# Counters
total=0
total_leaves=0
count_ready=0
count_complete=0
count_other=0
total_effort_minutes=0

# Parse effort string to minutes
effort_to_minutes() {
    local effort="$1"
    if [[ "$effort" =~ ^([0-9]+)h$ ]]; then
        echo $(( ${BASH_REMATCH[1]} * 60 ))
    elif [[ "$effort" =~ ^([0-9]+)m$ ]]; then
        echo "${BASH_REMATCH[1]}"
    elif [[ "$effort" =~ ^([0-9]+(\.[0-9]+)?)h$ ]]; then
        # Handle decimal hours like 1.5h
        echo "$effort" | sed 's/h//' | awk '{printf "%d", $1 * 60}'
    else
        echo "0"
    fi
}

# Print a node with indentation and color
print_node() {
    local file="$1" indent="$2"

    local title status type effort parallel_safe depends_on
    title=$(get_field "$file" "title")
    status=$(get_field "$file" "status")
    type=$(get_field "$file" "type")
    effort=$(get_field "$file" "estimated-effort")
    parallel_safe=$(get_field "$file" "parallel-safe")

    [ -z "$title" ] && title="(untitled)"
    [ -z "$status" ] && status="draft"
    [ -z "$type" ] && type="unknown"

    local icon color
    icon=$(status_icon "$status")
    color=$(color_for_status "$status")

    local suffix=""
    if [ "$type" = "leaf" ]; then
        total_leaves=$((total_leaves + 1))

        if [ -n "$effort" ]; then
            local mins
            mins=$(effort_to_minutes "$effort")
            total_effort_minutes=$((total_effort_minutes + mins))
            suffix=" [$effort"
            if [ "$parallel_safe" = "true" ]; then
                suffix="${suffix}, parallel"
            else
                suffix="${suffix}, sequential"
            fi
            suffix="${suffix}]"
        fi

        case "$status" in
            ready)    count_ready=$((count_ready + 1)) ;;
            complete) count_complete=$((count_complete + 1)) ;;
            *)        count_other=$((count_other + 1)) ;;
        esac
    fi

    printf "${indent}${color}${icon} ${title}${suffix}${RESET}\n"

    # Update total counter
    total=$((total + 1))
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
echo "Fractalexec — Execution Progress"
echo "================================="
echo ""

# Walk the tree
walk_tree "$PLAN_DIR" ""

# Calculate progress
if [ "$total_leaves" -gt 0 ]; then
    pct=$((count_complete * 100 / total_leaves))
else
    pct=0
fi

# Format total effort
if [ "$total_effort_minutes" -gt 0 ]; then
    total_hours=$((total_effort_minutes / 60))
    remaining_mins=$((total_effort_minutes % 60))
    if [ "$remaining_mins" -gt 0 ]; then
        effort_display="${total_hours}h ${remaining_mins}m"
    else
        effort_display="${total_hours}h"
    fi
else
    effort_display="unknown"
fi

# Progress bar
bar_width=30
filled=$((pct * bar_width / 100))
empty=$((bar_width - filled))
bar=$(printf "%${filled}s" | tr ' ' '█')
bar="${bar}$(printf "%${empty}s" | tr ' ' '░')"

# Summary
echo ""
echo "────────────────────────────────────"
printf "Progress: ${bar} ${pct}%%\n"
echo ""
echo "  Total nodes:     ${total}"
echo "  Leaf tasks:      ${total_leaves}"
echo "    ✓ Complete:    ${count_complete}"
echo "    ● Ready:       ${count_ready}"
echo "    ○ Not ready:   ${count_other}"
echo "  Estimated effort: ${effort_display}"
echo ""
echo "Legend: ○=not ready  ●=ready  ✓=complete  [parallel]=can run concurrently"
