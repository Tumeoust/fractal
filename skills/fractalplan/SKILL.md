---
name: fractalplan
description: "This skill should be used when the user wants to plan a software project from scratch, plan a new feature for an existing project, decompose a project into tasks, create a project roadmap, break down a large feature into implementation steps, or structure a complex build. Activate when the user says things like 'plan this project', 'help me break this down', 'I want to build X from scratch', 'create a project plan', 'decompose this into tasks', 'what's the implementation roadmap', 'add X to my app', 'plan the search feature', 'I need to add notifications to this project', or any request that involves going from a high-level idea to structured, actionable implementation steps. Also activate when the user mentions 'fractalplan', 'plan tree', or 'recursive planning'."
version: 1.0.0
---

# Fractalplan: Recursive Decomposition Planning

Fractalplan transforms a project spec into a tree of `.md` files where every leaf is an execution-ready task. The tree decomposes recursively — vision → strategy → tactics → atomic tasks — with different agent perspectives at each level.

## Core Concept

Planning is fractal: each level looks similar but adds specificity. A root vision splits into 3-6 strategic sections, each splits into tactical components, each splits into atomic leaf tasks. The process stops when a node represents 1-4 hours of focused work with clear acceptance criteria.

Six agents provide different perspectives:
- **Explorer** (Phase 0, feature mode only): Codebase understanding — the "what exists"
- **Visionary** (Level 0): Goals, users, constraints — the "why"
- **Architect** (Level 1-2): System design, component boundaries — the "how"
- **Critic** (every level): Gaps, risks, over-engineering — the "what if"
- **Researcher** (Level 1-2): Web-validated tech choices — the "is this real"
- **Taskmaster** (leaves): Atomic task definitions — the "what exactly"

## Planning Modes

Fractalplan supports two planning modes:

### New Project Mode (default)
Planning from scratch. No existing codebase to account for. The full Phase 1-5 flow runs as described below.

### Feature Mode
Planning a feature for an existing codebase. Adds **Phase 0 (Codebase Exploration)** before Phase 1. All subsequent phases receive the codebase knowledge document as additional context, and agents are instructed to respect existing architecture rather than designing from scratch.

The mode is determined at the start of a new plan and recorded in the root `index.md` frontmatter as `planning-mode: new-project` or `planning-mode: feature`.

## Configuration

At the start of any planning session, load the agent configuration:

1. Read `${CLAUDE_PLUGIN_ROOT}/fractal.config.yaml` as the base configuration.
2. If `.fractalplan/config.yaml` exists in the project root, read it and merge on top — project values override defaults at the leaf-field level. Only specified fields are overridden; everything else inherits from the base.
3. Use the merged configuration for ALL agent dispatches and workflow parameters throughout the session.

**Merge example:** Given base config `agents.architect: {prompt: agents/architect.md, model: opus, max-passes: 2}` and project override `agents.architect: {model: sonnet}`, the merged result is `{prompt: agents/architect.md, model: sonnet, max-passes: 2}`. The override replaces only `model`; `prompt` and `max-passes` inherit from the base. Array fields (like `hooks.pre-execute`) are replaced wholesale, not appended.

### Agent Dispatch from Config

For each agent listed under `agents.<role>` in the config:

- **`model`**: Pass to the Agent tool's `model` parameter (`opus`, `sonnet`, or `haiku`).
- **`prompt`**: If the path starts with `agents/` (relative to plugin root), use the corresponding `subagent_type` (e.g., `agents/architect.md` → `subagent_type: "fractalplan:architect"`). For any other path (absolute or pointing outside `agents/`), read the file's content and launch a `general-purpose` agent with that content included in the prompt.
- **`max-passes`**: Role-specific iteration count. For the architect, this is max revision rounds after critic feedback. For the critic, this is review passes per decomposition level.

### Workflow Parameters from Config

