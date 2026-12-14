"""Svar の文法を並べ尽くして、記術を作る（決定論の洗い出し）。
引数: 出力の置き場。cases/NNNN.svar と index.json を書く。
index の一件: {id, group, place, expect}
  group  … 同じ意味の記術の組（印の置き場所だけが違う）。組の中は結果が一字も違わないはず
  expect … 'run'（走る）/ 'refuse'（終了 2・一行も走らない）
"""
import json, sys, pathlib, itertools

out = pathlib.Path(sys.argv[1]); (out / "cases").mkdir(parents=True, exist_ok=True)

STMTS = {
    "s_echo": ['t = sh("echo tee")'],
    "s_block": ["t = sh <<'END'", "echo b1", "echo b2", "END"],
    "s_say": ['t = say("こえ")'],
    "s_fail": ['t = sh("exit 3")'],
    "s_pipe": ['t = pre | sh("tr a-z A-Z")'],
    "s_guard": ['t = pre?.sh("echo guarded")'],
}
NEEDS_PRE = {"s_pipe", "s_guard"}
MARKS = {
    "none": [],
    "tmo": ["@timeout(5)"],
    "idem": ['@idem("同じ行を足しても困らないから")'],
    "strict": ["@strict"],
    "expect": ['@expect("[a-z]")'],
    "two": ["@timeout(5)", "@strict"],
}
# 印の置き方。same=文と同じ行（0.12.0 までの形・正本）
PLACES = ["same", "own", "own_blank", "own_comment", "split"]
BASH = {
    "nobash": [],
    "bash": ["echo bash1"],
    "heredoc": ["cat <<EOF", "@timeout(1)", "x = sh(\"echo inside\")", "EOF"],
}

def place(marks, stmt, how):
    if not marks:
        return list(stmt)
    first, rest = stmt[0], stmt[1:]
    if how == "same":
        return [" ".join(marks) + " " + first] + rest
    if how == "own":
        return list(marks) + stmt
    if how == "own_blank":
        return list(marks) + [""] + stmt
    if how == "own_comment":
        return list(marks) + ["# 注釈"] + stmt
    if how == "split":
        if len(marks) < 2:
            return None
        return [marks[0], " ".join(marks[1:]) + " " + first] + rest
    raise ValueError(how)

cases = []
def add(lines, group, how, expect):
    i = len(cases)
    (out / "cases" / f"{i:04d}.svar").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    cases.append({"id": f"{i:04d}", "group": group, "place": how, "expect": expect})

for (sk, st), (mk, mk_l), (bk, bl) in itertools.product(STMTS.items(), MARKS.items(), BASH.items()):
    for how in PLACES:
        if mk == "none" and how != "same":
            continue
        if how == "split" and len(mk_l) < 2:
            continue
        if mk == "strict" and sk in ("s_say",):
            # @strict は sh と wsl だけ。どの置き方でも終了 2 のはず
            pass
        body = place(mk_l, st, how)
        lines = ["As t, plz."] + bl
        if sk in NEEDS_PRE:
            lines.append('pre = sh("echo pre")')
        lines += body
        lines.append('tail = sh("echo tail")')
        expect = "refuse" if (mk == "strict" or mk == "two") and sk == "s_say" else "run"
        add(lines, f"{sk}|{mk}|{bk}", how, expect)

# 印の行の後に文が無い・知らない印（どの置き方でも走らせない）
for bad, how_lines in {
    "then_bash": ["@timeout(5)", "echo ここは走らない"],
    "at_eof": ['ok = sh("echo ok")', "@timeout(5)"],
    "typo_own": ["@timout(5)", 'x = sh("echo x")'],
    "typo_same": ['@timout(5) x = sh("echo x")'],
    "comment_then_bash": ["@idem(\"同じ行を足しても困らないから\")", "# 注釈", "echo ここも走らない"],
}.items():
    add(["As t, plz."] + how_lines, f"bad|{bad}", "-", "refuse")

# @ で始まっても正しい bash の行は、bash のまま走る（Svar は bash の上位互換）
for good, how_lines in {
    "bash_at_func": ["function @notice { printf 'n:%s\\n' \"$1\"; }", "@notice ok", 'x = sh("echo x")'],
    "bash_at_def": ["@notice() { printf 'd:%s\\n' \"$1\"; }", "@notice ok", 'x = sh("echo x")'],
    "bash_at_noargs": ["function @strictly { echo s; }", "@strictly", 'x = sh("echo x")'],
}.items():
    add(["As t, plz."] + how_lines, f"ok|{good}", "-", "run")

(out / "index.json").write_text(json.dumps(cases, ensure_ascii=False, indent=1), encoding="utf-8")
print(len(cases), "cases")
