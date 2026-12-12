# Svar 0.9.0 validation

Measured 2026-12-13. Interpreter SHA-256: 1f90fa58d0ac632e98c401d13d13ee19a0ab45d1a7dd49a549592706e407aff7

Every number below was copied from a run of that interpreter (a frozen copy of the tree, outside git, with the
same `bin/svar`). Nothing from the 0.8.0 record is carried over.

## Functional suites

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 252 passed, 0 failed, 2 skipped | 187 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed, 0 skipped |
| tests/l4-resume.sh | 101 passed, 0 failed | 101 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | 227 passed, 0 failed, 27 skipped | 181 passed, 0 failed, 6 skipped |

The six suites ran at the same time on each OS (Git Bash and WSL also at the same time).
Windows native-parent tests used PowerShell 5.1.26100.9818, Python 3.14.7 and Node v22.23.2. Two native cases are
skipped because the tested parent's serialization preserves that value. The I/O suite skips its FIFO/symlink cases on
Windows. The no-Python suite reports all Python-specific skips.

Before the final snapshot, a WSL run of tests/test.sh failed each_zero_skips: the new scheduler reported a line as
lost when it wrote its finish mark and exited between the two checks. The finish mark is now read again after the
process is gone. After that fix tests/test.sh ran four times at once on WSL (169 passed each; the new fences were
added later).

## Mutation checks

Each of the 74 mutations is generated from the same frozen interpreter; the changed file must differ and parse.
SVAR_FAIL_FAST=1 stops a mutated run at its first failing assertion, and the name of that assertion was kept.
Mutations ran in parallel, one `tests/mutate.sh` per mutation (WSL: 10 at a time; Windows: see below).

| Platform | Mutations | Detected by failing tests | Expected platform-inapplicable survivors | Unexpected survivors | Inconclusive |
|---|---:|---:|---:|---:|---:|
| Windows | 74 | 73 | 1 | 0 | 0 |
| Linux | 74 | 65 | 9 | 0 | 0 |

The expected exceptions are explicit in tests/mutate.sh: Windows no_link; Linux
wsl_argv, space_class, no_edge, no_native, no_hop, path_raw, clip_units, arr_copy, wpath_c.

New in 0.9.0 (first failing assertion on WSL):

| Mutation | What it breaks | First failing assertion |
|---|---|---|
| wave_wall | waits for the whole previous wave again | wave_no_wall |
| no_deps | starts a line before what it waits for | truncation_full_passed |
| chunk_early | starts a bash chunk before the lines above it | again_chunk_reused_when_nothing_ran |
| after_chunk_early | starts a line before the chunk above it | example_superset |
| brief_all | shortens lines that are not ok | brief_not_ok_unchanged |
| brief_hide_out | hides the output of lines nobody reads | brief_one_line |
| brief_no_work | drops the work directory from the brief summary | brief_one_line |
| brief_no_full | drops `truncated.full` from brief lines | brief_held_and_full |
| literal_off | stops reporting `{name....}` left in bash chunks | literal_ref_run |
| literal_any_name | reports names that are not defined above | literal_ref_lineno |

On Windows the first pass ran 8 mutations at a time. Seven of them hit the runner's 240-second limit and were
inconclusive (brief_all, brief_hide_out, brief_no_full, brief_no_work, no_link, read_unbounded, wave_wall). They were
rerun from the same frozen copy, 3 at a time: six failed with a named assertion and no_link survived, as expected on
Windows. The table counts that rerun. On Linux all 74 finished in one pass, 10 at a time.

## Speed and size

The seeds of the 2026-12-12 instructions, with the 0.8.0 interpreter
(9d3ace4e6e228e5ebb2808e5c0200d2b41be203c468861a39c91beaec166f0d2) and this one, `SVAR_LANG=en`.
Byte counts include the final newline (`| wc -c`).

| Run | 0.8.0 Git Bash | 0.9.0 Git Bash | 0.8.0 WSL | 0.9.0 WSL |
|---|---:|---:|---:|---:|
| `-c 'echo hi'`, default reply | 446 | 455 | 432 | 433 |
| `-c 'echo hi'`, `--brief` | — | 143 | — | 143 |
| two-line pipe script, default | 7,915 | 7,929 | 7,872 | 7,878 |
| two-line pipe script, `--brief` | — | 203 | — | 203 |
| examples/superset.svar, default | 2,682 | 2,682 | 2,649 | 2,649 |
| examples/superset.svar, `--brief` | — | 787 | — | 771 |
| seed wave: `次` starts after `速い` ends | 3.03 s | 0.01 s | 3.01 s | 0.00 s |
| seed chain: until every line ended | 5.20 s | 3.30 s | 5.03 s | 3.03 s |

The default reply is unchanged in shape. Its small byte differences come from the directory the runs were started
from (it is printed as `cwd`).

## Reproduce

Run the commands in README section 11. Mutations use tests/mutate.sh; subsets can be selected with SVAR_MUT.
Full output and run records are retained by svar. A test count is not a promise of universal Bash compatibility.
The tested service cleanup covers the managed group, not descendants that deliberately leave it.

Not run for this interpreter: the FIO host adapter tests and a live native-tool call (the adapter pins its own copy
of 0.8.0, which this change did not touch).
