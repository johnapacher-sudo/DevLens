#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# DevLens Research Runner
# 按顺序从 01-16 执行 Claude Code 进程，传入 research prompt，产物输出到 research-results
# =============================================================================

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROMPTS_DIR="$PROJECT_ROOT/docs/research/research-prompts"
RESULTS_DIR="$PROJECT_ROOT/docs/research/research-results"
LOG_DIR="$PROJECT_ROOT/docs/research/research-logs"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# Defaults
START=1
END=16
SINGLE_TASK=""
DRY_RUN=false
SKIP_DONE=false
VERBOSE=false
CONTINUE=false

# =============================================================================
# Usage
# =============================================================================
usage() {
    cat <<'EOF'
DevLens Research Runner — 按顺序执行 Claude Code 调研任务

Usage:
  ./run-research.sh [options]

Options:
  --continue, -c   从上次进度继续执行（读取 .progress 文件）
  --start N        从第 N 个任务开始（默认: 1）
  --end N          到第 N 个任务结束（默认: 16）
  --task NN        仅执行单个任务（如 --task 01）
  --skip-done      跳过已有结果文件的任务
  --dry-run        仅显示将执行什么，不实际运行
  --verbose        显示详细输出
  -h, --help       显示此帮助信息

Examples:
  ./run-research.sh                          # 执行全部 01-16
  ./run-research.sh -c                       # 从上次进度继续
  ./run-research.sh --continue               # 同上
  ./run-research.sh --start 3 --end 8        # 执行 03 到 08
  ./run-research.sh --task 01                # 仅执行 01
  ./run-research.sh --skip-done              # 跳过已完成的任务
  ./run-research.sh --dry-run                # 预览模式

Output:
  调研结果 → docs/research/research-results/<NN>-<name>-result.md
  运行日志 → docs/research/research-logs/<NN>-<name>.log
  进度追踪 → docs/research/research-results/.progress
EOF
    exit 0
}

# =============================================================================
# Parse Arguments
# =============================================================================
while [[ "$#" -gt 0 ]]; do
    case $1 in
        --start)   START="$2"; shift 2 ;;
        --end)     END="$2"; shift 2 ;;
        --task)    SINGLE_TASK="$2"; shift 2 ;;
        --skip-done) SKIP_DONE=true; shift ;;
        --dry-run) DRY_RUN=true; shift ;;
        --verbose) VERBOSE=true; shift ;;
        -c|--continue) CONTINUE=true; shift ;;
        -h|--help) usage ;;
        *) echo -e "${RED}Unknown parameter: $1${NC}"; exit 1 ;;
    esac
done

# =============================================================================
# Resolve Prompt File
# =============================================================================
resolve_prompt_file() {
    local num="$1"
    local file
    # Try exact prefix match: 01-*.md, 02-*.md, etc.
    file=$(find "$PROMPTS_DIR" -maxdepth 1 -name "${num}-*.md" ! -name "00-*" | sort | head -1)
    if [[ -z "$file" ]]; then
        return 1
    fi
    echo "$file"
}

# =============================================================================
# Get Result File Path
# =============================================================================
get_result_path() {
    local prompt_file="$1"
    local basename
    basename=$(basename "$prompt_file" .md)
    echo "$RESULTS_DIR/${basename}-result.md"
}

# =============================================================================
# Check if Task is Done
# =============================================================================
is_task_done() {
    local result_file="$1"
    [[ -f "$result_file" ]] && [[ -s "$result_file" ]]
}

