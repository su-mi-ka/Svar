"""一本の引数（12000 字）の中身の字の種類で、MSYS の受け取りが変わるか。
Python の list2cmdline は、空白・タブを含むか空の引数だけを "..." で囲む。"""
import subprocess, sys

GB = r"C:\Program Files\Git\bin\bash.exe"
PRINTF = r"C:\Program Files\Git\usr\bin\printf.exe"
PY = sys.executable
N = 12000
CASES = {
    "x only": "x" * N,
    "space at head": " " + "x" * (N - 1),
    "space at tail": "x" * (N - 1) + " ",
    "tab": "\t" + "x" * (N - 1),
    "dq only (no space)": '"' + "x" * (N - 1),
    "backslash only": "\\" + "x" * (N - 1),
    "newline only": "\n" + "x" * (N - 1),
    "semicolon only": ";" + "x" * (N - 1),
}


def msys_len(arg):
    p = subprocess.run([GB, "-c", 'printf %s "$1" | wc -c', "_", arg], capture_output=True)
    return p.stdout.decode().strip()


def printf_len(arg):
    p = subprocess.run([PRINTF, "%s", arg], capture_output=True)
    return len(p.stdout)


def py_len(arg):
    p = subprocess.run([PY, "-c", "import sys;print(len(sys.argv[1].encode()))", arg], capture_output=True)
    return p.stdout.decode().strip()


for name, a in CASES.items():
    quoted = subprocess.list2cmdline([a]).startswith('"')
    print(f"{name:22s} 囲まれる={quoted!s:5s} bash$1={msys_len(a):6s} printf.exe={printf_len(a):6d} python={py_len(a)}")

# 境目: 囲まれた引数の中身の字数で 8186 か、囲み+中身の字数か
for n in (8184, 8185, 8186, 8187, 8188):
    a = " " + "x" * (n - 1)
    print(f"空白入り {n} 字 → {msys_len(a)}")
