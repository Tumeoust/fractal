# AGENTS.md

This file provides guidance to Codex when working with code in this repository.

## What This Is

Fractal is currently a Claude Code plugin providing two complementary skills, with a platform-neutral plan tree intended to support a future Codex orchestrator:
- **fractalplan** (`/fractalplan`) — recursively decomposes a project spec into a `.fractalplan/` tree of `.md` files, stopping when each leaf is 1–4 hours of focused work with acceptance criteria.
- **fractalexec** (`/fractalexec`) — consumes that tree, executing leaf tasks wave-by-wave with dependency ordering, independent verification, and troubleshooting retries.

The plugin is installed at `${CLAUDE_PLUGIN_ROOT}` and surfaces as slash commands via `commands/*.md` and skills via `skills/*/SKILL.md`.

## Architecture

### Two-Skill Split

Planning and execution are strictly separated. Fractalplan writes the plan; fractalexec reads it and writes code. Fractalexec never modifies plan content — it only sets `status: complete` in leaf frontmatter. If a plan is wrong, execution stops and directs back to fractalplan.

### Agent System

Nine specialized agents live in `agents/*.md`. Each is a subagent prompt template dispatched by the orchestrating skill. Agent models, prompt files, iteration counts, and pipeline hooks are all configurable via `fractal.config.yaml` (see Configuration below).

**Planning agents** (fractalplan):
- `explorer` — Phase 0 codebase analysis (feature mode only)
- `visionary` — Level 0 vision capture
- `architect` — Level 1–2 structural decomposition (3–6 children per node)
- `critic` — Mandatory review at every decomposition level; never skipped
- `researcher` — Web-validated technology choice verification only
- `taskmaster` — Atomic leaf task authoring

**Execution agents** (fractalexec):
- `executor` — Implements one leaf task (one agent per leaf, never batched)
- `code-review` — Post-execute hook: reviews code for bugs, security issues, and convention violations before verification
- `verifier` — Independent acceptance criteria checking (separate from executor)
- `troubleshooter` — Diagnoses and minimally fixes verification failures (max 2 rounds)

### Plan Tree Format

Output lives in `.fractalplan/` as a tree of `.md` files with YAML frontmatter. Format spec is in `skills/fractalplan/references/file-format.md`. Key points:
- Branch nodes are directories with `index.md`; leaf tasks are standalone `.md` files
- Naming: `NN-kebab-case` numeric prefixes encode execution order
- Status lifecycle: `draft → reviewed → approved → decomposed|ready → complete`
- Dependencies use relative paths between nodes
- Max depth, branching factor, and node limits are configurable via `fractal.config.yaml`

### Planning Modes

- **New project** — full Phase 1–5 flow
- **Feature mode** — adds Phase 0 (codebase exploration) and a `codebase-knowledge.md` artifact; all agents respect existing architecture

### Execution Model

Wave-based: topologically sort the DAG of `ready` leaves, group into waves. Within waves, `parallel-safe` tasks run concurrently (max configurable via `execution.max-parallel-agents`). Sequential tasks run after parallel ones complete. The per-task pipeline supports configurable hooks: `pre-execute → executor → post-execute → verifier → post-verify`, with custom agents injectable at each hook point.

## Configuration

`fractal.config.yaml` at the plugin root defines all configurable behavior. Per-project overrides go in `.fractalplan/config.yaml` (merged on top — only specified fields override).

What's configurable:
- **Agent models**: Which Claude Code model tier each agent uses (`opus`, `sonnet`, `haiku`)
- **Agent prompts**: Path to each agent's prompt file — swap in custom agents/skills by pointing to any `.md` file
- **Iteration counts** (`max-passes`): Architect revision rounds, critic review passes, troubleshooter retries, verifier passes
- **Planning limits**: Tree depth, branching factor, node count thresholds
- **Execution limits**: Max parallel agents per wave
- **Pipeline hooks**: Inject custom agents at `pre-execute`, `post-execute`, and `post-verify` points in the execution pipeline (e.g., code review, linting, security scanning)

## Key Reference Files

- `fractal.config.yaml` — agent configuration, workflow parameters, pipeline hooks
- `skills/fractalplan/references/decomposition-rules.md` — convergence criteria, branching factor, effort estimation
- `skills/fractalplan/references/file-format.md` — frontmatter schema, templates, dependency syntax
- `skills/fractalexec/references/execution-rules.md` — wave computation, failure handling, retry protocol
- `skills/fractalexec/references/verification-protocol.md` — PASS/PARTIAL/FAIL verdict criteria

## Scripts

Shell scripts in `scripts/` are called by the orchestrator during plan/exec workflows:
- `tree-status.sh` — displays plan tree with status indicators (used in fractalplan Phases 4–5 and resume)
- `exec-status.sh` — displays tree with execution results (used in fractalexec Phase 4 and status/resume)
- `dep-graph.sh` — dependency graph analysis

## Cross-Platform Strategy

The plugin targets Claude Code first, with a future Codex counterpart. The approach is **shared plan tree, platform-specific orchestrators**:

- `.fractalplan/` tree format is the portable contract — pure markdown + YAML frontmatter, no platform coupling
- Each platform gets its own orchestrator that reads/writes the same tree using native mechanisms
- Claude Code orchestrator: `skills/*/SKILL.md` + `Agent` tool with `subagent_type`
- Codex orchestrator: to be built after the Claude Code version is verified working

**What's already platform-agnostic** (no changes needed):
- Plan tree format, status lifecycle, dependency resolution
- Reference docs (decomposition rules, verification protocol, execution rules)
- Configuration structure (`fractal.config.yaml`)
- Critical invariants and approval gates
- Shell scripts (bash, read YAML frontmatter)

**What's Claude Code-specific** (needs a Codex counterpart):
- Agent dispatch via `Agent` tool with `subagent_type` and `model` params
- Tool names in agent frontmatter (`Read`, `Write`, `Edit`, `Bash`, `Glob`, `Grep`, `WebSearch`, `WebFetch`)
- `${CLAUDE_PLUGIN_ROOT}` environment variable
- Skill/command registration (`SKILL.md`, `commands/*.md`)

**Sequencing**: Build and verify the Claude Code version first, then write the Codex orchestrator against the proven plan format.

## Critical Invariants

These rules are enforced across both skills and must never be weakened:
1. Critic review is mandatory at every decomposition level — never skip it
2. Architect and critic are always separate agents — never combine or self-review
3. User approval must be explicit at every gate — inferred/partial approval is not approval
4. The orchestrator never writes project source code — only agents do
5. One executor per leaf — never batch multiple tasks
6. Verification is mandatory before marking complete — executor self-assessment is not sufficient
7. Status transitions follow the strict state machine — never skip states
8. Fractalexec never modifies plan content — only writes `status: complete`
