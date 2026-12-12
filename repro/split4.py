"""同じ引数を四つの道で通し、届いた中身が一致するかだけを見る（軽い切り分け）。
A: Windows python → MSYS bash（argv）  B: svar の sh（bin/svar・中身はファイル経由）
C: MSYS bash の中 → MSYS bash（argv）   D: WSL の Linux python → Linux bash（argv）"""
import json, subprocess, sys, base64, tempfile

import pathlib, os
WORK = os.environ.get("SVAR_REPRO_DIR", ".")
WSL_INNER = os.environ.get("SVAR_REPRO_WSL_INNER", "d_inner.py")  # WSL から見た d_inner.py の道
SVAR = (pathlib.Path(__file__).resolve().parents[1] / "bin" / "svar").as_posix()

GB = r"C:\Program Files\Git\bin\bash.exe"
CASES = {"x\"y": 'x"y', "it's": "it's", "改行": "a\nb", "*.py": "*.py", "~": "~",
         "空白+12000字": " " + "x" * 11999, "逆斜線+\"": 'a\\"b'}
SHOW = 'printf %s "$1" | base64 -w0'


def b64(s):
    return base64.b64encode(s.encode()).decode()


def A(a):
    return subprocess.run([GB, "-c", SHOW, "_", a], capture_output=True, cwd=WORK).stdout.decode().strip()


def B(a):
    # svar の文字は JSON の書き方。引数は bash の一重引用で包む（' は '\'' に）
    q = "'" + a.replace("'", "'\\''") + "'"
    body = f"set -- {q}; {SHOW}"
    src = "#!svar\nAs Raphael, plz.\nx = sh(" + json.dumps(body, ensure_ascii=False) + ")\n"
    with tempfile.NamedTemporaryFile("w", suffix=".svar", delete=False, encoding="utf-8", newline="\n") as f:
        f.write(src)
    try:
        env = {**os.environ, "SVAR_MAX": "1000000"}
        r = subprocess.run([GB, SVAR, pathlib.Path(f.name).as_posix()], capture_output=True, env=env)
        return json.loads(r.stdout.decode("utf-8").splitlines()[0])["out"].strip()
    finally:
        os.unlink(f.name)


def C(a):
    inner = 'bash -c \'printf %s "$1" | base64 -w0\' _ "$(printf %s "$1" | base64 -d)"'
    return subprocess.run([GB, "-c", inner, "_", b64(a)], capture_output=True, cwd=WORK).stdout.decode().strip()


def E(a):
    # Windows python → wsl.exe → Linux bash（境目を一つ通る）
    r = subprocess.run(["wsl", "-d", "Ubuntu", "--", "bash", "-c", 'printf %s "$1" | base64 -w0', "_", a], capture_output=True)
    return r.stdout.decode().strip()


def D(a):
    # wsl.exe は引数を引用せずにつなぎ直すので、Linux へ渡すのは base64 の字だけにする
    r = subprocess.run(["wsl", "-d", "Ubuntu", "--", "python3", WSL_INNER, b64(a)], capture_output=True)
    return r.stdout.decode().strip()


if __name__ == "__main__":
  print(f"{'引数':14s} A:win→msys  B:svar  C:msys→msys  D:linux  E:win→wsl")
  for name, a in CASES.items():
    want = b64(a)
    row = [("◯" if f(a) == want else "×") for f in (A, B, C, D, E)]
    print(f"{name:14s}   {row[0]}           {row[1]}        {row[2]}            {row[3]}       {row[4]}")
