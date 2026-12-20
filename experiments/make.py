"""Build the experiments: the ball as 3 x 3 multicolour characters, then both programs."""
import os
import subprocess

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BALL = """
....KKKK....
..KKBBBBKK..
.KBWBBBBBBK.
.KWWBBBBBBK.
KBWBBBBBBBBK
KBBBBBBBBBBK
KBWWBBBBWWBK
KBWWBBBBWWBK
KBWKBBBBWKBK
KBWKBBBBWKBK
KBWKBBBBWKBK
KBWWBBBBWWBK
KBBBBBBBBBBK
KBBBBBBBBBBK
KBBKBBBBKBBK
KBBKKBBKKBBK
.KBBKKKKBBK.
.KBBBBBBBBK.
..KKBBBBKK..
....KKKK....
""".split()
rows = ["." * 12] * 2 + BALL + ["." * 12] * 2
bits = {".": 0, "K": 1, "W": 2, "B": 3}
out = bytearray()
for cy in range(3):
    for cx in range(3):
        for y in range(8):
            b = 0
            for c in rows[cy * 8 + y][cx * 4:cx * 4 + 4]:
                b = b * 4 + bits[c]
            out.append(b)
os.makedirs("build", exist_ok=True)
with open("build/charball.bin", "wb") as f:
    f.write(out)
for name in ("retrigger", "charballs"):
    subprocess.run([os.path.abspath("tools/64tass/64tass.exe"), "-a", "-q", "experiments/%s.asm" % name,
                    "-o", "build/%s.prg" % name, "-l", "build/%s.lbl" % name], check=True)
    print(name, os.path.getsize("build/%s.prg" % name), "bytes")