Use these values from the `planning` section instead of hardcoded constants:
- `max-depth` — maximum tree depth (default: 5)
- `branching-factor.min` / `.max` — children per node (default: 3–6)
- `node-limits.soft` / `.hard` — node count thresholds (default: 50 / 100)

## Invariants — ALWAYS IN EFFECT

These rules apply across ALL phases, including autonomous Phase 3. They are non-negotiable. Violating any invariant is a workflow failure.

1. **Critic review is mandatory**. NEVER skip critic review at any decomposition level. Every node that gets decomposed MUST be reviewed by the critic first. No exceptions.
2. **Roles are separate**. The architect makes decisions; the critic challenges them. NEVER combine these into a single agent call. NEVER have the architect self-review.
3. **Researcher is scoped but mandatory when triggered**. The researcher activates ONLY for technology choices — but activation is MANDATORY when any of these conditions are met:
   - A node selects a specific framework, library, or SDK not already in the project's dependencies
   - A node specifies a third-party service, API, or hosting platform
   - A node makes a claim about a library's capabilities or API surface ("Library X supports Y")
   - A node proposes a technology the architect has not used earlier in this plan
   
   Do NOT launch the researcher for: internal architecture decisions, code organization, naming, testing strategy, or nodes that only use already-validated technologies from earlier in this plan. When in doubt about whether a technology claim needs validation, launch the researcher — false negatives (missing a bad tech choice) are worse than false positives (one extra research call).
4. **Status transitions are strict**. Follow the state machine defined in `references/file-format.md`. NEVER skip states (exception: Phase 3 `reviewed → decomposed` transition documented in `references/file-format.md` Status Transition Enforcement). NEVER set `approved` without explicit user approval. NEVER set `ready` without critic validation.
5. **Leaf completeness is non-negotiable**. Every leaf task MUST have: acceptance criteria, file list, implementation steps, and testing plan. If ANY are missing, the critic MUST reject the leaf. The orchestrator MUST NOT mark it `ready`.
6. **User approval is explicit**. At every approval checkpoint (end of Phase 1, end of Phase 2, autonomy gate, end of Phase 4), you MUST ask a direct question and wait for a direct answer. Inferred approval is not approval. NEVER treat partial feedback ("looks good but change X") as approval — that is feedback.
7. **Frontmatter is always current**. Update node frontmatter `status` immediately after each state transition. NEVER leave a node at `draft` after the critic has reviewed it. NEVER leave a node at `reviewed` after the user has approved it.
8. **Low-engagement responses**. If the user responds with non-committal answers ("ok", "sure", "whatever", "you decide") to an approval checkpoint, do NOT treat this as approval. State your recommendation clearly: "Based on our discussion, I recommend approving this as-is. If you agree, please confirm with 'yes, approve it' so I can proceed." If the user explicitly says "just decide for me" or "I trust you, go ahead": treat this as approval but log it in the node's Decisions Log with the note "User deferred approval to orchestrator."

## Output

A `.fractalplan/` directory in the project root containing a tree of `.md` files. Read `references/file-format.md` for the complete specification including frontmatter schema and templates.

## Orchestration Workflow

### Setup & Configuration Review — Every New Plan

*This step runs once at the start of every new plan. Skip for `status` and `resume` modes.*

Orient the user and review the active configuration before any planning work begins.

1. **Load configuration** per the Configuration section above (base config + project override if it exists).

