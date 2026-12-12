"""bash -c に n 字を渡した時、bash が受け取った長さ（BASH_EXECUTION_STRING）を測る。
Git の bash 二つ・WSL の bash・cmd.exe 経由の比較つき。"""
import subprocess, sys

BASHES = {
    "git_bin": r"C:\Program Files\Git\bin\bash.exe",
    "git_usr": r"C:\Program Files\Git\usr\bin\bash.exe",
}


def recv(bash, n, filler="x"):
    head = 'printf "%s" "${#BASH_EXECUTION_STRING}"; exit 0; '
    cmd = head + "#" + filler * (n - len(head) - 1)
    assert len(cmd) == n
    try:
        p = subprocess.run([bash, "-c", cmd], capture_output=True, stdin=subprocess.DEVNULL)
    except OSError as e:
        return "OSError " + str(e)[:40]
    return p.stdout.decode().strip() or p.stderr.decode()[:80]


for name, b in BASHES.items():
    print("==", name)
    for n in (8000, 8100, 8150, 8180, 8190, 8191, 8192, 8193, 8200, 8300, 9000, 16383, 16384, 16385, 20000, 32000):
        print(f"  送った {n:6d} → 受け取った {recv(b, n)}")
    # 日本語（UTF-8 で 3 バイト・UTF-16 で 1 単位）で、字か byte かを見分ける
    print("  日本語 3000 字:", recv(b, 3000, "あ"), "/ 6000 字:", recv(b, 6000, "あ"), "/ 9000 字:", recv(b, 9000, "あ"))
