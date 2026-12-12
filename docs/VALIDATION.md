# Svar 0.8.0 validation

Measured 2026-12-12. Interpreter SHA-256: bfe1056272dfe1b7da3420f210146cb16c61f672680d28513a2123c15918da4c

## Functional suites

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh (final snapshot) | 233 passed, 0 failed, 2 skipped | 168 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed |
| tests/l4-resume.sh | 101 passed, 0 failed | 101 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | 207 passed, 0 failed, 27 skipped | 161 passed, 0 failed, 6 skipped |

The final snapshot includes one additional readiness-deadline assertion after the nopython runs.
Those counts describe their actual runs, not an inferred rerun.
Windows native-parent tests used PowerShell 5.1.26100.9818, Python 3.14.7 and Node v22.23.2.
Two native cases are skipped because the tested parent's serialization preserves that value.
The I/O suite skips its FIFO/symlink cases on Windows. The no-Python suite reports all Python-specific skips.

## Mutation checks

Each mutation is generated from the same frozen interpreter. The changed file must differ and parse.
A passing mutation means the regression test failed with a named assertion. Harness timeouts or crashes are
inconclusive and make the runner fail. SVAR_FAIL_FAST=1 closes a mutated test at its first detected regression.

| Platform | Mutations | Detected by failing tests | Expected platform-inapplicable survivors | Unexpected survivors |
|---|---:|---:|---:|---:|
| Windows | 64 | 63 | 1 | 0 |
| Linux | 64 | 55 | 9 | 0 |

The serve_orphan mutation initially survived due to asynchronous guard cleanup. A separate service-cleanup.sh test now uses a TERM-ignoring child and checks that cleanup completes before return. Both OSes passed the baseline and failed the mutant; these rechecks replace that survivor in the table.

The expected exceptions are explicit in tests/mutate.sh: Windows no_link; Linux
wsl_argv, space_class, no_edge, no_native, no_hop, path_raw, clip_units, arr_copy, wpath_c.
An applicable exception can still be detected by another assertion; it need not survive.

The first high-concurrency run was discarded: some tests timed out, and the runner was edited while running.
The reported mutation counts are from the subsequent immutable snapshot, two groups per OS. The last three Windows cases were resumed separately after the batch time limit, using the same snapshot. The final test-fixture cleanup change was also checked with six service cases on each OS (all passed).

## Independent review and host integration

A separate reviewer reproduced three release blockers, then re-ran their cases against the fixes on both OSes:

- readiness checks must respect their remaining deadline, including read and TERM-ignoring checks;
- process-substitution scripts must execute their captured bytes, not re-read a consumed pipe;
- plain Bash files must not reuse a result from a different path or from earlier self-inspected bytes.

All three rechecks passed. Plain files execute afresh under --again.
The FIO adapter's nine tests passed. A live native-tool call also passed parallel steps, fan-out,
write/read-back and service startup/shutdown. The first live test omitted a file dependency and failed;
the corrected test explicitly referenced the writer's output, as required by the language.

## Reproduce

Run the commands in README section 11. Mutations use tests/mutate.sh; subsets can be selected with SVAR_MUT.
Full output and run records are retained by svar. A test count is not a promise of universal Bash compatibility.
The tested service cleanup covers the managed group, not descendants that deliberately leave it.