2. **Present the setup summary** to the user. Fill in all bracketed values from the loaded config:

   > **Fractalplan** will decompose your spec into execution-ready tasks through these phases:
   >
   > | Phase | What Happens | Your Role |
   > |-------|-------------|-----------|
   > | Phase 1: Vision | Capture goals, users, constraints | Review & approve |
   > | Phase 2: Strategy | Break into major sections | Review & approve |
   > | Autonomy Gate | Choose supervised vs. autonomous decomposition | Your decision |
   > | Phase 3: Decompose | Recursively create atomic tasks | Monitor progress |
   > | Phase 4: Review | Review complete task tree | Approve or request changes |
   > | Phase 5: Finalize | Compute execution order | Informational |
   >
   > *Feature mode adds Phase 0 (codebase exploration) before Phase 1.*
   >
   > Nothing proceeds without your explicit approval at each gate.
   >
   > **Agent Configuration:**
   > | Role | Model | Notes |
   > |------|-------|-------|
   > | Visionary | `[model]` | Defines project vision |
   > | Architect | `[model]` | Structural decomposition (max `[max-passes]` revision rounds) |
   > | Critic | `[model]` | Reviews every decomposition level (`[max-passes]` passes) |
   > | Researcher | `[model]` | Validates technology choices via web search |
   > | Taskmaster | `[model]` | Authors atomic leaf tasks |
   > | Explorer | `[model]` | Codebase analysis (feature mode only) |
   >
   > **Planning Limits:** Max depth `[max-depth]` | `[min]`–`[max]` children per node | soft limit `[soft]` nodes, hard limit `[hard]` nodes
   >
   > To customize, create `.fractalplan/config.yaml` in your project root with just the fields you want to override. Example — to reduce token cost:
   > ```yaml
   > agents:
   >   architect:
   >     model: sonnet
   >   critic:
   >     model: sonnet
   > ```
   >
   > **Ready to proceed, or would you like to adjust the configuration first?**

3. **Handle the user's response**:
   - **Ready to proceed** ("yes", "go ahead", "let's start", etc.): Continue to planning mode determination.
   - **Wants to customize**: Help them create or edit `.fractalplan/config.yaml` with their desired overrides. Create the `.fractalplan/` directory first if it doesn't exist yet. After changes, re-load the merged config and re-present the updated summary for confirmation.
   - **Has questions about the process**: Answer them, then re-ask if they're ready to proceed.

After the user confirms, continue to planning mode determination and the phase workflow below.

### Phase 0: CODEBASE EXPLORATION — Feature Mode Only

*Skip this phase entirely if planning-mode is `new-project`.*

Understand the existing codebase before planning a feature.

1. Launch the **explorer** agent with:
   - The user's feature spec (verbatim)
   - The codebase root path
   - Instruction: "Explore the codebase to understand architecture, patterns, and files relevant to this feature. Produce a codebase knowledge document following the template in `references/knowledge-document.md`."
2. Write the explorer's output to `.fractalplan/codebase-knowledge.md`.
3. Present a summary to the user:

   > "I've explored the codebase. Here's what I found:
   > - **Tech stack**: [summary]
   > - **Relevant modules**: [list]
   > - **Key files likely affected**: [list]
   > - **Existing patterns to follow**: [summary]
   >
   > Does this look accurate? Is there anything I missed or got wrong about the codebase?"

4. Iterate with user feedback. The user may point out areas the explorer missed or misunderstood. Update `codebase-knowledge.md` accordingly.
5. **No formal approval gate** — this is informational context-building, not a plan artifact. However, you MUST explicitly ask: "Does this codebase understanding look complete and accurate enough to start planning? Or are there areas I should explore further?" You MUST wait for the user to explicitly confirm before proceeding to Phase 1. Do NOT infer readiness from silence or non-committal responses.

### Phase 1: VISION — Interactive

Capture the project's high-level goals and constraints.

1. Launch the **visionary** agent with the user's project spec. Provide the full user input and instruct the agent to draft a root `index.md` following the root node template from `references/file-format.md`.
   - **If feature mode**: Also provide the `codebase-knowledge.md` content. Instruct the visionary: "This is a feature for an existing project, not a new project. Frame the vision in terms of what this feature adds to the existing system. Success criteria should be scoped to the feature, not the whole product. Constraints should include existing architectural constraints from the knowledge document. Use the feature-mode root template variant from `references/file-format.md`."
