# Plan Tree File Format Specification

## Directory Structure

The plan tree lives at `.fractalplan/` in the project root. Every node is either:
- A **directory** containing an `index.md` (branch or root node)
- A standalone **`.md` file** (leaf task)

```
.fractalplan/
├── index.md                    # Root node (type: root)
├── 01-section-name/
│   ├── index.md                # Branch node (type: branch)
│   ├── 01-subsection/
│   │   ├── index.md            # Deeper branch
│   │   ├── 01-task-name.md     # Leaf task (type: leaf)
│   │   └── 02-task-name.md     # Leaf task
│   └── 02-subsection/
│       └── index.md            # Could be leaf-level branch
└── 02-section-name/
    └── index.md
```

### Naming Conventions
- Directories: `NN-kebab-case-name/` (numeric prefix for ordering)
- Leaf files: `NN-kebab-case-name.md`
- Branch markers: always `index.md`
- Numeric prefixes start at `01` and encode suggested execution order within siblings

## Frontmatter Schema

Every `.md` node has YAML frontmatter. Fields vary by node type.

### All Nodes (required)

```yaml
---
type: root | branch | leaf       # Node type
title: "Human-readable title"    # Displayed in tree views
status: draft                    # Current lifecycle state
depth: 0                         # Level in tree (root = 0)
agents-used: []                  # Which agents contributed
---
```

### Root Node (additional fields — feature mode)

```yaml
planning-mode: new-project | feature    # How this plan was initiated
codebase-root: "/path/to/project"       # Feature mode only: path to existing codebase
```

### Branch Nodes (additional fields)

```yaml
depends-on: []                   # Relative paths to prerequisite nodes
```

### Leaf Nodes (additional fields)

```yaml
depends-on: []                   # Relative paths to prerequisite nodes
parallel-safe: true              # Can run concurrently with other leaves
estimated-effort: "2h"           # Human-readable effort estimate
```

## Status Lifecycle

```
draft → reviewed → approved → decomposed (branch) or ready (leaf) → complete
```

| Status | Meaning | Who sets it |
|--------|---------|-------------|
| `draft` | Initial content written | Agent (visionary/architect/taskmaster) |
| `reviewed` | Critic has challenged it | Critic agent |
| `approved` | User has signed off | Orchestrator after user approval |
| `decomposed` | Children created | Orchestrator after architect creates children |
| `ready` | Leaf task, fully specified | Orchestrator after critic validates leaf |
| `complete` | Work done | User/executor marks during implementation |

### Status Transition Enforcement

The lifecycle is a strict state machine. The following transitions are the ONLY valid transitions:

| From | To | Required Condition |
|------|----|--------------------|
| `draft` | `reviewed` | Critic agent has returned a structured review for this node |
| `reviewed` | `approved` | User has given explicit verbal approval in the conversation |
| `approved` | `decomposed` | Child nodes have been created in the filesystem |
| `approved` | `ready` | Node is a leaf AND critic has validated leaf completeness |
| `reviewed` | `decomposed` | Phase 3 autonomous mode only: branch created children during auto-decompose |
| `ready` | `complete` | Implementation is done (set by user/executor, NOT the planner) |

**Invalid transitions** (NEVER do these):
- `draft` → `approved` (skips critic review)
- `draft` → `ready` (skips both review and approval)
- `draft` → `decomposed` (skips review and approval)
- `reviewed` → `ready` (skips user approval for non-Phase-3 nodes)

**Phase 3 exception**: During autonomous decomposition (Phase 3), the `reviewed → approved` transition is deferred to Phase 4 batch review, since Phase 3 has no user interaction. Nodes in Phase 3 transition through: `draft` → `reviewed` → `decomposed` (for branches that get children) or remain at `reviewed` (for leaves, which await Phase 4 batch approval to reach `ready`). The `approved` status is set only after the user reviews in Phase 4.

## Templates

### Root Node Template

```markdown
---
type: root
title: "Project Name"
status: draft
depth: 0
agents-used: [visionary]
---

# Project Name

## Vision
What this project achieves and why it matters.

## Success Criteria
- [ ] Measurable outcome 1
- [ ] Measurable outcome 2
- [ ] Measurable outcome 3

## Constraints
- Timeline: ...
- Team: ...
- Technical: ...

## Target Users
Who benefits and how.

## Decisions Log
| Decision | Rationale | Agent | Date |
|----------|-----------|-------|------|
```

### Root Node Template (Feature Mode Variant)

```markdown
---
type: root
title: "Feature Name"
status: draft
depth: 0
planning-mode: feature
codebase-root: "/path/to/project"
agents-used: [explorer, visionary]
---

# Feature: Feature Name

## Vision
What this feature adds to the existing system and why it matters.

## Existing System Context
Brief description of the system this feature is being added to.
(Reference: ./codebase-knowledge.md for full details)

## Success Criteria
- [ ] Feature-scoped measurable outcome 1
- [ ] Feature-scoped measurable outcome 2
- [ ] Feature-scoped measurable outcome 3

## Constraints
- **Existing architecture**: Must integrate with [existing patterns]
- **Existing conventions**: Must follow [documented conventions]
- Timeline: ...
- Team: ...

## Target Users
Who benefits and how this changes their experience with the existing product.

## Decisions Log
| Decision | Rationale | Agent | Date |
|----------|-----------|-------|------|
```

### Branch Node Template

```markdown
---
type: branch
title: "Section Name"
status: draft
depth: 1
depends-on: []
agents-used: [architect]
---

# Section Name

## Purpose
What this section covers and why it exists as a separate concern.

## Scope
- **Included:** ...
- **Excluded:** ...

## Architecture Notes
Key design decisions and rationale for this subsystem.

## Research Findings
Validated technical choices (populated by researcher agent).

## Critic Review
Issues raised and how they were addressed.

## Children
1. **01-child-name** — Brief description
2. **02-child-name** — Brief description
3. **03-child-name** — Brief description
```

### Leaf Node Template

```markdown
---
type: leaf
title: "Task Name"
status: draft
depth: 2
depends-on: []
parallel-safe: true
estimated-effort: "2h"
agents-used: [taskmaster]
---

# Task Name

## Task
Clear, one-paragraph description of what to build.

## Acceptance Criteria
- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3

## Files to Create/Modify
- `path/to/file.ts` (create) — purpose
- `path/to/existing.ts` (modify) — what changes

## Implementation Steps
1. Step 1
2. Step 2
3. Step 3

## Dependencies
- Packages: ...
- Services: ...

## Testing
- Unit: ...
- Integration: ...
- Manual: ...

## Notes
Context, gotchas, or caveats.
```

**Feature Mode Note**: In feature plans, the "Files to Create/Modify" section is especially important. Use `(modify)` for existing files and `(create)` for new files. For `(modify)` entries, describe what specifically changes in the file (e.g., "Add notification handler to the existing event dispatcher"). The explorer's codebase knowledge document should be consulted to verify file paths are accurate.

## Dependency References

Dependencies use relative paths from the node's location:

```yaml
# From .fractalplan/02-core/01-auth/01-setup.md
depends-on:
  - ../../01-foundation/01-tech-stack/01-choose-frontend
  - ../../01-foundation/02-project-setup
```

Rules:
- Path points to the node (directory name for branches, filename without `.md` for leaves)
- No circular dependencies allowed
- Dependencies should reference sibling or cousin nodes, not deeply nested cross-tree paths
