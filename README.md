# Svar

**AI × HUMAN**  
A shell language that accelerates the more you write it, for people and AI agents alike.  
Lines that don't read each other run side by side; only the ones that didn't pass come back, by name.  
Make friends with the angel.

**Seraph's Voice, Again, Reply.**

Svar is a shell language for people and AI agents. It extends Bash with named steps, dependencies and observed outcomes. Plain Bash files can run through it;
section 2 defines the compatibility limits. One Bash 5 file runs it on Linux and Windows (Git Bash) alike. No Python, no Node, no daemon.

## Thirty seconds

A check that does not pass, piped into `tail`:

```bash
cat > check.sh <<'E'
echo "12 tests, 1 failed"
exit 1
E
bash check.sh | tail -n 1; echo "exit: $?"
```

```text
12 tests, 1 failed
exit: 0
```

Bash reports `tail`'s exit code, so an agent reading `0` goes on to ship. The same line in Svar:

```bash
cat > first.svar <<'E'
As Agent, plz.
lint = sh("echo lint clean")
test = sh("bash check.sh | tail -n 1")
ship = test?.sh("echo shipped > release.txt")
E
bash /path/to/Svar/bin/svar --brief --lang en first.svar; echo "exit: $?"
```

```text
{"name":"lint","state":"ok","out":"lint clean"}
{"line":3,"name":"test","state":"err","code":0,"out":"12 tests, 1 failed","err":"","attempts":1,"note":"On the left of the last |, bash (exit 1) did not pass"}
{"line":4,"name":"ship","state":"skipped","code":null,"out":"","err":"","attempts":0,"note":"receiver \"test\" was not ok (?.)"}
{"reply":{"text":"Completed: lint\nDid not pass: test\nSkipped: ship"},"summary":{"state":"err","actor":"Agent","work":"/tmp/svar.X5DaWw","said":{"done":["lint"],"failed":["test"],"skipped":["ship"]}}}
exit: 1
```

`test` is `err`, so `ship` never started and `release.txt` does not exist. `lint` does not read `test`, so it ran alongside. The last record is the reply an agent can repeat as it is.

## Fix it, and go on

The last record above returns a work directory in `summary.work`. That directory is the run, as far as it got: the
script and the results of the steps that passed are kept there. Fix the check, then hand the directory back to Svar:

```bash
printf '%s\n' 'echo "12 tests, 0 failed"' > check.sh
bash /path/to/Svar/bin/svar --brief --lang en /tmp/svar.X5DaWw; echo "exit: $?"
```

```text
{"name":"lint","state":"ok","out":"lint clean","reused":true}
{"name":"test","state":"ok","out":"12 tests, 0 failed"}
{"name":"ship","state":"ok"}
{"reply":{"text":"Completed: test, ship\nReused without rerunning: lint"},"summary":{"state":"ok","actor":"Agent","work":"/tmp/svar.UJOyxG","again":"/tmp/svar.X5DaWw","said":{"done":["test","ship"],"kept":["lint"]}}}
exit: 0
```

`lint` did not run again. `test`, which had not passed, ran; `ship`, which was waiting for it, ran for the first time.
When a statement itself needs fixing, write only that statement and add it with `--with`:

```bash
printf '%s\n' 'ship = test?.sh("echo shipped twice > release.txt")' > fix.svar
bash /path/to/Svar/bin/svar --brief --lang en --with fix.svar /tmp/svar.UJOyxG; echo "exit: $?"
```

```text
{"name":"lint","state":"ok","out":"lint clean","reused":true}
{"name":"test","state":"ok","out":"12 tests, 0 failed","reused":true}
{"name":"ship","state":"ok"}
{"reply":{"text":"Completed: ship\nReused without rerunning: lint, test"},"summary":{"state":"ok","actor":"Agent","work":"/tmp/svar.SCxV6b","again":"/tmp/svar.UJOyxG","said":{"done":["ship"],"kept":["lint","test"]}}}
exit: 0
```

A statement with a name the script already has is replaced; a new name is appended. The script is not written again,
and the fixed run returns a work directory too, so fixes stack. A run that was stopped (a deadline, Ctrl+C) also
returns its work directory in its last record (section 4.8).

## Three things to remember

1. The first statement is `As NAME, plz.` Everything else can stay Bash.
2. A line with a name, `name = sh("...")`, starts without waiting for the other lines. A line that needs an earlier
   result writes `{name.out}` and waits for that line.
3. Bash's `;`, `&&`, `||` and `|` are written like this between named lines:

| Bash | Svar | Runs |
|---|---|---|
| `a; b` | `b = a.sh("...")` | after `a` ends, passed or not |
| `a && b` | `b = a?.sh("...")` | only when `a` passed |
| `a \|\| b` | `b = a!.sh("...")` | only when `a` did not pass |
| `a \| b` | `b = a \| sh("...")` | with `a`'s output on standard input |

Marks (`@timeout`, `@expect` and the rest) can wait until you need one; section 3.5 lists them. A mistake is cheap: the
run returns how far it got, and you continue from there with only the statements you fix.

## What it moves into the language

An agent types shell faster than it can check what it typed. Svar moves the checks out of the agent's attention and
into the language:

- **Every step has a name and one of four states**: `ok`, `err`, `unknown`, `skipped`. Passing and not passing never share a shape.
- **Sent is not done.** A step whose declared read-back does not pass is `unknown`, and the last line of output says so.
- **The language writes the reply.** The final line states what may be called done, from observation. The agent repeats it; it does not compose it.
- **Svar declarations are checked before execution.** An unknown call, an unknown mark, a name that does not exist yet, an unterminated string or an empty command stops the script before its first line runs.
- **Text is never an argument.** Commands, blocks and data travel in files and pipes, so length, newlines, quotes and globbing cannot change them on the way.
- **Independent steps run together.** Lines that do not read each other start in the same wave, `|*` fans one step out over the lines of an earlier output, and `@serve` keeps a process alive for later steps and manages its process group until the run ends.
- **A step can write the next steps.** `gen | svar()` runs the statements another step wrote as one more Svar, with the same checks, and its lines join the voices as `run/name`. Fixed scripts are read, nested ones too, before the first line runs.
- **Human rights.** A person names themselves with `As NAME, plz.` like a program, then says `Hello, world`: sudo asks for the password at the terminal, and from that line on, children included, the reasons Svar asks a program for are not needed.
- **A second run can reuse prior results.** `--again` keeps what was verified, re-checks what was only sent, and runs only what has to run.
- **Other languages run the same way.** `ruby(...)`, `pwsh(...)`, `go(...)`, `c(...)` and thirty more follow the rules of `sh`, `py` and `node`: the code travels in a file, and the step reports the selected tool's exit code. For the C, C++ and Rust build entries, it reports the compiler's exit code if compilation fails and the executable's exit code otherwise (3.2; `svar --langs`).

The name follows bash (Bourne-Again SHell). *Svar* is Swedish and Norwegian for "answer".

This document specifies Svar 0.25.0 (`bin/svar`).

On Windows, run `.\windows\build.ps1` once after cloning, then invoke `.\bin\svar.exe` from PowerShell, cmd, or another process. Put that checkout's `bin` directory on the calling process's PATH to use `svar` by name. The launcher inherits stdin, stdout, stderr and the working directory and returns the interpreter's exit code. It starts Git Bash directly. For a custom Git install, set `SVAR_BASH` to its absolute `bash.exe` path.
日本語の仕様書: [README.ja.md](README.ja.md) / What we found in bash on Windows: [windows/README.md](windows/README.md)

### Preview and run repairs

Running a Svar file or stdin with `--auto` (or `SVAR_AUTO=1`) applies parser-recognized syntax repairs before the run. Auto exists so that a program a writer meant can run. It repairs syntax only: it never changes the semantics, that is, how the language reads the computed results (exit codes, outputs), and it is not where defects of the language are fixed (since 0.23.0 string escapes and the left of the last `|` are read the same with or without it). Since 0.22.0 Auto is not the default (0.21.0 and 0.21.1 enabled it by default): in the author's words, with Auto on by default the course of a run, its causes, its timeline and its meaning cannot be controlled as intended. Defects of the language itself are fixed by computation in the language, not by Auto; without it Svar reads the original syntax. A clean script produces the usual execution records either way. If Svar corrects syntax, it adds a JSON Lines `repair` record with the physical line and rule for each applied change. The input file stays intact. `--no-auto` wins over `SVAR_AUTO=1`, and an explicit `--auto` wins over `SVAR_AUTO=0`.

For clients that parse JSON Lines, each entry in the execution record's `repair.changes` contains `line`, `rule`, and `selected: true`. If Svar has recognized a repair and subsequently refuses the program before it starts, it reports `repair.action: "blocked"`. A syntax refusal exits 2. A refusal before any repair is recognized can have just an error record. The `"run"` action means execution setup succeeded. The test itself can still return a nonzero code and leave an `err` in the trace.

Use `svar --auto --plan script.svar` or `svar --auto --graph script.svar` to inspect the dependencies an ordinary run would use after syntax repair. Each prints its usual output (one plan JSON record or a Mermaid graph) without executing any steps. Plain `--plan` and `--graph` read the original syntax. Expanded child scripts keep their usual syntax checks.

Use `svar --fix script.svar` to preview corrections and suggestions, with the source, before/after text, reasons, and wave plan. This preview never executes the script. The single-command interface (`-c` or `-s`) consumes literal commands and does not accept repair options.

| Form | Execution rule | Repair |
|---|---|---|
| `@strict step = py(...)` | Python already reads a nonzero exit as not passing. Shell strict mode applies to sh and wsl. | Remove the redundant mark. |
| `!\| undo = sh(...)` | A rescue requires a named receiver. Only its `err` enables the handler. | Bind this incomplete form to the immediately preceding named step using `!.`. No input is piped. |
| `check = writeStep.sh(...)` | A dot waits for completion in any state. A success guard waits for `ok`. | Preview `?.` when the receiver may have side effects. Auto retains the original edge. |
| `check = writeStep?.sh(...)` followed by `undo = check!.sh(...)` | If the write does not pass, the check is skipped. A skipped check never triggers its rescue. | Preview attaching the rescue to the earlier operation. Review which step not passing the handler should cover. |

The left of the last `|` (`pipe_known`; under Auto in 0.22.0, in every run since 0.23.0. The exit codes are computed results; reading them as `ok`, `err` or `unknown` is a deterministic machine reading that the language defines as its semantics. It belongs to the language itself, not to Auto, which repairs syntax toward what a writer meant). When an `sh` line exits 0 but a command on the left of the last pipeline it ran does not, Svar names that command from the script text and applies its exit contract, unless that name was a shell function or an alias when the line ended (the EXIT trap records `declare -F` and `alias -p`, so a function named `grep` is not read as grep). Lines with a success condition (`@strict`, `@expect`, `@reject`, `@verify`) are still judged by that condition.

| Command on the left | Reading |
|---|---|
| `grep`, `rg`, `diff`, `cmp`, `test`, `expr`, `which`, `pgrep`, `git grep`, `git diff` and similar | Exit 1 answers "nothing found" or "different": `ok`, with the reason in `note`. Exit 2 or more is `err` |
| `ls`, `find`, `du`, `stat` and similar | They may print what they could read and still exit nonzero: `unknown`, as before |
| A later command may stop reading early (`head`, `grep -q`, ...) | The left may have been cut off: `unknown` |
| `sudo` in front, exit 1 | sudo also exits 1 when it could not run the command, so it is not read as the command's answer: `unknown` (0.24.6) |
| A name with a path, such as `script/test` | Your own script, not the builtin `test`: nonzero is `err` (0.24.6) |
| Standard error contains `Broken pipe` | The reader closed first (Python and Node report it instead of dying by SIGPIPE): a left command that ended with 1, 101 (Rust) or 120 (Python failing to flush at exit) is not counted as a step that did not pass. Any other exit code is still read (0.24.3) |
| Any other command (`python`, `node`, `pytest`, `sh`, ...) | Nonzero (141, SIGPIPE, aside) is `err` |
| The name cannot be read (a name decided at run time such as `$x`, more than one pipeline in the text) | No guessing: `unknown`, as before |
| The name was a function or an alias when the line ended | Its exit status is not the command's: `unknown` |

This reading does not depend on `--auto` (0.22.0 applied it only under Auto, so the same run had a different state with and without the flag). Expanded child scripts read the same way.

A write’s exit status describes the whole step. Earlier changes made inside a Python or shell call can survive a later step that does not pass. Put recovery on the step whose effects it can reverse. If a later check also needs recovery, give that case its own handler. A read-back that does not pass is `unknown` and does not select an error rescue.

Repairs use parsed Svar tokens. Bash, quoted command text, heredoc contents and plugin code stay under their own language rules. Additional parse errors block execution. `repair.source` uses the parser’s normalized LF line endings.

