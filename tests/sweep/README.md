# tests/sweep — every form of a mark, on every machine

Svar is our own language, so its grammar can be swept deterministically instead of sampled.
`gen.py` writes every combination of a statement (6 kinds), its marks (6 sets) and where the marks stand
(same line, own line, own line after a blank line, after a comment, split), with and without plain bash before it
(including a bash heredoc whose body looks like Svar), plus scripts that must be refused. 401 scripts in all.

```
python3 tests/sweep/gen.py /tmp/sw                              # write the scripts
bash tests/sweep/run.sh "$PWD/bin/svar" /tmp/sw/cases /tmp/sw/res_win   # Windows (Git Bash)
bash tests/sweep/run.sh "$PWD/bin/svar" /tmp/sw/cases /tmp/sw/res_lin   # Linux or WSL (optional)
python3 tests/sweep/compare.py /tmp/sw                          # exit 0 when nothing differs
```

Checks: C1 the two machines agree (when both ran); C2 a mark on its own line gives exactly the result of the same
mark on the statement's line (line numbers aside); C3 scripts that must be refused exit 2 with no line run;
C4 no bash error leaks; C5 a bash heredoc body stays bash text. Python is used only to write and compare.
