# Svar 0.11.0 validation

Measured 2026-12-13. Interpreter SHA-256: 34fcb1bff62d43b0b4f76578b8c7d12dea4c441096c1e22374ac6d4f614d6dcb

Every number below was copied from a run of that interpreter (`bin/svar` of this commit, unchanged between the runs).
Nothing from the 0.10.0 record is carried over.

## Functional suites

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 269 passed, 0 failed, 2 skipped | 204 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed, 0 skipped |
| tests/l4-resume.sh | 104 passed, 0 failed | 104 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | 244 passed, 0 failed, 27 skipped | 198 passed, 0 failed, 6 skipped |
| tests/service-cleanup.sh | passed | passed |
| tests/serve-marks.sh | exit 0 | exit 0 |

All eight suites ran at the same time on each OS, and Git Bash and WSL also at the same time.
Windows native-parent tests used PowerShell 5.1.26100.9818, Python 3.14.7 and Node v22.23.2. Two native cases are
skipped because the tested parent's serialization preserves that value. The I/O suite skips its FIFO/symlink cases on
Windows. The no-Python suite reports all Python-specific skips. tests/l6-review.sh is sourced by tests/test.sh.

## Mutation checks

Each of the 92 mutations is generated from the same interpreter; the changed file must differ and parse.
SVAR_FAIL_FAST=1 stops a mutated run at its first failing assertion.

| Platform | Mutations | Detected by failing tests | Expected platform-inapplicable survivors | Unexpected survivors | Inconclusive |
|---|---:|---:|---:|---:|---:|
| Windows | 92 | 91 | 1 | 0 | 0 |
| Linux | 92 | 83 | 9 | 0 | 0 |

The expected exceptions are explicit in tests/mutate.sh: Windows no_link; Linux
wsl_argv, space_class, no_edge, no_native, no_hop, path_raw, clip_units, arr_copy, wpath_c.

How the Windows numbers were reached, in order:

1. All 92 ran as five `tests/mutate.sh` at once, while WSL ran its own four. 85 were red and 7 stopped at the
   240-second limit of a mutated run (timeout_no_kill, no_link, brief_all, brief_keep_allow, brief_hide_failed,
   brief_no_full, brief_state_counts). Those 7 were inconclusive, not red.
2. The 7 ran again as three groups at once. Six settled (no_link green, as expected; five red). timeout_no_kill
   survived.
3. timeout_no_kill removes `-k 1` from `timeout`. The only test that saw it was timeout_unknown, which times a
   `sleep 5`. On Windows `sleep` stops on TERM, so with or without `-k` that line returned in 1.1 to 1.3 seconds
   (measured three times each with this interpreter and with 0.10.0, both before and after the mutation). The earlier
   red on Windows depended on load. A test was added, timeout_kills_term_ignoring_child: a line that ignores TERM
   (`trap '' TERM; sleep 5`) under `@timeout(1)`. With `-k 1` it returned in 2.3 seconds, without it in 5.2 seconds.
4. With that test, timeout_no_kill is red on Windows and on Linux. no_link was run again and is green on Windows,
   as expected; the nine Linux survivors were run again and are still the expected nine.

The other 90 mutations were not run again after the test was added. A test that is added can only make more of them
fail, so their red results stand. The functional suites above already include the added test.

New in 0.11.0:

| Mutation | What it breaks |
|---|---|
| again_upstream | reuses results below a line with side effects that ran again |
| again_upstream_wait | starts a read-only line again before the lines above it have finished |
| again_upstream_skip | counts a skipped line above as having run again |
| again_upstream_write | counts a `write` that kept the same bytes as having run again |
| again_stale_rc | ends with 0 although a result was kept as `unknown` |
| reply_stale_cause | names the stale line without the line above that ran again |
| reply_noisy | puts a line that exited 0 with stderr and no success condition under "Completed" |
| serve_probe_silent | leaves `err` empty when a `@serve` was not ready |

## Not measured for this interpreter

The reply sizes and the speed seeds (wave, chain). 0.11.0 does not change the scheduler or the `--brief` rules;
the reply can be longer by the added groups (stale lines, exit 0 with stderr).

## Reproduce

Run the commands in README section 11. Mutations use tests/mutate.sh; subsets can be selected with SVAR_MUT.
A test count is not a promise of universal Bash compatibility.

Not run before release: the FIO host adapter tests against this interpreter (their environment pins the bundled
copy). They are run after the bundled copy is replaced.