# =============================================================================
# Run a Single Task
# =============================================================================
run_task() {
    local prompt_file="$1"
    local basename task_num result_file log_file

    basename=$(basename "$prompt_file" .md)
    task_num="${basename%%-*}"
    result_file=$(get_result_path "$prompt_file")
    log_file="$LOG_DIR/${basename}.log"

    echo -e ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║  Task ${BOLD}${task_num}${NC}${CYAN}: ${BOLD}${basename}${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
    echo -e "  Prompt:  ${prompt_file}"
    echo -e "  Result:  ${result_file}"
    echo -e "  Log:     ${log_file}"

    # Check if already done
    if $SKIP_DONE && is_task_done "$result_file"; then
        echo -e "  ${GREEN}Status:   Already done, skipping${NC}"
        return 0
    fi

    if $DRY_RUN; then
        echo -e "  ${YELLOW}Status:   DRY RUN${NC}"
        echo -e "  Command: claude -p \"\$(cat ${prompt_file})\""
        return 0
    fi

    # Execute
    local start_time end_time duration exit_code
    start_time=$(date +%s)

    echo -e "  ${GREEN}Starting at $(date '+%Y-%m-%d %H:%M:%S')...${NC}"
    echo -e ""

    # Run claude in non-interactive print mode
    # stdin from /dev/null to prevent interactive prompts
    local prompt_content
    prompt_content=$(cat "$prompt_file")

    if $VERBOSE; then
        claude -p "$prompt_content" \
            --dangerously-skip-permissions \
            --verbose \
            2>"$log_file" \
            | tee "$result_file" || true
        exit_code=${PIPESTATUS[0]}
    else
        claude -p "$prompt_content" \
            --dangerously-skip-permissions \
            2>"$log_file" \
            >"$result_file" || true
        exit_code=$?
    fi

    end_time=$(date +%s)
    duration=$((end_time - start_time))
    local minutes=$((duration / 60))
    local seconds=$((duration % 60))

    # Verify result
    if [[ $exit_code -eq 0 ]] && [[ -s "$result_file" ]]; then
        local lines
        lines=$(wc -l < "$result_file" | tr -d ' ')
        echo -e ""
        echo -e "  ${GREEN}✓ Completed in ${minutes}m ${seconds}s (${lines} lines)${NC}"

        # Record progress
        echo "${task_num}|${basename}|done|$(date -Iseconds)|${duration}s" \
            >> "$RESULTS_DIR/.progress"
    else
        echo -e ""
        echo -e "  ${RED}✗ Failed (exit: ${exit_code}) after ${minutes}m ${seconds}s${NC}"
        echo -e "  ${RED}  Log: ${log_file}${NC}"

        echo "${task_num}|${basename}|failed|$(date -Iseconds)|${duration}s|exit=${exit_code}" \
            >> "$RESULTS_DIR/.progress"

        return $exit_code
    fi

    return 0
}

# =============================================================================
# Summary
# =============================================================================
print_summary() {
    local total="$1"
    local success="$2"
    local failed="$3"
    shift 3

    local failed_tasks=()
    if [[ $# -gt 0 ]]; then
        failed_tasks=("$@")
    fi

    echo -e ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║  Summary                                         ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
    echo -e "  Total:    ${BOLD}${total}${NC}"
    echo -e "  Success:  ${GREEN}${success}${NC}"
    echo -e "  Failed:   ${RED}${failed}${NC}"

    if [[ ${#failed_tasks[@]} -gt 0 ]]; then
        echo -e "  Tasks:    ${RED}${failed_tasks[*]}${NC}"
        echo -e ""
        echo -e "  ${YELLOW}Re-run failed tasks with:${NC}"
        for t in "${failed_tasks[@]}"; do
            echo -e "    ${YELLOW}./run-research.sh --task ${t}${NC}"
        done
    fi

    echo -e ""
    echo -e "  Results: ${RESULTS_DIR}/"
    echo -e "  Logs:    ${LOG_DIR}/"
}

# =============================================================================
# Progress Management
# =============================================================================
PROGRESS_FILE="$RESULTS_DIR/.progress"

# Read progress file, return last consecutive done task number (0 if none)
get_last_done_task() {
    local progress="$PROGRESS_FILE"
    if [[ ! -f "$progress" ]]; then
        echo 0
        return
    fi

    local last_done=0
    while IFS='|' read -r task_num task_name status timestamp duration; do
        [[ "$task_num" =~ ^# ]] && continue
        [[ -z "$task_num" ]] && continue
        if [[ "$status" == "done" ]]; then
            local num=$((10#$task_num))
            if [[ $num -gt $last_done ]]; then
                last_done=$num
            fi
        fi
    done < "$progress"

    echo "$last_done"
}

# Get all done task numbers from progress file
get_all_done_tasks() {
    local progress="$PROGRESS_FILE"
    local done_tasks=""
    if [[ ! -f "$progress" ]]; then
        echo ""
        return
    fi

    while IFS='|' read -r task_num task_name status timestamp duration; do
        [[ "$task_num" =~ ^# ]] && continue
        [[ -z "$task_num" ]] && continue
        if [[ "$status" == "done" ]]; then
            done_tasks="${done_tasks} ${task_num}"
        fi
    done < "$progress"

    echo "$done_tasks"
}

# Count done tasks
count_done_tasks() {
    local done_tasks
    done_tasks=$(get_all_done_tasks)
    local count=0
    for t in $done_tasks; do
        count=$((count + 1))
    done
    echo "$count"
}

# Print progress status and return START number for continue
# Display goes to stderr, only the start number goes to stdout
print_progress_and_get_start() {
    local last_done
    last_done=$(get_last_done_task)
    local done_count
    done_count=$(count_done_tasks)

    echo -e "" >&2
    echo -e "${CYAN}Current Progress:${NC}" >&2

    if [[ $done_count -eq 0 ]]; then
        echo -e "  No tasks completed yet." >&2
        echo -e "  Starting from ${BOLD}Task 01${NC}" >&2
        echo 1
        return
    fi

    # Show completed tasks
    local done_list
    done_list=$(get_all_done_tasks)
    echo -e "  Completed (${GREEN}${done_count}/16${NC}):${GREEN}${done_list}${NC}" >&2

    # Show which tasks are missing (gaps)
    local missing=""
    for i in $(seq 1 16); do
        local num
        num=$(printf "%02d" "$i")
        if ! echo "$done_list" | grep -qw "$num"; then
            if [[ -z "$missing" ]]; then
                missing="$num"
            else
                missing="$missing $num"
            fi
        fi
    done

    if [[ -n "$missing" ]]; then
        echo -e "  Remaining:     ${YELLOW}${missing}${NC}" >&2
    fi

    # Determine start point
    local next_start=$((last_done + 1))
    if [[ $next_start -gt 16 ]]; then
        echo -e "" >&2
        echo -e "  ${GREEN}All 16 tasks are completed!${NC}" >&2
        echo 0
        return
    fi

    echo -e "  Resuming from: ${BOLD}Task $(printf "%02d" "$next_start")${NC}" >&2
    echo "$next_start"
}

# =============================================================================
# Main
# =============================================================================
main() {
    echo -e "${BOLD}${CYAN}DevLens Research Runner${NC}"
    echo -e "Date: $(date '+%Y-%m-%d %H:%M:%S')"

    # Validate directories
    if [[ ! -d "$PROMPTS_DIR" ]]; then
        echo -e "${RED}Error: Prompts directory not found: ${PROMPTS_DIR}${NC}"
        exit 1
    fi
    mkdir -p "$RESULTS_DIR" "$LOG_DIR"

    # Initialize progress file
    if [[ ! -f "$RESULTS_DIR/.progress" ]]; then
        echo "# task|name|status|timestamp|duration" > "$RESULTS_DIR/.progress"
    fi

    local total=0 success=0 failed=0
    local failed_tasks
    failed_tasks=()

    if [[ -n "$SINGLE_TASK" ]]; then
        # Single task mode
        local prompt_file
        prompt_file=$(resolve_prompt_file "$SINGLE_TASK") || {
            echo -e "${RED}Error: No prompt file for task ${SINGLE_TASK}${NC}"
            exit 1
        }
        run_task "$prompt_file"
        exit $?
    fi

    # --continue: read progress and auto-set START
    if $CONTINUE; then
        local resume_start
        resume_start=$(print_progress_and_get_start)
        if [[ "$resume_start" -eq 0 ]]; then
            exit 0
        fi
        START="$resume_start"
        SKIP_DONE=true  # also skip any non-consecutive done tasks
    fi

    # Sequential execution
    for i in $(seq "$START" "$END"); do
        local num
        num=$(printf "%02d" "$i")

        local prompt_file
        prompt_file=$(resolve_prompt_file "$num") || {
            echo -e "${YELLOW}⚠ Task ${num}: no prompt file found, skipping${NC}"
            continue
        }

        total=$((total + 1))

        if run_task "$prompt_file"; then
            success=$((success + 1))
        else
            failed=$((failed + 1))
            failed_tasks+=("$num")
            # Ask whether to continue on failure (only in interactive terminal)
            if [[ -t 0 ]]; then
                echo -e ""
                echo -e "${YELLOW}Task ${num} failed. Continue with next task? [Y/n]${NC}"
                read -r answer
                if [[ "$answer" =~ ^[Nn] ]]; then
                    echo -e "${RED}Aborted by user.${NC}"
                    break
                fi
            fi
        fi
    done

    if [[ ${#failed_tasks[@]} -gt 0 ]]; then
        print_summary "$total" "$success" "$failed" "${failed_tasks[@]}"
    else
        print_summary "$total" "$success" "$failed"
    fi
}

main
