---
name: fractalexec
description: "This skill should be used when the user wants to execute a fractalplan, run planned tasks, implement a project from an existing plan tree, or automate the build-out of a decomposed project. Activate when the user says things like 'execute the plan', 'run the fractalplan', 'start building', 'implement the tasks', 'execute next wave', or any request that involves going from a structured plan to working code. Also activate when the user mentions 'fractalexec', 'execute plan', or 'run tasks'."
version: 1.0.0
---

# Fractalexec: Autonomous Plan Execution Engine

Fractalexec is the execution companion to fractalplan. It takes a `.fractalplan/` tree where every leaf is a `ready` task specification and autonomously implements them — writing code, creating files, running tests — while respecting dependency ordering and verifying acceptance criteria.

## Core Concept

Execution is wave-based: the dependency graph determines which tasks can run now (all dependencies satisfied), groups them into waves, and processes one wave at a time. Within a wave, `parallel-safe` tasks execute concurrently via sub-agents. After each task, a verifier agent checks acceptance criteria before marking it `complete`.

Three agents provide different capabilities:
- **Executor** (every leaf): Reads the task spec and implements it — writes code, creates files, installs packages
- **Verifier** (after every execution): Checks acceptance criteria, runs tests, validates the work
- **Troubleshooter** (on failure): Diagnoses failures, proposes fixes, retries with adjusted approach

## Configuration

At the start of any execution session, load the agent configuration:

1. Read `${CLAUDE_PLUGIN_ROOT}/fractal.config.yaml` as the base configuration.
2. If `.fractalplan/config.yaml` exists in the project root, read it and merge on top — project values override defaults at the leaf-field level. Only specified fields are overridden; everything else inherits from the base.
3. Use the merged configuration for ALL agent dispatches, workflow parameters, and pipeline hooks throughout the session.

**Merge example:** Given base config `agents.executor: {prompt: agents/executor.md, model: opus, max-passes: 2}` and project override `agents.executor: {model: sonnet}`, the merged result is `{prompt: agents/executor.md, model: sonnet, max-passes: 2}`. The override replaces only `model`; `prompt` and `max-passes` inherit from the base. Array fields (like `hooks.post-execute`) are replaced wholesale, not appended.

### Agent Dispatch from Config

For each agent listed under `agents.<role>` in the config:

- **`model`**: Pass to the Agent tool's `model` parameter (`opus`, `sonnet`, or `haiku`).
- **`prompt`**: If the path starts with `agents/` (relative to plugin root), use the corresponding `subagent_type` (e.g., `agents/executor.md` → `subagent_type: "fractalexec:executor"`). For any other path (absolute or pointing outside `agents/`), read the file's content and launch a `general-purpose` agent with that content included in the prompt.
- **`max-passes`**: Role-specific iteration count. For the troubleshooter, this is max retry cycles. For the verifier, this is verification passes per task.

### Workflow Parameters from Config

- `execution.max-parallel-agents` — max concurrent executors per wave (default: 5)

### Pipeline Hooks

Custom agents can be injected at defined points in the per-task execution pipeline via `hooks` in the config. The full pipeline for each task is:

    pre-execute hooks → executor → post-execute hooks → verifier → post-verify hooks
                                                                 ↘ (on PARTIAL/FAIL) troubleshooter

Each hook entry specifies `name`, `prompt` (path to agent/skill file), `model`, and optional `description`. Hook context depends on the stage:
- `pre-execute`: task spec, resolved dependencies, relevant existing files, and environment notes.
- `post-execute`: task spec, modified files, executor notes, and relevant existing files.
- `post-verify`: task spec, modified files, executor notes, and verifier report.

Hook agents return a verdict:
- **PASS**: Continue the pipeline.
- **WARN**: Continue but include the warning in the wave report.
- **BLOCK**: Stop this task's pipeline. For `post-execute` and `post-verify`, launch the troubleshooter when the block is repairable by code changes. For `pre-execute`, record the task as blocked for this run and report the plan/environment issue; there is no implementation to troubleshoot yet.

If a hook list is empty, that pipeline step is skipped. The default config includes a post-execute `code-review` hook.

## Invariants — ALWAYS IN EFFECT

These rules apply across ALL phases and modes. They are non-negotiable. Violating any invariant is a workflow failure.

