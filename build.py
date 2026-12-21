"""Draw the graphics and assemble the game, on Windows and Linux.

    python build.py

Takes 64tass from tools/64tass on Windows, from the PATH elsewhere (Debian: apt install 64tass).
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
TASS = os.path.join(ROOT, "tools", "64tass", "64tass.exe") if os.name == "nt" else "64tass"


def step(*command):
    subprocess.run(command, cwd=ROOT, check=True)


def assemble(name, *options):
    step(TASS, "-a", "-q", *options, "main.asm", "-o", "build/%s.prg" % name, "-l", "build/%s.lbl" % name)


def main():
    step(sys.executable, "tools/gen_art.py")
    assemble("fireballs")
    # the same game, timing its ticks (tools/playtest.py --measure)
    assemble("measure", "-D", "MEASURE=1")
    print("fireballs.prg %d bytes" % os.path.getsize(os.path.join(ROOT, "build", "fireballs.prg")))


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit("build failed: %s" % error)