To check a normalization on a deterministic example, apply the reported execution repairs to a separate copy and run it with `--no-auto` against the same initial inputs in a fresh directory. Compare the dependency edges, named outcomes, command output and changed files. Timestamps, temporary paths and the automatic repair notice belong to the individual run. A review suggestion can change a dependency or which branch runs, so it requires its own comparison.

### Develop with a test that does not pass yet, then resume

In an empty directory, save the following as `development.svar`. This example uses Bash, Svar 0.23.0 on `PATH`, and Python 3. The index step appends a line to a file, so its contents will tell you how many times that step actually ran.

```svar
As Author, plz.
index = sh("printf 'index built\\n' >> index.log")
@strict @pure("reads only the example under test") check = py <<'PY'
from pathlib import Path
import sys
value = Path("sample.txt").read_text(encoding="utf-8").strip()
if value != "42":
    print(f"expected 42, got {value}", file=sys.stderr)
    sys.exit(7)
print(value)
PY
report = check.say("check={_.state}, code={_.code}")
passed = check?.say("test passed")
```

```bash
printf '41\n' > sample.txt
svar --auto --plan development.svar
svar --auto --graph development.svar
status=0
svar --auto development.svar > first.jsonl || status=$?
printf 'First exit: %s\n' "$status"
```

The plan puts `index` and `check` in wave 0. The graph shows two different edges from `check` to wave 1. Neither inspection creates `index.log`. When executed, Auto removes the shell-only `@strict` from the Python call on line 3. Python still sees the value `41`, writes `expected 42, got 41` to stderr and exits 7. Svar exits **1**. The ordinary receiver lets `report` record what did not pass; the success guard keeps `passed` from claiming the test passed.

Correct the input and resume from the directory named in the first run's final JSON record. Leave `development.svar` as written.

```bash
previous=$(python3 -c 'import json; print(json.loads(open("first.jsonl", encoding="utf-8").readlines()[-1])["summary"]["work"])')
printf '42\n' > sample.txt
svar --auto --again "$previous" development.svar > second.jsonl
wc -l < index.log
```

| Step | First run, exit 1 | Resumed run, exit 0 |
|---|---|---|
| `index` | `ok`, appended one line | `ok`, `reused: true`. The file still has one line. |
| `check` | `err`, code 7 | `ok`, code 0, output `42` |
| `report` | `ok`, output `check=err, code=7` | `ok`, output `check=ok, code=0` |
| `passed` | `skipped` | `ok`, output `test passed` |

The first run's trace still contains the test that did not pass. Resumption retries an `err` line, so the test reads the corrected file. Changes to arbitrary external files do not by themselves invalidate a previously successful step. Section 4.8 describes how to declare and check external effects.

## Contents