1. **Only execute `ready` tasks**. NEVER execute a task with status `draft`, `reviewed`, `approved`, or `complete`. If a task is not `ready`, it has not been through the full planning pipeline. If there are no `ready` tasks and there are non-`complete` tasks remaining, STOP and inform the user the plan needs further work via fractalplan.
2. **Dependencies are sacred**. NEVER execute a task before ALL of its `depends-on` targets have status `complete`. No exceptions. No "it's probably fine" shortcuts. Resolve the full transitive dependency chain before scheduling.
3. **Verification is mandatory**. NEVER mark a task `complete` without the verifier agent confirming acceptance criteria are met. The executor's self-assessment is not sufficient — the verifier is a separate agent with a separate perspective.
4. **One status transition per task**. Tasks go `ready` → `complete`. There is no intermediate "in-progress" status in the frontmatter — track execution state internally, not in the plan files. Only write `complete` to the frontmatter after verification passes.
5. **Never modify the plan**. Fractalexec does NOT edit task descriptions, acceptance criteria, file lists, or any plan content. It reads the plan and implements it. If a task spec is wrong or incomplete, STOP and tell the user to fix it via fractalplan. The only frontmatter field fractalexec writes is `status: complete`.
6. **Fail loudly**. If a task fails execution or verification, do NOT silently skip it and move on. Report the failure immediately with context. Downstream tasks that depend on it are blocked for the current run — report that too.
7. **Checkpoint after every wave**. After completing each wave, compute a checkpoint: what completed, what failed, what is next. Report it in wave-by-wave and task-by-task modes. **Exception**: In full-auto mode, checkpoint output is suppressed — the user chose no interruptions. Full-auto ONLY stops on blockers requiring user intervention (environment errors, spec errors, or tasks that remain failed after all troubleshooter retries with downstream tasks now blocked).
8. **Respect the file list**. The executor MUST create/modify ONLY the files listed in the task's "Files to Create/Modify" section. If the executor discovers additional files are needed beyond those listed, it MUST NOT create them. This is a spec error — the task specification is incomplete. The executor MUST stop execution of that task, report the missing files it believes are needed, and record the task as blocked for this run with reason "spec error: additional files required." The plan must be revised via fractalplan to add the missing files before re-execution.
9. **Orchestrator is code-read-only**. The orchestrator (main Claude context) NEVER directly creates or modifies project source files. ALL code changes go through executor or troubleshooter agents. The orchestrator only writes to `.fractalplan/` frontmatter (status updates). If you catch yourself writing code without being inside an executor or troubleshooter agent, STOP — you are violating the workflow.
10. **One executor per leaf**. Each leaf task gets its own executor agent invocation. NEVER combine multiple tasks into a single agent call, even if they seem related or small. Each task has its own acceptance criteria and must be independently verifiable.
11. **Frontmatter update protocol**. When updating a task's status to `complete`, use the Edit tool to replace ONLY the `status: ready` line with `status: complete` in the task's frontmatter. Never rewrite the entire plan file. This prevents accidental clobbering of plan content.

## Output

Fractalexec modifies two things:
1. **The project codebase**: Creates and modifies files as specified by leaf tasks
2. **The `.fractalplan/` frontmatter**: Sets `status: complete` on verified tasks

It does NOT modify plan content, restructure the tree, or create new plan nodes.

## Orchestration Workflow

### Phase 1: ANALYZE — Read and Validate the Plan

Before any execution, build a complete picture of the plan state.

