# Fractal

Fractal is a Claude Code plugin for turning a rough software idea into an executable markdown plan, then implementing that plan task by task.

It provides two slash-command skills:

- `/fractalplan` recursively decomposes a project or feature spec into a `.fractalplan/` tree. Planning stops when each leaf task is roughly 1-4 hours of focused work and includes acceptance criteria, file scope, implementation steps, and a testing plan.
- `/fractalexec` consumes that tree, computes dependency-ordered execution waves, runs one executor per leaf task, verifies acceptance criteria independently, and retries failures through a troubleshooter.

## Best Fit

Fractal is most useful for fresh projects, substantial feature additions, and work that benefits from a deliberate planning pass before implementation. It is intentionally not a silent one-shot system: user approval gates are part of the workflow, and reviewing the plan before execution is expected.

For existing codebases, use feature mode. Fractal first builds `.fractalplan/codebase-knowledge.md` so later planning agents can respect the current architecture, conventions, and file layout.

## Workflow

1. Run `/fractalplan <project-or-feature-spec>`.
2. Choose whether the plan is for a new project or an existing-codebase feature.
3. Review and approve the vision, strategic decomposition, autonomy mode, and final task tree.
4. Run `/fractalexec plan` to preview execution waves, or `/fractalexec run` to start execution.
5. Choose full-auto, wave-by-wave, or task-by-task execution.

## Configuration

Defaults live in `fractal.config.yaml`. Per-project overrides go in `.fractalplan/config.yaml` and are merged on top of the defaults.

Configurable areas include:

- Agent prompt files and model tiers (`opus`, `sonnet`, `haiku`)
- Architect, critic, verifier, and troubleshooter pass counts
- Planning depth, branching factor, and node limits
- Execution parallelism
- Pipeline hooks such as post-execution code review

Example override:

```yaml
agents:
  architect:
    model: sonnet
  critic:
    model: sonnet
execution:
  max-parallel-agents: 3
```

## Requirements

The helper scripts are Bash scripts and expect a Bash-capable environment. The plan format itself is plain Markdown plus YAML frontmatter, so the `.fractalplan/` tree is portable even when the orchestrator implementation is platform-specific.

## Status

The current implementation targets Claude Code. The shared plan tree and reference docs are intended to support a future Codex orchestrator without changing the plan format.
