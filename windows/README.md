# Bash on Windows: argument and text handling

[日本語](README.ja.md) · [svar documentation](../README.md)

A Windows program can pass a command to Git Bash, receive exit status 0, and still lose part of the command. This report records where that happens, which checks in svar detect it, and which cases still depend on the caller.

The original measurements, dated 2026-12-12, used Windows 11 Pro 10.0.26200, Git for Windows 2.55.0.windows.3 (MSYS runtime 3.6.9, Bash 5.3.15), Ubuntu on WSL (Bash 5.3.9), Windows PowerShell 5.1.26100.9818, Python 3.14.7 and 3.13.12, Node v22.23.2, and Claude Code 2.1.337. A separate MSYS2 check covered **Bash 5.3.20-3 with msys2-runtime 3.6.12-1** for #13 and #14. It did not remeasure the other entries.

## What the caller should do

For a native Windows caller, pass a short, simple script path across the process boundary. Put the script itself in a file, or send its bytes on standard input. Use UTF-8 and LF for scripts intended for Linux. Exit status alone cannot tell the caller whether Bash received everything.

- svar's `sh(…)`, `wsl(…)`, and `--wsl` paths carry the script body in a file.
- For the one-line interface, a native caller must supply `--argv-sha256` as the first option. It covers the **entire remaining argument vector**, including options. Calculate it from the intended UTF-8 bytes, with a NUL terminator after each argument. A mismatch or a missing required digest gives exit status **4**, before execution.
- `--len` and `--sha256` check the command body only. With `-s`, supply the length in bytes and the digest of the intended input to detect encoding or line-ending changes. These checks alone do not protect the other arguments.
- On Windows, svar refuses an unchecked `-c` command of **8,185 bytes or more**. This is a conservative byte limit. The observed MSYS limit in a UTF-8 locale is **8,186 code points per affected argument**.

## Issue index

The numbers match the project ledger. #6 concerns svar itself. #8 applies to Bash on other platforms as well.

| # | Observed behavior | Boundary | What svar can do |
|---|---|---|---|
| 1 | A long argument is silently truncated. A command can still exit 0. | Native Windows → Git Bash | File transport or integrity checks |
| 2 | Wildcards, braces and a leading tilde can expand before Bash sees the argument. | Native Windows → Git Bash | File transport or full-vector check |
| 3 | An argument containing LF or CR can split into multiple arguments. | Native Windows → Git Bash | File transport or full-vector check |
| 4 | Quotes can change or disappear. Repeated backslashes inside quotes can collapse. | Native Windows → Git Bash | File transport or full-vector check |
| 5 | The default WSL launcher path can lose argument boundaries. | Windows → WSL | File transport with `wsl(…)` or `--wsl`. A direct launch of Linux-side svar needs an explicit check. |
| 6 | svar 0.4.0 leaked its own `LC_ALL=C` to child processes. | svar → child | Fixed in 0.4.1 |
| 7 | The C locale's space class includes byte `0xA0`, which can occur inside UTF-8 text. | Git Bash | svar recognizes only space and tab as separators in its name parser. |
| 8 | A successful last pipeline stage can mask an earlier failure. | Bash pipelines | Declare meaningful output checks with `@expect` and `@reject`. |
| 9 | The runtime can treat an argument beginning with `@` as a response file. | Native Windows → Git Bash | Check the entire argument vector. |
| 10 | A parent shell can build a new invocation from text that was already changed. | Native Windows → Bash → svar | svar cannot reconstruct the original invocation. |
| 11 | The default PowerShell 5.1 pipeline can replace non-ASCII characters with question marks. | PowerShell → native stdin | Supply the expected byte length and digest with `-s`. |
| 12 | CRLF from a text-mode caller reaches Linux with the CR intact. An early failure can be hidden by the exit status of the last command. | Native stdin → svar → WSL | Use LF and check the original byte length and digest. |
| 13 | Certain carriage-return quotes inside command substitutions cause a parse error before execution. | Git Bash and MSYS2 Bash | Bash returns failure. svar reports `err`. |
| 14 | Command substitution can remove a CR along with a trailing LF. | Git Bash and MSYS2 Bash | Captured output can differ across systems. Use a file for byte-exact output. |
| 15 | A compound array assignment made through `local`, `declare` or `readonly` drops CR characters inside the elements. | Git Bash and MSYS2 Bash | svar no longer copies its arguments this way. Inside user scripts it cannot help: declare first, assign second. |
| 16 | A CR written as `$'\r'` inside `$( … )` is dropped. | Git Bash and MSYS2 Bash | Bash behavior; svar cannot change it. Build the string outside the substitution. |
| 17 | Windows PowerShell 5.1 started in a directory whose name contains `[` `]` reports another location. | Any parent → PowerShell 5.1 | Outside svar. Run `Set-Location -LiteralPath` first. |
| 18 | `cygpath` under `LC_ALL=C` drops non-ASCII characters from the path and exits 0. | Git Bash and MSYS2 | svar converts paths under a UTF-8 locale. |
| 19 | Inside svar on Windows, `/dev/null` given to a native Windows program is not translated, and the program can fail while its other output looks normal (`curl -o /dev/null` exits 23). | svar → native Windows program | Caused by the `MSYS_NO_PATHCONV=1` that svar passes to children (README 4.11). Use `nul`, or a file in the work directory. |
| 20 | A non-ASCII argument passed from Git Bash to a native Windows program can arrive garbled (a Japanese JSON body sent with `curl -d` reached the server as different bytes). | Git Bash → native Windows program | Pass the data through a UTF-8 file (`curl --data-binary @file`). The conversion that changed it is not verified. |