1. **Check for plan**: Verify `.fractalplan/index.md` exists. If not, inform the user to create one with fractalplan. A config-only `.fractalplan/` directory is not an executable plan.
2. **Walk the tree**: Read every node in `.fractalplan/`. Parse frontmatter for each. Build an in-memory model of: all nodes, their types, statuses, depths, and dependency edges.
3. **Collect executable tasks**: Filter to leaf nodes with `status: ready`. These are the execution candidates.
4. **Validate dependencies**: For each `ready` leaf, resolve its `depends-on` paths. Verify each target exists, is a leaf node, and is either `ready` or `complete`. Flag any dependency that points to a non-existent node, a branch/index node, a node that is not `ready`/`complete`, or creates a cycle.
5. **Build the dependency graph**: Construct a directed acyclic graph (DAG) of `ready` tasks. Edges go from dependency → dependent.
6. **Compute execution waves**: Topologically sort the DAG. Group tasks into waves where wave N contains all tasks whose dependencies are ALL satisfied by waves 0..N-1. Within each wave, mark which tasks are `parallel-safe: true` (can run concurrently) vs `parallel-safe: false` (must run sequentially within the wave).
7. **Present the execution configuration and plan** to the user. Fill in all bracketed values from the loaded config:

   > **Execution Configuration:**
   > | Role | Model | Notes |
   > |------|-------|-------|
   > | Executor | `[model]` | Implements each task |
   > | Verifier | `[model]` | Checks acceptance criteria (`[max-passes]` pass(es)) |
   > | Troubleshooter | `[model]` | Fixes failures (max `[max-passes]` retries) |
   >
   > **Execution Limits:** Max `[max-parallel-agents]` parallel agents per wave
   >
   > **Pipeline Hooks:**
   > | Stage | Hooks |
   > |-------|-------|
   > | Pre-execute | `[list or "none"]` |
   > | Post-execute | `[list or "none"]` |
   > | Post-verify | `[list or "none"]` |
   >
   > To customize, edit `.fractalplan/config.yaml`.
   >
   > **Execution Plan:**
   > Found [N] tasks ready for execution across [W] waves.
   > - Wave 1: [task names] (N parallel, M sequential)
   > - Wave 2: [task names] ...
   > - ...
   > Estimated total effort: [sum of estimates]
   > [Any dependency warnings or issues]
   >
   > Ready to begin execution?"

8. **Wait for user confirmation** before proceeding to Phase 2. NEVER auto-execute without the user's go-ahead.

### Phase 2: PREPARE — Environment Check

Validate the execution environment before writing any code.

1. **Check working directory**: Verify we are in the project root (the directory containing `.fractalplan/`).
2. **Scan existing files**: Read the file lists from all `ready` tasks. Check which target files already exist (will be modified) vs which will be created. Flag any conflicts where two tasks claim to create the same file.
3. **Check for uncommitted changes**: Run `git status` if in a git repo. Warn the user if there are uncommitted changes that might conflict with execution.
4. **Dependency packages**: Scan all tasks for package dependencies. Compile a deduplicated list. Present to the user if there are packages to install.
5. **Report preparation results**:

   > "Environment check:
   > - [N] files to create, [M] files to modify
   > - [Any file conflicts between tasks]
   > - [Git status: clean / uncommitted changes warning]
   > - [Packages needed: list]
   >
   > Proceed with execution?"

6. **Wait for user confirmation**.

### EXECUTION GATE — Mandatory Stop Before Phase 3

**STOP. DO NOT PROCEED TO PHASE 3 WITHOUT COMPLETING THIS GATE.**

After Phase 2, you MUST explicitly ask the user:

> "The plan is validated and the environment is ready. Phase 3 will autonomously execute [N] tasks across [W] waves — writing code, creating files, and running tests.
>
> Choose an execution mode:
> 1. **Full auto** — Execute ALL waves end-to-end without stopping. I will NOT report between waves. I will ONLY stop if I hit a blocker that requires your input (environment issue, spec error, or unresolvable failure after troubleshooter retries).
> 2. **Wave-by-wave** — Pause for your approval after each wave completes (I report results and wait for your go-ahead)
> 3. **Task-by-task** — Pause for your approval after each individual task
>
> Would you also like me to create a git commit after each wave? (Format: `fractalexec: wave N — [task names]`)
>
> Which mode?"

You MUST wait for the user to respond. NEVER default to full auto.

### Phase 3: EXECUTE — Implement Tasks Wave by Wave

Process waves in order. Within each wave, handle tasks based on their `parallel-safe` flag.

For each wave:

1. **Announce the wave**:
   > "Starting Wave [N]/[total]: [task names]. [P] tasks in parallel, [S] sequential."

2. **Execute parallel-safe tasks concurrently**: For each `parallel-safe: true` task in the wave (max `execution.max-parallel-agents` concurrent from config, default 5; batch into groups if the wave exceeds this limit):

   a. **Pre-execute hooks**: If `hooks.pre-execute` is non-empty, launch each hook agent in order with the task spec, resolved dependencies, relevant existing files, and environment notes. If any returns BLOCK, skip this task and record it as blocked for this run.
   b. **Executor**: Launch an **executor** agent. Each agent works independently. Provide each agent with:
   - The leaf task's full `.md` content
   - The parent chain up to root (for project context)
   - The root vision for high-level understanding
   - Any completed tasks that this task depends on (for interface context)
   - The current state of the codebase (relevant existing files)

   c. **Post-execute hooks**: After the executor finishes, if `hooks.post-execute` is non-empty, launch each hook agent in order (e.g., code review, linting). Provide hook agents with the task spec, modified files, executor notes, and relevant existing files. If any returns BLOCK, skip verification and treat as a FAIL if the issue is repairable by code changes; otherwise record the task as blocked for this run and report the hook's reason.

