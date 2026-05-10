# Codebase Knowledge Document Format

## Purpose

This document captures what the explorer agent learned about an existing codebase before feature planning begins. It provides context to all downstream agents (visionary, architect, critic, researcher, taskmaster) so they can plan a feature that fits naturally into the existing project.

## File Location

Written to: `.fractalplan/codebase-knowledge.md`

This file has NO frontmatter — it is not a plan node. It is a reference document that exists alongside the plan tree.

## When It Is Created

Phase 0 (Codebase Exploration) produces this document. It only exists in feature-mode plans.

## Template

```markdown
# Codebase Knowledge: [Project Name]

## Project Overview
- **Language(s)**: ...
- **Framework(s)**: ...
- **Package manager**: ...
- **Repository root**: ...
- **Entry point(s)**: ...

## Architecture Summary
High-level description of how the codebase is organized. How do requests flow through the system? What are the major layers or boundaries? (2-3 paragraphs max)

## Directory Structure
Top-level directory map with brief purpose annotations.
```
project-root/
├── src/           # Application source
├── tests/         # Test suite
├── config/        # Configuration files
└── ...
```

## Key Modules Relevant to Feature
For each module/directory relevant to the planned feature:

### [Module Name]
- **Path**: `src/module/`
- **Purpose**: What this module does
- **Key files**:
  - `file.ts` — one-line description
  - `other.ts` — one-line description
- **Patterns**: How this module is structured (e.g., "controller-service-repository pattern")
- **Integration points**: How other modules interact with this one

(Repeat for each relevant module. Focus on what matters for the feature — do not catalog the entire codebase.)

## Existing Infrastructure to Reuse
List only what exists and is relevant. Omit sections that don't apply.

- **Authentication**: [description and location]
- **API layer**: [description and location]
- **Database/ORM**: [description and location]
- **State management**: [description and location]
- **Testing setup**: [description and location]
- **Logging/monitoring**: [description and location]
- **Build system**: [description and location]

## Conventions
- **File naming**: ...
- **Code style**: ...
- **Testing pattern**: ...
- **Import style**: ...
- **Error handling**: ...

## Files Likely to Be Modified
Based on the feature spec, these existing files will probably need changes:
- `path/to/file.ts` — Reason this file is relevant
- `path/to/other.ts` — Reason this file is relevant

## Constraints from Existing Code
- [Architectural constraints the new feature must respect]
- [Existing patterns it should follow]
- [Known tech debt or limitations that affect the feature]

## Dependencies and Versions
Key dependency versions that may affect feature decisions.
```

## Usage by Downstream Agents

| Agent | How it uses the knowledge document |
|-------|-----------------------------------|
| **Visionary** | Scopes the vision to the feature, references existing system context, includes architectural constraints |
| **Architect** | Splits by integration concern, references real file paths, reuses existing infrastructure |
| **Critic** | Verifies path accuracy, convention compliance, integration risks, no duplication of existing functionality |
| **Researcher** | Checks compatibility with existing dependency versions |
| **Taskmaster** | Uses accurate paths, marks create/modify explicitly, follows existing naming conventions |