## Native Windows → Git Bash (#1–#4, #9)

Windows passes a single command-line string when it creates a process. Native callers such as Python serialize their argument list into that string. The MSYS startup code then reconstructs an argument list using its own quoting and expansion rules. A change at this point can affect a script path, option, pattern, or command body. Bash can successfully run the altered command.

**#1. Truncation.** Source inspection of msys2-runtime 3.6.9 traced the limit to the fixed-size pattern buffer in `glob.cc`, reached through `build_argv` and `globify` in `dcrt0.cc`. The affected words include those processed as patterns and arguments quoted by the native parent to preserve spaces. The observed ceiling was `8192 − MB_CUR_MAX`. The project predicted the locale dependence from the source before measuring it.

| Child locale | `MB_CUR_MAX` | Measured maximum, code points |
|---|---:|---:|
| C or ISO-8859-1 | 1 | 8,191 |
| SJIS | 2 | 8,190 |
| EUC-JP | 3 | 8,189 |
| UTF-8 | 6 | 8,186 |

The child selects its locale before rebuilding the argument list. The limit applies per affected argument. In the reported Unicode test, an argument containing 9,000 emoji was cut at 8,186 code points. A 9,022-byte command submitted by PowerShell lost its last operation and still returned 0. An independent 9,029-byte ASCII test also executed only the prefix and returned 0.

**#2. Expansion.** The runtime can expand `*`, `?`, bracket patterns, braces, and a leading tilde. It can also change an argument that the caller intended as a regular expression. Some changes depend on the files in the working directory. A short rejection pattern in svar 0.5.0 arrived with a different meaning, so the intended output check was lost. Version 0.6.0 added the full-vector digest.

**#3. Line boundaries.** MSYS treats space, tab, LF, and CR as separators in this path. Python and Node did not quote an argument solely because it contained a newline. An embedded newline split the argument and a leading one could disappear. Windows PowerShell 5.1 quoted the tested argument and preserved its newline.

**#4. Quotes and backslashes.** Python, Node, and Windows PowerShell 5.1 serialize quotes differently. In the double-quote case in the original test, Python changed the quote into a backslash, Node preserved it, and PowerShell removed it. A run of *n* backslashes inside quotes became ⌈*n*/2⌉ backslashes with all three parents. Quoted DOS paths can also be affected.

**#9. Response files.** During startup the runtime can read a file named by an unquoted `@` argument after the initial argument. Its contents can change both the values and the number of arguments. This was observed with all three native callers. The tested runtime left an unreadable reference unchanged and limited nested expansion to ten levels. The full-vector digest checks these changes as well as the command body.

| Property checked at the receiving process | Python 3.14.7 | Node v22.23.2 | Windows PowerShell 5.1 |
|---|---|---|---|
| Brace pattern, wildcard, escaped brackets | Changed | Changed | Changed |
| A pair of backslashes inside quotes | Became one | Became one | Became one |
| Embedded newline | Split | Split | Preserved |
| Embedded double quote | Changed | Preserved | Removed |
| Response-file interpretation | Observed | Observed | Observed |

`MSYS=noglob` prevented the truncation, pattern expansion, and paired-backslash change in the tests. Newline splitting remained, and an ordinary quoted multiword value no longer survived intact. File transport avoids depending on that setting.

## WSL and multiple process boundaries (#5, #10)