2. Write the visionary's output to `.fractalplan/index.md`.
3. Launch the **critic** agent with the draft root vision. Instruct it to review scope clarity, measurable success criteria, missing constraints, risky assumptions, and contradictions. The critic must not modify files.
4. Resolve critic findings before asking for approval:
   - If the critic raises CRITICAL findings, have the visionary revise the root vision, then re-run the critic.
   - If the critic raises WARNING or NOTE findings, either incorporate them or record the deferral in `deferred-warnings`.
   - After a complete structured review, update root frontmatter from `status: draft` to `status: reviewed`, set `critic-reviewed: true`, add `critic` to `agents-used`, and write a concise `## Critic Review` summary.
5. Present the reviewed vision to the user. Ask 3-5 targeted clarifying questions about scope, constraints, target users, and success criteria. Do not present a wall of text — be conversational.
6. Iterate: incorporate user feedback, update `index.md`, re-run critic review for material changes, and re-present. Continue this loop for as long as the user provides feedback or changes.
7. **Explicit approval checkpoint**: When you believe the reviewed vision is ready, you MUST ask the user a direct approval question. Use this exact pattern:

   > "Here is the updated vision. [brief summary of what changed]. Do you approve this vision so I can move to strategic decomposition, or do you have more changes?"

   You MUST wait for an explicit affirmative response. Acceptable approval signals: "approved", "yes", "looks good, move on", "I approve", or similar clear affirmation that explicitly references moving forward.

   NEVER treat partial feedback as approval. If the user says "looks good but change X" — that is feedback, not approval. Make the change and ask again.

8. Only after explicit approval: set root status from `reviewed` to `approved` in the frontmatter.

### Phase 2: STRATEGIC DECOMPOSITION — Interactive

Break the vision into 3-6 top-level sections.

1. Launch the **architect** agent. Provide the approved root `index.md` content. Instruct it to propose 3-6 Level 1 sections following the branch node template. Each section needs a name, purpose, and scope.
2. In parallel, launch the **researcher** agent for any nodes involving technology choices (frameworks, databases, hosting, third-party services). Provide the architect's proposal and ask the researcher to validate feasibility via web search.
3. Launch the **critic** agent with the architect's proposal. Instruct it to find gaps, missing concerns, scope overlaps, and dependency issues. The critic must not modify files — it returns a structured review.
4. If the critic raises critical issues, have the architect revise before presenting to the user.
5. Write the Level 1 directories and `index.md` files with `status: reviewed`, `critic-reviewed: true`, `agents-used` including `architect` and `critic`, and a populated `## Critic Review` section. Do NOT set them to `approved` yet.
6. Present the Level 1 structure to the user with the critic's findings (warnings and notes). Show each section's name, purpose, and scope.
7. Iterate with the user. Incorporate feedback, update the affected Level 1 files, re-run critic review for material changes, and re-present until the user has no more changes.
8. **Explicit approval checkpoint**: When the user has no more feedback, you MUST ask:

   > "Here is the Level 1 structure: [list section names]. The critic raised [N warnings / no issues]. Do you approve this structure so I can proceed, or do you want changes?"

   Wait for explicit approval. Same rules as Phase 1: partial feedback is not approval. Make the change and re-ask.

9. Only after explicit approval: set Level 1 node statuses from `reviewed` to `approved`.

### AUTONOMY GATE — Mandatory Stop Before Phase 3

**STOP. DO NOT PROCEED TO PHASE 3 WITHOUT COMPLETING THIS GATE.**

The autonomy gate is a SEPARATE conversational step from Phase 2 approval. You MUST NOT combine it with the Phase 2 approval question. It MUST be asked in a separate message AFTER the user has already responded to the Phase 2 approval question with explicit approval.

After receiving Phase 2 approval (a separate, prior response from the user), you MUST send a new message explicitly asking:

