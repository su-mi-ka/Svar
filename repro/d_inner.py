import subprocess, base64, sys
a = base64.b64decode(sys.argv[1]).decode()
print(subprocess.run(["bash", "-c", 'printf %s "$1" | base64 -w0', "_", a], capture_output=True, cwd="/tmp").stdout.decode())
