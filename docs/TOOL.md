# Native agent tool

Windows programs can also call `bin/svar.exe` directly after running `windows/build.ps1`. This console executable starts Git Bash and inherits standard input, output, error, and the current directory. Pass the program as a file or send it to `svar -` on stdin. The executable transports its received argument vector in a UTF-8 file with NUL separators. The calling shell still interprets its own command line, and the Windows process argument limit still applies. Use `tests/windows-launch.ps1` to exercise both shell lookup and direct process calls. The FIO tool below remains available.

The FIO tool named `svar` runs this interpreter, using file transport for both the program and the argument vector.
The tool is a Python host adapter; the shell interpreter itself remains Bash-only.

| Argument | Meaning |
|---|---|
| `command` | Bash source for the checked single-command mode |
| `script` | Complete Svar source including an actor line |
| `actor` | Actor for command mode |
| `cwd` | Working directory |
| `expect`, `reject` | Command-mode output checks |
| `timeout_sec` | Command deadline, or whole script limit |
| `wsl` | Command mode in WSL |
| `plan` | Parse a script and show its waves without executing |
| `auto` | Script mode: apply syntax repairs (default true). False preserves strict parsing; plan mode always reads the original script. |
| `again` | Work directory from an earlier result. With `script`, that script resumes it (`--again`). Alone, the run resumes from the script kept in the directory (0.25.0) |
| `fix` | With `again` and no `script`: only the statements to replace or add; the rest of the kept script and the results that passed are reused (`svar --with`, 0.25.0) |

Supply exactly one of command and script, or `again` alone (optionally with `fix`). Script mode supports write, pipes, fan-out, @in, @serve and named dependencies.
Use decorators in script mode; command-only options are rejected there.

The adapter preserves the run directory and returns its path for resumption and full output. It distinguishes serving,
stopped, failed and reused records. Unknown outcomes remain unknown instead of being described as not executed.
When a script reaches its time limit, the adapter first asks Svar to stop (TERM). Svar then returns the voices of the
lines that finished and its work directory, so the run can be resumed. Only if Svar has not ended 30 seconds later is
the local process tree stopped, and the effect reported as undetermined.

The host pins a copy of bin/svar in its vendor directory; FIO_SVAR can explicitly select another installation.
The adapter sources, host configuration and credentials are not part of this shell distribution.

## 日本語

フィオの常駐ツール `svar` は、完成版の解釈器を同梱して呼びます。命令も引数もファイルで渡して照合します。
シェル本体はPython不要、フィオとの接続部分だけがPythonです。

`command` にBashの命令、または `script` に名乗りからの記術を渡します。`cwd` で作業場所、
`plan` で実行しない計画、`again` で前回の「再開と全文の記録」の道を指定できます。
`again` だけを渡すと、置き場に残した記術で続きから走ります。`again` と `fix`（直す文だけ）を渡すと、
名前の合う文を置き換えてから続きを走らせます（0.25.0）。
`script` は行ごとの並列・パイプ・write・一時サービス・読み戻しを扱います。

再開に必要な記録を消さず、返りには維持中・停止・前回の結果・項目ごとの数を表示します。
記術の上限が来たら、先に svar へ止まるよう伝えます。svar は終わっていた行の声と置き場を返すので、続きから走らせられます。
それでも終わらない時だけ子ごと止め、どこまで実行されたかは未確定として返します。
