---
name: fractal
description: Recursive project planning and execution — plan a project into atomic tasks, then execute them wave-by-wave
argument-hint: plan <spec> | exec [run|status|next|task <path>|resume|verify <path>] | status
allowed-tools: [Read, Write, Edit, Glob, Grep, Bash, WebSearch, WebFetch]
---

# Fractal

Initial request: $ARGUMENTS

## Dispatch

Parse `$ARGUMENTS` to determine whether this is a **planning** or **execution** command, then route accordingly.

### Routing Rules

1. **`plan <anything>`** → Planning mode. Strip the "plan" prefix and pass the rest as the planning argument.
2. **`exec <anything>`** → Execution mode. Strip the "exec" prefix and pass the rest as the execution argument.
3. **`status`** (no prefix) → Show both plan status and execution status if a plan exists.
4. **No argument or ambiguous** → Ask the user:
   > "What would you like to do?
   > - `/fractal plan <project-spec>` — create a new plan (or `plan status` / `plan resume`)
   > - `/fractal exec` — execute an existing plan (or `exec status` / `exec next` / `exec task <path>`)
   > - `/fractal status` — overview of current plan and execution state"

---

## Planning Mode

Activated by: `/fractal plan <args>`

Parse the planning argument to determine the sub-mode:

### Plan Sub-mode: "status"
If the argument after "plan" is literally "status":
1. Check if `.fractalplan/index.md` exists in the current working directory
2. If it exists, run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/tree-status.sh` to display the tree
3. If it does not exist, inform the user no plan exists yet

### Plan Sub-mode: "resume" or "resume <path>"
If the argument after "plan" starts with "resume":
1. Check if `.fractalplan/index.md` exists. If not, inform the user no plan exists.
2. Run `tree-status.sh` to display the current state.
3. Apply the phase determination decision table from the skill (SKILL.md "Resuming an Existing Plan" section) to identify the correct resume point.
4. Present the status summary and recommended resume phase to the user.
5. WAIT for user confirmation before proceeding. NEVER auto-resume.
6. If a branch path is provided (e.g., `resume 02-core`), scope to that subtree only.

### Plan Sub-mode: New plan (any other argument)
The argument is a project/feature spec. Follow the fractalplan skill orchestration workflow:

0. **Setup & Configuration Review**: Load the configuration and present it to the user following the "Setup & Configuration Review" instructions in the skill (SKILL.md). You MUST display the full configuration summary table (agent models, planning limits) to the user. Do NOT skip or abbreviate this display. Wait for the user to confirm they're ready — or help them customize the config — before proceeding to step 1.

1. **Determine planning mode**: Before anything else, ask the user:

   > "Before we begin: is this a plan for a **new project** (building from scratch), or a **new feature for an existing project** (adding to an existing codebase)?"

   Wait for the user's response.

   - If **new project**: Set `planning-mode: new-project`. Proceed with the standard workflow below (skip Phase 0).
   - If **feature on existing project**: Set `planning-mode: feature`. Ask the user to confirm the codebase root path (default: current working directory). This activates Phase 0 (codebase exploration) before Phase 1.

2. **Check for existing plan**: If `.fractalplan/index.md` exists, warn the user and ask whether to continue the existing plan or start fresh. A config-only `.fractalplan/` directory does not count as an existing plan.
3. **Create plan directory**: `mkdir -p .fractalplan`
4. **Phase 0 — CODEBASE EXPLORATION** (feature mode only): Launch the explorer agent to understand the existing codebase. Produce `.fractalplan/codebase-knowledge.md`. Present findings to the user and iterate until accurate. Skip this phase entirely for new-project mode.
5. **Phase 1 — VISION**: Launch the visionary agent with the user's spec. Launch the critic to review the draft vision, resolve critical findings, then present the reviewed vision and iterate with the user until approved.
6. **Phase 2 — STRATEGIC DECOMPOSITION**: Launch the architect agent to propose 3-6 top-level sections. Launch the researcher in parallel for tech-choice validation. Launch the critic to review. Write Level 1 nodes as `reviewed`, then present them to the user for explicit approval before setting them to `approved`.
7. **AUTONOMY GATE**: After Phase 2 approval, STOP and explicitly ask the user whether to proceed autonomously or interactively for the remaining decomposition. NEVER skip this gate. NEVER treat Phase 2 approval as implicit permission for autonomous work.
8. **Phase 3 — DECOMPOSE**: Only after the user chooses a Phase 3 mode via the autonomy gate. For each approved Level 1 branch, recursively decompose using architect → critic → taskmaster agents. Parallelize independent branches when the chosen mode allows it. Report progress after each branch completes.
9. **Phase 4 — BATCH REVIEW**: Present the complete tree using `tree-status.sh`. Highlight unresolved critic warnings. Get explicit user approval.
10. **Phase 5 — FINALIZE**: Display summary with total nodes, effort estimates, parallel groups, and critical path.

Read the fractalplan skill (SKILL.md) for detailed orchestration instructions. Read `references/file-format.md` for node format specs and `references/decomposition-rules.md` for convergence criteria.

---

## Execution Mode

Activated by: `/fractal exec <args>`

Parse the execution argument to determine the sub-mode. If no argument is given after "exec", default to "run".

### Exec Sub-mode: "status"
If the argument is literally "status":
1. Check if `.fractalplan/index.md` exists in the current working directory
2. If it exists, run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/exec-status.sh` to display execution progress
3. If ready leaves exist, also run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dep-graph.sh` to display the current execution waves and next executable work. If there are no ready leaves, report that from the status summary.
4. If it does not exist, inform the user no plan exists yet — suggest running `/fractal plan` first

### Exec Sub-mode: "plan"
If the argument is literally "plan":
1. Check if `.fractalplan/index.md` exists. If not, inform the user.
2. Run Phase 1 (ANALYZE) and Phase 2 (PREPARE) from the skill only.
3. Present the full execution plan (waves, dependencies, environment check) without executing anything.
4. This is a dry run — no code is written, no statuses change.

### Exec Sub-mode: "next"
If the argument is literally "next":
1. Check if `.fractalplan/index.md` exists. If not, inform the user.
2. Run Phase 1 (ANALYZE) to build the current dependency graph.
3. Identify the next wave (first wave with unexecuted tasks whose dependencies are all `complete`).
4. If no next wave exists (all done, or remaining ready tasks are unschedulable because dependencies failed or are invalid), report that.
5. Execute ONLY that wave using wave-by-wave mode (report results, then stop).
6. Skip the execution gate — the user is explicitly asking for one wave only.

### Exec Sub-mode: "task <path>"
If the argument starts with "task":
1. Extract the path after "task" (e.g., `01-foundation/02-setup/01-init-project`).
2. Resolve it relative to `.fractalplan/`. Try both as a `.md` file and as a directory with `index.md`.
3. Verify the node exists and is a leaf with `status: ready`.
4. Verify ALL dependencies are `complete`. If not, list the unsatisfied dependencies and stop; do not offer to proceed out of dependency order.
5. Execute that single task: executor → verifier → (troubleshooter if needed).
6. Report result.

### Exec Sub-mode: "resume"
If the argument is literally "resume":
1. Check if `.fractalplan/index.md` exists. If not, inform the user.
2. Run `exec-status.sh` to display current state.
3. Load the configuration (base + project override). Rebuild the execution plan from remaining `ready` tasks (ignoring `complete` ones).
4. Present the execution configuration (agent models, parallel limit, pipeline hooks) and remaining work:

   > **Execution Configuration:** [agent models, parallel limit, hooks — same format as Phase 1 in the skill]
   >
   > Resuming execution. [N] tasks already complete, [M] tasks remaining across [W] waves.
   > Next wave: [task names]
   >
   > Ready to continue?"

5. WAIT for user confirmation. Then proceed with Phase 3 from the skill, starting at the next unfinished wave.
6. Go through the execution gate to let the user choose their execution mode (full auto, wave-by-wave, task-by-task).

### Exec Sub-mode: "verify <path>"
If the argument starts with "verify":
1. Extract the path after "verify".
2. Resolve the node. It should be a leaf with `status: complete`.
3. Launch the **verifier** agent against the current codebase state.
4. Report verification results. If criteria now fail (e.g., after manual edits broke something), warn the user.
5. Do NOT change the task status — this is informational only.

### Exec Sub-mode: "run" (default — no argument or "run" explicitly)
Follow the full fractalexec skill orchestration workflow:

1. **Check for plan**: If `.fractalplan/index.md` does not exist, inform the user:
   > "No plan found. Create one first with `/fractal plan <project-spec>`."

2. **Check plan readiness**: Walk the tree and count nodes by status. If there are no `ready` leaves:
   - If there are `draft`/`reviewed`/`approved` leaves: inform the user the plan is not fully processed. Suggest running `/fractal plan resume` to complete planning.
   - If all leaves are `complete`: inform the user execution is already done.
   - If there are no leaves at all: inform the user the plan needs decomposition via `/fractal plan resume`.

3. **Phase 1 — ANALYZE**: Load the configuration (base + project override). Build the dependency graph and compute execution waves. You MUST present the full execution configuration table (agent models, parallel limit, pipeline hooks) to the user — do NOT skip or abbreviate this display. Present it alongside the execution plan. Read the skill (SKILL.md) for detailed instructions.

4. **Phase 2 — PREPARE**: Check the environment — existing files, git status, package dependencies. Present preparation results. Read the skill for detailed instructions.

5. **EXECUTION GATE**: STOP and explicitly ask the user to choose an execution mode (full auto, wave-by-wave, task-by-task). NEVER skip this gate. NEVER default to full auto.

6. **Phase 3 — EXECUTE**: Process waves according to the chosen mode. For each task: executor agent implements → verifier agent checks → troubleshooter agent fixes failures (up to 2 rounds). Report after each wave. Read the skill for detailed instructions.

7. **Phase 4 — REPORT**: Present the execution summary — what completed, what failed, what is blocked. Recommend next steps.

Read the fractalexec skill (SKILL.md) for detailed orchestration instructions. Read `references/execution-rules.md` for wave scheduling and dependency resolution. Read `references/verification-protocol.md` for acceptance criteria checking.

---

## Overview Status Mode

Activated by: `/fractal status`

1. Check if `.fractalplan/index.md` exists. If not, inform the user no plan exists.
2. Run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/tree-status.sh` to display the plan tree.
3. If any leaves have `status: complete`, also run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/exec-status.sh` for execution progress.
4. Present a brief summary: total nodes, status breakdown, next action recommendation.

---

## Interplay Between Planning and Execution

Fractal's two modes share the `.fractalplan/` tree as their contract:

- **Planning produces**: A tree where leaf nodes have `status: ready`, complete acceptance criteria, file lists, implementation steps, and testing plans.
- **Execution consumes**: Those `ready` leaf nodes, executing them in dependency order.
- **Execution writes back**: Only `status: complete` to the frontmatter of verified tasks.
- **If the plan is wrong**: Execution stops and directs the user back to `/fractal plan resume`.

This separation ensures planning and execution remain independent phases with a clear interface.