**#5. WSL.** On the default `wsl.exe --` route tested, the launcher rejoined arguments without preserving their original quoting. Newlines, expressions, and strings intended to stay literal changed meaning. A 40,000-character argument failed explicitly with `Argument list too long`. The `wsl.exe -e` control preserved argument boundaries in the tested cases. svar's WSL support writes a file and passes its mounted path to Linux. When the caller launches the Linux copy of svar through the default WSL route, automatic parent detection cannot cover the Windows side. The explicit vector digest detected the mismatch and returned 4.

**#10. Shell-built invocations.** Once an intermediate shell constructs new arguments, svar sees that shell as its parent and cannot infer what the native caller originally meant. The reported single-command `exec` case also showed different parent-ID behavior. Call svar directly with a digest computed by the original caller, or carry the program in a file or checked stdin.

| Tested route | 9,000 characters | 40,000 characters | Patterns | Newlines | Quotes |
|---|---|---|---|---|---|
| Native Windows → MSYS | Silently truncated at 8,186 | Same | Expanded | Could split | Could change |
| MSYS Bash → MSYS Bash | Intact | Intact | Intact | Intact | Intact |
| MSYS Bash → default WSL launcher, via arguments | Intact | Explicit size error | Intact | Could split | Intact in these cases |
| svar `sh` or `wsl`, via file | Intact | Intact | Intact | Intact | Intact |

MSYS processes can pass their argument vectors to each other without the native Windows command-line reconstruction step. That accounts for the difference in direction.

## Text and output capture (#7, #11–#14)

**#7. Byte classification.** In the tested Git Bash C locale, `[[:space:]]` included byte `0xA0`. It matched the final byte of the UTF-8 encoding of ム (`E3 83 A0`), splitting the name セラフィム. The Linux C-locale control preserved the name. svar's parser now uses explicit space and tab. Attribution of the observed classification to newlib remains **unverified**.

**#11. PowerShell encoding.** Windows PowerShell 5.1 used its default ASCII `$OutputEncoding` for the native stdin pipeline. Non-ASCII input became question marks. In the original test those characters subsequently matched a filename and svar reported `ok`. Send UTF-8 bytes explicitly and check the body at the receiver.

**#12. CRLF.** Text-mode output from a parent such as Python can convert LF to CRLF. Git Bash 5.3.15 accepted the example script, whereas Bash under WSL retained a CR in a directory name. The directory change failed, but the last line succeeded. With explicit checks, svar returned 4 for 31 received bytes against 28 intended bytes.

**#13. Parsing a carriage return inside command substitution.** Certain positions of an ANSI-C-quoted carriage return inside a double-quoted expression gave an unexpected-end-of-file diagnostic before the script ran. The project compared the same labeled cases on three builds.

| Recorded cases | Git Bash 5.3.15 | WSL Bash 5.3.9 | MSYS2 Bash 5.3.20-3 / runtime 3.6.12-1 |
|---|---|---|---|
| c1–c4, affected quote positions | Parse error | Passed | Exit 1 in all four |
| c5–c7, comparison cases | Passed | Passed | Passed |
| Quoted-tab comparison | Passed | Passed | Passed |

The December 10 comment on claude-code#112905 also reported a problem with a quoted tab. The quoted-tab comparison passed on the measured builds. Generating a required CR at execution time with `printf` avoided the parser problem in the tested case. svar receives a nonzero exit and reports `err`.

The MSYS2 patch `0005-bash-4.3-msys2-fix-lineendings.patch` changes carriage-return handling in the Bash input reader. Its role is a hypothesis. No matched build with that patch removed was tested. GNU Bash patches `bash53-010` through `bash53-015` did not change `parse.y`; the later `bash53-016` through `bash53-020` did not change it either. A patch-file inventory alone cannot establish causation.

**#14. Trailing output bytes.** Bash command substitution discards a trailing LF. For output ending in bytes `61 0d 0a`, Git Bash 5.3.15 captured `61`, while WSL Bash 5.3.9 captured `61 0d`. For output ending in `61 0d` alone, both preserved the CR. The CRLF difference **persists on MSYS2 Bash 5.3.20-3 / runtime 3.6.12-1**. Whether this is intentional Windows compatibility behavior remains open. As a result, svar's `{name.out}` can differ by platform. For byte-exact verification, write output directly to a file and inspect its bytes independently of shell substitution.

## Carriage returns, arrays and paths inside MSYS Bash (#15–#18)

Measured on 2026-12-12 with Git Bash 5.3.15, MSYS2 Bash 5.3.20-3 and Bash 5.3.9 under WSL. Each entry has a script in `repro/` that prints the bytes.