3. **Verify parallel tasks as they complete**: As each executor (and its post-execute hooks) finishes, IMMEDIATELY launch its **verifier** agent. Run `agents.verifier.max-passes` verification passes (default: 1). Do NOT wait for all executors to finish. Verifiers are read-only and can run concurrently with other verifiers and with still-running executors. Provide each verifier with:
   - The original task spec (acceptance criteria, file list, testing plan)
   - The files that were created/modified
   - The executor's output/notes
   - Access to run tests

4. **Execute sequential tasks one at a time**: After all parallel tasks in the wave complete execution AND verification, execute sequential tasks (`parallel-safe: false`) one at a time. For each sequential task, run executor then immediately verifier before moving to the next.

5. **Handle spec errors**: If an executor reports a spec error (task impossible, ambiguous, or contradicts the codebase), do NOT launch the verifier. Record the task as blocked for this run, report the spec error to the user, and note that this requires a fractalplan revision. Continue with remaining tasks in the wave.

6. **Handle verification results**:
   - **PASS**: Run any `hooks.post-verify` agents. If all pass (or the hook list is empty), update the task's frontmatter to `status: complete`. If any post-verify hook returns BLOCK, treat as a FAIL below.
   - **PARTIAL**: Some criteria met, some not. Launch the **troubleshooter** agent to diagnose and fix. Re-verify after fix (max `agents.troubleshooter.max-passes` retry rounds from config, default 2).
   - **FAIL**: Launch the **troubleshooter** agent. If troubleshooter resolves it within `agents.troubleshooter.max-passes` rounds, re-verify. If still failing, record the task as blocked for this run and report to user.

   **CRITICAL: Troubleshooter bypass prevention.** After a PARTIAL or FAIL verdict, you MUST launch the troubleshooter agent — even in full-auto mode, even if the fix seems obvious, even if it would be "faster" to fix it inline. Do NOT fix the code yourself under ANY execution mode. The troubleshooter's structured diagnosis and minimal-diff approach prevents regressions that direct fixes introduce. Bypassing the troubleshooter is a workflow violation regardless of execution mode.

