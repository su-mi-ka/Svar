# Svar 0.25.0 validation

A run returns itself. Measured on 2027-01-03. `bin/svar` SHA-256 `d498a5fe1b2bf824d4d3e5d2feabd9a96550d6238eed22ca2626a7f6993bd661`.

- The work directory (`summary.work`) keeps the script that was read and how the run was started (actor, `--in`, script arguments, starting directory, `--auto`). `svar WORK` resumes the run from it. `svar --with FIX WORK` first replaces statements by name (a new name is appended) and runs the rest; a statement given through `--with` always runs, and the composed script is kept in the new work directory, so fixes stack.
- A stopped Svar (TERM, INT, HUP) prints the voices of the lines that had finished and were not printed yet, names the lines that were running (in the reply and in `summary.running`), and returns its work directory in a last record with `"interrupted":true`. A member of a `@tx` group that was not settled is not voiced: its held write is not written yet.
- `tests/laws.sh` has one more run: a heredoc body with a quote, and one with an `&`. The mutation `law_pipe_heredoc` (the pipeline reader forgets heredoc delimiters) survived the first pass of this release, and survives on 0.24.6 as well: the body the law used (`a | b`) reads the same either way. 0.24.4 to 0.24.6 did not rerun the whole inventory, so this was not seen.
- README: the thirty-second example goes on ("Fix it, and go on"), and "Three things to remember" maps Bash's `;`, `&&`, `||` and `|` to `.`, `?.`, `!.` and `|`. In that example `lint` is now written above `test`, so that the resumed run reuses it (see the fourth known limit).
- `docs/TOOL.md`: the FIO tool takes `again` alone and `fix`, and at its time limit asks Svar to stop before it stops the process tree.

What was run, all on the final `bin/svar`:

- WSL Bash 5.3.9: `tests/test.sh` 472 passed, 0 did not pass, 0 skipped (0.24.6: 447); `tests/nopython.sh` 466 passed, 6 skipped; compat 88; l4-io 49; l4-resume 104; l4-text 8; laws 33 runs; langs 90 checks; `fix.sh`, `ascii.sh`, `messages.sh` and `service-cleanup.sh` passed.
- Windows Git Bash 5.3.15: `tests/test.sh` 533 passed, 0 did not pass, 5 skipped; `tests/nopython.sh` 508 passed, 30 skipped; compat 88; l4-io 41 (2 skipped); l4-resume 104; l4-text 8; laws 33 runs; langs 87 checks; `fix.sh`, `ascii.sh`, `messages.sh` and `service-cleanup.sh` passed. The five skips are the ones of 0.24.3.
- The 25 new checks are `resume_*`, `with_*` and `stopped_*` in `tests/test.sh`. Against 0.24.6, 21 of them do not pass on WSL; the other four are refusals that 0.24.6 also makes, for another reason.
- New mutations (20): `rv_no_script`, `rv_fresh_run`, `rv_in_lost`, `rv_cwd_lost`, `rv_args_lost`, `rv_with_ignored`, `rv_with_marks_left`, `rv_with_body_left`, `rv_with_bash_ok`, `rv_with_seam_open`, `rv_with_twice_ok`, `rv_with_plain_ok`, `rv_line_from_cat`, `rv_with_must_run`, `rv_stopped_silent`, `rv_stopped_noise`, `rv_stopped_no_voices`, `rv_stopped_tx_voice`, `rv_stopped_no_running`, `rv_stopped_twice`. All 20 are red on WSL and on Windows; `law_pipe_heredoc` is red on both as well.
- The whole inventory of mutations on WSL: 270 red, 15 skipped (green is correct on that host), 0 green.
- Not run for this release: the whole inventory of mutations on Windows; `tests/hello-sudo.sh` (it needs a real password).
- Known limits. (1) A script that is refused before anything runs (exit 2) has no work directory; the script is fixed and passed again as a whole. (2) `--with` cannot replace a plain Bash block, which has no name. (3) A line that was running when Svar was stopped left no result and runs again on resume. (4) Under `--again`, and so on resume, a line written below one that ran again and may have side effects keeps its earlier result as `unknown`, also when the two are unrelated: the rule of 0.11.0 reads the written order, not the waits. Writing unrelated lines above, or marking them `@after()`, avoids it. (5) A Svar that is killed outright (KILL) returns nothing.

# Svar 0.24.6 validation

Three fixes, from issues #7 to #9. Measured on 2026-12-31. `bin/svar` SHA-256 `f503f1c1b7c79de0fa7a126acffa4a4912d4e7832e03004a91322fa191b85577`.