**#15. Array assignment through a declaration.** `local a=("$@")`, `local -a b=("$1")`, `declare -a c=("$1")`, `local -A h=([k]="$1")` and `readonly -a r=("$v")` lost every CR inside the elements on both MSYS builds: `a CR LF b` became `a LF b`, and `a CR b` became `ab`. A plain assignment (`local d; d=("$@")`, `e+=("$1")`) and a scalar `local s="$1"` kept the bytes. Bash under WSL kept them in every form. The loss is silent. svar itself copied its arguments this way, so a command with CR LF line ends arrived without its CRs and the `normalized` mark was never set. svar now reads its arguments in place (fence `c_crlf_normalized`, mutant `arr_copy`). `repro/cr_in_array_decl.sh`

**#16. `$'\r'` inside `$( … )`.** With the CR written as an ANSI-C quote inside a command substitution, both MSYS builds ran the command without it: `$(printf '%s' $'a\r\nb')` produced `a LF b`. The same text inside backticks, a variable assigned outside the substitution, and a CR produced by `printf '\r'` kept the CR. Bash under WSL kept it everywhere. This is the silent sibling of #13 and fits the same hypothesis (the text of the substitution is read again through the patched input reader); no build without that patch was tested. One of this project's own fences was written this way and checked nothing until it failed. `repro/cr_ansi_in_comsub.sh`

**#17. PowerShell 5.1 in a directory with brackets.** Started with the current directory `…\[set]`, Windows PowerShell 5.1.26100.9818 reported `Get-Location` as `C:\WINDOWS\System32\WindowsPowerShell\v1.0`, while `[Environment]::CurrentDirectory` was the real directory. Relative paths given to cmdlets and to .NET calls then resolve in two different places. Running `Set-Location -LiteralPath ([Environment]::CurrentDirectory)` first restored the location in the measured case. A separate measurement with PowerShell 7.7.1 showed the real directory in both. `repro/ps51_bracket_cwd.sh`

**#18. `cygpath` in the C locale.** `LC_ALL=C cygpath -m` on a path ending in `sp ace 日本` printed it up to `sp ace ` and exited 0; under `LC_ALL=C.UTF-8` the path was complete. svar keeps `LC_ALL=C` for its own parsing, so its `wsl(…)` call lost the command file whenever `TMPDIR` contained non-ASCII characters (exit 127 from the Linux side). It now converts paths under a UTF-8 locale (fence `wsl_spaced_tmp_and_args`, mutant `wpath_c`). `repro/cygpath_c_locale.sh`

**Changes in svar 0.8.0 for earlier entries.** #5: `wsl(…)` starts `wsl.exe -e bash FILE ARGS…`; paths with spaces and non-ASCII characters and each script argument arrived intact in the fences, and the earlier restriction on path characters is gone. #12: loading a script turns CR LF into LF (a lone CR stays), and the one-command form adds `"normalized":"crlf"` to the voice when it did. #14: `{name.out}` and the displayed `out` have trailing CR and LF removed by svar itself, identically on Windows and Linux; `{name.path}` gives the exact bytes.

## Other entries (#6, #8)

- **#6. Locale propagation.** svar 0.4.0 exported its internal `LC_ALL=C` to `sh(…)` and `wsl(…)` children. For an MSYS child this moved the observed #1 ceiling to 8,191. Version 0.4.1 restored the caller's locale for children.
- **#8. Pipeline status.** The default status of a pipeline is that of the last stage. A successful output filter can hide an earlier test failure on any Bash. Use `@expect` or `@reject` to verify the expected result.

## Native programs started from svar (#19, #20)

- **#19. `/dev/null` for native programs.** svar gives children `MSYS_NO_PATHCONV=1`, so an argument that starts with `/` reaches a Windows program unchanged. That includes `/dev/null`: on 2026-12-13 `curl -s -o /dev/null -w '%{http_code}' URL` printed `200` and still exited 23 inside svar, and 0 outside it. In a line that runs a native Windows program, write `nul` instead, or a file in the work directory.
- **#20. Non-ASCII arguments to native programs.** On the same day `curl -d '{"body":"二行目"}'` from Git Bash stored different bytes on a local server; the same body sent with `--data-binary @file` (UTF-8) arrived intact. Which conversion changed the argument was not verified.

## Claude Code on Windows

The following entries summarize the product's published changelog. They describe the harness's handling of Git Bash commands. Only the 2.1.337 observations below were measured in this report. [Claude Code changelog](https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md)

| Version | Reported change |
|---|---|
| 2.1.335 | Long Bash commands on Pro and Max arrive intact or are refused with a message. |
| 2.1.336 | Extended the changes to Team, Enterprise, and API keys. Added `disableWindowsBashCommandSplit`. |
| 2.1.337 | Extended long-command handling to Bedrock, Vertex, Foundry, gateway sign-ins, and clients with telemetry disabled. |
| 2.1.340 | Changed Bash backslash handling to match Git Bash. |
| 2.1.341 | Refuses most commands when a `PreToolUse` hook doubles backslashes. The changelog recommends removing the obsolete hook. |

