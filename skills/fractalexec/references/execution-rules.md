# Execution Rules

## Dependency Resolution

### Building the Dependency Graph

1. **Collect all `ready` leaves**: Walk the `.fractalplan/` tree. For each leaf node with `status: ready`, record its path and `depends-on` list.
2. **Resolve dependency paths**: Each `depends-on` entry is a relative path from the node's location. Resolve it to an absolute path within `.fractalplan/`. Executable dependencies must resolve to leaf `.md` files. A dependency that resolves to a directory or `index.md` is a planning artifact that should have been expanded during fractalplan Phase 5; report it as a plan error.
3. **Classify dependency status**: For each resolved dependency target:
   - `complete` → satisfied, no action needed
   - `ready` → not yet satisfied, must be scheduled before this task
   - Any other status → the plan is not fully ready. Report to user.
   - Any non-leaf target → the plan is not execution-ready. Report to user.
4. **Detect cycles**: Traverse the dependency graph. If any cycle is found, STOP and report. Cycles make execution impossible.
5. **Build the DAG**: Nodes are `ready` tasks. Edges go from dependency → dependent (task A must complete before task B can start).

### Computing Execution Waves

A wave is a maximal set of tasks that can execute once all prior waves are complete.

1. **Wave 0**: All `ready` tasks with no unsatisfied dependencies (all `depends-on` targets are `complete` or the list is empty).
2. **Wave N**: All `ready` tasks whose dependencies are entirely satisfied by tasks in waves 0..N-1 (either already `complete` or scheduled in prior waves).
3. **Termination**: When no more tasks can be scheduled. If there are remaining `ready` tasks that cannot be scheduled, they have unsatisfiable dependencies — report them.

### Wave-Internal Ordering

Within a wave, tasks are partitioned into two groups:

1. **Parallel group**: Tasks with `parallel-safe: true`. These can execute concurrently via sub-agents.
2. **Sequential group**: Tasks with `parallel-safe: false`. These execute one at a time, after the parallel group completes.

Within the sequential group, execute in numeric-prefix order (the `NN-` prefix in filenames).

3. **Verifier parallelism**: Verifiers for parallel-group tasks also run in parallel. As each executor in the parallel group completes, its verifier launches immediately — it does not wait for other executors to finish. Verifiers are read-only and safe to run concurrently with both other verifiers and still-running executors.

**Agent cap note**: The 5-agent concurrency cap (see Resource Limits below) applies to the combined count of active executors + verifiers. For example, if 4 executors are running and 1 verifier launches, that uses all 5 slots. Additional verifiers must wait for a slot to free up.

### Cross-Wave Dependencies

Tasks in wave N+1 may depend on specific tasks in wave N (not necessarily all of them). The wave system is conservative — it waits for the entire wave to complete before starting the next. This is simpler than fine-grained scheduling and ensures consistent state.

**Exception**: If a task in wave N fails but a task in wave N+1 does not depend on it (directly or transitively), the wave N+1 task CAN still execute. Only tasks with a transitive dependency on the failure are blocked.

## Failure Handling

### Failure Categories

| Category | Action | Blocks Downstream? |
|----------|--------|-------------------|
| **Execution failure** | Executor could not complete the implementation steps | Yes — troubleshooter gets `agents.troubleshooter.max-passes` attempts |
| **Verification failure (PARTIAL)** | Some criteria pass, some fail | Yes — troubleshooter gets `agents.troubleshooter.max-passes` attempts |
| **Verification failure (FAIL)** | Most criteria fail | Yes — troubleshooter gets `agents.troubleshooter.max-passes` attempts |
| **Spec error** | Task spec is wrong or impossible | Yes — escalate to user immediately |
| **Environment error** | Missing tool, wrong version, permission issue | Pause all — ask user to fix environment |

### Retry Protocol

1. **Round 1**: After verification failure, launch troubleshooter. Troubleshooter diagnoses and fixes. Re-run verifier.
2. **Additional rounds**: If still failing, launch troubleshooter again with all previous failure reports and fix attempts as context. Re-run verifier after each attempt.
3. **Escalate**: If still failing after `agents.troubleshooter.max-passes` rounds, record the task as blocked for the current run. Report to user with full context: original failure, each fix attempt, and current state.

### Failure Cascade

When a task is blocked for the current run:

1. Find all tasks that have it in their `depends-on` (direct dependents).
2. Find all tasks that transitively depend on those (transitive dependents).
3. Record all of them as blocked for this execution run.
4. Report the full cascade: "Task X blocked → Y, Z blocked (direct) → W blocked (transitive)."
5. Continue executing non-blocked tasks in subsequent waves.

## Execution Constraints

### File Conflict Detection

Before execution begins, scan all `ready` tasks' file lists:

- If two tasks in the **same wave** both create the same file → conflict. Report to user.
- If two tasks in **different waves** both modify the same file → expected (later wave sees earlier wave's changes). No conflict.
- If a task creates a file that already exists in the codebase → warn (the task may have already been partially executed). Ask user whether to overwrite or skip.

### Git Integration

If the project is a git repository:

- **Before execution**: Check `git status`. Warn about uncommitted changes.
- **After each wave**: Optionally commit the wave's changes (only if user requested git integration at the execution gate).
- **Commit message format**: `fractalexec: wave N — [task names]`
- **Never force-push, rebase, or modify git history**.

### Resource Limits

- **Max concurrent sub-agents**: 5 (to avoid overwhelming the system). This cap applies to the combined count of executors + verifiers running simultaneously. If a wave has more than 5 parallel-safe tasks, batch them into groups of 5. When verifiers start launching alongside still-running executors, the combined total must not exceed 5.
- **Execution timeout per task**: No hard timeout, but if a task's executor agent has been running for significantly longer than its `estimated-effort` suggests, check on it.
- **Total execution**: No hard limit, but checkpoint after every wave so the user can interrupt.

## Execution State Tracking

Fractalexec tracks execution state internally (not in plan files) during a run:

| State | Meaning |
|-------|---------|
| `pending` | In a future wave, not yet scheduled |
| `executing` | Executor agent is currently working |
| `verifying` | Verifier agent is checking the work |
| `troubleshooting` | Troubleshooter is fixing failures (round N) |
| `verified` | Verifier returned PASS — ready to write `complete` to frontmatter |
| `blocked` | Failed after max retries or dependency failed |

These states exist only during the execution run. The only persistent state change is writing `status: complete` to the `.fractalplan/` frontmatter after verification passes.