- #7 Only the last pipeline of an `sh` line was read, so one command after it hid a left side that did not pass: the line was `ok` and `?.` ran the next step. A DEBUG trap now records every top-level pipeline whose left exited other than 0 or 141, with its command texts. A recorded text gives a name only when it matches a pipeline of the script; otherwise the line is `unknown`. All eight shapes tried (`;`, `&&`, a new line, `for`, `if`, `case`, a second pipeline, `sed` on the right) are `err`, and the step after `?.` is `skipped`.
- #8 A name with a path was shortened to its last part, so `script/test` followed the contract of the builtin `test`. Only names in system tool directories are shortened now. Exit 1 behind `sudo` is `unknown`, because sudo exits 1 when it could not run the command. `sudo -n` no longer swallows the command name.
- #9 `--fix` proposes `?|` for `|` and `?|*` for `|*`, for review, under the same condition as `?.`. With the proposal applied, the example of the issue keeps its file.
- The shape warning also sees a command followed by `;`, `)`, `&` or `|` (`| cat; ...`).

What was run:

- WSL Bash 5.3.9: `test.sh` 447 passed, 0 skipped; `laws.sh` 32. `l4-io.sh` 49, `l4-resume.sh` 104, `langs.sh` 90 and `ascii.sh` passed on the first draft of this version, before two corrections to how recorded texts are compared.
- Windows Git Bash 5.3.15: the 17 new checks passed; 16 of them do not pass on 0.24.5, and the other shows that the trap leaves `$_`, `$?`, `BASH_REMATCH` and `set -e` as they were. `laws.sh` 32 and `fix.sh` passed.
- Mutations on WSL: the ten new ones (`i246_*`) and 18 older ones around `|` are red.
- Not run for this release: the rest of the main suite and the mutations on Windows, `l4-text.sh`, `service-cleanup.sh`, and the whole inventory of mutations.
- Known limit: the trap costs about 0.05 ms per command on the machine measured, only on lines that contain a `|` and state no success condition.

# Svar 0.24.5 validation

One fix. Measured on 2026-12-31. `bin/svar` SHA-256 `abce4918997ac6bcd793139ee6caffe9643842485d4e18ef31532539cb674419`.

- `name = @strict sh(...)` was not recognized as a statement: no accepted form allowed `@` after `=`. The line became plain Bash and ended with `name: command not found` (127), while the lines that do not depend on it ran. Marks are now read by one function, at the head of a statement and right after `=`. The plan is byte for byte the same in both places (`i245_plan_*`).
- A misspelled mark after `=` is refused before anything runs. A mark at the end of a statement was already refused; the message now says where marks go.
- `a = @notice x` still calls the Bash function `a` (`i245_bash_fn2`).

What was run:

- WSL Bash 5.3.9: `test.sh` 430 passed, 0 skipped; `laws.sh` 32; `l4-io.sh` 49; `l4-resume.sh` 104; `langs.sh` 90; `ascii.sh`, `compat.sh` and `nopython.sh` passed.
- Windows Git Bash 5.3.15: the 11 new checks passed. Nine of them do not pass on 0.24.4; the other two keep Bash lines as Bash.
- Mutations, on both systems: the four new ones (`i245_*`) and four whose text moved (`i243_anno_after`, `i243_anno_undo`, `anno_any_at`, `anno_known_only`) are red.
- Not run for this release: the rest of the main suite on Windows, `l4-text.sh`, `service-cleanup.sh`, and the whole inventory of mutations.

# Svar 0.24.4 validation

Two fixes and one correction of the documentation. Measured on 2026-12-31. `bin/svar` SHA-256 `c763c42050be666b948f1c86c07ac4a2199dd770a2cdbfbd912bdd0e702d4fdb`.

- `read("-")` ran `cat -- -`, which reads standard input, so the line was `ok` with the caller's input instead of the file named `-`. It now reads `./-`.
- The standard error of a line was rewritten through `$(...)` to replace the path of the temporary script with the name of the line. That added a newline when the text had none and reduced several to one, and a rescue (`!|`) received the changed bytes. The text is now rewritten only when the path appears in it, and the trailing bytes stay as written.
- Section 3.4 advised quoting a spliced value (`"{name.out}"`). A `$(...)`, a backtick or a quote inside the value still runs or ends the string. The section now says so, and points to `{name.path}`, a pipe and `|*`.

This was a targeted run, not the whole set:

- WSL Bash 5.3.9: `test.sh` 419 passed, 0 skipped; `laws.sh` 32; `l4-io.sh` 49; `langs.sh` 90.
- Windows Git Bash 5.3.15: the four new checks (`i244_*`) passed. Three of them do not pass on 0.24.3; the fourth keeps the existing replacement of the script path.
- The two new mutations (`i244_read_dash`, `i244_err_newline`) are red on both systems.
- Not run for this release: the rest of the main suite on Windows, `compat.sh`, `l4-resume.sh`, `l4-text.sh`, `nopython.sh`, `service-cleanup.sh`, and the whole inventory of mutations.

