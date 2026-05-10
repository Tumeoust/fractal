---
name: fractalplan
description: Recursively decompose a project spec into an executable plan tree of .md files
argument-hint: <project-spec> | status | resume [branch-path]
allowed-tools: [Read, Write, Edit, Glob, Grep, Bash, WebSearch, WebFetch]
---

# Fractalplan

Initial request: $ARGUMENTS

## Dispatch

Parse `$ARGUMENTS` to determine the mode:

### Mode: "status"
If the argument is literally "status":
1. Check if `.fractalplan/index.md` exists in the current working directory
2. If it exists, run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/tree-status.sh` to display the tree
3. If it does not exist, inform the user no plan exists yet

### Mode: "resume" or "resume <path>"
If the argument starts with "resume":
1. Check if `.fractalplan/index.md` exists. If not, inform the user no plan exists.
2. Run `tree-status.sh` to display the current state.
3. Apply the phase determination decision table from the skill (SKILL.md "Resuming an Existing Plan" section) to identify the correct resume point.
4. Present the status summary and recommended resume phase to the user.
5. WAIT for user confirmation before proceeding. NEVER auto-resume.
6. If a branch path is provided (e.g., `resume 02-core`), scope to that subtree only.

### Mode: New plan (any other argument)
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
