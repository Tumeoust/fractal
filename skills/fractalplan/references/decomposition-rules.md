# Decomposition Rules

## Convergence Criteria

A node is a **leaf** (stop decomposing) when ALL of:

1. **Effort-bounded**: Estimated at 1-4 hours of focused work
2. **Scope-clear**: A single developer could complete it without asking clarifying questions
3. **File-bounded**: Touches at most 5-8 files
4. **Test-definable**: Acceptance criteria can be written as concrete checkboxes
5. **Context-independent**: Can be understood without reading sibling nodes (only declared dependencies)

A node MUST be **split further** if ANY of:

1. Estimated effort exceeds 4 hours
2. Requires decisions that have not yet been made
3. Touches more than 2 unrelated subsystems
4. An implementer would need to ask "how should I..." questions
5. Contains both infrastructure and application logic

## Branching Factor

- **Target**: 3-6 children per node
- **Minimum**: 3 — fewer means the parent scope was too narrow (merge upward or reconsider)
- **Maximum**: 6 — more means children are too granular for this level (push detail to next level)
- If a node naturally has 7+ concerns, group related ones into intermediate branch nodes

## Depth Guidelines

- **Level 0** (root): Vision, goals, success criteria. One node.
- **Level 1**: Major project phases or domains (3-6 nodes). Examples: Foundation, Core Features, Delivery.
- **Level 2**: Subsystems or feature groups within each phase. Examples: Tech Stack, Authentication, API Layer.
- **Level 3+**: Specific tasks or component implementations. These are typically leaves.
- **Maximum depth**: 5 levels. If deeper decomposition seems needed, the parent scope is probably too broad.

## Decomposition Patterns

### By Domain
Split by functional area: frontend, backend, data layer, infrastructure.
Best for: Full-stack applications with clear layer boundaries.

### By Feature
Split by user-facing feature: auth, search, payments, notifications.
Best for: Feature-rich applications where features are largely independent.

### By Phase
Split by build order: scaffolding, core, integration, polish, deployment.
Best for: Greenfield projects where order of construction matters.

### Hybrid
Most real projects use a mix. Level 1 is often by phase, Level 2 by domain or feature.

## Feature-Scoped Decomposition (Feature Mode)

When decomposing a feature for an existing codebase, the decomposition patterns change:

**Level 1 splits by integration concern, not project phase.** A feature typically does not need "Foundation" or "Delivery" phases since those already exist. Instead, Level 1 sections might be:
- Changes to existing modules (grouped by module)
- New modules to create
- Integration/wiring between new and existing code
- Testing and validation

**Convergence criteria adjustment**: In feature mode, the "File-bounded" criterion (touches at most 5-8 files) applies to files the *task* will modify, not all files that exist in the module. A task that modifies 2 existing files and creates 1 new file is appropriately scoped even if the module it lives in contains 50 files.

**Dependency awareness**: Feature tasks often depend on the existing codebase state. These are *implicit* dependencies (not tracked in `depends-on`) because the existing code is assumed stable. Only dependencies *between plan nodes* go in `depends-on`.

## Cross-Cutting Concerns

These do NOT get their own top-level branch. Instead:

### Testing
- Each leaf node includes its own Testing section (unit, integration, manual)
- A final top-level node for E2E/integration testing only if needed
- The critic agent verifies every leaf has a testing plan

### Documentation
- Each branch node documents its architecture in Architecture Notes
- User-facing documentation gets a dedicated leaf task only if the project requires it

### Security
- The critic agent checks every node for security implications
- Auth-related, user-data, or external-API nodes get explicit security notes
- A dedicated security review leaf task is added when the project handles sensitive data

### CI/CD and Deployment
- Gets its own Level 1 branch when relevant (e.g., "05-delivery")
- For simple projects, deployment is a leaf task under the final phase

## Dependency Rules

### Valid Dependencies
- Sibling nodes (same parent): `01-setup` depends on nothing, `02-feature` depends on `01-setup`
- Cousin nodes (different parents, same grandparent): `02-core/01-auth` depends on `01-foundation/01-tech-stack`
- Cross-branch leaf dependencies: `03-delivery/01-deploy.md` depends on `02-core/04-api-contract/03-openapi-schema`
- Branch-level planning dependencies may appear on branch nodes while planning, but Phase 5 must expand them into concrete leaf dependencies before any affected leaf is marked `ready`

### Invalid Dependencies
- Circular: A depends on B depends on A
- Self-referential: A depends on A
- Upward: A child depending on its own parent (implicit — parent must decompose before children exist)
- Executable leaf depending on a branch directory or `index.md` instead of a concrete leaf task

### Dependency Detection
The critic agent checks for:
1. Circular dependency chains (traverse the graph)
2. Missing dependencies (a task references files that another task creates, but no dependency declared)
3. Over-constraining (unnecessary dependencies that block parallelism)

## Effort Estimation Guidelines

| Effort | Meaning | Typical Scope |
|--------|---------|---------------|
| 30m | Sub-leaf — merge with siblings | Config change, single file edit. Too small for a standalone leaf; combine with related tasks to reach the 1h minimum. |
| 1h | Small (leaf minimum) | Single component, 1-2 files |
| 2h | Medium | Feature slice, 2-4 files, some testing |
| 3h | Large | Multi-file feature, integration points |
| 4h | Maximum for a leaf | Complex feature, 5-8 files |
| >4h | Must decompose further | — |

## Phase 3 Decomposition Behavior

During recursive Phase 3 decomposition (Level 1+ → leaves):

Decomposition proceeds level-by-level within each branch. Complete ALL siblings at the current level before recursing into any child. The sequence for each branch is:

1. The architect proposes children for the current node (all siblings at the next level)
2. The critic reviews the proposed siblings immediately
3. If critic raises **critical** issues: architect revises the sibling set (max 2 rounds)
4. If critic raises **warnings** or **notes**: the architect MUST acknowledge each warning with a one-line response stating whether it will be addressed now (with a brief fix) or deferred to Phase 4 (with justification for why deferral is safe). Unacknowledged warnings are treated as unresolved critical issues. After acknowledgment, proceed to the next step. All deferred warnings MUST appear in the node's frontmatter `deferred-warnings` field for Phase 4 review.
5. If 2 revision rounds fail to resolve critical issues: stop decomposing that branch, flag for user intervention
6. Once all siblings at this level are accepted, recurse into each sibling that is not yet a leaf (apply this same sequence to each)
7. Independent Level 1 branches decompose in parallel via sub-agents when the selected Phase 3 mode allows it

## Aggregate Limits

Individual branching factor (3-6) and depth (max 5) constraints are necessary but not sufficient. The following aggregate limits apply to the entire tree:

- **Soft limit**: 50 nodes total. Triggers a mandatory user check-in during Phase 3. The orchestrator MUST pause and ask if the user wants to continue.
- **Hard limit**: 100 nodes total. Forces immediate stop of Phase 3 and transition to Phase 4 batch review.
- **Rationale**: A human cannot meaningfully review more than ~50-100 items in a single session. Larger plans should be split into separate plan trees (one per major workstream).
