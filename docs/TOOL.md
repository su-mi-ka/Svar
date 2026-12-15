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
| `again` | Script mode: work directory from an earlier result |

Supply exactly one of command and script. Script mode supports write, pipes, fan-out, @in, @serve and named dependencies.
Use decorators in script mode; command-only options are rejected there.

The adapter preserves the run directory and returns its path for resumption and full output. It distinguishes serving,
stopped, failed and reused records. Unknown outcomes remain unknown instead of being described as not executed.
A whole-tool timeout stops the local process tree and reports that the effect is undetermined.

The host pins a copy of bin/svar in its vendor directory; FIO_SVAR can explicitly select another installation.
The adapter sources, host configuration and credentials are not part of this shell distribution.

## 日本語

フィオの常駐ツール `svar` は、完成版の解釈器を同梱して呼びます。命令も引数もファイルで渡して照合します。
シェル本体はPython不要、フィオとの接続部分だけがPythonです。

`command` にBashの命令、または `script` に名乗りからの記術を渡します。`cwd` で作業場所、
`plan` で実行しない計画、`again` で前回の「再開と全文の記録」の道を指定できます。
`script` は行ごとの並列・パイプ・write・一時サービス・読み戻しを扱います。

再開に必要な記録を消さず、返りには維持中・停止・前回の結果・項目ごとの数を表示します。
道具全体の上限で止めた場合も、どこまで実行されたかは未確定として返します。
