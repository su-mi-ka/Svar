# Svar 0.10.0 validation

Measured 2026-12-13. Interpreter SHA-256: 938124f39fbfd58853cc1eb32107c642efa0040d534ad0bb2aef4e1211e64425

Every number below was copied from a run of that interpreter (`bin/svar` of this commit, unchanged between the runs).
Nothing from the 0.9.0 record is carried over.

## Functional suites

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 259 passed, 0 failed, 2 skipped | 194 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed, 0 skipped |
| tests/l4-resume.sh | 101 passed, 0 failed | 101 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | 234 passed, 0 failed, 27 skipped | 188 passed, 0 failed, 6 skipped |
| tests/service-cleanup.sh | passed | passed |
| tests/serve-marks.sh | exit 0 | exit 0 |

The suites ran at the same time on each OS (Git Bash and WSL also at the same time).
Windows native-parent tests used PowerShell 5.1.26100.9818, Python 3.14.7 and Node v22.23.2. Two native cases are
skipped because the tested parent's serialization preserves that value. The I/O suite skips its FIFO/symlink cases on
Windows. The no-Python suite reports all Python-specific skips. tests/l6-review.sh is sourced by tests/test.sh.

Before the final run, one assertion added for 0.10.0 failed on WSL: brief_superset expected `"wrote":31`, but the
file `page` writes holds the platform name, so its size differs (15 bytes on WSL). The assertion now checks that
`wrote` is a byte count without a fingerprint. The interpreter did not change.

## Mutation checks

Each of the 84 mutations is generated from the same interpreter; the changed file must differ and parse.
SVAR_FAIL_FAST=1 stops a mutated run at its first failing assertion. Windows ran four `tests/mutate.sh` at once
(21 mutations each); WSL ran two at once (42 each).

| Platform | Mutations | Detected by failing tests | Expected platform-inapplicable survivors | Unexpected survivors | Inconclusive |
|---|---:|---:|---:|---:|---:|
| Windows | 84 | 83 | 1 | 0 | 0 |
| Linux | 84 | 75 | 9 | 0 | 0 |

The expected exceptions are explicit in tests/mutate.sh: Windows no_link; Linux
wsl_argv, space_class, no_edge, no_native, no_hop, path_raw, clip_units, arr_copy, wpath_c.

New in 0.10.0:

| Mutation | What it breaks |
|---|---|
| brief_hide_failed | hides output although a line that read it failed |
| brief_order_counts | counts order alone (`.`) as reading the output |
| brief_state_counts | counts `{name.state}` alone as reading the output |
| brief_emit_early | prints a line before the lines that read it have ended |
| brief_keep_allow | keeps `allow` on lines that are not ok |
| brief_full_not_ok | prints lines that are not ok in the default form |
| brief_no_actor | drops the actor from the brief summary |
| brief_items_full | prints the item breakdown although every item was ok |
| brief_wrote_full | prints the write fingerprint |
| brief_cwd_always | prints `cwd` although it is where the run started |

## Size

The seeds of the 2026-12-13 instructions, `SVAR_LANG=en`, Windows Git Bash. Byte counts include the final newline
(`| wc -c`). 0.8.0 is a55f2e0 (9d3ace4e…), 0.9.0 is 9357e88 (1f90fa58…).

| Run | 0.8.0 default | 0.9.0 `--brief` | 0.10.0 default | 0.10.0 `--brief` |
|---|---:|---:|---:|---:|
| `-c 'echo hi'` | 446 | 143 | 446 | 146 |
| two-line pipe script | 8,024 | 203 | 8,024 | 243 |
| examples/superset.svar | 2,745 | 787 | 2,745 | 819 |
| seed handoff_fail | 788 | 485 | 788 | 381 |
| seed order_only | 644 | 200 | 644 | 189 |
| nine-line script with six failing lines | 2,812 | 2,115 | 2,812 | 1,375 |

0.10.0 `--brief` is larger than 0.9.0 where output is hidden: `out_path` is the whole path (on Windows
`C:/Users/…/Temp/svar.XXXXXX/N.out`), where 0.9.0 gave only the file name. In handoff_fail and order_only 0.10.0 prints
outputs that 0.9.0 hid, and the lines are still shorter, because lines that are not ok lose six fields.

Not measured for this interpreter: the speed seeds (wave, chain). The scheduler did not change from 0.9.0.

## Reproduce

Run the commands in README section 11. Mutations use tests/mutate.sh; subsets can be selected with SVAR_MUT.
A test count is not a promise of universal Bash compatibility.

Not run before release: the FIO host adapter tests against this interpreter (their environment pins the bundled
copy). They are run after the bundled copy is replaced.