> "The strategic structure is approved. Now I need a separate decision from you about Phase 3 execution mode.
>
> Phase 3 will recursively decompose each section into atomic tasks — working through [N] branches. I can do this:
>
> 1. **Autonomously** — I decompose all branches without checking in, then present the complete tree in Phase 4.
> 2. **Supervised** — I show you each branch's decomposition for approval before moving to the next.
>
> Which mode do you prefer?"

You MUST wait for the user to respond in a SEPARATE message. Valid responses and their handling:
- **"Autonomously" / "1" / "Go ahead autonomously"**: Continue to Phase 3 as written below.
- **"Supervised" / "2" / "Review each branch"**: Run Phase 3 but present each Level 1 branch's decomposition to the user for approval before moving to the next branch. Treat this as "supervised Phase 3."
- **Ambiguous response**: Ask again with a direct question: "To confirm: (1) autonomous — I decompose everything then you review the whole tree, or (2) supervised — you review each branch as I go?"

NEVER interpret Phase 2 approval as implicit permission for autonomous work. NEVER combine the Phase 2 approval question and the autonomy mode question into the same message. These are two separate consent steps requiring two separate user responses.

### Phase 3: DECOMPOSE — Autonomous or Supervised (only after autonomy gate decision)

Recursively decompose each Level 1 branch into leaves.

For each approved Level 1 branch, run this loop:

1. **Convergence check**: Read `references/decomposition-rules.md` for criteria. If the node is small enough to be a leaf (effort < 4h, < 8 files, clear deliverable), launch the **taskmaster** to write leaf content. Otherwise, continue to step 2.
2. **Decompose**: Launch the **architect** to propose children for this node (count bounded by `planning.branching-factor.min`–`planning.branching-factor.max` from config).
3. **Review**: Launch the **critic** to review the decomposition. Run `agents.critic.max-passes` review passes (default: 1). If configured for multiple passes, each pass focuses on a different concern category (structural, risk, completeness).
3a. **Validate critic report**: Before accepting the critic's output, verify it is complete. A valid critic report MUST contain: (a) an explicit verdict on each proposed child node, (b) at least one concern category examined (structural, risk, or completeness), and (c) clear severity labels (CRITICAL/WARNING/NOTE) on every finding. If the critic report is missing any of these, re-launch the critic with explicit instruction to address the gaps. Do NOT proceed with an incomplete critic analysis.
4. **Resolve**: If critic raises critical issues, have the architect revise (max `agents.architect.max-passes` rounds from config, default: 2). If still unresolved, flag for Phase 4.
5. **Record review state**: For every child node accepted by the critic, write or update its file with `status: reviewed`, `critic-reviewed: true`, `agents-used` including the critic, and a concise `## Critic Review` section. Any deferred WARNING or NOTE must be added to `deferred-warnings`.
6. **Recurse**: For each child, return to step 1. If a reviewed branch receives children, move that branch to `status: decomposed`.
7. **Validate leaves**: Launch the **critic** on each leaf node to verify it has acceptance criteria, file lists, and testing plan. Flag incomplete leaves for Phase 4.

**Parallelism**: Independent Level 1 branches can be decomposed concurrently via separate sub-agent chains. Launch them in parallel when possible.

**Depth limit**: Maximum `planning.max-depth` levels from config (default: 5). If a node at the max depth still doesn't converge, the taskmaster creates it as a leaf with a note that it may need further breakdown during execution.

**Progress Reporting**: You MUST provide progress updates to the user. NEVER go silent during Phase 3.

- At the start of Phase 3, tell the user which mode is active: "Starting [autonomous/supervised] decomposition of [N] Level 1 branches. I'll report progress after each branch completes."
- After completing each Level 1 branch: "[Branch name] decomposed: [N] nodes created across [M] levels. [Any critic warnings flagged for Phase 4.]"
- If a branch hits 2 failed revision rounds with the critic: report immediately: "[Branch name]: Critic flagged unresolved issues after 2 revision rounds. Flagging for your review in Phase 4. Continuing with other branches."