# Svar 0.24.3 validation

Five fixes, from issues #2 to #6. Measured on 2026-12-22. `bin/svar` SHA-256 `789bcb5c19353cbe1dbc848cb571d6d371356aaa8bb504d5ffdf55f0771e27ee`.

- #2 `--again` and `write`: a write whose target already held the same bytes was kept without rewriting, but its `@expect` and `@reject` were not checked again, so a write that had not passed became `ok` and the step after it ran. The kept output is now judged again: both examples of the issue stay `err`, the next step is `skipped`, and the run exits 1. A write that passes is still not rewritten, and its `@verify` still runs again.
- #3 `Broken pipe` on standard error excused every nonzero command on the left of the last `|`, even one that had nothing to do with a closed reader (`echo EPIPE >&2; bash -c 'exit 7' | cat` was `ok`). The text now excuses only the exit codes a writer ends with when its reader closes: 1 (Python, Node, Ruby), 101 (Rust) and 120 (Python failing to flush at exit). The example is `err` and names `bash (exit 7)`; the earlier fence for a real closed reader still passes.
- #4 `grep` and `cmp`: their exit 1 means "no match" and "different", and a missing command (127) or an unreadable file (2) went down the same branch, so `@reject` passed without grep and `--again` repeated a side effect without cmp. Svar now checks both before it reads a script and stops with exit 2, naming the missing command in the JSON (`"missing":["grep"]`). While running, grep's exit 2 or more makes the line `unknown` (the `@expect` or `@reject` could not be checked), and a comparison that cmp could not finish keeps the earlier result as `unknown` instead of acting twice; read-only and `@idem` lines run again.
- #5 `@tx` and `--again`: a line outside a group that reads a member waits until the group is decided. Under `--again` a later member also waited for that line (the wait for side-effecting lines above it), the two waited for each other, and both ended as `err` without starting (`the step ended without recording a result`). A line above whose waits reach this line or a later one (through such a forward wait) is no longer waited for under `--again`; it also ran after this line the first time. Waiting only for lines whose farthest reach is above adds no cycle. A line that never started is now reported as such (`the step never started`), apart from a line that ended without a record.
- #6 `@undo` and `@after()` on a line of their own were not read as marks (`@after()` has empty parentheses, so the `@name(...)` form missed it too) and became plain Bash lines. They now attach to the next statement like the other marks; the plan and the result match the same-line form except for line numbers. A mark line with no statement after it is still refused, and a Bash function named `@notice()` stays Bash.
- Windows Git Bash 5.3.15: `tests/test.sh` 476 passed, 0 did not pass, 5 skipped (0.24.2: 447 and 3); `tests/nopython.sh` 451 passed, 30 skipped; compat 88; l4-io 41 (2 skipped); l4-resume 104; l4-text 8; laws 32 runs; langs 87 checks; service-cleanup passed.
- WSL Bash 5.3.9: `tests/test.sh` 415 passed, 0 did not pass, 0 skipped (0.24.2: 384); `tests/nopython.sh` 409 passed, 6 skipped; compat 88; l4-io 49; l4-resume 104; l4-text 8; laws 32 runs; langs 89 checks; service-cleanup passed.
- The 31 new checks are the section `i243_*` of `tests/test.sh`. Two of them (`i243_missing_grep`, `i243_missing_cmp`) take one command out of `PATH` and are skipped on Windows, where a copied MSYS program does not start without its DLLs. Against 0.24.2, 16 of the section's checks did not pass on WSL.
- New mutations (13: `i243_write_judge`, `i243_epipe_any`, `i243_epipe_rust`, `i243_judge_expect`, `i243_judge_reject`, `i243_same_file_rc`, `i243_uncompared_rerun`, `i243_no_need_tools`, `i243_fail2_extra`, `i243_skipw_off`, `i243_skipw_upstream`, `i243_anno_after`, `i243_anno_undo`) and four earlier ones whose text moved (`no_expect`, `again_upstream_wait`, `anno_any_at`, `again_all`): 17 red of 17 on WSL; 15 red of 15 on Windows, where `i243_no_need_tools` and `i243_fail2_extra` are listed as surviving on this host and skipped.
- The whole inventory on WSL: 234 red, 15 skipped, 0 green, 0 not applied, 106 seconds. It was not run again on Windows.
- The issues' own steps were run again on WSL with this version: #2 exits 1 on resume with `w` `err` and `next` `skipped`; #3 exits 1 with `early` `err`; #4 stops with exit 2 and `"missing":["grep"]` before anything runs; #5 exits 0 on resume with `a`, `b` and `c` reused; #6 gives the same plan and result for a mark on its own line.

# Svar 0.24.2 validation

