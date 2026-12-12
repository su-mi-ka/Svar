"""本物の境目の柵（親 = Windows のネイティブの Python）。tests/test.sh から呼ぶ。

  python driver.py BASH SVAR PROBE WORK TIMEOUT

親は subprocess.run（引数は並びで渡す＝list2cmdline。空白かタブのある引数だけを "…" で包む）。
出力は「鍵=値」の行で、ASCII だけ。鍵の意味は tests/test.sh の native_fences。
"""
import base64
import hashlib
import subprocess
import sys

BASH, SVAR, PROBE, WORK, TIMEOUT = sys.argv[1:6]
CMD = r"printf '%s\n' 'C:\\Users\\seraph'"  # 33 バイト（指示書の P1）
LONG = "echo START " + "a" * 9000 + " ; echo END"
# 名前: (作業フォルダの下, svar の一行の口へ渡す引数, 素の bash へ渡す穴の種)
CASES = {
    "brace": ("", ["--as", "t", "--reject", "E[0-9]{3}", "-c", "echo E501 line too long"], ["E[0-9]{3}"]),
    "star": ("g", ["--as", "t", "--reject", "fail*", "-c", "echo 3 failed"], ["fail*"]),
    "bs": ("", ["--as", "t", "--reject", r"\[ERROR\]", "-c", "echo all OK"], [r"\[ERROR\]"]),
    "bs2": ("", ["--as", "t", "-c", CMD], [CMD]),
    "newline": ("", ["--as", "t", "-c", "a\nb"], ["a\nb"]),
    "quote": ("", ["--as", "t", "--reject", 'x"y', "-c", "echo hi"], ['x"y']),
    "at": ("actor", ["--as", "@note", "-c", "echo hi"], ["@note", "tail"]),
}


def sha(args):
    return hashlib.sha256(b"".join(a.encode("utf-8") + b"\0" for a in args)).hexdigest()


def run(argv, sub="", inp=b""):
    cwd = WORK + ("/" + sub if sub else "")
    return subprocess.run(argv, cwd=cwd, input=inp, capture_output=True, timeout=120)


for name, (sub, args, seed) in CASES.items():
    got = run([BASH, PROBE, *seed], sub).stdout.decode("ascii", "replace").split()
    arrived = [base64.b64decode(x).decode("utf-8", "replace") for x in got[1:]]
    state = "intact" if arrived == seed else "altered"
    print(f"raw_{name}={state} {' '.join(got)}")
    print(f"sv_{name}={run([BASH, SVAR, *args], sub).returncode}")
    print(f"sv_{name}_h={run([BASH, SVAR, '--argv-sha256', sha(args), *args], sub).returncode}")

OUT_HI = b'"out":"hi"'
OUT_CMD = b'"out":"' + CMD.split("'")[3].replace("\\", "\\\\").encode() + b'"'  # JSON の中の C:\\Users\\seraph
ok = ["--as", "t", "-c", "echo hi"]
r = run([BASH, SVAR, "--argv-sha256", sha(ok), *ok])
print("sv_ok_h=%d" % r.returncode)
print("sv_ok_h_hi=%d" % (OUT_HI in r.stdout))
print("sv_ok=%d" % run([BASH, SVAR, *ok]).returncode)
print("sv_hop=%d" % run([TIMEOUT, "60", BASH, SVAR, *ok]).returncode)
print("sv_hop_h=%d" % run([TIMEOUT, "60", BASH, SVAR, "--argv-sha256", sha(ok), *ok]).returncode)
lng = ["--as", "t", "-c", LONG]
print("sv_len_h=%d" % run([BASH, SVAR, "--argv-sha256", sha(lng), *lng]).returncode)
s = ["--as", "t", "-s"]
print("sv_s=%d" % run([BASH, SVAR, *s], inp=CMD.encode()).returncode)
r = run([BASH, SVAR, "--argv-sha256", sha(s), *s], inp=CMD.encode())
print("sv_s_h=%d" % r.returncode)
print("sv_s_h_intact=%d" % (OUT_CMD in r.stdout))
print("py_version=" + sys.version.split()[0])