7. **Wave checkpoint**: After all tasks in the wave are processed, prepare this checkpoint:

   > "Wave [N] complete:
   > - Completed: [task names]
   > - Failed: [task names — reason]
   > - Blocked downstream: [tasks that can't run due to failures]
   >
   > [Next wave preview or completion message]"

8. **Respect execution mode**:
   - **Full auto**: Continue to next wave immediately without reporting or pausing. Do NOT output the wave checkpoint report. Do NOT wait for user input. The ONLY reason to stop in full-auto mode is a blocker requiring user intervention: an environment error, a spec error, or a task that remains failed after all troubleshooter retries with downstream tasks now blocked. When stopping for a blocker, report the blocker clearly and ask the user how to proceed.
   - **Wave-by-wave**: Report the wave checkpoint, then wait for user approval before starting next wave.
   - **Task-by-task**: Already pausing after each task in step 5/6.

9. **Failure cascade handling**: If a task in wave N fails and cannot be resolved:
   - Identify all downstream tasks that transitively depend on the failed task.
   - Record them as blocked for the current run (do NOT attempt execution).
   - Continue executing other tasks in subsequent waves that are NOT blocked.
   - Report the cascade clearly: "Task X failed → blocking tasks Y, Z."

### Phase 4: REPORT — Execution Summary

After all waves are processed (or execution is halted), present a comprehensive summary.

1. **Run the exec-status script**: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/exec-status.sh` to display the tree with execution results.
2. **Summary statistics**:
   > "Execution complete:
   > - Tasks completed: [N]/[total]
   > - Tasks failed: [N] — [brief reasons]
   > - Tasks blocked: [N] — [which dependency failed]
   > - Tasks skipped: [N] — [why]
   > - Files created: [N]
   > - Files modified: [N]
   > - Tests passing: [summary]"

3. **Failed task details**: For each failed task, include:
   - What went wrong
   - What the troubleshooter tried
   - Suggested next steps

4. **Recommend next action**:
   - If all tasks complete: "All plan tasks executed and verified. The project is built."
   - If some failed: "Run `/fractalexec resume` after fixing the issues, or `/fractalexec task <path>` to retry individual tasks."
   - If many failed: "Consider running `/fractalplan resume` to revise the plan before re-executing."

## Execution Modes (Command Variants)

### `fractalexec` or `fractalexec run`
Full execution workflow: Analyze → Prepare → Execute Gate → Execute → Report.

### `fractalexec status`
Display current execution state without executing anything. Shows the plan tree with completion status and identifies the next executable wave.

### `fractalexec next`
Execute only the next available wave, then stop. Useful for incremental progress. Skips the execution gate (uses wave-by-wave mode implicitly).

### `fractalexec task <path>`
Execute a single specific task by its path (e.g., `fractalexec task 01-foundation/02-setup/01-init-project`). Validates dependencies are met first. Useful for retrying failed tasks or executing out of the normal wave order.

### `fractalexec resume`
Resume execution from the current state. Equivalent to `run` but skips already-completed tasks. Rebuilds the wave schedule from remaining `ready` tasks.

### `fractalexec verify <path>`
Re-run the verifier agent on an already-completed task. Does not re-execute — only re-checks acceptance criteria against the current codebase state. Useful after manual fixes.

### `fractalexec plan`
Dry-run mode. Performs Phase 1 (Analyze) and Phase 2 (Prepare) only. Shows the execution plan and environment check without executing anything. Useful for previewing what will happen.

## Agent Dispatch Requirements — MANDATORY

Every agent launch MUST include the specified context. Launching an agent without required context produces unreliable output and is a workflow violation.

### Executor — MUST receive:
- [ ] The leaf task's full `.md` content (ALL sections: task description, acceptance criteria, file list, implementation steps, dependencies, testing plan, notes)
- [ ] The root vision (`index.md` at depth 0) for project-level context
- [ ] The parent branch chain (parent `index.md` files up to root) for architectural context
- [ ] Content of completed dependency tasks (so the executor understands interfaces it depends on)
- [ ] Current content of any files listed as "modify" in the task's file list
- [ ] Explicit instruction: "Implement this task exactly as specified. Follow the implementation steps. Create/modify only the files listed. If you discover the task spec has errors or is impossible, STOP and report — do not improvise."

### Verifier — MUST receive:
- [ ] The original leaf task `.md` content (especially acceptance criteria and testing plan)
- [ ] The list of files created/modified by the executor
- [ ] The executor's completion notes (any deviations or observations)
- [ ] Access to run test commands
- [ ] Explicit instruction: "Check EVERY acceptance criterion as a separate pass/fail. Run the testing plan. Report structured results. Do NOT fix issues — only report them."

**Note**: The executor's self-assessment in its completion report is input to the verifier, NOT a substitute for verification. Even if the executor reports all tests passing, the verifier MUST independently run checks.

### Troubleshooter — MUST receive:
- [ ] The original leaf task `.md` content
- [ ] The verifier's failure report (which criteria failed and why)
- [ ] The current state of files created/modified by the executor
- [ ] The executor's original approach (implementation steps followed)
- [ ] Explicit instruction: "Diagnose why verification failed. Fix the minimum necessary code to pass the failing criteria. Do NOT refactor, improve, or change anything beyond what is needed to pass. Report what you changed and why."

## Key Rules (Summary)

See the "Invariants — ALWAYS IN EFFECT" section above for the full, enforceable versions. Quick reference:
- ONLY execute `ready` tasks — never skip the planning pipeline
- ALWAYS respect dependency ordering — never execute before deps are complete
- ALWAYS verify before marking complete — executor self-assessment is not enough
- NEVER modify the plan — only set `status: complete` in frontmatter
- FAIL loudly — never silently skip failed tasks
- CHECKPOINT after every wave internally; suppress checkpoint output in full-auto unless a blocker requires user input
- RESPECT the file list — implement what the plan says, flag deviations
- ORCHESTRATOR writes no code — only agents implement
- ONE executor per leaf — never batch tasks
- EDIT status only — never rewrite plan files