1. [Try it](#1-try-it)
2. [Bash compatibility](#2-bash-compatibility)
3. [Statements](#3-statements)
4. [Running](#4-running)
5. [Output](#5-output)
6. [Exit codes](#6-exit-codes)
7. [One command in place of `bash -c`](#7-one-command-in-place-of-bash--c)
8. [Environment variables](#8-environment-variables)
9. [What the language closes](#9-what-the-language-closes)
10. [Platforms](#10-platforms)
11. [Fences (tests)](#11-fences-tests)
12. [Ideas it stands on](#12-ideas-it-stands-on)
13. [History](#13-history)

## 1. Try it

```
git clone https://github.com/su-mi-ka/Svar.git && cd Svar
bin/svar examples/superset.svar               # run
bin/svar --plan examples/superset.svar        # do not run: show waves, waits and effects
bin/svar --brief examples/superset.svar       # run, and print a short reply (5.4)
bin/svar --as me build.sh arg1 arg2           # any bash script, unchanged
bin/svar --as me -s < command.sh              # one command, in place of bash -c (section 7)
bin/svar --again /tmp/svar.XXXXXX script.svar # continue an earlier run (section 4.8)
bin/svar /tmp/svar.XXXXXX                     # continue it with the script it kept (section 4.8)
bin/svar --with fix.svar /tmp/svar.XXXXXX     # continue it with some statements replaced (section 4.8)
bin/svar examples/expand.svar                 # steps that write steps (section 4.12)
bin/svar --help
bin/svar --version
```

If `bin/svar` has no execute bit, call it as `bash bin/svar ...`. It needs bash 5 or later and coreutils
(`mktemp`, `sha256sum`, `timeout`, `sed`, `grep`, `cmp`). `iconv` is used when present. Svar checks for `grep` and `cmp`
before it reads a script: `@expect`, `@reject` and `--again` compare with them, and read their exit 1 as "no match" and
"different". When one is missing, nothing runs: Svar exits 2 and names it in the JSON (`"missing":["grep"]`, 0.24.3).

`examples/superset.svar` (the fence `example_superset` runs this file as it is):

```
#!svar
As Raphael, plz.

# 1. Plain bash stays bash. These lines run as one chunk (one bash process), in order.
set -eu
mkdir -p site
printf 'alpha\nbeta\ngamma\n' > site/names.txt

# 2. svar statements are named and observed. Lines that read nothing from each other start together.
names = read("site/names.txt")
host = sh("uname -s")

# 3. write: temp file, rename, then read the bytes back (sha256) before the line may say ok.
page = write("site/index.txt") <<END
built on {host.out}
END

# 4. |* runs the block once per line of the receiver's output, in parallel, in input order.
sizes = names |* sh <<'END'
printf '%s has %s letters\n' "$SVAR_ITEM" "${#SVAR_ITEM}"
END

# 5. @serve keeps a process alive for the later lines and always stops it at the end.
@serve(sh("test -s site/beat")) ticker = sh <<'END'
while :; do date +%s > site/beat; sleep 1; done
END
heard = ticker.read("site/beat")

# 6. Bash again. A chunk waits for everything above it; everything below waits for it.
wc -l < site/names.txt
cat site/index.txt
```

Its last line of output (the reply):

The reply lists all eight completed steps and ticker's shutdown. The full JSONL also carries platform values,
paths and timestamps; see the example itself and docs/VALIDATION.md for the executable test.

## 2. Bash compatibility

Svar executes Bash and reports what happened. What it adds is a small set of statement forms that bash does
not have a meaning for.

**A file without an actor line is bash.** If the first statement of the file is not `As NAME, plz.`, Svar does not
look for Svar statements in it. The whole file goes to Bash as one chunk. An LF regular file runs from its original path, preserving $0 and BASH_SOURCE. One leading UTF-8 byte order mark is skipped when a script is read, from a file or from standard input (0.24.2); a file whose mark was removed runs from the copy, like a CRLF file, because Bash would read the mark as part of the first command name. Name the actor
with `--as NAME` or `SVAR_AS`; without an actor nothing runs (exit 2).

**In a file with an actor line, every line that is not a Svar statement is bash.** Consecutive bash lines form one
chunk. A chunk:

- runs as one bash process, named `bash:<number of its first line>`;
- is padded with empty lines in front, so `$LINENO` and bash's error messages show the line numbers of the file;
- waits for every line above it, and every line below waits for it. Around bash, the written order holds.

**Exactly these lines are Svar statements:**

| Form | Example |
|---|---|
| `name = call(` | `host = sh("uname -s")` |
| `name = receiver OP call(` where OP is `.` `?.` `\|` `?\|` `\|*` `?\|*` | `count = names \| sh("wc -l")` |
| `name = call <<` and `name = receiver OP call <<`, only when `call` is a known call | `page = write("index.txt") <<END` |
| a line that starts with `@` and a lowercase letter and continues with one of the forms above | `@strict tests = sh("make test")` |

The spaces around `=` are required: `name=value` is bash, `name = sh("...")` is svar. A line inside an open bash
construct (a here-document, a quote, a `\` continuation, an unclosed `(` or `{`) belongs to bash even when it looks
like a statement; Svar asks `bash -n` whether the chunk so far is complete.

**A person at a terminal.** After the actor line, a line `Hello, world` (also `Hello,world`, `Hello, World.`,
`Hello, world!`) raises the statements after it to human rights; a file may also open with it. See section 4.13.

**Arguments.** Everything after the script is the script's arguments: `$1`, `$2`, `$@` in bash chunks and in
`sh` and `wsl` calls (`py` and `node` do not receive them). Svar's own options come before the script. With no
script argument and a standard input that is not a terminal, the script is read from standard input.

**Processes.** A file without an actor line is one bash process from top to bottom. In a file with an actor line,
each chunk and each call is its own process: state crosses from one to the next through files, `{name.out}`,
`{name.path}` and pipes, not through shell variables.

**What is checked.** `tests/compat.sh` runs each script in `tests/compat/` once with bash and once with Svar and
compares standard output, standard error and exit status; it also checks which lines of a mixed file go to bash.

### Compatibility limits

The wrapper emits JSONL rather than a raw output stream, and maps child exit codes to its own status codes.
There is no interactive terminal: stdin is /dev/null unless supplied by a pipe or item. CRLF-normalized files,
stdin scripts and mixed-script chunks run from temporary files, so their $0 and BASH_SOURCE differ.
State such as cd, functions and variables does not cross named-step boundaries.
Only Svar declarations are validated before execution; errors within Bash chunks are Bash execution results.
Do not edit a script during a run.

Independent writes to the same file are not inferred as dependencies. Add an explicit receiver to serialize them.
This is an execution language, not a sandbox: @pure is the author's declaration, not enforced isolation.
A successful @verify proves only what its command actually checks.

## 3. Statements

### 3.1 Forms

```
[marks] name = call                  [.again(n)]
[marks] name = receiver.call         run after receiver has finished (even when it did not pass)
[marks] name = receiver?.call        run only when receiver is ok; otherwise skipped
[marks] name = receiver | call       receiver's whole standard output becomes standard input
[marks] name = receiver ?| call      the same, only when receiver is ok
[marks] name = receiver |* call      once per non-empty line of receiver's output, in parallel
[marks] name = receiver ?|* call     the same, only when receiver is ok
[marks] name = receiver | svar()     run the statements the receiver wrote (also ?|)

call = NAME("string")  |  NAME <<END ... END  |  NAME <<'END' ... END
```

- A name may contain any character except space, tab and `( ) . ? = , " @ { } < > |`. Names in Japanese work.
- `_` cannot be a name (it stands for the receiver).
- A name cannot be given twice. Records are not overwritten.
- A receiver, and every name read with `{name...}`, must be defined on an earlier line.
- Blanks may surround a receiver's operator (`.` `?.` `!.` `|` `?|` `!|` `|*` `?|*`): `a ?. call` is the statement `a?.call`. For `.` and `?.` this holds since 0.24.0; until then the recognizer accepted the blanks and the reader refused them.

### 3.2 Calls

| Call | What it does | `effect` |
|---|---|---|
| `sh` | Runs bash. The command is written to a file and started as `bash file args...` | may reach outside (read-only with `@pure`) |
| `wsl`, `linux` | On Windows, runs bash inside WSL (`wsl.exe -e bash /mnt/.../file args...`). On Linux, the same as `sh` | same |
| `py`, `python` | Runs Python. The source is written to a file (`python -X utf8 file`). Found through `SVAR_PYTHON` or `PATH` | same |
| `node`, `js` | Runs Node. Found through `SVAR_NODE` or `PATH` | same |
| `ruby`, `perl`, `pwsh`, `go`, `c` and the other languages of the table below | Runs the file with that language's command (0.24.0) | same |
| `read`, `読む` | Reads a file | read-only |
| `say`, `声` | Returns the string | read-only |
| `write`, `書く` | Writes the block, or what is piped in, to the path (4.7) | reaches outside (writes a file) |
| `svar`, `展開` | Runs Svar statements as one more Svar: a block, a string, or what is piped in (4.12) | may reach outside (read-only with `@pure`) |

If the command of a language is not installed, only the lines that call it do not pass (exit code 127). Svar itself needs none of them.

**Other languages (0.24.0).** A step can be written in a language other than Bash, Python and Node: name the language as the call.

```
As Raphael, plz.
sum = ruby("puts (1..10).sum")
row = sum | awk("{ print \"total\", $1 }")
built = c <<'END'
#include <stdio.h>
int main(void) { puts("built and run"); return 0; }
END
count = pwsh("Get-ChildItem | Measure-Object | ForEach-Object Count")
```

The rules are those of `sh`, `py` and `node`. The code always travels in a file, never as an argument. Standard input, pipes, `|*`, `@serve`, `@timeout`, `@expect`, `@reject`, `@verify`, `.again` and `{name.out}` work unchanged, and the step ends with the language's own exit code. Script arguments are not passed (only `sh` and `wsl` receive them), and `@strict` is for `sh` and `wsl` only. A body of comments only is refused before anything runs, by each language's own comment sign (`#` for `ruby`, `--` for `lua`, `//` for `go`, `::` for `cmd`).

| Call | Aliases | File | How it runs (candidates are tried in this order) |
|---|---|---|---|
| `ruby` | `rb` | `.rb` | `ruby FILE` |
| `perl` | `pl` | `.pl` | `perl FILE` |
| `php` |  | `.php` | `php FILE` |
| `lua` |  | `.lua` | `lua FILE` → `lua5.4 FILE` → `lua5.3 FILE` → `luajit FILE` |
| `rscript` | `R` | `.R` | `Rscript FILE` |
| `julia` | `jl` | `.jl` | `julia FILE` |
| `pwsh` | `powershell`, `ps` | `.ps1` | `pwsh -NoLogo -NoProfile -NonInteractive -File FILE` → `powershell -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File FILE` |
| `cmd` | `bat` | `.cmd` | `cmd.exe /d /q /c FILE` → `cmd /d /q /c FILE` |
| `deno` |  | `.ts` | `deno run -A FILE` |
| `bun` |  | `.ts` | `bun run FILE` |
| `ts` | `typescript` | `.ts` | `deno run -A FILE` → `bun run FILE` → `tsx FILE` → `node --experimental-strip-types FILE` |
| `go` | `golang` | `.go` | `go run FILE` |
| `java` |  | `.java` | `java FILE` |
| `kotlin` | `kts` | `.kts` | `kotlinc -script FILE` → `kotlin FILE` |
| `swift` |  | `.swift` | `swift FILE` |
| `dart` |  | `.dart` | `dart run FILE` |
| `cs` | `csharp` | `.csx` / `.cs` | `dotnet-script FILE.csx` → `csi FILE.csx` → `dotnet FILE.cs` (.NET SDK 10+) |
| `fsharp` | `fsx` | `.fsx` | `dotnet fsi FILE` |
| `haskell` | `hs` | `.hs` | `runghc FILE` → `runhaskell FILE` |
| `ocaml` | `ml` | `.ml` | `ocaml FILE` |
| `elixir` | `exs` | `.exs` | `elixir FILE` |
| `nim` |  | `.nim` | `nim r --hints:off FILE` |
| `zig` |  | `.zig` | `zig run FILE` |
| `crystal` | `cr` | `.cr` | `crystal run FILE` |
| `tcl` |  | `.tcl` | `tclsh FILE` |
| `groovy` |  | `.groovy` | `groovy FILE` |
| `scala` |  | `.scala` | `scala-cli run FILE` → `scala FILE` |
| `awk` |  | `.awk` | `awk -f FILE` → `gawk -f FILE` |
| `sed` |  | `.sed` | `sed -f FILE` |
| `jq` |  | `.jq` | `jq -f FILE` |
| `zsh` |  | `.zsh` | `zsh FILE` |
| `fish` |  | `.fish` | `fish FILE` |
| `dash` |  | `.sh` | `dash FILE` |
| `ksh` |  | `.ksh` | `ksh FILE` |
| `c` |  | `.c` | compile, then run what was built: `cc` → `gcc` → `clang` → `tcc` |
| `cpp` | `cxx` | `.cpp` | compile, then run what was built: `c++` → `g++` → `clang++` |
| `rust` | `rs` | `.rs` | compile, then run what was built: `rustc --edition 2021` |

- **Naming the command.** `SVAR_<NAME>` (upper case: `SVAR_RUBY=/opt/ruby/bin/ruby`) gives the path of the command; the arguments of the first candidate are kept. The Microsoft Store stubs under `WindowsApps` are not counted as commands.
- **`svar --langs`** prints this table and the commands found on this machine, one JSON object per language (`"found":null` means not installed). The parser, the runner and `--langs` read the same single table.
- **`php`**: unless the body starts with `<?`, `<?php ` is put before it.
- **`pwsh`**: runs with `pwsh` (7), else with `powershell` (5.1). Windows PowerShell 5.1 reads a script without a BOM as ANSI and writes in the console's code page, so the file gets a BOM and one statement before the body that makes the output UTF-8 and gives the console its code page back on exit. That statement is left out when the body starts with `using`, `param`, `#requires`, a block comment (`<#`), or a bracket (`[`, which can introduce a parameter attribute) (the output encoding is then PowerShell's default).
- **`cmd`**: the script is written with CR LF. On Windows a wrapper switches the console to code page 65001, calls the script and puts the code page back, so the script's text and its output are UTF-8.
- **`c`, `cpp`, `rust`**: compiled, then run. If the code does not compile, the compiler's exit code and text are the step's result.
- **`ts`**: runs with the first of `deno`, `bun`, `tsx` and `node --experimental-strip-types` (Node 22.6 or later) that is installed.
- **What was checked.** That every row and alias reaches its command with a file of the right suffix is checked with stand-in commands (`tests/langs.sh`). The languages that ran with their real commands are listed in [docs/VALIDATION.md](docs/VALIDATION.md); for the others only the wiring was checked.

### 3.3 Strings and blocks

A string is written `"..."`. Its escapes are `\"` `\\` `\n` `\t` and `\uXXXX` (four hexadecimal digits). Any other
backslash stays as written, as a double-quoted shell word keeps a backslash that escapes nothing: `"C:\fio"` reaches
the command as `C:\fio`, `"a\|b"` as `a\|b`, and `"\users"` as `\users`. A string that is not closed stops the
script before it runs, and so does a script that holds a NUL byte (Bash strings cannot hold one: it would vanish and
join its neighbors). Write Windows paths with `/` (`C:/new`), because `\n` and `\t` are still escapes. Up to 0.22.0
strings used the escapes of JSON: `\f` became a form feed, `\b` a backspace, `\r` a carriage return, `\/` a slash,
and any other backslash refused the whole script.

A block starts with `<<WORD` and ends at a line that is exactly `WORD` (letters, digits and `_`).
`<<END` fills in `{name.out}` and friends. `<<'END'` passes the lines exactly as written: no interpolation, no
trimming, no unescaping. A block is the way to hand over a script without quoting it.

### 3.4 Reading earlier results

Inside a string or an unquoted block, `{name.out}`, `{name.err}`, `{name.state}`, `{name.code}` and `{name.path}` are
replaced when the line runs.

- A line that reads another line waits for it.
- The value is the whole text, also when the displayed field was clipped (4.9). Trailing CR and LF are removed, in the same way on every platform.
- `{name.path}` is the path of the file that holds the whole standard output of that line, in the form the reading call can open: a POSIX path for `sh`, `C:/...` for `py` and `node` on Windows, `/mnt/...` for `wsl`. Use it to hand over output that is large or hard to quote.
- `{_....}` is the receiver in a call, and the line itself inside `@verify(...)` and `@serve(...)`.
- A value is inserted as it is, without quoting. In `sh` and `wsl` it becomes part of the command text: a `$(...)`, a backtick or a quote inside the value is read by the shell, and writing `"{name.out}"` does not prevent that. Splice only values whose form you know (a number, a commit id). Hand over anything else with `{name.path}`, a pipe or `|*`; those never turn data into code.
- Bash chunks and the one-command form (section 7) are not interpolated.
- In a script with an actor line, a `{name.out}`, `{name.err}`, `{name.state}`, `{name.code}` or `{name.path}` written in a bash chunk, for a name defined above, is reported before you have to guess: `--plan` and the chunk's voice carry `literal` (line and text), and the reply has one line about it. The chunk still runs unchanged, with the same state and exit status. To use the value, read it from a named line (`sh("...{name.out}...")`) or through `{name.path}`.

### 3.5 Marks

| Mark | Meaning |
|---|---|
| `@idem("reason")` | This line is safe to repeat. Allows `.again(n)` and re-sending under `--again`. The reason is required (10 characters or more) |
| `@pure("reason")` | This call does not reach outside. The reason is required. Not allowed on `write` |
| `@strict` | `sh` and `wsl` only: `set -euo pipefail` in front, so a command that does not pass, in the middle or inside a pipeline, stops the line |
| `@timeout(seconds)` | When it expires the line is `unknown`: it may or may not have run to the end |
| `@expect("regex")` | Exit 0 is not enough: standard output must match, or the line is `err`. If grep could not check (exit 2 or more), the line is `unknown`, not `ok` (0.24.3) |
| `@reject("regex")` | Exit 0 is not enough: if standard output or standard error matches, the line is `err`. If grep could not check (exit 2 or more), the line is `unknown`, not `ok` (0.24.3) |
| `@verify(call)` | After `ok`, read back. If the read-back does not exit 0 the line is `unknown`. `say`, `write` and `svar` cannot be the read-back, and it cannot be empty |
| `@in("dir")` | Run this line in that directory (relative to `--in`). If it does not exist, the line is `err` with code 126 |
| `@serve(call)` | Keep the process alive for later lines and stop it at the end (4.6) |
| `.again(n)` | With `@idem`: run again until `ok`, at most n more times |
| `@hold(name, ...)` | Lines holding the same name never run at the same time. `@hold(*)` runs alone (4.14) |
| `@tx(group)` | The `write` lines of the group are put in place only if every line of the group ends `ok` (4.14) |
| `@after(name, ...)` | Wait for these lines, whatever their state, without reading them. Under `--again` only they can make this line's earlier result stale; `@after()` names none (4.1, 4.8) |
| `@undo` | On a rescue line: it only puts things back, so the run still does not pass even when the rescue ends `ok` (4.14) |

Regular expressions are those of `grep -E`. One that grep cannot read stops the script before it runs.
A permission without a reason is refused: `@idem` and `@pure` switch a check off, and Svar wants to know why.

Marks may also stand on lines of their own, above the statement they belong to (0.13.0). Blank lines and comments
may come between; several mark lines add up. A mark line with no statement after it (a bash line, or the end of the
script) is refused before anything runs (exit 2), so a mark is never handed to bash as a command. This holds for
`@after(...)`, `@after()` and `@undo` too (0.24.3; on a line of their own they used to become Bash lines).

A mark may also stand right after `=`: `name = @strict sh(...)` means the same as `@strict name = sh(...)` (0.24.5). At the
end of a statement it is refused before anything runs, and the message says where marks go.

```
@idem("appending the same line twice does no harm")
@timeout(60)
log = sh("echo done >> run.log")
```

### 3.6 Refused before anything runs (exit 2)

Svar prints one line, `{"state":"err","line":N,"note":"..."}`, and exits 2 without running any line when it finds:
no actor; an actor that differs from `--as`; an unknown call or mark; a regular expression that cannot be read; a
name that does not exist yet; a name given twice; `_` used as a name; `{_....}` without a receiver; `.again` without
`@idem`; `@idem` or `@pure` without a reason; a string or block that is not closed; a NUL byte in the script; unreadable
characters at the end of a statement; a command or read-back with nothing in it (only blank lines and comments); a
`write` without content; a pipe into a call that cannot read one; `--in` pointing at a directory that does not exist;
a file that cannot be read; a `svar` call without exactly one script, or with an empty one; a fixed `svar` script that
would itself be refused (the note names its line, nested scripts included); `Hello, world` without a terminal or
without the sudo password; `Hello, world` said twice; `Hello, world` in a script that a step wrote, unless the `svar`
line that runs it has human rights; an actor line that is not the first statement; an option given an empty value or no value at all (`--again ""`, `--in ""`, `--as ""`, and in the one-line form `--expect`, `--reject`, `--timeout`, `--len` and `--sha256` with `""`; 0.24.1); an empty pattern in `@expect("")` or `@reject("")` (0.24.1).

## 4. Running

### 4.1 Waves

- A line waits for its receiver, for every line it reads with `{name...}`, and for the lines read inside its `@verify` and `@serve`. Around a bash chunk, see section 2.
- A line with nothing to wait for is in wave 0. Otherwise its wave is one more than the highest wave it waits for. The wave orders the voices; it is not a barrier.
- A line starts as soon as everything it waits for has finished and fewer than `SVAR_PAR` (16) lines are running. It does not wait for unrelated lines, nor for the rest of the previous wave.
- Voices (5.1) are printed wave by wave, in file order within a wave, once every line of that wave has finished.
- A named line waits only for its receiver, the lines it reads, and its `@after(...)`. It does not wait for a line written above it that it does not read, even when both touch the same file. To keep an order, use a receiver (`a.call`), a Bash chunk, or `@after(a, b)`, which waits for several lines at once (0.18.0).

### 4.2 States

1. Exit 0 is `ok`. Then `@expect` not matching, or `@reject` matching, makes it `err`.
2. With `@timeout`, a deadline that fired is `unknown`. A command that exits by itself with 124 or 137 before its deadline is `err` with that code (0.24.0; until then both were `unknown`). A quiet 137 with no exit record from the shell cannot be told from a monitor that disappeared, and stays `unknown`.
3. Any other exit status is `err`.
4. An `ok` line with `@verify` is read back. A read-back that does not exit 0 makes it `unknown`.

### 4.3 Receivers and guards

- `a.call` runs after `a` has finished, whatever its state.
- `a?.call`, `a ?| call` and `a ?|* call` run only when `a` is `ok`. Otherwise the line is `skipped`.
- A line that waits for a `skipped` line is `skipped` too. The `note` says why.

### 4.4 Pipes

`a | call` gives the whole standard output of `a` to the call as standard input. Nothing is quoted, spliced or
truncated. Every call that runs code (`sh`, `wsl`, `py`, `node` and the languages of 3.2) and `write` can receive a pipe.

### 4.5 One run per line: `|*`

`a |* call` runs the call once for every non-empty line of the output of `a`.

- The item is never spliced into the command. It arrives as the environment variable `SVAR_ITEM`, its position (from 0) as `SVAR_INDEX`, and the item is also on standard input.
- Items run in parallel (at most `SVAR_PAR` at a time). The outputs are joined in the order of the input.
- The voice carries `items`: `{"total":3,"ok":3,"err":0,"unknown":0,"not_ok":[]}`. `not_ok` lists the first items that were not `ok`, with index, item and state.
- No items: the line is `skipped`. Nothing ran, so nothing is called `ok`.
- More than `SVAR_EACH_MAX` (256) items: the line is `err` and no item runs.
- Any item that did not pass makes the line `err`; otherwise any timed-out item makes it `unknown`. `.again(n)` applies to each item.
- Only calls that run code (`sh`, `wsl`, `py`, `node` and the languages of 3.2) can be run per line.

### 4.6 Processes that stay: `@serve`

`@serve(check) name = call` starts the call in the background, in its own process group, and repeats the check
(a `sh`, `wsl`, `py`, `node` or `read` call) until it exits 0. Then the line is `ok` with `"serving":true`, and the
lines that wait for it start while it is still running.

- If the process ends before the check passes, the line is `err`.
- After readiness, `@expect` checks the service's stdout so far and `@reject` checks its stdout and stderr. A mismatch stops the service with `err`. If these pass, `@verify` runs once within the remaining startup deadline. A read-back that does not pass stops the service with `unknown`. Conditional dependents start only after these checks pass.
- If the check does not pass within `@timeout` seconds (`SVAR_SERVE_WAIT`, 30, when there is none), Svar stops the process and the line is `err`. The exit code and the tail of the last check's stderr (or stdout) are added to the line's `err`, so the first reply says why it was not ready.
- When Svar itself exits early (TERM, INT or HUP), every line that is still running gets TERM together with its children and grandchildren, and KILL two seconds later if it is still there (0.18.1; before, only Svar got the TERM and its lines kept running). KILL cannot be caught, so a Svar that is killed outright leaves its lines.
- When all lines are done, and also when Svar itself exits early, every served process group gets TERM, and KILL two seconds later if it is still there. A separate guard also attempts cleanup after the parent is killed. This is asynchronous and scoped to the process group; detached daemons, processes escaping that group and remote operating systems are not covered.
- Readiness checks, including read, get the remaining deadline and a one-second TERM-to-KILL grace. The process and deadline are checked again before accepting readiness. A service that exits on its own before cleanup is err with stopped:false and exited; already executed downstream effects are not rolled back.
- Each stopped service adds a voice line `{"line":N,"name":"...","stopped":true,"out":"...","err":"..."}`, and the reply names it.
- `@serve` cannot be combined with pipes or `.again`.

### 4.7 Where, and writing files

`--in DIR` (or `SVAR_IN`) is the directory every line runs in; the default is the directory Svar was called from.
`@in("dir")` changes it for one line. `summary.cwd` and the `cwd` of each voice say where things ran.

`write("path")` takes a block, or a pipe (`a | write("path")`):

1. the content is written to a temporary file beside the target;
2. the temporary file replaces the target (the mode of an existing file is kept; a link is followed, not replaced);
3. the target is read back and its sha256 compared with what was sent.

Only then is the line `ok`, with `"verified":true` and `"wrote":{"bytes":N,"sha256":"..."}`. Its `out` is the path.
A target that is a directory or a FIFO is left untouched and the line is `err`.

### 4.8 Continuing an earlier run: `--again`

Every run leaves its work directory (`summary.work`). `svar --again WORK script` continues from it (an empty `WORK`, as in `--again ""`, is refused before anything runs with exit 2, like a directory that does not exist; 0.24.1):

| Earlier state of the line | What happens now |
|---|---|
| `ok`, and it is the same work (same text, same place, same arguments, same results read) | Not run again. A `@verify` is checked again; if it does not pass now, the line is `unknown` (re-sent only with `@idem`) |
| `ok` or `unknown`, same work, but a line above that may have side effects ran in this run | Read-only lines (`@pure`, `read`, `say`) and `@idem` lines run again, after those lines above have finished. Other lines are not run twice: the earlier result is kept as `unknown`, with `stale_after` naming the line that ran |
| `unknown` (sent, not confirmed) | If its `@verify` passes now, `ok` without re-sending. If not: re-sent with `@idem`, otherwise it stays `unknown` |
| `err`, `skipped`, or the text or anything it reads has changed | Runs normally |
| the earlier run cannot be compared (`cmp` did not finish) | Read-only lines and `@idem` lines run again; other lines are not run twice: the earlier result is kept as `unknown` (0.24.3) |
| a line above waits, through a group (`@tx`), for this line or a later one | That line is not waited for before deciding; it also ran after this line the first time. Waiting for it would never end (0.24.3) |
| a directly executed plain Bash file | Always executed again, since it may inspect its own path and full bytes |
| a bash chunk | Runs again when any line before it ran again; so does everything after that chunk |
| `write` | Not written again when the target already holds the same bytes. Such a write does not count as having run for the lines below it. Its `@expect` and `@reject` are checked again on the kept output: a write that did not pass still does not pass (0.24.3) |
| `@serve` | Started every time |
| `svar` | Runs every time; the child gets the earlier expansion with `--again` and decides line by line. If a line above that may have side effects ran again, the child keeps its earlier results as `unknown` (`stale_after` names that line) |

An err result can still have partial side effects. Review the steps that did not pass before using --again, which reruns them.

Changes in environment variables or external resources are not automatically tracked. Use @verify or a fresh run when these determine validity.

A line can read what an earlier line changed without naming it (a file it wrote, a database it updated). Svar cannot see that, so in `--again` a line above that ran again (not reused, not skipped) and may have side effects makes the earlier results below it unknowable. Lines that only read run again; lines that may have effects are not repeated and stay `unknown` until checked. Mark a line `@pure` (it only reads) or `@idem` (running it twice is harmless) when it should simply run again. In `--again` such lines start only after the lines above that may have side effects have finished.

A line with `@after(...)` is affected only by the lines it names, not by every line above it: list the steps whose effects it reads, or write `@after()` when it reads none (0.18.0). Without the mark, the written order stays the safe default, because Svar cannot see which files a step touched.

The reply separates what was done in this run from what was confirmed in the earlier one.

#### The work directory is the run: hand it back, with or without a fix (0.25.0)

Since 0.25.0 the work directory also keeps the script as it was read and how the run was started (actor, `--in`, the
script's arguments, the directory it was started in, whether `--auto` was on). Given where a script goes, the directory
resumes that run:

- `svar WORK` is the kept script run with `--again WORK`: the table above decides line by line. It runs in the
  directory the earlier run was started in, wherever you type it. Actor, `--in` and arguments come from the earlier
  run unless you give them again.
- `svar --with FIX WORK` replaces statements of the kept script first. `FIX` holds named statements only, with no actor
  line. A statement with a name the script already has replaces that statement whole, from marks on their own lines
  through the end of a heredoc; a new name is appended. `--with -` reads the fix from standard input.
- A statement given through `--with` always runs, even when its text is unchanged. To run a step again that was `ok`,
  write it as it is.
- The fixed run keeps the composed script in its own work directory, so fixes stack.
- A plain Bash line in the fix stops everything with exit 2 before anything runs, because it names nothing to replace;
  to change a Bash block, edit the script and use `--again`. Errors in the fix are reported by the fix's line numbers.
  A run of a plain Bash script without an actor line takes no `--with` (`svar WORK` still runs it again).
- `--plan --with FIX WORK` reads the plan after the fix, and runs nothing.
- A stopped Svar (TERM, INT, HUP) returns its work directory in a last record too: `"interrupted":true`, state
  `unknown`, and the exit code it always had (143, 130, 129). Before that record come the voices of the lines that
  had finished and were not printed yet; the lines that were running are named in the reply and in `summary.running`
  (a member of a `@tx` group that was not settled yet is not voiced: its held write is not written). The lines that
  finished are in the directory, so handing it back continues the run. A line that was running when Svar was stopped left no result and runs normally when you
  continue; when running it twice would hurt, give it a `@verify`, or check before it acts. A Svar that is killed
  outright (KILL) can return nothing.

Lines below a statement that ran again, if they may have side effects, keep their earlier result as `unknown` (second
row of the table). Put unrelated lines above the ones you may fix, or mark them `@after()`.

A script that is refused before anything runs (exit 2) has no work directory, because no run began: fix the script and
pass it again.

### 4.9 Long output and bytes

- A field (`out`, `err`) longer than `SVAR_MAX` (4000) characters is shown with its head and its tail, and a marker in between that says how much was taken out. Characters are code points, not bytes or UTF-16 units.
- `truncated` then holds, per field, `chars` (the full length), `cut` (how many were taken out) and `full` (the file with everything; on Windows as `C:/...`).
- The work directory is never deleted by svar.
- Bytes that are not valid UTF-8 are left out of the JSON voice, which is then marked `"invalid_utf8":true`. The file named by `{name.path}` still has the exact bytes.

### 4.10 Line endings

When a script is loaded, CR LF becomes LF and nothing else changes: a lone CR stays where it is. The one-command
form does the same and adds `"normalized":"crlf"` to the voice when it did.

### 4.11 How a command is started

- The command is written to a file in the work directory and started as `bash file`. It is never passed as an argument.
- Standard input is `/dev/null` unless the line receives a pipe or an item.
- Children get `MSYS_NO_PATHCONV=1`, so on Windows an argument that starts with `/` reaches a Windows program unchanged.
- Two functions in `sh` lines help with Windows programs (0.18.0). `svar_path PATH` prints the path in the `C:/...` form a Windows program can open (unchanged where there is no `cygpath`). `svar_native COMMAND ARG...` runs that one command with MSYS path conversion switched back on: `svar_native curl -o /dev/null URL` hands curl `nul`, and `/tmp/x` becomes a Windows path. Every other command keeps `MSYS_NO_PATHCONV=1`.
- Svar sets `LC_ALL=C` for its own reading only, and hands the caller's locale back to every child.
- In standard error, the path of the temporary command file is replaced by `svar:<name>`.

### 4.12 Steps that write steps: `svar`

```
gen = sh <<'END'
for f in *.md; do printf 'n_%s = sh("wc -l < %s")\n' "${f%.md}" "$f"; done
END
counts = gen | svar()
```

`svar` runs Svar statements as one more Svar, started by the same bash from the same file. The statements come from
a block (`svar <<'END'`), a string (`svar("...")`) or the receiver's whole output (`gen | svar()`); exactly one of the
three. The generated script needs no actor line: the actor is the parent's.

- **Read before running.** A fixed script (a quoted block, or a string or block with no `{name...}`) is read by a child
  `--plan` while the parent is still loading, nested `svar` calls included. If any of it would be refused, the parent
  runs nothing and the note names the line inside. `--plan` shows the child's plan under `expands`; a script that comes
  from a pipe or `{name...}` shows `"expands":"at run"` and is read by the child when it starts.
- **Voices.** The child's lines are printed before the line's own voice, named `line/child` (nested: `a/b/c`). The reply
  lists them in their groups, and `summary.lines` has every name.
- **State.** The line is `ok` only when the child's exit code and its records agree: no `err`, no `unknown`. A child line
  that did not pass makes it `err`, an unconfirmed one `unknown`, a timeout `unknown`. A child that ends without its records
  (refused, killed) is `err`, and a refusal says why. Nothing to expand (an empty or comment-only script) is `skipped`.
  `{name.out}` is the child's reply; `expanded` has its counts and its work directory.
- **Again.** `.again(n)` (with `@idem`) and `--again` hand the earlier expansion to the child, so child lines that were
  `ok` do not run twice.
- **Limits.** Nesting deeper than `SVAR_EXPAND_DEPTH` (8), or a script with more than `SVAR_EXPAND_MAX` (256) lines, is
  refused before any of it runs. `SVAR_PAR` applies inside each child. A `@serve` inside a child stops when the child ends.
- `svar` cannot be used with `|*`, `@serve`, `@strict` or as a read-back. A generated script cannot say `Hello, world`;
  it has human rights only when the `svar` line that runs it has them (4.13).

### 4.13 Human rights: `As NAME, plz.`, then `Hello, world`

```
As alice, plz.
check = sh("git status --short")
Hello, world!
@idem tidy = sh("rm -f build/*.o")
build = tidy.sh("make")
```

The checks that ask a program to name itself and to explain its permissions are for programs. A person should be able
to write by human factors, without explaining their own permissions to themselves. So a person enters like anyone
else, with a name, and then says `Hello, world` on a line of its own. The statements after it have human rights; the
statements before it are a program's statements and keep the fences (`check` above still needs a reason for `@idem`).

1. Standard input must be a terminal. A program started by a harness has none, and is refused before anything runs.
2. sudo asks for the password at the terminal, every time (`sudo -k`: cached credentials are neither used nor left
   behind). The password never passes through Svar. On Windows, where `sudo.exe` asks for no password, Svar asks the
   sudo of WSL (run Git Bash in Windows Terminal, so WSL can reach the terminal).
3. The password is checked once, before any line runs, wherever `Hello, world` stands. If it is not confirmed, nothing
   runs, not even the lines above it.
4. The name stays the one declared (`As alice, plz.` gives `actor: "alice"`): the name is a label, the password
   decides the rights. The user sudo confirmed is in `summary.sudo_user` (on Windows, the WSL user whose password was
   checked), `summary.human` is `true`, and `summary.human_from` is the line of `Hello, world`. In `--plan`, each
   statement with human rights carries `"human":true`.
5. A `svar` line with human rights passes them to its child: the script it expands has human rights from its first
   statement, records `human_from: 0` and the same `sudo_user`, and a `Hello, world` in it does nothing. The child of a
   line above `Hello, world`, or of any program's script, still cannot say `Hello, world`. The rights travel on the
   internal mark `--sub-human`, which Svar refuses without `--sub`. A program that forges Svar's internal marks goes
   around the language as much as one that edits `bin/svar`; the boundary is the password at the root of the run.
6. `Hello, world` may be said once in a script. The actor line is the first statement only: an `As NAME, plz.` later
   in the file is refused before anything runs (0.16.0 ran it as a bash command `As` and stopped with exit 127).
7. A file may still open with `Hello, world` and no actor line: then the name is the user sudo confirmed, and `--as`
   must name that user.

With human rights, the reasons for `@idem` and `@pure` and `@idem` for `.again(n)` are not required. Everything that
keeps the results honest stays, for a person too: unknown calls and names, empty commands, `@verify`, the four states,
the reply. Those fences protect the reader of the results, and a person reads results as well. `--plan` reads such a
script without asking for the password, because it runs nothing.

### 4.14 Composition borrowed from berylx: `@hold`, `!.`, `@tx`, `--graph`

Svar reads the named steps and their dependencies before execution. The same program has four readings. For a top-level file that uses a repairable form, these commands select the **execution** repairs in all four.

| Reading | Command | What it produces |
|---|---|---|
| Run | `svar FILE` | A fresh execution, observed outcomes and a reply |
| Plan | `svar --auto --plan FILE` | JSON describing calls, dependencies, waves and declared effects |
| Resume | `svar --again WORK FILE` | Another execution using the earlier evidence and reuse rules |
| Graph | `svar --auto --graph FILE` | A Mermaid diagram of nodes and dependency edges |

Plan and graph leave the steps unexecuted. The execution examples pass `--auto`. Plain `--plan` and `--graph` check the original syntax, so they can refuse a script that the Auto runner accepts. `--fix` also proposes changes requiring author review. Its proposed plan can differ from the plan selected for execution. The human reply summarizes observed outcomes from a run.

**Resources: `@hold(name, ...)`.** Lines that hold the same name never run at the same time; other lines still run
alongside. `@hold(*)` holds everything: the line waits until nothing else runs, nothing starts while it runs, and the
lines written after it do not start ahead of it. Use it for fences that measure time, or for two steps that share a
port or a directory. An `@hold(*)` line is not overtaken while it waits for its receiver either: only the later
lines it waits for (the rest of a group it reads) may start first (0.18.2). A name is held as written, even with `$`
or `]` in it (0.18.2). The names a fixed `svar` child holds are also held, in the parent, by the line that calls it
(0.18.2); inside the child its own lines still keep them apart. A child decided at run time (through a pipe or
`{name...}`) keeps its own, so write `@hold` on the calling line for a name it must not share with the parent.

```
@hold(port8080)
a = sh("serve-and-test --port 8080")
@hold(port8080)
b = sh("other-test --port 8080")
@hold(*)
timing = sh("bash tests/timing.sh")
```

**Rescue: `receiver!.call` and `receiver !| call`.** The line runs only when the receiver ended `err`, with the
reason at hand: `{_.err}`, `{_.code}`, `{_.out}`, and with `!|` the receiver's standard error on standard input. A
receiver that is `ok` or `skipped` is not rescued. A receiver that is `unknown` (sent, effect not confirmed) is not
rescued either: it may have taken effect, and another path would do the same thing twice. The line that did not pass keeps its
`err` in its own voice and in `summary.lines`; when a rescue line ends `ok` the reply names both
("Did not pass, then picked up by a rescue step: a (picked up by "r")") and that line no longer makes the run exit 1. A
rescue that does not pass either is a plain step that did not pass. Mark a rescue `@undo` when it only puts things back (a rollback) and does not do the work another way: the line is then reported as "Did not pass, so undone", `summary.state` is `err`, and the run exits 1 (0.18.0).

```
fetch = sh("curl -fsS https://example.invalid/data.json -o data.json")
cached = fetch!.sh("cp cache/data.json data.json && echo 'used the cache after: {_.err}'")
```

The arithmetic of rescue does not depend on the order in which the lines are written or finish (0.24.0):

1. A line *passed* when it is `ok`, or when it was recovered.
2. An `err` line is *recovered* when at least one of its rescues without `@undo` passed.
3. An `err` line is *undone* when one of its `@undo` rescues passed. Unless it is also recovered, the run still exits 1. With both, the reply names both and the run exits 0.
4. A rescue that does not pass can be rescued itself, and that reaches the first receiver: `a` did not pass, `r1 = a!....` did not pass, `r2 = r1!....` passed, so `a` and `r1` are both recovered.
5. When a `svar` line (an expansion) is recovered, the steps inside it that did not pass are covered by it: the whole call was done another way. The reply names them ("x/c1 (inside "x", which a rescue step picked up)"); a step inside that an `@undo` rolled back stays under "undone" as well.
6. An `unknown` left inside a recovered expansion keeps the run `unknown` (exit 3): a rescue only stands in for what is known not to have passed.

Up to 0.23.3 the first rescue that ended `ok` decided alone: writing the `@undo` line before or after a fallback changed the exit code, a rescue of a rescue never reached the first receiver, and a recovered expansion still exited 1 because of the steps inside it.

**Continuing after a recovery.** `a?.call` runs only when `a` is `ok`. A recovered `a` keeps its `err`, so `a?.` lines stay `skipped`: the rescue need not have rebuilt what `a` would have produced. To continue when "the step or its rescue passed", put both in one `svar` block and guard on that line. The block delimits the scope of the handler.

```
got = svar <<'END'
fetch = sh("curl -fsS https://example.invalid/data.json -o data.json")
cached = fetch!.sh("cp cache/data.json data.json")
END
report = got?.sh("python report.py data.json")
```

**Transactions: `@tx(group)`.** A `write` line in a group does not touch its file when it runs: its content is held.
When every line of the group has ended, the group is settled. If all of them are `ok`, the held writes are put in
place in the order they were written, each the usual way (a temporary file in the same directory, then a rename, then
the bytes read back), and `@verify` runs after that. If any line of the group is not `ok`, none of them is written:
those `write` lines become `skipped` with the line that stopped them in `note`. If one cannot be put in place, the
ones after it are not written either, and `note` says where it stopped. Lines inside the group can read the held
content through `{name.staged}`, so a check can look at a file before it lands. Lines outside the group that read a
group line wait until the group is settled. Interleaved groups (a line of B reads a line of A, and another line of A reads it) therefore wait on each other in a
cycle that no line could leave; Svar names the cycle and refuses the script before anything runs (also `--plan` and
`--graph`, exit 2, 0.18.2). A Bash chunk below the whole group runs after it is settled (a chunk waits
for every line above it); a chunk between two lines of one group runs before the group is settled and sees the files
as they were. `@tx` cannot stand on an `@serve` line. A `svar` line can stand in a group (0.18.0): in its child, the `write` lines of a group with the same name are not put in place when the child's group settles. They are handed to the parent, which writes them only when every line of its own group is `ok`, so batches split across several `svar` lines land all together or not at all. Inside the child they can still be read through `{name.staged}`; a `@verify` on them is refused there, because the parent writes them (read them back from a line of the parent).
Only `write` is held: Svar cannot take back what a `sh` line did, so the other lines of a group are its conditions.
Since 0.15.0 a `write` in a group goes through `@expect` and `@reject` like any other `write`, both when its content
is held and when it is put in place; if it does not pass, the group writes nothing. And the moment of writing is covered by
`@hold`: a group whose `write` holds a resource is settled only when no other running line holds it (with `@hold(*)`,
only when nothing else runs, and no new line starts while it waits).

```
@tx(config)
cfg = write("app/config.json") <<'END'
{"port": 8080}
END
@tx(config)
check = sh("python -m json.tool {cfg.staged} >/dev/null")
reload = cfg?.sh("systemctl --user reload app")
```

**The same tree as a picture: `--graph`.** `svar --graph script.svar` prints a Mermaid flowchart and runs nothing.
Edges are what a line waits for, labelled with the receiver's operator (`.` `?.` `|` `?|` `|*` `?|*` `!.` `!|`), or
`{}` for a line that only reads a field; dotted edges are the order Bash chunks keep. A chunk waits for everything
above it, so its dotted edges come from the lines above that no other line above waits for (waiting for those is
waiting for all); `--plan` lists the same lines in its `waits`, and a line below a chunk lists the chunk (0.18.2). A `@tx` group is drawn as a box,
and `@hold` is written in the node.

## 5. Output

Standard output carries one JSON object per line.

### 5.1 The voice of a line

| Field | Content |
|---|---|
| `line` | Line number in the script (0 in the one-command form) |
| `name` | Name of the line (`bash:N` for a chunk) |
| `state` | `ok`, `err`, `unknown` or `skipped` |
| `code` | Exit status (`null` when nothing was run, and for a served line) |
| `out`, `err` | Standard output and standard error (clipped when long, 4.9) |
| `attempts` | How many times it ran (0 when skipped) |
| `actor` | Who ran it |
| `effect` | Whether the line is read-only, may reach outside, or writes a file |
| `wave` | Wave, from 0 |
| `started`, `ended` | UNIX time in seconds |
| `cwd` | Where it ran |
| `note` | Why it has this state (when there is something to say) |
| `verified` | Result of the read-back |
| `wrote` | `bytes` and `sha256` of a `write` |
| `items` | Counts of a `\|*` line |
| `expanded` | Counts of a `svar` line (`lines`, `ok`, `err`, `unknown`, `skipped`) and the child's `work` |
| `serving`, `stopped` | A served line while it runs, and when it was stopped |
| `reused` | Under `--again`: the result comes from the earlier run |
| `truncated`, `invalid_utf8`, `normalized` | What Svar did to the displayed text (4.9, 4.10) |
| `literal` | A bash chunk only: `{name....}` references that Svar passed to bash unchanged (3.4), each with its line |

### 5.2 The reply

The last line is `{"reply":{"text":"..."},"summary":{...}}`. The text has one line per group that is not empty:

Completed; exited 0 but wrote to stderr with no success condition; confirmed in a previous run; sent with effect unconfirmed;
kept from the previous run but possibly stale (each with the line above that ran again); did not pass; skipped; services started and stopped.
Only groups present in this run are included.

A line that exits 0 but writes to stderr, and has none of `@strict`, `@expect`, `@reject` or `@verify`, is still `ok` (the state and
exit code do not change), but the reply does not put it under "Completed": a pipeline such as `grep x missing.log | wc -l` exits 0
with the reason only on stderr. Add one of those marks to let Svar judge the line.

Since 0.24.0 the last pipeline of an `sh` line is found by reading pipelines, not by counting `|` characters. A `|` inside quotes (`'a|b'`, `"a|b"`, `$'...'`), `$( )`, backticks, `( )`, `(( ))`, `[[ ]]`, a comment or the body of a here-document is not a pipeline of that shell, so the command on the left of `grep -E 'a|b' log | head` is read as `grep`. A left side that starts with `( ... )` or `{ ...; }` and a name known only at run time (`$x | ...`) are still not guessed: the line stays `unknown`.

Since 0.24.6 earlier pipelines are read too. When an `sh` line has a `|` and states no success condition, a DEBUG trap looks at each top-level pipeline as it ends, inside `for` and `if` as well, and records the exit codes and command texts of any whose left exited other than 0 or 141. They are judged by the same contracts: `bash check.sh | tail -n 1; echo done` is `err` when the check does not pass. The trap cannot see pipelines inside functions, `( )` or `$( )`, in the background, or in a loop that is itself part of a pipeline, and it is not set for scripts that use `PIPESTATUS`, a DEBUG trap, `set -x` or `set -T`. Those lines keep the shape warning in the reply.

The agent says "done" only within this reply. `summary` holds `state` (`err` if any line is `err`, else `unknown` if
any is `unknown`, else `ok`), `actor`, `shebang`, `impl` (the bash that ran Svar), `work`, `cwd`, `args`, `lines`
(name to state) and `observed` (when).

Since 0.18.0 `summary` also holds `said`: the groups of the reply as language-free keys (`done`, `noisy`, `piped`, `pipeleft`, `kept`, `sent`, `stale`, `failed`, `rescued`, `undone`, `skipped`, `served`), each a list of names. The text follows `SVAR_LANG` or `--lang` (and otherwise the locale, which differs between Git Bash and WSL), so a program that judges a run reads `summary.state`, `summary.lines` and `summary.said`, not the text. The brief reply (5.4) keeps `said`.

### 5.3 The plan

`--plan` runs nothing and prints `{"plan":{"actor":...,"lines":[...]}}`: for each line its number, name, call, wave,
the lines it waits for and its effect, plus `"bash":true` for a chunk, `"each":"receiver"` for `|*`, `"serve":true`,
`literal` (3.4), and `expands` for a `svar` line (the child's plan, or `"at run"`). A script with `Hello, world`
has `"human":true` and `"human_from"` (its line), and each statement after it has `"human":true`.

### 5.4 Brief replies: `--brief`

`--brief` (or `SVAR_BRIEF=1`) leaves out what repeats the defaults. States, exit status and files are the same,
and the default reply does not change. It follows two rules.

Rule 1: do not print a field that says what the defaults already say.

- A line that is not `ok` (`err`, `unknown`, `skipped`) is the line of 5.1 without `actor`, `effect`, `wave`, `started`,
  `ended` and `allow`. Nothing else changes, character for character.
- An `ok` line has `name`, `state`, and `out` and `err` when they are not empty. `note`, `verified`, `truncated`,
  `reused`, `serving`, `normalized` and `literal` appear when they apply. `wrote` is the byte count only. `items` is the
  total when every item was `ok` (otherwise the whole object). `attempts` appears from 2. `cwd` appears only when it
  differs from where the run started.
- A stopped service has `name`, `stopped`, and `out` and `err` when they are not empty.
- The summary has `state`, `actor` and `work` (and `again` under `--again`).

Rule 2: do not print output that was only handed on.

- An `ok` line whose output a later line read — through a pipe (`|`, `?|`, `|*`, `?|*`) or `{name.out}` / `{name.path}`
  (including `{_.out}` / `{_.path}` of a receiver) — does not print `out` when every line that read it ended `ok`.
  `out_path` gives the file with the whole output (the same file as `{name.path}`).
- If any line that read it is not `ok`, `out` is printed, so the reason it did not pass can be read at once.
- Order alone (`.` and `?.`) and `{name.state}`, `{name.code}`, `{name.err}` do not count as reading. `{_....}` inside
  `@verify` and `@serve` is the line itself and does not count.
- So that rule 2 can see how the readers ended, a brief reply prints a wave once the lines that read it have also
  finished. The order of lines is the same as in the default reply.

## 6. Exit codes

| Exit | Meaning |
|---|---|
| 0 | No err or unknown; skipped lines may be present |
| 1 | At least one line is `err` |
| 3 | No `err`, but at least one `unknown` |
| 2 | The script or the arguments could not be read. Nothing ran |
| 4 | An integrity or internal consistency check did not hold. Argument checks come before anything runs; an internal check at run time may come after earlier effects |

The exit status of a bash chunk or command is in its `code`, not in Svar's own exit status.

## 7. One command in place of `bash -c`

For a harness that would otherwise call `bash -c`:

```
svar --as NAME [marks] -c 'command'
svar --as NAME [marks] -s < command.sh      # from standard input: crosses no argument boundary

marks: --len BYTES  --sha256 HEX  --expect REGEX  --reject REGEX  --timeout SECONDS  --wsl
```

- Without `--as`, nothing runs (exit 2).
- `-c` takes the next argument as the command. If more arguments arrive after it, nothing runs (exit 4): the command was split on the way.
- `-s` reads the command from standard input. A NUL byte anywhere refuses it (exit 4).
- `--len N` and `--sha256 H` compare what arrived with what the sender measured. A difference is exit 4.
- On Windows, a `-c` command of 8,185 bytes or more is refused unless one of the checks is given: that is where the Windows-to-MSYS boundary silently cuts.
- The voice and the reply have the same shape as for a script.

**The whole argument list.** `svar --argv-sha256 HEX ...` must come first. HEX is the sha256 of every following
argument, each terminated by NUL (UTF-8):

```sh
h=$(printf '%s\0' "$@" | sha256sum); h=${h%% *}
```

If the list that arrived differs, nothing runs (exit 4). When the one-command form is called from a native Windows
process (Python, Node, PowerShell, cmd), Svar refuses to run without this fingerprint, because that boundary changes
arguments silently: see [windows/README.md](windows/README.md). Inside bash, and for script files, it is optional.

A command without @verify can be ok on exit 0. This does not independently prove its external effects.

## 8. Environment variables

| Name | Default | Meaning |
|---|---|---|
| `SVAR_AS` | (none) | Actor, when the script has no actor line and `--as` is not given |
| `SVAR_AUTO` | `0` | Set to a nonzero value such as `1` to run files and stdin as if `--auto` were given (off by default since 0.22.0). `--no-auto` and an explicit `--auto` take precedence. |
| `SVAR_IN` | (none) | Same as `--in` |
| `SVAR_LANG` | from the locale | Language of notes, the reply and `--help`: `en` or `ja`. `--lang en\|ja` sets it too (0.18.0) |
| `SVAR_PAR` | 16 | Lines (and `\|*` items) running at the same time |
| `SVAR_MAX` | 4000 | Characters shown per field before clipping |
| `SVAR_EACH_MAX` | 256 | Most items one `\|*` line may run |
| `SVAR_SERVE_WAIT` | 30 | Seconds to wait for a `@serve` check |
| `SVAR_EXPAND_DEPTH` | 8 | Deepest nesting of `svar` calls |
| `SVAR_EXPAND_MAX` | 256 | Most lines one `svar` script may have |
| `SVAR_BRIEF` | 0 | `1` prints the brief reply (5.4), like `--brief` |
| `SVAR_WSL_DISTRO` | (none) | Distribution for `wsl` (`wsl.exe -d`) |
| `SVAR_PYTHON`, `SVAR_NODE` | (none) | Path of the interpreter for `py` and `node` |
| `SVAR_<NAME>` (`SVAR_RUBY`, ...) | (none) | Path of the command for a language of 3.2 (the name in upper case) |
| `TMPDIR` | `/tmp` | Where the work directory is created |

Inside a `|*` item: `SVAR_ITEM`, `SVAR_INDEX`.

`SVAR_LANG` changes only text meant for people. Keys, states, codes and names are the same in every language.

## 9. What the language closes

| What an agent does | The form that stops it |
|---|---|
| Types a call, mark or name that does not exist | The whole script is refused before any line runs (exit 2) |
| Reports success because the command returned | Four states. The reply is written by the language, from observation |
| Treats "sent" as "done" | `@verify`; without a passing read-back the line is `unknown` |
| Trusts exit 0 behind a pipeline (`pytest \| tail`) | `@strict`, `@expect`, `@reject`; without them the reply names the line apart from "done" (0.15.0); since 0.16.0 an `sh` line whose last pipeline had a command on its left exit non-zero is `unknown`, not `ok`; since 0.24.6 earlier pipelines are read too, and named commands are `err` |
| Reads clipped output as the whole | Head and tail are kept, `truncated` says how much is missing and where all of it is |
| Takes a timeout for "did not happen" | `@timeout` gives `unknown` |
| Repeats a step that must not be repeated | Explicit retries and resends after unknown require @idem; err steps rerun under --again |
| Passes an empty value where a value was meant (`--again "$dir"` with `dir` empty) | An empty value is refused before anything runs (exit 2); it is never read as "not given" (0.24.1) |
| Switches a check off without saying why | `@idem` and `@pure` are refused without a reason |
| Counts a command that did nothing as passed | Empty commands and empty read-backs are refused; zero `\|*` items is `skipped` |
| Loses a quote, a newline or 8,000 characters in an argument | Commands and data go through files and pipes; `--len`, `--sha256`, `--argv-sha256` |
| Splices data into a command line | `{name.path}`, pipes and `SVAR_ITEM` hand it over as data. `{name.out}` in a command is spliced as text (3.4) |
| Says a file was written | `write` reads it back and compares the sha256 |
| Leaves a server running | `@serve` stops what it started, also when Svar exits early |
| Runs unrelated steps one by one | A line starts when what it waits for is done; `\|*` |
| Runs everything again when one step does not pass | `--again`; `svar WORK` continues a run from the work directory it returned (0.25.0) |
| Writes the whole script again to fix one line | `svar --with FIX WORK` replaces the named statements and continues; what passed does not run again (0.25.0) |
| Forgets who ran what, and where | No actor, no run. `actor`, `cwd` and `observed` are in the record |
| Trips over CR LF or a non-ASCII path on another machine | One interpreter; CR LF handled the same way everywhere; paths converted for the reader |
| Generates commands and runs them unchecked | `svar`: generated statements are parsed and run with every check; a fixed script is read before anything runs |
| Reports a parent step as done while a generated step did not pass | The `svar` line is `ok` only when the child's exit code and its records agree |
| Recurses without end | `SVAR_EXPAND_DEPTH` and `SVAR_EXPAND_MAX`, checked before the child runs anything |
| Pretends to be the person | `Hello, world` needs a terminal and the sudo password, now; a generated script cannot say it, and has human rights only when a line with them runs it |

## 10. Platforms

The same `bin/svar` runs under bash 5 on Linux (WSL included) and under Git Bash / MSYS2 on Windows. On Windows,
`wsl(...)` starts a Linux bash from the same script, so one script can drive both sides.

Measured by the fences on both sides: a temporary directory whose name has a space and non-ASCII characters; script
arguments with spaces, `*` and `$HOME` reaching `sh` and `wsl` unchanged; trailing CR LF removed
identically; clipping that counts an emoji as one character; `{name.path}` opened from Python on Windows.

On Windows every process start is expensive (a fork alone measured about 11 ms in Git Bash, 2026-12-14). Svar
restores the caller's locale inside the child's own shell instead of going through `env`, which saved one process
per command (about 14 ms each; 40 `sh` lines went from 1.4 to 1.1 seconds).

The defects of bash on Windows that we met on the way are written up in [windows/README.md](windows/README.md)
(日本語: [windows/README.ja.md](windows/README.ja.md), ledger: [docs/HOLES.md](docs/HOLES.md)), with scripts to
reproduce them in `repro/`. Svar is built so that its own work does not cross those boundaries.

## 11. Fences (tests)

```
bash tests/test.sh        # the language, on this machine (sources l6-review.sh, expand.sh, hello.sh)
HP=... bash tests/hello-sudo.sh   # Hello, world with the real sudo and password, by hand (Linux or WSL)
bash tests/compat.sh      # bash scripts under bash and under svar, compared
bash tests/l4-io.sh       # places, write, paths
bash tests/l4-resume.sh   # --again
bash tests/l4-text.sh     # line endings, clipping, arguments
bash tests/nopython.sh    # the same fences where python cannot be called
bash tests/laws.sh        # the laws of 12: order, handlers, wrapping, spacing, pipelines (0.24.0)
bash tests/langs.sh       # every language of --langs, with stand-ins and with the real commands found here
bash tests/mutate.sh      # break bin/svar one place at a time; every break has to turn a fence red
```

- `SVAR=/other/copy bash tests/test.sh` tests another copy.
- On Windows the fences also cross the real boundary (a native parent starting MSYS bash); the parents are in `tests/native/`. `SVAR_TEST_NATIVE=0` skips them, `SVAR_TEST_WSL=0` skips the WSL fences.
- What was skipped, and why, is printed after the last line.
- `tests/mutate.sh` runs the mutations in parallel, one worker per CPU; a worker takes the next mutation when it is done, and the results are printed in the order of the inventory. `SVAR_MUT_JOBS=1` runs them one at a time, `SVAR_MUT` selects a subset. A mutation that the script lists as surviving on this host is only applied, not run against the fences (`飛ばした`); `SVAR_MUT_CONFIRM_GREEN=1` runs the fences for those too. The mutations whose fences measure time (`term_leaves_lines`, `timeout_no_kill`, `after_chunk_early`, `expand_timeout_err`) run alone, after the parallel ones.

Earlier releases' commands, counts and platform-specific skips are recorded in [docs/VALIDATION.md](docs/VALIDATION.md).

Svar 0.25.0 passed 533 main-suite checks on Windows Git Bash (5 skipped) and 472 on WSL (0 skipped). The 25 new checks pass on both systems; 21 of them do not pass on 0.24.6. The laws and language suites passed 33 and 87 checks on Windows, 33 and 90 on WSL. The 20 new mutations are red on both systems. The whole inventory of mutations was run again on WSL: 270 red, 15 skipped as correctly surviving there, none green. On a first pass `law_pipe_heredoc` survived, and it survives on 0.24.6 as well (0.24.4 to 0.24.6 did not rerun the whole inventory); one more run in `tests/laws.sh` turns it red on both systems. The whole inventory was not rerun on Windows.

Svar 0.24.6 passed 447 main-suite checks on WSL (0 skipped). On Windows Git Bash the 17 new checks passed (16 of them do not pass on 0.24.5); the rest of the main suite was not run there. The ten new mutations and 18 older ones around `|` are red on WSL.

Svar 0.24.5 passed 430 main-suite checks on WSL (0 skipped). On Windows Git Bash the 11 new checks passed; the rest of the main suite was not run there. The four new mutations, and four older ones whose text moved, are red on both systems.

Svar 0.24.4 was checked where it changed: 419 main-suite checks on WSL (0 skipped), the four new checks on Windows Git Bash, and the two new mutations on both systems. What was not run is listed in `docs/VALIDATION.md`.

Svar 0.24.3 passed 476 main-suite checks on Windows Git Bash (5 skipped) and 415 on WSL (0 skipped); the other suites passed as listed in `docs/VALIDATION.md`. The new mutations of the fixes and the four earlier ones whose text moved were caught on both systems (15 on Windows, where two are skipped as surviving there, and 17 on WSL). The whole inventory was run again on WSL (234 red, 15 skipped, 0 green); it was not run again on Windows.

Svar 0.24.2 passed 447 main-suite checks on Windows Git Bash (3 skipped) and 384 on WSL (0 skipped); the other suites passed as listed in `docs/VALIDATION.md`. The five new mutations of the fixes were caught on both systems. The whole inventory was run again on WSL (220 red, 15 skipped, 0 green; `pipe_left_user_env`, which no longer applied after the fix, was updated and is red on both systems); it was not run again on Windows.

Svar 0.24.1 passed 439 main-suite checks on Windows Git Bash (3 skipped) and 376 on WSL (0 skipped); the other suites passed as listed in `docs/VALIDATION.md`. The four new mutations of the fix were caught on both systems; the whole inventory was not run again for this release.

Svar 0.24.0 passed 418 main-suite checks on Windows Git Bash (3 skipped) and 355 on WSL (0 skipped). Windows passed 32 law runs and 87 language checks. WSL passed 32 law runs and 89 language checks. The sweep compared 404 scripts across both hosts. Of 227 mutations per host, Windows detected 222 and WSL detected 212. The manual real-password test (`tests/hello-sudo.sh`) was not run.

The 0.23.0 interpreter (SHA-256 `d509263e9fe8c1034cc0a1c8b5e7e1f48b6bb6f2c9ecb386723f52c3be32b449`) passed `tests/test.sh` on Windows Git Bash (413 passed, 3 skipped) and WSL (350 passed). The WSL run with Python disabled passed 344 cases and skipped 6 Python cases. On WSL `compat.sh` (88), `l4-io.sh` (49), `l4-resume.sh` (104) and `l4-text.sh` (8) passed. Reading all 128 ASCII characters inside a string, raw and after a backslash: 0.22.0 refused the script for 119 characters after a backslash, turned `\/` `\b` `\f` `\r` into other characters, and dropped a NUL in the script silently. 0.23.0 refuses only NUL and a newline that ends the line inside a string (`tests/ascii.sh`). The 41 mutations of the 0.23.0 changes were each detected (WSL). The first run missed one, counting SIGPIPE as a step that did not pass: when the left command's name can be read, `pipe_known` also skips 141, so breaking one of the two guards did not show. A fence with an unreadable left name was added and the mutation run again.

The 0.22.0 interpreter (SHA-256 `703d5fcc8f10f743327098be11973b58faf87d7631823754cfa5dbecfb10f2be`) passed `tests/test.sh` on Windows Git Bash (406 passed, 3 skipped) and WSL (343 passed). The WSL run with Python disabled passed 337 cases and skipped 6 Python cases. On WSL `compat.sh` (88), `l4-io.sh` (49), `l4-resume.sh` (104) and `l4-text.sh` (8) passed. Thirty-one mutations were each detected: fourteen of the two new rules, four of the opt-in Auto, and thirteen of the 0.16.0 pipe reading and the 0.21 Auto rules (WSL; `fix_default_off` first ended the suite silently under `set -e`, so the fence was made to stop with a name and the mutation was rerun on Windows).

The 0.21.1 interpreter (`179701e`, SHA-256 `71f13fa643c168fea9a2e6ae691392bb4a97df80521a12d9160ff51e0fd1d5d4`) passed `tests/test.sh` on Windows Git Bash (403 passed, 3 skipped) and WSL (340 passed). The WSL run with Python disabled passed 334 cases and skipped 6 Python cases. On Windows one interactive check lacked its prerequisites and two native-argument corruption cases did not arise on this installation. The native launcher tests passed. The eight selected Auto mutations were each detected.

Two limits were reproduced on 0.21.1. When an ordinary rescue and an `@undo` handler both succeed for the same step that did not pass, the summary selects the first successful handler in source order. Swapping them can change the process exit status between 1 and 0, even though the original step and both handlers have the same individual outcomes. A timed external command that exits with its own status 124 or 137 before its deadline is classified as `unknown`, the same observation reported on an actual timeout. Both are fixed in 0.24.0 (4.14 and 4.2).

The native FIO tool contract is documented in [docs/TOOL.md](docs/TOOL.md).

## 12. Ideas it stands on

**Partial order and execution trace.** A receiver, a reference to an earlier result, or an explicit wait constrains which steps can start. Steps with no dependency between them may overlap, subject to parallelism limits and resource holds. Wave numbers describe dependency depth. Within a wave, voices are printed in source order even when completion times differ. The plan gives the constraints; the trace records actual outcomes. In the example above the graph stays the same across both runs, while the values of `check.state` and `check.code` change.

**Composition and effects.** A monadic reading helps explain one part of Svar: a named computation produces an outcome, and a later computation can use the value and context it receives. The choice between `.` and `?.` makes the continuation explicit; `!.` and `!|` select handlers for an observed `err`. For example, a handler can read the stderr of the line that did not pass or take an alternate action. An ordinary successful rescue can cover the step that did not pass in the final status while the source line retains its original `err`. An `@undo` handler records an attempt to put effects back. See section 4.14 for its status rules.

This is a design interpretation. A shell call may already have changed files or sent data before returning `err` or `unknown`. Two steps whose declared dependencies are independent can still touch the same external resource. Their observable effects can depend on the chosen order. Svar does not establish a general monad-law proof or a guarantee that arbitrary shell effects commute.

**Laws that are tested (0.24.0).** Each of the views above was written down as arithmetic that must not change when steps are swapped, wrapped or chained, and checked against the real interpreter (`tests/laws.sh`). Five places where the answer depended on the written order or on the shape of the text were found in the language and fixed.

| View | Law (what `tests/laws.sh` checks) | Up to 0.23.3 |
|---|---|---|
| Partial order and lattice | Swapping a successful fallback and a successful `@undo` on the same failed step preserves both records, the summary state and the exit code | The first rescue that ended `ok` decided alone; swapping an `@undo` line and a fallback changed the exit code between 1 and 0 |
| Trace theory | Lines that do not read each other give the same states when swapped, and when run one at a time (`SVAR_PAR=1`) | Held already (now a fence) |
| Monads and effects | One table of receiver states (`ok`, `err`, `unknown`, `skipped`) against operators (`.`, `?.`, `!.`), the same with or without blanks | The recognizer accepted `a ?. call`, the reader refused it: two readers of one syntax disagreed |
| Algebraic effects and handlers | A rescue is a handler. A rescue of a rescue reaches the first receiver. Wrapping a step in `svar` does not change what a rescue of it means. To continue outside a handler, delimit its scope with a `svar` block (4.14) | A rescue of a rescue did not reach the first receiver, and a recovered expansion still exited 1 |
| Graph theory | Inserting spaces around a receiver operator preserves its dependency edge. The two scripts produce byte-identical `--plan` output | A spaced `?.` or `.` stopped parsing (exit 2) |
| Program semantics | The last pipeline is found by reading pipelines, not by counting `\|` characters; a `\|` inside quotes, `$( )`, `(( ))`, `[[ ]]`, a comment or a here-document is not one | A quoted `\|` (`grep -E 'a\|b' log \| head`) made the reader give up and the line `unknown` (most of the unknown replies in 953 recorded runs of the author's agent had this shape) |
| Category theory (unit, idempotence) | An empty script is `ok`; an expansion that generated nothing is `skipped`, never called `ok`; resuming a finished run again runs nothing again | Held already (now a fence) |

The laws are finite examples run on the real interpreter, not a proof over all programs with arbitrary external commands. For each law a mutation of the interpreter (`law_*` in `tests/mutate.sh`) turns the fence red.

- **rye-fences**: a fence that never runs is not green; a permission without a reason is a fence taken down; do not write as present what was only true once. In Svar: empty commands are refused, `@idem` and `@pure` need a reason, the reply is written from this run's observations, and the fences themselves are tested by breaking the interpreter.
- **berylx**: compose first, run second; say what a step may touch; confirm a write by reading it back; after an unknown outcome, reconcile instead of sending again; commit only when the whole step succeeded; pick a step that did not pass up with its context; hold a resource. In Svar: `--plan`, `--graph`, `effect`, `@verify`, `--again`, `svar`, which composes a tree of scripts and reads the fixed parts of it before running any, `@tx`, `!.` / `!|` and `@hold`.

## 13. History

| Version | What changed |
|---|---|
| svah 0.1.0 | Actor line, four states, parallel lines, `?.`, `@verify` (written in Python) |
| 0.2.0 | Renamed svar. `--plan`, `@expect`, `@reject`, full text kept when clipped, exit codes |
| 0.3.0 | Found the Windows-to-MSYS argument defects; commands travel in files. `wsl(...)` |
| 0.4.0 | The interpreter rewritten in bash 5 alone (`bin/svar`) |
| 0.5.0 | One command in place of `bash -c` (`-c`, `-s`, `--len`, `--sha256`) |
| 0.6.0 | Fingerprint of the whole argument list (`--argv-sha256`); native parents must send it |
| 0.7.0 | `py`, `node`, blocks, pipes, `@strict`, reasons for `@idem` and `@pure`, empty commands refused |
| 0.8.0 | A superset of bash (chunks, script arguments, files without an actor line). `--in`, `@in`, `write`, `{name.path}`, `--again`, `\|*`, `@serve`, head-and-tail clipping by code point, CR LF only, `SVAR_LANG`. The Python implementation is gone |
| 0.9.0 | No wave barrier: a line starts when what it waits for has finished. `--brief` / `SVAR_BRIEF`. `literal` for `{name....}` left in bash chunks. Fences for many shells calling at once |
| 0.10.0 | `--brief` follows two rules: fields that repeat the defaults are left out (also from lines that are not `ok`), and output is hidden only when every line that read it ended `ok`. `out_file` became `out_path`, the whole path |
| 0.12.0 | `svar` (alias `展開`): statements written by one step run as another Svar, with every check, nested, limited, resumable; fixed scripts read before running. `Hello, world`: a person at a terminal, confirmed by sudo, skips the actor line and the reasons. Commands start one process sooner on Windows (no `env`) |
| 0.13.0 | Marks on lines of their own attach to the next statement; a mark line with no statement after it is refused (exit 2). Ledger #19: Windows programs built with an ANSI `main` (Git for Windows' `curl`) re-encode their arguments in the system code page, so Japanese text is passed in files |
| 0.14.0 | From berylx: `@hold(name)` keeps lines that share a resource apart (`@hold(*)` runs alone); `receiver!.call` and `receiver !| call` pick up a line that did not pass, with its error (never an `unknown` one); `@tx(group)` puts the group's writes in place only when every line of it is `ok`, with `{name.staged}` to check them first; `--graph` draws the tree as Mermaid |
| 0.15.0 | `@tx` writes go through `@expect` / `@reject` (held and put in place); a group is put in place only when no other running line holds a resource of its writes (`@hold(*)`: nothing runs, nothing new starts while it waits). The reply names an `sh` / `wsl` line that pipes into `tail`, `head`, `grep`, `wc` and the like and has no success condition apart from "done": a command on the left of the pipe that did not pass would not show in its state |
| 0.16.0 | An `sh` line reads the exit codes of the last pipeline it ran, through an EXIT trap set by `BASH_ENV` (the script text and its line numbers are untouched). If it exited 0 while a command on the left of that pipeline did not (141, SIGPIPE, aside), it is `unknown`, not `ok`: Svar cannot tell a command that did not pass from `grep` finding nothing. `@strict`, `@expect`, `@reject` and `@verify` still decide when written. When every `|` in the text belongs to that pipeline, the shape warning is dropped; pipelines inside functions or `( )`, scripts that set their own EXIT trap, and `wsl` lines keep the warning. The shape warning now also sees `| cat` at the end of a line (0.15.0 missed it). The caller's `BASH_ENV` is still sourced, and none of the trap's variables reach child processes |
| 0.17.0 | Human rights. A person enters with `As NAME, plz.` and raises the statements after `Hello, world` to human rights; the statements before it keep the fences. The password is checked once, before anything runs; the declared name stays, and the user sudo confirmed is `summary.sudo_user` (on Windows the WSL user whose password was checked; the old form now names that user too). A `svar` line with human rights passes them to its child. `Hello, world` said twice, and an actor line that is not the first statement, are refused before anything runs (0.16.0 ran a late `As NAME, plz.` as the bash command `As`) |
| 0.18.1 | A Svar stopped with TERM, INT or HUP also stops the lines that are still running, with their children (found when a harness timed Svar out on Git Bash: `find | xargs grep` kept running for minutes after Svar had exited 143). The descendants are found from `/proc/*/stat`, which Linux, Cygwin and MSYS all have. `wsl` lines stop `wsl.exe`; what runs inside WSL may outlive it |
| 0.18.2 | Five issues found in a lecture on 0.18.1. A held name with `$` in it no longer stops the run silently after `--plan` accepted it (`unset "HELD[$h]"` expanded the key twice). An `@hold(*)` line waiting for its receiver is no longer overtaken by the lines written after it. Interleaved `@tx` groups that wait on each other in a cycle are refused before anything runs, naming the cycle (they ended with lines that left no result). `--graph` and `--plan` show every line a Bash chunk waits for, and a line below a chunk shows the chunk. A fixed `svar` child's held names are held by the line that calls it, like `@tx` since 0.18.0 |
| 0.18.0 | Six fixes found by building ten tools with Svar. `svar_path` and `svar_native` in `sh` lines for Windows programs (children keep `MSYS_NO_PATHCONV=1`, so `curl -o /dev/null` ended with 23 and `git init /tmp/x` made `C:\tmp\x`). `@after(name, ...)` waits for lines that are not read, and under `--again` sees only their effects (a named line never waited for the line above it, and `--again` ran every read-only line below any line that ran again). `@undo` on a rescue: a rollback that succeeds no longer turns a run that did not pass into exit 0. `@tx` across `svar` lines: a child's group of the same name hands its writes to the parent. `summary.said` (the reply's groups as keys, also in the brief reply) and `--lang`: the text follows the locale, and a check that read it broke between Git Bash and WSL |
| 0.22.0 | Two Auto repairs, both from the ways the author's agent (Fio) stumbled in 98 runs after Auto became the default, while Auto repaired nothing: 3 scripts with a backslash in a string never ran, and 6 lines reported a command that did not pass on the left of a pipe only as `unknown` or a note. `literal_backslash` spells an unknown escape `\X` as `\\X`, so the command receives `\X` (the double-quoted shell rule). `pipe_known` names the command on the left of the last `|` from the script text and applies its exit contract; when the name cannot be read it does not guess and the line stays `unknown`. Several `--fix` edits on one line land in the right place whatever their order, and Auto no longer stops a run when a column cannot be mapped (it reports only line numbers). By the author's decision Auto is no longer the default: `--auto` or `SVAR_AUTO=1` turns it on, because while it was the default almost no run needed a repair |
| 0.23.0 | Strings read the way a double-quoted shell word does. The escapes are `\"` `\\` `\n` `\t` `\uXXXX`; any other backslash stays as written (0.22.0 refused the script for `\|`, and turned `\f` `\b` `\r` `\/` into a form feed, a backspace, a carriage return and a slash, so `C:\fio` silently became `C:` and a form feed). The author asked whether this was a bug of the parser rather than of Auto, and to sweep the ASCII table: all 128 characters, raw and after a backslash, are now a test (`tests/ascii.sh`). The sweep also found that a NUL byte in a script vanished silently and joined its neighbors; such a script is now refused. Auto's `literal_backslash` rule is gone, as the parser keeps the backslash itself. `pipe_known` moved from Auto into every run: the author pointed out that it is a machine reading, not a repair, and asked to keep semantics (how the language reads a computed result, which can be formalized) apart from the computed results themselves (exit codes); and with Auto opt-in the same run had a different state with and without `--auto`. The script text alone could be fooled by a function named `grep`, so the EXIT trap now records the functions and aliases at exit and such a name stays `unknown`. |
| 0.23.1 | Words only. The reply and the notes say a line "did not pass" instead of "failed" (Japanese: 通らなかった instead of 失敗した), in both languages. The author pointed out that "failed" makes an agent shrink, when usually a check or a compile simply did not pass. The state name `err`, the `said` keys and the exit codes do not change, so programs that read the JSON are not affected. |
| 0.23.2 | Words only, the rest of 0.23.1. The help text for the exit codes, the two Auto notes, the English messages that still said "failed", and both READMEs now say a step "did not pass". The author: an error or a nonzero exit is not a failure, it is a step toward passing. The state name `err`, the `said` keys and the exit codes do not change. |
| 0.23.3 | Words only, what 0.23.2 left. The author found more: "failed" still left in the text, "be kind to people and AI" (The Blue Hearts). The `!.` line of the help, the comments inside the interpreter and the sentences of both READMEs that describe behaviour now say a step "did not pass". The state name `err`, the `said` keys (including `failed`), the exit codes and the message keys do not change. |
| 0.23.4 | Three issues the author's agent (Fio) found while 0.24.0 was being checked. On Git Bash, a line whose `@timeout` ends in KILL no longer puts bash's job notice ("Killed", followed by a piece of Svar's own source) on Svar's stderr: Git Bash's `timeout` dies by KILL together with its child, and the shell running Svar reported it. The notice now stays in the record as `<n>.notice`; WSL's `timeout` does not die that way, so nothing changes there. The fence for a child that ignores TERM measures the line's own `started` and `ended` instead of whole seconds around the run (it did not pass at 3.6 seconds on a loaded machine). The fence for 0.18.1 no longer leaves the mutant Svar and its `sleep` running after a mutation run (one had been running for 34 hours): it kills Svar 10 seconds after TERM and cleans up on exit, also when `SVAR_FAIL_FAST` stops the suite early. New mutation: `notice_loud`. State names, exit codes and replies are unchanged. |
| 0.24.0 | Three things, from the author's instruction to review Svar's own run logs from the views of category theory, semantics, monads and computational effects, partial orders and lattices, trace theory, algebraic effects and handlers, graph theory and program semantics, to support many programming languages, and to fix any defect of the language that is plain arithmetic. (1) The views became laws with a fence (`tests/laws.sh`), and five defects of arithmetic were fixed: the exit code depended on the written order of a rescue and an `@undo`; a rescue of a rescue did not reach the first receiver; a recovered expansion still exited 1; a spaced `?.` or `.` could not be read; a `|` inside quotes stopped the reading of the last pipeline. (2) A language table: `ruby`, `perl`, `php`, `lua`, `pwsh`, `cmd`, `go`, `java`, `c`, `cpp`, `rust` and others, 37 in all, run under the rules of `sh`, `py` and `node` (3.2, `svar --langs`). (3) The classification of timeouts found and fixed by another agent (GPT) was taken in: a timed command that exits by itself with 124 or 137 is `err`, not `unknown`. Merged with 0.23.0, whose exit record is followed by function and alias lines, the reading of 137 was off; it now reads the first line only. On an `@undo` inside a recovered expansion that agent's proposal (an outer fallback does not resolve a name inside: exit 1) and the handler reading (what did not pass inside a wrapped computation is handled by the outer handler: exit 0, the rollback still reported) differed; the handler reading was taken. |
| 0.24.1 | An issue from outside (#1): `--again ""` silently started a fresh run, so a resume path taken from an empty shell variable repeated side effects. An option given an empty value is now refused before anything runs (exit 2): `--again`, `--in` and `--as`, and in the one-line form `--expect`, `--reject`, `--timeout`, `--len`, `--sha256` and `--in`, where an empty value had silently removed a fence. A value-taking option of the one-line form given no value at all is refused too (it used to spin on `shift 2`; `--sha256` ended with an unbound variable). An empty `@expect("")` or `@reject("")` is refused when the script is read: it matched everything and checked nothing. `SVAR_AS` and `SVAR_IN` set to an empty string still mean "not set". New fences: the section `empty_values_first` of `tests/test.sh`; new mutations: `empty_option_ok`, `empty_c_option_ok`, `missing_value_loops`, `empty_pattern_ok`. |
| 0.24.2 | Two fixes. (1) One leading UTF-8 byte order mark is skipped when a script is read, from a file or from standard input (`svar -`). Windows PowerShell 5.1 and some editors write it; it hid the actor line, and the run stopped with exit 2 (`Missing actor`; `docs/HOLES.md` #20). When a mark is removed, a plain Bash file runs from the copy instead of its own path, because Bash would read the mark as part of the first command name. Only the first mark is skipped. (2) On an `sh` line, `$_` at the start of the script is again the value Bash starts with; it was `EXIT`, the last argument of the trap that 0.16.0 sets through `BASH_ENV`. With a caller's `BASH_ENV`, `$_` is what its last command left, as in plain Bash (it was the path of that file). New fences: the sections `bom_first` and `underscore_start` of `tests/test.sh`; new mutations: `bom_kept`, `bom_pure_orig`, `underscore_lost`, `underscore_user_lost`. |
| 0.24.3 | Five fixes, from issues #2 to #6. (1) `--again` checks a kept `write` again against its `@expect` and `@reject`; a write that did not pass no longer becomes `ok`. (2) `Broken pipe` on standard error excuses only the exit codes a writer ends with when its reader closes (1, 101, 120); an unrelated message no longer makes exit 7 on the left `ok`. (3) `grep` and `cmp` are checked before a script is read (exit 2, `"missing"` in the JSON). While running, grep's exit 2 or more makes the line `unknown`, and a comparison that `cmp` could not finish keeps the earlier result as `unknown` instead of acting twice. (4) Under `--again`, a line no longer waits for a line above that waits for it through a group (`@tx`); the two used to wait for each other and ended as `err` without starting. A line that never started is now reported as such. (5) `@undo` and `@after()` on a line of their own attach to the next statement. New fences: the section `i243_*` of `tests/test.sh`; 13 new mutations. |
| 0.24.4 | Two fixes and one correction. (1) `read("-")` reads the file named `-`; it used to read the standard input of `svar`. (2) The standard error a rescue receives through `!\|` keeps its trailing bytes; a newline was added when there was none, and several were reduced to one. (3) Section 3.4 advised quoting a spliced value as `"{name.out}"`. That does not stop a `$(...)` inside the value from running, so the section now says to hand data over with `{name.path}`, a pipe or `\|*`. |
| 0.24.5 | A mark right after `=` (`name = @strict sh(...)`) is read as a mark. The line used to become plain Bash and end with `name: command not found` (127) while the other lines ran. A misspelled mark there is refused before anything runs, and a mark at the end of a statement is refused with the places where marks go. |
| 0.24.6 | Three fixes, from issues #7 to #9, which another Claude reported after running this repository. (1) One command after a checking pipeline (`bash check.sh \| tail -n 1; echo done`) made the line `ok` and let `?.` through, because only the last pipeline was read. A DEBUG trap now reads every top-level pipeline, and earlier ones follow the rules of the last. `false \| cat; true` is `err` too; to ignore a left on purpose, state a success condition with `@expect` or `@reject`. (2) `script/test \| tail` was read as the builtin `test`, and sudo's own exit 1 in `sudo grep ... \| tail` as grep finding nothing. (3) `--fix` proposes `?\|` and `?\|*` where it only proposed `?.`. New fences: the section `i246_*` of `tests/test.sh`; 10 new mutations. |
| 0.25.0 | A run returns itself. After another Claude read this repository ("`.` goes on after a step that did not pass", "many rules to learn"), the author said: not by keeping dangerous things from running; if the unfinished run is the return value, it can be fixed and run again without writing it all over. The work directory now keeps the script and how it was started: `svar WORK` continues the run, `svar --with FIX WORK` replaces statements by name first, and a stopped Svar still returns what it had: the voices of the lines that finished, the names of the ones that were running, and its work directory in a last record (`"interrupted":true`). The README opens with three things to remember: Bash's `;`, `&&`, `\|\|` and `\|` are `.`, `?.`, `!.` and `\|` between named lines |
| 0.11.0 | `--again`: when a line above that may have side effects runs again, earlier results below it are not reused (read-only and `@idem` lines run again, others stay `unknown` with `stale_after`). The reply names lines that exited 0 with stderr and no success condition. A `@serve` that is not ready shows the last check in `err` |

## The name

The name was born from a made-up language in a novel the author is writing.

## License

MIT. See [LICENSE](LICENSE).