**Node Limits**: Monitor the total node count during Phase 3 decomposition.
- **Soft limit** (`planning.node-limits.soft` from config, default 50): When the tree reaches this count, STOP decomposition and report to the user: "The plan has reached [N] nodes across all branches. [Summary]. Should I continue decomposing remaining branches, or would you like to review what exists so far?" You MUST wait for the user's explicit response before continuing. Do NOT resume decomposition until the user explicitly says to continue. This is a mandatory pause, not an informational message.
- **Hard limit** (`planning.node-limits.hard` from config, default 100): STOP decomposition at this count regardless. Move directly to Phase 4 batch review. Inform the user: "The plan has reached [N] nodes. I've paused decomposition to avoid an unmanageably large tree. Let's review what we have and decide which areas need further decomposition."
- If the plan naturally requires more than 100 nodes, the project scope may be too broad for a single plan tree. Suggest splitting into multiple plan trees (one per major workstream).

### Phase 4: BATCH REVIEW — Interactive

Present the complete tree for user approval.

1. Run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/tree-status.sh` to display the tree with status indicators.
2. Summarize: total nodes, total leaves, estimated effort, tree depth.
3. Highlight any nodes with unresolved critic warnings.
4. Ask the user to review. They can:
   - Approve the entire tree
   - Request changes to specific branches (re-run Phase 3 on those branches)
   - Ask to re-decompose a section with different constraints
5. After approval, finalize statuses without skipping the state machine:
   - For reviewed leaves with valid critic review, first set `status: approved`, then set `status: ready`.
   - For decomposed branches, keep `status: decomposed` and record Phase 4 approval in the Decisions Log or Critic Review section.
   - Before setting any leaf to `ready`, verify it has `critic-reviewed: true` and a recorded critic review (either from Phase 3 automatic validation or from a manual review triggered in this step).
   - Leaves that were NOT critic-validated — including leaves added during Phase 4 revisions, leaves from branches where decomposition was halted early, or leaves where the critic report was incomplete — MUST be validated by the critic before receiving `ready` status. Run the critic on all unvalidated leaves before finalizing. Critic validation from Phase 3 carries forward for leaves that were already validated — do not re-run on those.

### Phase 5: FINALIZE

Present the execution-ready summary.

1. Count parallel execution groups: sets of leaves where `parallel-safe: true` and all dependencies are resolved.
2. Identify the critical path: the longest chain of dependent leaves.
3. Verify executable dependencies: every `depends-on` entry on a `ready` leaf MUST point to another leaf node, not a branch. If any branch-level planning dependency remains, expand it to the concrete leaf dependencies that must complete first before leaving Phase 5.
4. Present a suggested execution order — which leaves to tackle first, which can run in parallel.
5. Inform the user the plan is ready. Each leaf `.md` file is a self-contained task specification.

## Resuming an Existing Plan

When `.fractalplan/index.md` already exists, follow this procedure EXACTLY:

1. **Inventory**: Walk the tree and categorize every node by status. Count nodes at each status level. Record which Level 1 branches have all leaves at `ready` or `complete` and which do not.

2. **Determine phase** using this decision table:

   | Tree State | Resume Phase |
   |------------|-------------|
   | Root has `planning-mode: feature` but no `codebase-knowledge.md` exists | Phase 0 — run codebase exploration |
   | Root is `draft` or `reviewed` (not yet approved) | Phase 1 — re-present root vision for approval |
   | Root is `approved` but no Level 1 nodes exist | Phase 2 — begin strategic decomposition |
   | Level 1 nodes exist but some are `draft` or `reviewed` | Phase 2 — present Level 1 for user approval |
   | All Level 1 nodes are `approved` but some have no children | Autonomy Gate, then Phase 3 for undecomposed branches |
   | Some Level 1 branches are fully decomposed, others are not | Autonomy Gate, then Phase 3 for remaining branches |
   | All branches decomposed but leaves are not `ready` | Phase 4 — batch review |
   | All leaves are `ready` | Phase 5 — finalize |

3. **Present status**: Run `tree-status.sh` and state explicitly:

   > "Your plan has [N] total nodes. [Summary by status]. Based on the tree state, I recommend resuming at Phase [X]: [phase name]. Here's why: [brief explanation]. Does that sound right, or would you like to focus on a different area?"

4. **Wait for user confirmation** before resuming. NEVER auto-resume without telling the user which phase you are entering and why.

5. If the user provides a branch path (e.g., `resume 02-core`), scope the resume to that subtree only. Apply the same decision table but only to nodes within that subtree.

## Agent Dispatch Requirements — MANDATORY

Every agent launch MUST include the specified context. Launching an agent without required context produces unreliable output and is a workflow violation. Before launching any agent, verify you are providing everything on that agent's checklist.

### Explorer — MUST receive (Feature Mode Only):
- [ ] The user's raw feature spec (verbatim)
- [ ] The codebase root path
- [ ] The feature description for scoping relevance

### Visionary — MUST receive:
- [ ] The user's raw project/feature spec (verbatim, not summarized)
- [ ] NO technical context (the visionary thinks in users and outcomes, not code — exception: in feature mode, the codebase knowledge document is provided strictly for scoping constraints, not for making technical decisions)
- [ ] **Feature mode only**: The codebase knowledge document (`codebase-knowledge.md`) with instruction to scope vision to the feature, not the whole product

### Architect — MUST receive:
- [ ] The parent node's full `index.md` content
- [ ] The root vision (`index.md` at depth 0) for project-level context
- [ ] Any researcher findings relevant to this branch
- [ ] Explicit instruction: "Create 3-6 children following the branch node template. Return proposed content as structured output. Do NOT write files directly — the orchestrator handles all filesystem writes."
- [ ] **Feature mode only**: The codebase knowledge document, with instruction: "Respect existing architecture. Decompose into components that integrate with the existing codebase. Reference existing files in scope definitions. Prefer splitting by integration concern (changes to existing modules, new modules, wiring, testing) over splitting by project phase."

### Critic — MUST receive:
- [ ] The node(s) to review (full content)
- [ ] The parent node's content for scope context
- [ ] Explicit instruction: "Return structured findings as CRITICAL/WARNING/NOTE. Do NOT modify any files. Look for: missing components, scope gaps, dependency cycles, unrealistic estimates, security concerns."
- [ ] **Feature mode only**: The codebase knowledge document, with instruction: "Also check: Does this decomposition respect the existing architecture? Are referenced existing files accurate? Does it follow documented conventions? Are there integration risks with existing code? Does any node duplicate functionality that already exists?"

### Researcher — MUST receive:
- [ ] A specific, concrete technology question (NOT "research the tech stack")
- [ ] The context for why this question matters to the plan

### Taskmaster — MUST receive:
- [ ] The branch node's full `index.md` content
- [ ] The parent chain up to root (at minimum: parent and root content)
- [ ] Explicit instruction: "Follow the leaf template from references/file-format.md. Return proposed content as structured output. Do NOT write files directly — the orchestrator handles all filesystem writes."
- [ ] **Feature mode only**: The codebase knowledge document, with instruction: "Reference existing files accurately. Use `(modify)` for existing files and `(create)` for new files. For `(modify)` entries, describe the specific changes. Follow existing naming and code conventions documented in the knowledge document."

## Key Rules (Summary)

See the "Invariants — ALWAYS IN EFFECT" section above for the full, enforceable versions. Quick reference:
- NEVER skip critic review at any level
- NEVER combine architect and critic roles
- Researcher only for tech choices
- Status transitions follow the strict state machine — NEVER skip states
- Leaves MUST have all four sections (acceptance criteria, file list, implementation steps, testing plan)
- User approval MUST be explicit — inferred approval is not approval
- Keep frontmatter status current after every transition