Two fixes. Measured on 2026-12-18. `bin/svar` SHA-256 `e483d2d88768a01efeff9e8bfa1eec627ab012fd0c48341b7fcbb332b5e4f14e`.

- One UTF-8 byte order mark (`EF BB BF`) at the start of a script is skipped, for a file and for standard input. Windows PowerShell 5.1 and some editors write it; with 0.24.1 it hid the actor line and the run stopped with exit 2 (`Missing actor`). When the mark was removed, a plain Bash file runs from the copy, not from the original path (Bash would read the mark as part of the first command name). A second mark stays as text. This was hole 20 of `docs/HOLES.md`.
- `$_` at the start of an `sh` line is what plain Bash gives. Since 0.16.0 the `BASH_ENV` that reads the last pipeline left `EXIT`, the last argument of its `trap` command. It now saves `$_` first and gives it back at the end; with a caller's `BASH_ENV`, a `RETURN` trap keeps the `$_` that file's last command left, and the trap is removed only while it is still Svar's own.
- Windows Git Bash 5.3.15: `tests/test.sh` 447 passed, 0 did not pass, 3 skipped (0.24.1: 439 and 3); `tests/nopython.sh` 422 passed, 28 skipped; compat 88; l4-io 41 (2 skipped); l4-resume 104; l4-text 8; laws 32 runs; langs 87 checks; service-cleanup passed.
- WSL Bash 5.3.9: `tests/test.sh` 384 passed, 0 did not pass, 0 skipped (0.24.1: 376); `tests/nopython.sh` 378 passed, 6 skipped; compat 88; l4-io 49; l4-resume 104; l4-text 8; laws 32 runs; langs 89 checks; service-cleanup passed.
- The 8 new checks are the sections `bom_first` and `underscore_start` of `tests/test.sh`.
- New mutations `bom_kept`, `bom_pure_orig`, `underscore_lost`, `underscore_user_lost` and `underscore_trap_dropped`: 5 red of 5 on both systems (caught by `bom_first`, `bom_pure`, `underscore_start`, `underscore_user_env` and `underscore_user_trap`).
- The whole inventory on WSL: 220 red, 15 skipped, 0 green, 1 not applied, 102 seconds. The one not applied was `pipe_left_user_env`: the step it removes (reading the caller's `BASH_ENV`) moved into the new `if` block. Its replacement now follows the new text, and it is red on both systems (caught by `pipe_left_keeps_user_env`). The whole inventory was not run again on Windows for this release.
- The suites ran side by side: nine suites on each system at once. The longest were Windows `tests/test.sh` (695 seconds) and `tests/nopython.sh` (681 seconds).

# Svar 0.24.1 validation

One fix, from issue #1 (an outside report): an option given an empty value, or given no value at all, is refused before anything runs, and so is an empty `@expect("")` or `@reject("")`. `bin/svar` SHA-256 `243a432b81b36aa88f1f4f98b3753eda861df11cd3dc6386393a02ed6db7ae26`.

- The steps of the issue: `svar probe.svar` exits 0 and the marker holds `x`; `svar --again missing probe.svar` exits 2; `svar --again "" probe.svar` now exits 2 (`--again was given an empty value. Nothing ran.`) and the marker still holds `x`. With 0.24.0 the last step exited 0 and the marker held `xx`.
- Windows Git Bash 5.3.15: `tests/test.sh` 439 passed, 0 did not pass, 3 skipped (0.24.0: 418 and 3); `tests/nopython.sh` 414 passed, 28 skipped; compat 88; l4-io 41 (2 skipped); l4-resume 104; l4-text 8; laws 32 runs; langs 87 checks; service-cleanup passed. The real native parents were PowerShell 5.1.26100.9818, Python 3.14.7 and Node v22.23.2.
- WSL Bash 5.3.9: `tests/test.sh` 376 passed, 0 did not pass, 0 skipped (0.24.0: 355); `tests/nopython.sh` 370 passed, 6 skipped; compat 88; l4-io 49; l4-resume 104; l4-text 8; laws 32 runs; langs 89 checks; service-cleanup passed.
- The 21 new checks are the section `empty_values_first` of `tests/test.sh`.
- New mutations `empty_option_ok`, `empty_c_option_ok`, `missing_value_loops` and `empty_pattern_ok`: 4 red of 4 on both systems (caught by `empty_main_again`, `empty_one_expect`, `missing_one_expect` and `empty_pattern_expect`). Thirteen earlier mutations around the same code (`no_len`, `no_sha`, `no_split`, `no_expect`, `actor_any`, `no_in`, `again_all`, `again_resend`, `again_chunk`, `no_stray`, `no_argv_sha`, `no_empty`, `no_reason`) still apply and are red on WSL. The whole mutation inventory was not run again for this release.
- The suites ran side by side: nine suites on each system at once.

# tests/mutate.sh in parallel (after 0.24.0; the interpreter is unchanged)

The interpreter is the same as 0.24.0 (`bin/svar` SHA-256 `51c9ce8e3edeed67e960c7fa54c747ee7ffbc79c8ea8870c4c72fd27ddd76565`). Only the mutation runner changed:

- The mutations run in parallel, one worker per CPU (`SVAR_MUT_JOBS`, default `getconf _NPROCESSORS_ONLN`). A worker takes the next mutation when it is done, so one slow mutation does not hold a fixed share of the list. The focused sections are checked on the unmodified interpreter, once each, before any mutation that uses them runs. Each mutation writes only its own result file; the results are printed in the inventory order.
- A mutation listed as surviving on this host (Windows `no_link` and `hello_no_sudo`, the root-only `hello_*` and `sub_human_all_lines` when not root, the Linux list) is applied but not run against the fences; it is printed as `飛ばした`. Before, each of these ran the whole suite only to come out green. `SVAR_MUT_CONFIRM_GREEN=1` runs them.
- Mutations that run a whole suite (`fix_*`, `law_*`, `pl_*`, `serve_orphan`) start first, because a long job left to the end runs almost alone. The mutations whose fences measure time (`term_leaves_lines`, `timeout_no_kill`, `after_chunk_early`, `expand_timeout_err`) run one at a time after the parallel ones, and a section that did not pass under load is checked again alone: in a first parallel run of twelve workers, the section of `term_leaves_lines` did not pass even on the unmodified interpreter, the mutation fell back to the whole suite, and the suite reached its 1800-second limit.
- `clip_head` is now focused on `lang_en_clip`, the section that turns it red; its old tag missed, and it fell back to the whole suite.

Measured on 2026-12-17, the full inventory of 227, Windows and WSL at the same time on one machine (12 logical CPUs):

- Windows Git Bash 5.3.15: 222 red, 5 skipped, 0 green, 0 not applied, 2690 seconds. One at a time, in the 0.24.0 run, the same inventory had taken about 80 minutes. Process creation in Git Bash is the limit: the CPU stayed near half load.
- WSL Bash 5.3.9: 212 red, 15 skipped, 0 green, 0 not applied, 106 seconds. One at a time, in the 0.24.0 run, the first 136 mutations had taken 20 minutes.

The red and skipped names are the same as the detected and permitted-survivor names of the 0.24.0 run below.

# Svar 0.24.0 validation

Completed 2026-12-17. Interpreter SHA-256: `51c9ce8e3edeed67e960c7fa54c747ee7ffbc79c8ea8870c4c72fd27ddd76565`.

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| test | 418 passed, 0 failed, 3 skipped (script or sudo unavailable, ps newline condition absent, node quote condition absent) | 355 passed, 0 failed, 0 skipped |
| laws | 32 runs passed | 32 runs passed |
| langs | 87 checks passed (real tools: perl, pwsh, cmd, ts, java, tcl, awk, dash, sed) | 89 checks passed (real tools: ruby, perl, lua, java, awk, dash, c, cpp, rust, sed, jq) |
| compat | 88 passed, 0 failed | 88 passed, 0 failed |
| l4-io | 41 passed, 0 failed, 2 skipped (FIFO unavailable, POSIX symlink unavailable) | 49 passed, 0 failed, 0 skipped |
| l4-resume | 104 passed, 0 failed | 104 passed, 0 failed |
| l4-text | 8 passed, 0 failed | 8 passed, 0 failed |
| nopython | 393 passed, 0 failed, 28 skipped (Python unavailable, script or sudo unavailable, ps newline condition absent, node quote condition absent) | 349 passed, 0 failed, 6 skipped (Python unavailable) |
| service-cleanup | passed | passed |
| launcher | passed | Windows only |

The no-Python row reruns the main suite with Python commands returning exit 99.
The sweep compared the normalized results of 404 scripts. Expected-run refusals flagged for review: Windows 0, WSL 0. No other comparison discrepancies were reported.

- Windows Git Bash: 222/227 detected. Permitted survivors (5): `no_link`, `hello_no_sudo`, `sub_human_all_lines`, `hello_up_rename`, `hello_up_no_record`.
- WSL: 212/227 detected. Permitted survivors (15): `notice_loud`, `wsl_argv`, `space_class`, `no_edge`, `no_native`, `no_hop`, `path_raw`, `clip_units`, `arr_copy`, `wpath_c`, `sub_human_all_lines`, `hello_up_rename`, `hello_up_no_record`, `native_noconv`, `pl_cmd_no_wrap`.

The mutations ran in batches of four, each batch with its own record. On WSL the first 34 of the 57 batches ran one at a time; the remaining 23 ran as four parallel workers, each on a byte-identical copy of the frozen source (`bin/svar`, `tests/mutate.sh` and `tests/test.sh` were hashed against the original before the workers started). After the workers finished, the completion check was run again: every batch on both hosts present, and the mutation names in inventory order.

The manual real-password test (`tests/hello-sudo.sh`) was not run.

In matrix-06 the Windows launcher returned exit 2 (Missing actor) for a repair preview read from standard input. The test requested UTF-8 without a BOM. The original input bytes were not captured, so the cause remains unknown. The same candidate passed the launcher on retry in matrix-06-resume-01. The nine Windows suites that had already passed were carried forward with their original logs and checksums.

# Svar 0.23.4 validation

Measured 2026-12-17 with interpreter SHA-256 f018a1d75cd9192bc31383af02cf3f3bff797a317f98207f39cdebee8f19b6ce.
The Windows runs shared the machine with another, heavier verification run (the 0.24.0 candidate) and a Unity build,
so the Windows timings below are from a loaded machine.

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 413 passed, 1 did not pass (again_unknown_idem_resent), 3 skipped (run before the change to that test) | 351 passed, 0 did not pass, 0 skipped (after all changes) |
| changed sections alone (TERM-ignoring child, the job notice, `--again` of unknown lines, 0.18.1 stop) | 7 passed | covered by tests/test.sh above |

again_unknown_idem_resent did not pass on the loaded machine because the line's 1-second `@timeout` came before bash
had started and run `echo`. The same script passed alone with both 0.23.3 and 0.23.4. The three lines of that test
now use `@timeout(3)` and `sleep 8` (they still time out); the full Windows suite was not run again after that change.

Mutations:
- WSL, `SVAR_MUT="notice_loud timeout_no_kill term_leaves_lines again_resend again_all" bash tests/mutate.sh`: 4 red,
  1 green (`notice_loud`, expected on Linux: WSL's `timeout` does not die with its child, so there is no notice to hide).
- Windows, tests/mutate.sh: `notice_loud` red. `timeout_no_kill` reached the harness time limit (240 seconds) on the
  loaded machine before its fence, and was not counted. The four mutations were then run against the changed sections
  alone: `notice_loud`, `timeout_no_kill`, `term_leaves_lines` and `again_resend` were each red on the fence they target,
  and no `sleep` of the 0.18.1 fence was left running.

Not run for this release: tests/compat.sh, the l4 suites, tests/nopython.sh, tests/service-cleanup.sh,
tests/serve-marks.sh, tests/sweep, and the full mutation set.

Known limit: timeout_kills_term_ignoring_child still measures time (the line's own `started` and `ended`, under 6
seconds). On a very heavily loaded Windows machine a normal run was measured at 13 seconds, so the fence can still fail
there without a bug.

# Svar 0.14.0 validation (partial, pushed for others to check)

Measured 2026-12-14 with interpreter SHA-256 e8cdeaebba9842d47a3bd061a74b431bbf33eabe4c44ea3e947b9c1d729bd7df.
The suites ran under Svar itself, using the new `@hold`: Windows suites one at a time, WSL suites one at a time,
the two machines side by side.

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 346 passed, 1 failed (chain_no_wall), 3 skipped | 283 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed, 0 skipped |
| tests/l4-resume.sh | 104 passed, 0 failed | 104 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | not finished when pushed | 277 passed, 0 failed, 6 skipped |
| tests/service-cleanup.sh | not run before the push | passed |
| tests/serve-marks.sh | not run before the push | exit 0 |
| tests/sweep (404 scripts) | not run before the push | 404 run |

chain_no_wall is the load-sensitive timing fence described below (0.12.0); a WSL suite was running alongside.
New mutations (tests/mutate.sh, 17 for `@hold`, rescue, `@tx`, `--graph` and expansion counts), run against
tests/compose.sh through `SVAR_MUT_SUITE`: Windows 17 red, WSL 17 red. One more mutation written at first
(tx_bash_early) survived; the code it broke was not needed and could deadlock a group split by a Bash chunk, so the
code and the mutation were both removed. The full mutation set was not run again for this release.

# Svar 0.12.0 validation

Measured 2026-12-14. Interpreter SHA-256: f9b43ea727aa2acdb33b66ba0d051e60038e422c00a87bddc43f9f6884c842e9

Every number below was copied from a run of that interpreter (`bin/svar` of this commit, unchanged between the runs).
Nothing from the 0.11.0 record is carried over.

## 0.17.0: human rights (`As NAME, plz.`, then `Hello, world`)

Measured 2026-12-15 with interpreter SHA-256 6266d290a048f45c5c37840c17fc1da2e2cbe2eac610fd9a6ebc0253a58c18e8.

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9, user | WSL Bash 5.3.9, root |
|---|---|---|---|
| tests/test.sh | 371 passed, 0 failed, 3 skipped | 308 passed, 0 failed, 0 skipped | 309 passed, 0 failed, 0 skipped |

The three suites first ran side by side: Windows then failed chain_no_wall, the load-sensitive timing fence (0.12.0),
and passed when run alone. tests/hello.sh gained 14 checks without a terminal (the chant after an actor line needs a
terminal; the lines above it keep their reasons and `@idem` for `.again`; `human_from`; said twice; a late actor
line; `Hello, world` inside a here-document or a `write` block is text; a child inherits human rights in the plan; a
child of a line above it does not; a child that was not given the rights cannot say it after its own actor line;
`--sub-human` without `--sub`) and 4 with a pseudo-terminal (root: the declared name stays, `sudo_user` and
`human_from` are recorded, a child runs `@idem` without a reason; a child of a line above `Hello, world` is refused;
user: three wrong passwords run nothing).

Mutations: 10 new and the 6 earlier `Hello, world` ones, against a suite of tests/hello.sh alone, run as one Berylx
step with Svar running the three machines side by side (76 seconds). Windows: 12 red, 4 green (`hello_no_sudo`, and the
three that only the root terminal checks catch). WSL user: 13 red, 3 green (those three). WSL root: 15 red of 15
(`hello_no_sudo` is not run as root: root's sudo asks no password).

Not measured: the right password of a user whose sudo asks for one (tests/hello-sudo.sh gained cases P and Q for the
chant after an actor line, run by hand with `HP=...`), and the Windows path, where `sudo_user` now comes from
`wsl.exe -e id -un`.

## Functional suites

| Suite | Windows Git Bash 5.3.15 | WSL Bash 5.3.9 |
|---|---|---|
| tests/test.sh | 312 passed, 0 failed, 3 skipped | 248 passed, 0 failed, 0 skipped |
| tests/compat.sh | 88 passed, 0 failed | 88 passed, 0 failed |
| tests/l4-io.sh | 41 passed, 0 failed, 2 skipped | 49 passed, 0 failed, 0 skipped |
| tests/l4-resume.sh | 104 passed, 0 failed | 104 passed, 0 failed |
| tests/l4-text.sh | 8 passed, 0 failed | 8 passed, 0 failed |
| tests/nopython.sh | 287 passed, 0 failed, 28 skipped (alone; see below) | 242 passed, 0 failed, 6 skipped |
| tests/service-cleanup.sh | passed | passed |
| tests/serve-marks.sh | exit 0 | exit 0 |

All eight suites ran at the same time on each OS, and Git Bash and WSL also at the same time. In that run the
Windows tests/nopython.sh had one failure, chain_no_wall, a timing test (three 0.6-second steps in a chain must end
within 2.6 seconds of a 2-second step); under the load of sixteen suites one 0.6-second step took 1.3 seconds. Run alone
it passed (287 passed, 0 failed, 28 skipped). The same test failed once in tests/test.sh during an earlier run of all
suites at once with this release's changes, and passed alone. It is load-sensitive on Windows; it was not changed.

tests/test.sh now sources tests/expand.sh (the `svar` call, 38 checks) and tests/hello.sh (`Hello, world`, 5 checks
plus one that needs a pseudo-terminal: `script` and sudo are not in Git Bash, so it is skipped on Windows). After the
suites ran, tests/hello.sh changed in one place (the no-terminal check now starts Svar with `setsid` and reads its
output from a file, see Mutation checks); it was run again alone: Windows 5 passed, 1 skipped; WSL 6 passed. As root
in WSL (sudo asks root for no password, so a chant goes through) it passed 6 of 6.

## Hello, world with the real sudo

tests/hello-sudo.sh is run by hand with the password in the environment (`HP=... bash tests/hello-sudo.sh`); it is
not part of the suites because it needs a person's password. Run in WSL as a user whose sudo asks for a password:
19 of 19 passed. It checks: the right password runs the script and names the user; `Hello,world`, `hello, World!` and
`Hello, world.` are the chant and `Hello world` is not; a wrong or empty password runs nothing; sudo's cached
credentials from the same terminal are not used, and none are left after a chant; a fake `sudo` first in PATH is not
used; `--as` the same user runs and another name runs nothing; no terminal, or the script on standard input, runs
nothing; `--plan` asks for no password; an unknown call or an empty command is refused before the password is asked;
a script written by a step cannot say `Hello, world`; the password is in none of Svar's records (work directories and
JSON lines). The pseudo-terminal transcripts of that script hold the typed-ahead password as the terminal echoed it
before sudo turned echo off, so the script removes them when it ends.

Not measured: the Windows path of the chant (Svar asks `wsl.exe -e sudo`). From this machine the harness has no
terminal to give Git Bash, so only its refusals were run.

## Mutation checks

Each of the 117 mutations is generated from the same interpreter; the changed file must differ and parse.
SVAR_FAIL_FAST=1 stops a mutated run at its first failing assertion. `SVAR_MUT_TIMEOUT` (new, default 240) sets the
limit of one mutated run; the suite grew by 44 checks and Windows needed longer under parallel load.

| Platform | Mutations | Detected by failing tests | Expected platform-inapplicable survivors | Unexpected survivors | Inconclusive |
|---|---:|---:|---:|---:|---:|
| Windows | 117 | 115 | 2 | 0 | 0 |
| Linux | 117 | 108 | 9 | 0 | 0 |

The expected exceptions are explicit in tests/mutate.sh: Windows no_link and hello_no_sudo (the check that reaches
sudo needs a pseudo-terminal); Linux wsl_argv, space_class, no_edge, no_native, no_hop, path_raw, clip_units, arr_copy,
wpath_c.

How the numbers were reached, in order:

1. A first Windows run, six groups at once with the 240-second limit, while WSL ran four: WSL settled all but the
   expected; Windows had 26 runs stopped by the limit (inconclusive, not red). The interpreter changed after that
   run (the `Hello, world` chant), so it is not counted.
2. With this interpreter, Windows ran four groups at once with `SVAR_MUT_TIMEOUT=900` and WSL four groups with 240.
   Windows: 115 red, 2 green (no_link, hello_no_sudo, both expected), nothing inconclusive, in 59 minutes. WSL: 107 red,
   9 green (all expected), 1 inconclusive.
3. WSL: hello_no_tty was stopped by the limit. With the tty check gone, Svar reached sudo, which opened the terminal of
   the WSL session and waited for a password while holding the test's output pipe. tests/hello.sh now starts that
   check with `setsid` (no controlling terminal: sudo refuses at once) and `timeout -k 2 20`, and reads the output from
   a file. Run again alone through tests/mutate.sh: red, in about 5 seconds, which makes 108 red on Linux. On Windows the same mutation is red in
   about 23 seconds (the 20-second limit; WSL's sudo is asked through `wsl.exe`).

New in 0.12.0:

| Mutation | What it breaks |
|---|---|
| expand_no_ns | names expanded lines without `line/` |
| expand_no_voices | drops the voices of expanded lines |
| expand_no_merge | leaves expanded lines out of the reply |
| expand_no_check | does not read a fixed `svar` script before running |
| expand_check_lang | reads it with a language other than the caller's |
| expand_no_records | ignores that the child left no records (refused, killed) |
| expand_trust_exit | judges the line by exit code alone, not by the child's failed count |
| expand_unknown_ok | turns an unconfirmed child line into a failure above |
| expand_empty_ok | calls an empty expansion `ok` |
| expand_no_depth / expand_no_max | removes the nesting and size limits |
| expand_retry_fresh / expand_resume_fresh | runs child lines that were `ok` again on `.again` / `--again` |
| expand_no_stale / expand_child_stale_off | loses "a line above ran again" on the way to the child |
| expand_timeout_err | calls a timed-out expansion `err` instead of `unknown` |
| expand_as_bash | runs a generated script without an actor line as plain Bash |
| expand_no_reply_out | leaves `{name.out}` of a `svar` line empty |
| locale_lost | does not give children the caller's locale (now without `env`) |
| hello_no_tty, hello_no_sudo | accepts the chant without a terminal / without the sudo password |
| hello_child_ok | lets a generated script say `Hello, world` |
| hello_reason_always, hello_again_always | drops the reasons / `@idem` for `.again` without the chant |
| hello_plan_flag | leaves `"human":true` out of the plan |

Updated for the changed code: no_pure, no_reason, again_upstream, reply_stale_cause.

## Speed

Measured on Windows (Git Bash 5.3.15), the 0.11.0 interpreter against this one, each run twice:

| Script | 0.11.0 | 0.12.0 |
|---|---:|---:|
| 40 independent `sh("true")` lines | 1.415 s, 1.364 s | 1.083 s, 1.153 s |
| `\|*` over 30 items | 0.996 s, 0.844 s | 0.812 s, 0.773 s |

The difference is the `env` that started every child: in a shell of Svar's size, `env bash -c :` took 39 ms against
25 ms for `bash -c :` (100 runs each). Reading Svar's own small files with `$(<file)` cost 0.09 ms each in this
bash, so they were left as they were.

## Other users of this interpreter

The FIO host adapter tests (fio/tests/test_svarの道具.py) passed 12 of 12 after the bundled copy was replaced, and
the kikaku desk's check_all.svar ended ok.

## Reproduce

Run the commands in README section 11. Mutations use tests/mutate.sh; subsets can be selected with SVAR_MUT.
A test count is not a promise of universal Bash compatibility.
