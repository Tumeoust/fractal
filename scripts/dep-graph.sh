#!/usr/bin/env bash
# dep-graph.sh — Resolve dependencies and compute execution waves
# Usage: bash dep-graph.sh [plan-dir]
#   plan-dir: path to the .fractalplan directory (default: .fractalplan)
#
# Output: Execution waves in order, with task paths and metadata
# Exit codes:
#   0 — success
#   1 — no plan found
#   2 — no ready tasks
#   3 — dependency cycle detected
#   4 — unresolvable dependency (target not found, not a leaf, or not ready/complete)

set -e

PLAN_DIR="${1:-.fractalplan}"

if [ ! -d "$PLAN_DIR" ]; then
    echo "ERROR: No plan found at $PLAN_DIR" >&2
    exit 1
fi

if [ ! -f "${PLAN_DIR}/index.md" ]; then
    echo "ERROR: No plan root found at ${PLAN_DIR}/index.md" >&2
    exit 1
fi

# Extract frontmatter field from a .md file
get_field() {
    local file="$1" field="$2"
    sed -n '/^---$/,/^---$/p' "$file" 2>/dev/null | grep "^${field}:" | head -1 | sed "s/^${field}:[[:space:]]*//" | tr -d '"'
}

# Extract depends-on as a list.
# Supports both inline YAML arrays (`depends-on: [a, b]`) and block lists:
#   depends-on:
#     - a
#     - b
get_depends_on() {
    local file="$1"
    awk '
        function trim(s) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
            gsub(/^"|"$/, "", s)
            return s
        }
        /^---$/ {
            fm++
            if (fm == 2) exit
            next
        }
        fm == 1 {
            if ($0 ~ /^depends-on:[[:space:]]*/) {
                raw = $0
                sub(/^depends-on:[[:space:]]*/, "", raw)
                if (raw ~ /^\[/) {
                    gsub(/[\[\]"]/, "", raw)
                    n = split(raw, items, ",")
                    for (i = 1; i <= n; i++) {
                        item = trim(items[i])
                        if (item != "") print item
                    }
                    in_depends = 0
                } else {
                    in_depends = 1
                }
                next
            }
            if (in_depends && $0 ~ /^[[:space:]]*-[[:space:]]*/) {
                item = $0
                sub(/^[[:space:]]*-[[:space:]]*/, "", item)
                item = trim(item)
                if (item != "") print item
                next
            }
            if (in_depends && $0 !~ /^[[:space:]]/) {
                in_depends = 0
            }
        }
    ' "$file"
}

# Portable realpath: tries GNU realpath, then python3, then perl as fallback.
# GNU realpath -m handles non-existent path components; the fallbacks emulate this.
portable_realpath() {
    local target="$1" relative_to="$2"
    if [ -n "$relative_to" ]; then
        realpath -m --relative-to="$relative_to" "$target" 2>/dev/null && return 0
        python3 -c "import os,sys; print(os.path.relpath(os.path.normpath(os.path.join(os.getcwd(), sys.argv[1])), sys.argv[2]))" "$target" "$relative_to" 2>/dev/null && return 0
        perl -e 'use File::Spec; use Cwd qw(abs_path); print File::Spec->abs2rel(File::Spec->canonpath(File::Spec->rel2abs($ARGV[0])), $ARGV[1]), "\n"' "$target" "$relative_to" 2>/dev/null && return 0
    else
        realpath -m "$target" 2>/dev/null && return 0
        python3 -c "import os,sys; print(os.path.normpath(os.path.join(os.getcwd(), sys.argv[1])))" "$target" 2>/dev/null && return 0
        perl -e 'use File::Spec; print File::Spec->canonpath(File::Spec->rel2abs($ARGV[0])), "\n"' "$target" 2>/dev/null && return 0
    fi
    return 1
}

# Resolve a relative dependency path from a node's location to an absolute plan path
resolve_dep_path() {
    local from_file="$1" dep_rel="$2"
    local from_dir
    from_dir=$(dirname "$from_file")

    # Resolve relative path
    local resolved
    resolved=$(cd "$from_dir" && portable_realpath "$dep_rel") || resolved="${from_dir}/${dep_rel}"
    # Normalize to relative path matching how collect_leaves stores keys
    resolved=$(portable_realpath "$resolved" "$PWD") || true

    # Try as .md file first
    if [ -f "${resolved}.md" ]; then
        echo "${resolved}.md"
    elif [ -f "${resolved}" ]; then
        echo "${resolved}"
    elif [ -f "${resolved}/index.md" ]; then
        echo "${resolved}/index.md"
    else
        echo "NOTFOUND:${dep_rel}"
    fi
}

# Collect all leaf nodes with status ready
declare -A TASKS        # path -> title
declare -A TASK_STATUS  # path -> status
declare -A TASK_EFFORT  # path -> effort
declare -A TASK_PARALLEL # path -> true/false
declare -A TASK_DEPS    # path -> space-separated resolved dep paths
declare -a READY_TASKS  # ordered list of ready task paths
declare -a ALL_LEAVES   # all leaf paths regardless of status

collect_leaves() {
    local dir="$1"

    # Check leaf .md files
    for f in "${dir}"/*.md; do
        [ -f "$f" ] || continue
        [ "$(basename "$f")" = "index.md" ] && continue

        local type status title effort parallel
        type=$(get_field "$f" "type")
        status=$(get_field "$f" "status")

        if [ "$type" = "leaf" ]; then
            title=$(get_field "$f" "title")
            effort=$(get_field "$f" "estimated-effort")
            parallel=$(get_field "$f" "parallel-safe")

            ALL_LEAVES+=("$f")
            TASK_STATUS["$f"]="$status"
            TASKS["$f"]="${title:-$(basename "$f" .md)}"
            TASK_EFFORT["$f"]="${effort:-unknown}"
            TASK_PARALLEL["$f"]="${parallel:-false}"

            if [ "$status" = "ready" ]; then
                READY_TASKS+=("$f")

                # Resolve dependencies
                local deps=""
                while IFS= read -r dep_rel; do
                    [ -z "$dep_rel" ] && continue
                    local resolved
                    resolved=$(resolve_dep_path "$f" "$dep_rel")
                    deps="${deps} ${resolved}"
                done < <(get_depends_on "$f")
                TASK_DEPS["$f"]="$(echo "$deps" | xargs)"
            fi
        fi
    done

    # Recurse into subdirectories
    for d in "${dir}"/*/; do
        [ -d "$d" ] || continue
        collect_leaves "${d%/}"
    done
}

collect_leaves "$PLAN_DIR"

if [ ${#READY_TASKS[@]} -eq 0 ]; then
    echo "No tasks with status 'ready' found." >&2
    echo ""
    echo "Leaf task summary:"
    for leaf in "${ALL_LEAVES[@]}"; do
        echo "  ${TASK_STATUS[$leaf]}: ${TASKS[$leaf]}"
    done
    exit 2
fi

# Check for unresolvable dependencies
has_errors=false
for task in "${READY_TASKS[@]}"; do
    for dep in ${TASK_DEPS[$task]}; do
        if [[ "$dep" == NOTFOUND:* ]]; then
            echo "ERROR: Task '${TASKS[$task]}' depends on '${dep#NOTFOUND:}' which was not found" >&2
            has_errors=true
        elif [ -n "$dep" ]; then
            local_status="${TASK_STATUS[$dep]}"
            local_type=""
            if [ -z "$local_status" ]; then
                # Check if it exists at all
                if [ -f "$dep" ]; then
                    local_status=$(get_field "$dep" "status")
                    local_type=$(get_field "$dep" "type")
                fi
            else
                local_type=$(get_field "$dep" "type")
            fi
            if [ -n "$local_type" ] && [ "$local_type" != "leaf" ]; then
                echo "ERROR: Task '${TASKS[$task]}' depends on '$(basename "$dep" .md)' which is type '${local_type}' (dependencies must target leaf tasks)" >&2
                has_errors=true
            fi
            if [ -n "$local_status" ] && [ "$local_status" != "ready" ] && [ "$local_status" != "complete" ]; then
                echo "ERROR: Task '${TASKS[$task]}' depends on '$(basename "$dep" .md)' which has status '${local_status}' (not ready/complete)" >&2
                has_errors=true
            fi
        fi
    done
done

if [ "$has_errors" = true ]; then
    exit 4
fi

# Topological sort — compute waves
declare -A TASK_WAVE  # path -> wave number
wave_num=0
remaining=("${READY_TASKS[@]}")
max_iterations=${#READY_TASKS[@]}
iteration=0

while [ ${#remaining[@]} -gt 0 ]; do
    iteration=$((iteration + 1))
    if [ "$iteration" -gt "$max_iterations" ]; then
        echo "ERROR: Dependency cycle detected — cannot compute execution waves" >&2
        echo "Remaining tasks:" >&2
        for task in "${remaining[@]}"; do
            echo "  ${TASKS[$task]} depends on: ${TASK_DEPS[$task]}" >&2
        done
        exit 3
    fi

    wave_tasks=()
    next_remaining=()

    for task in "${remaining[@]}"; do
        all_deps_satisfied=true
        for dep in ${TASK_DEPS[$task]}; do
            [ -z "$dep" ] && continue
            [[ "$dep" == NOTFOUND:* ]] && continue

            dep_status="${TASK_STATUS[$dep]}"
            if [ "$dep_status" = "complete" ]; then
                continue  # Already done
            fi

            # Check if dep is in a prior wave
            if [ -n "${TASK_WAVE[$dep]+x}" ]; then
                continue  # Scheduled in a prior wave
            fi

            # Dep not yet satisfied
            all_deps_satisfied=false
            break
        done

        if [ "$all_deps_satisfied" = true ]; then
            wave_tasks+=("$task")
        else
            next_remaining+=("$task")
        fi
    done

    if [ ${#wave_tasks[@]} -eq 0 ]; then
        echo "ERROR: Dependency cycle or unresolvable deps — no tasks can be scheduled" >&2
        echo "Stuck tasks:" >&2
        for task in "${remaining[@]}"; do
            echo "  ${TASKS[$task]} depends on: ${TASK_DEPS[$task]}" >&2
        done
        exit 3
    fi

    for task in "${wave_tasks[@]}"; do
        TASK_WAVE["$task"]="$wave_num"
    done

    wave_num=$((wave_num + 1))
    remaining=("${next_remaining[@]}")
done

# Output execution plan
total_waves=$wave_num
echo ""
echo "Execution Plan"
echo "=============="
echo ""
echo "Ready tasks: ${#READY_TASKS[@]}"
echo "Complete tasks: $(printf '%s\n' "${ALL_LEAVES[@]}" | while read -r l; do [ "${TASK_STATUS[$l]}" = "complete" ] && echo 1; done | wc -l | tr -d ' ')"
echo "Execution waves: ${total_waves}"
echo ""

for ((w=0; w<total_waves; w++)); do
    echo "--- Wave $((w+1)) ---"
    parallel_count=0
    sequential_count=0

    for task in "${READY_TASKS[@]}"; do
        if [ "${TASK_WAVE[$task]}" = "$w" ]; then
            local_parallel="${TASK_PARALLEL[$task]}"
            if [ "$local_parallel" = "true" ]; then
                marker="parallel"
                parallel_count=$((parallel_count + 1))
            else
                marker="sequential"
                sequential_count=$((sequential_count + 1))
            fi
            # Show path relative to plan dir
            rel_path="${task#${PLAN_DIR}/}"
            echo "  ${TASKS[$task]} (${TASK_EFFORT[$task]}, ${marker})"
            echo "    path: ${rel_path}"
            if [ -n "${TASK_DEPS[$task]}" ]; then
                echo "    deps: ${TASK_DEPS[$task]}"
            fi
        fi
    done
    echo "  [${parallel_count} parallel, ${sequential_count} sequential]"
    echo ""
done
