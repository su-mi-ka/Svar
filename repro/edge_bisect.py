"""bash -c で崩れる境目を探す。改行入り／空白入り／区切り無し の三通りで、字数の境を二分探索する。"""
import subprocess, sys

BASH = sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files\Git\bin\bash.exe"


def ok(body):
    cmd = 'printf %s "' + body + '" | wc -c'
    try:
        p = subprocess.run([BASH, "-c", cmd], capture_output=True, stdin=subprocess.DEVNULL)
    except OSError as e:
        return False, 'OSError', '', str(e)[:80]
    got = p.stdout.decode().strip()
    return p.returncode == 0 and got == str(len(body.encode())), p.returncode, got, p.stderr.decode()[:120]


def make(kind, n):
    unit = {"nl": "x\n", "sp": "x ", "none": "xx", "dq_nl": "x\n"}[kind]
    return (unit * (n // 2 + 1))[:n]


for kind in ("nl", "sp", "none"):
    lo, hi = 1, 32700
    if ok(make(kind, hi))[0]:
        print(kind, "32700 でも崩れない")
        continue
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ok(make(kind, mid))[0]:
            lo = mid
        else:
            hi = mid
    cmdlen = len(subprocess.list2cmdline([BASH, "-c", 'printf %s "' + make(kind, hi) + '" | wc -c']))
    print(f"{kind}: 通る最大 {lo} 字 / 崩れる最小 {hi} 字 / その時のコマンドライン全体 {cmdlen} 字")
    print("   崩れ方:", ok(make(kind, hi))[1:])
