---
name: fractalexec
description: Autonomously execute a fractalplan tree — resolve dependencies, implement tasks in waves, verify acceptance criteria
argument-hint: [run] | status | next | task <path> | resume | verify <path> | plan
allowed-tools: [Read, Write, Edit, Bash, Glob, Grep, WebSearch, WebFetch]
---

# Fractalexec

Initial request: $ARGUMENTS

## Dispatch

Parse `$ARGUMENTS` to determine the mode. If no argument is given, default to "run".

### Mode: "status"
If the argument is literally "status":
1. Check if `.fractalplan/index.md` exists in the current working directory
2. If it exists, run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/exec-status.sh` to display execution progress
3. If ready leaves exist, also run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dep-graph.sh` to display the current execution waves and next executable work. If there are no ready leaves, report that from the status summary.
4. If it does not exist, inform the user no plan exists yet — suggest running `/fractalplan` first

### Mode: "plan"
If the argument is literally "plan":
1. Check if `.fractalplan/index.md` exists. If not, inform the user.
2. Run Phase 1 (ANALYZE) and Phase 2 (PREPARE) from the skill only.
3. Present the full execution plan (waves, dependencies, environment check) without executing anything.
4. This is a dry run — no code is written, no statuses change.

### Mode: "next"
If the argument is literally "next":
1. Check if `.fractalplan/index.md` exists. If not, inform the user.
2. Run Phase 1 (ANALYZE) to build the current dependency graph.
3. Identify the next wave (first wave with unexecuted tasks whose dependencies are all `complete`).
4. If no next wave exists (all done, or remaining ready tasks are unschedulable because dependencies failed or are invalid), report that.
5. Execute ONLY that wave using wave-by-wave mode (report results, then stop).
6. Skip the execution gate — the user is explicitly asking for one wave only.

### Mode: "task <path>"
If the argument starts with "task":
1. Extract the path after "task" (e.g., `01-foundation/02-setup/01-init-project`).
2. Resolve it relative to `.fractalplan/`. Try both as a `.md` file and as a directory with `index.md`.
3. Verify the node exists and is a leaf with `status: ready`.
4. Verify ALL dependencies are `complete`. If not, list the unsatisfied dependencies and stop; do not offer to proceed out of dependency order.
5. Execute that single task: executor → verifier → (troubleshooter if needed).
6. Report result.

### Mode: "resume"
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

### Mode: "verify <path>"
If the argument starts with "verify":
1. Extract the path after "verify".
2. Resolve the node. It should be a leaf with `status: complete`.
3. Launch the **verifier** agent against the current codebase state.
4. Report verification results. If criteria now fail (e.g., after manual edits broke something), warn the user.
5. Do NOT change the task status — this is informational only.

### Mode: "run" (default — any other argument or no argument)
The argument is either "run" explicitly or empty/absent. Follow the full fractalexec skill orchestration workflow:

1. **Check for plan**: If `.fractalplan/index.md` does not exist, inform the user:
   > "No plan found. Create one first with `/fractalplan <project-spec>`."

2. **Check plan readiness**: Walk the tree and count nodes by status. If there are no `ready` leaves:
   - If there are `draft`/`reviewed`/`approved` leaves: inform the user the plan is not fully processed. Suggest running `/fractalplan resume` to complete planning.
   - If all leaves are `complete`: inform the user execution is already done.
   - If there are no leaves at all: inform the user the plan needs decomposition via `/fractalplan resume`.

3. **Phase 1 — ANALYZE**: Load the configuration (base + project override). Build the dependency graph and compute execution waves. You MUST present the full execution configuration table (agent models, parallel limit, pipeline hooks) to the user — do NOT skip or abbreviate this display. Present it alongside the execution plan. Read the skill (SKILL.md) for detailed instructions.

4. **Phase 2 — PREPARE**: Check the environment — existing files, git status, package dependencies. Present preparation results. Read the skill for detailed instructions.

5. **EXECUTION GATE**: STOP and explicitly ask the user to choose an execution mode (full auto, wave-by-wave, task-by-task). NEVER skip this gate. NEVER default to full auto.

6. **Phase 3 — EXECUTE**: Process waves according to the chosen mode. For each task: executor agent implements → verifier agent checks → troubleshooter agent fixes failures (up to 2 rounds). Report after each wave. Read the skill for detailed instructions.

7. **Phase 4 — REPORT**: Present the execution summary — what completed, what failed, what is blocked. Recommend next steps.

Read the fractalexec skill (SKILL.md) for detailed orchestration instructions. Read `references/execution-rules.md` for wave scheduling and dependency resolution. Read `references/verification-protocol.md` for acceptance criteria checking.

## Interplay with Fractalplan

Fractalexec is the consumer of fractalplan's output. The contract between them:

- **Fractalplan produces**: A `.fractalplan/` tree where leaf nodes have `status: ready`, complete acceptance criteria, file lists, implementation steps, and testing plans.
- **Fractalexec consumes**: Those `ready` leaf nodes, executing them in dependency order.
- **Fractalexec writes back**: Only `status: complete` to the frontmatter of verified tasks.
- **If the plan is wrong**: Fractalexec stops and directs the user back to fractalplan. It never rewrites the plan.

This separation ensures planning and execution remain independent phases with a clear interface.
