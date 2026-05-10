# Verification Protocol

## Purpose

Verification is the quality gate between execution and completion. Every task must pass verification before its status is set to `complete`. The verifier agent is a separate perspective from the executor — it checks independently, like a code reviewer who did not write the code.

## What Gets Verified

### 1. Acceptance Criteria (Mandatory)

Every checkbox in the task's "Acceptance Criteria" section is checked individually.

**How to check each type:**

| Criterion Type | Verification Method |
|---------------|-------------------|
| Behavioral ("endpoint returns 200") | Run the code, make the request, check the response |
| Structural ("uses TypeScript strict mode") | Read the config file, check the setting |
| Data ("migration creates users table") | Run the migration, inspect the schema |
| Integration ("connects to Redis on startup") | Start the service, check logs or connection |
| Negative ("rejects invalid email format") | Send invalid input, confirm rejection |
| Performance ("responds in <200ms") | Run benchmark if feasible, or inspect for obvious bottlenecks |

**Rules:**
- Every criterion gets an explicit PASS or FAIL with evidence.
- "I assume it works" is not evidence. Evidence quality is ranked (strongest to weakest):
  1. **Run** — execute the code and observe the result (REQUIRED for behavioral, integration, and negative criteria)
  2. **Read** — inspect the source file and confirm the structural property exists (acceptable for structural and data criteria when running is not feasible)
  3. **Trace** — follow the logic path through the code (acceptable ONLY when both running and reading are insufficient to verify the criterion, e.g., verifying that a code path handles an edge case). Trace-only evidence MUST include the specific file, function, and line range examined.
  
  Always use the strongest feasible evidence level. NEVER use trace-level evidence when run-level or read-level evidence is available.
- If a criterion is untestable in the current environment (e.g., "works in production"), note it as UNTESTABLE rather than guessing.

### 2. File List Compliance (Mandatory)

Check that every file in "Files to Create/Modify" was handled:

- **Create** files: Must exist, be non-empty, and contain relevant content.
- **Modify** files: Must have been changed (diff against pre-execution state if available), and the changes must be relevant to the task.
- **No phantom files**: The executor should not have created significant files not listed in the spec. Minor additions (e.g., a `.gitkeep`) are acceptable. New source files not in the spec are a deviation worth noting.

### 3. Testing Plan (Mandatory)

Execute the tests specified in the task's "Testing" section:

- **Unit tests**: Run them. Report pass/fail counts.
- **Integration tests**: Run them if the environment supports it. If not, note as SKIPPED with reason.
- **Manual checks**: Perform them and document what you observed.

**Rules:**
- Tests must actually run, not just exist as files.
- A test that exists but is skipped/pending does not count as passing.
- If the test framework is not set up, that is itself a failure (the task should have set it up or listed it as a dependency).

### 4. Dependency Compliance (When applicable)

If the task listed dependencies (packages, services):
- Packages should be installed (check `package.json`, `requirements.txt`, `go.mod`, etc.).
- Services should be accessible (or noted as environment prerequisites).

## Verdict Criteria

### PASS — All of:
- Every acceptance criterion: PASS or UNTESTABLE (with justification)
- File list: Complete (all files exist/modified as specified)
- Tests: All pass (or SKIPPED with valid reason — environment limitation, not laziness)
- No critical deviations from spec

### PARTIAL — Any of:
- 50-99% of acceptance criteria pass
- Tests have mixed results (some pass, some fail)
- Files exist but content is incomplete
- Minor deviations that affect functionality

### FAIL — Any of:
- Less than 50% of acceptance criteria pass
- Critical tests fail
- Key files are missing
- Major deviations from spec
- Code does not compile or run

## Re-verification After Troubleshooting

When re-verifying after the troubleshooter applies a fix:

1. **Re-check failing criteria**: The primary goal — do the previously-failing criteria now pass?
2. **Regression check**: Do previously-passing criteria still pass? The troubleshooter's fix must not break other things.
3. **Re-run tests**: Run the full test suite, not just the previously-failing tests.
4. **Updated verdict**: Issue a new PASS/PARTIAL/FAIL based on the complete picture.

## Re-verification on Demand (`fractalexec verify`)

When the user requests re-verification of an already-completed task:

1. Check the task's acceptance criteria against the **current** codebase state (not the state at execution time).
2. Run the testing plan against the current code.
3. Report any criteria that now fail (possible regression from later tasks or manual edits).
4. Do NOT change the task's `status` — this is informational only. If criteria fail, the user decides what to do.

## Edge Cases

### Criteria that depend on other tasks
Some acceptance criteria may reference behavior that depends on other tasks (e.g., "login page redirects to dashboard" requires both login and dashboard tasks). If the dependency task is also in the current wave or a future wave:
- Check what you can check (e.g., the redirect target is configured, even if the dashboard page does not exist yet)
- Mark criteria as PARTIAL with note: "Full verification requires task [X] to be complete"

### Flaky tests
If a test fails intermittently:
- Run it 3 times. If it passes 2/3, mark as PASS with a note about flakiness.
- If it fails 2/3 or 3/3, mark as FAIL.

### No test framework
If the project has no test framework set up and the task did not include "set up testing framework" in its implementation steps:
- Manual verification of acceptance criteria is acceptable.
- Note the gap: "No test framework available. Verified acceptance criteria via code inspection and manual execution."

### Large test suites
If running the full test suite takes an unreasonable amount of time:
- Run the task-specific tests.
- Run a quick smoke test of the broader suite.
- Note: "Full suite not run due to time. Task-specific tests pass."