In the 2.1.337 measurement, a command of over 10,000 characters reached its final marker. The observed Bash `-c` argument was 1,581 characters, consistent with the harness splitting the command. A short command still reduced two backslashes to one. Other native callers do not automatically inherit this harness behavior.

## External reports

Statuses are the project's **2026-12-12 snapshot**. An issue report and a local measurement are separate evidence.

| Report | Subject | Recorded status |
|---|---|---|
| [git-for-windows/git#6516](https://github.com/git-for-windows/git/issues/6516) | 8,186-character limit | Open |
| [git-for-windows/git#6517](https://github.com/git-for-windows/git/issues/6517) | Quoted backslashes and `MSYS=noglob` | Open |
| [msys2/msys2-runtime#404](https://github.com/msys2/msys2-runtime/issues/404) | Argument truncation | Open |
| [anthropics/claude-code#85111](https://github.com/anthropics/claude-code/issues/85111) | Bash tool truncation | Open |
| [anthropics/claude-code#97692](https://github.com/anthropics/claude-code/issues/97692) | Bash tool truncation | Open |
| [anthropics/claude-code#102533](https://github.com/anthropics/claude-code/issues/102533) | Truncation and backslashes | Open |
| [anthropics/claude-code#112905](https://github.com/anthropics/claude-code/issues/112905) | Commands over 8 KB | Open |
| [anthropics/claude-code#92543](https://github.com/anthropics/claude-code/issues/92543) | Truncation and backslashes | Closed 2026-11-20 as a duplicate of #102533 |
| [NousResearch/hermes-agent#156436](https://github.com/NousResearch/hermes-agent/issues/156436) | Wrapper exceeded the length limit | Closed 2026-11-30 |
| [rtk-ai/rtk#4326](https://github.com/rtk-ai/rtk/issues/4326) | Backslashes inside quotes | Open |

A Git for Windows member traced knowledge of the behavior back to at least 2014 in an October 26 comment on #6516 citing the Cygwin mailing list. The report does not establish why the behavior persisted.

## Evidence and open questions

The repository keeps the comparison cases in `repro/cr_in_comsub.sh`, the five-route comparison in `repro/split4.py`, and the length, quoting and same-runtime observations in `repro/received.py`, `repro/edge_bisect.py`, `repro/quoted.py`, `repro/split.py`, and `repro/inside.sh`. Native caller and receiver checks are under `tests/native/`, including `probe.sh`. The legacy Python implementation exposes the diagnostic `svar.msys.doctor(bash)`.

| Area | Regression check names |
|---|---|
| Length and full-vector integrity | `sh_len9000`, `c_len_refuses`, `c_edge_refuses`, `c_ja_refuses`, `native_bash_c_silently_cut`, `native_svar_*`, `native_*_len_hash_refused`, `argv_sha_refuses` |
| Expansion and quoting | `sh_glob`, `c_split_refuses`, `sh_quotes`, `c_sha_refuses`, `native_*_brace_*`, `native_*_star_*`, `native_*_bs_*`, `native_*_bs2_*`, `native_*_quote_*`, `native_*_at_*` |
| Newlines and WSL | `sh_newline`, `native_py_newline_*`, `native_node_newline_*`, `native_ps_newline_intact_runs`, `wsl_*` |
| Locale, names, output expectations | `child_lc_unset`, `child_lc_kept`, `name_with_A0_byte`, `expect_mismatch_err`, `c_expect` |

Source references for MSYS2 runtime tag `msys2-3.6.9` are `winsup/cygwin/dcrt0.cc` (argument construction, file expansion, and initial locale), `winsup/cygwin/glob.cc` (pattern processing), `winsup/cygwin/winsup.h` (separators), and `winsup/cygwin/local_includes/wchar.h` lines 56–62 (character conversion). The Bash-side references are the MSYS2 line-ending patch and the GNU Bash 5.3 patches listed under #13.

Still unverified are the cause of #13, the difference from the external quoted-tab report, and the conditions for reported truncation in Claude Code 2.1.341. Coverage also remains open for PowerShell 7 and `cmd.exe` as parents, intermediaries other than the tested `timeout.exe` case or multiple wrappers, stock Cygwin, and digest handling with non-UTF-8 child locales. A byte mismatch in the last case is expected to produce exit 4, but that prediction was not measured here.
