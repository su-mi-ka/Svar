"""(a) 改行は引数の区切りとして扱われるか (b) 8186 は引数ごとか全体か (c) 切られた後の中身の形。"""
import subprocess

GB = r"C:\Program Files\Git\bin\bash.exe"


def args_of(*xs):
    p = subprocess.run([GB, "-c", 'for a in "$@"; do printf "[%s] " "${#a}"; done; echo "n=$#"', "_", *xs], capture_output=True)
    return p.stdout.decode().strip()


def show(*xs):
    p = subprocess.run([GB, "-c", 'for a in "$@"; do printf "<%s>" "$a"; done; echo', "_", *xs], capture_output=True)
    return p.stdout.decode().strip()


print("(a) 'a\\nb'        →", show("a\nb"), args_of("a\nb"))
print("(a) 'a\\n\\nb c'    →", show("a\n\nb c"))
print("(a) 'x\\r\\ny'      →", repr(show("x\r\ny")))
print("(a) leading \\n    →", repr(show("\nz")))
print("(b) 囲み 5000×2   →", args_of(" " + "x" * 4999, " " + "x" * 4999))
print("(b) 囲み 9000+短い →", args_of(" " + "x" * 8999, "short"))
print("(c) 囲みの末尾が \"  →", args_of(" " + "x" * 9000 + '"'))
# 切った後の引数の後ろに続く引数は、ずれずに届くか
print("(d) 囲み9000 の後  →", show(" " + "x" * 8999, "NEXT")[-20:])
