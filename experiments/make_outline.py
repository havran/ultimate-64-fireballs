"""Data for outline.asm: the game's own ball, its fill as characters and its outline as a sprite.

The balls of a row stand 24 pixels apart, so there are 12 pictures of a row (2 pixels each).
"""
import os
import subprocess
import sys

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, "tools")
import gen_art as G

LEFT, RIGHT = 72, 240           # the window between the pipes
PIPE = 24                       # width of a pipe, its inner 8 pixels are the rim
COL0, COLS = 5, 28              # the columns that are drawn again
PINK, WHITE, OWN = 1, 2, 3      # $d022, $d023, colour RAM
PIPE_CLASS = 8

line, fill = G.ball()
conv = {0: 0, G.WHITE: WHITE, G.BODY: OWN, G.PINK: PINK}
chars = {bytes(8): 0}


def code(cell):
    """cell: 8 lines of 4 pairs."""
    data = bytes(sum(v << (6 - 2 * i) for i, v in enumerate(r)) for r in cell)
    return chars.setdefault(data, len(chars))


def purple(x):
    return LEFT - PIPE <= x < LEFT - 8 or RIGHT + 8 <= x < RIGHT + PIPE


def rim(x):
    return LEFT - 8 <= x < LEFT or RIGHT <= x < RIGHT + 8


layout = bytearray()
for p in range(0, 24, 2):
    f = p & 7
    grid, owner = [[0] * 200 for _ in range(24)], {}
    for j in range(8):
        x0 = LEFT + p - 24 + 24 * j
        for c in range(3):
            owner[(x0 - f) // 8 + c] = j
        for y in range(21):
            for i in range(12):
                # where the sprite is black on both pixels it must show, even behind the characters
                black = line[y][2 * i] and line[y][2 * i + 1]
                grid[y + 1][(x0 - f) // 2 + i] = 0 if black else conv[fill[y][i]]
    for y in range(24):
        for i in range(200):
            x = 2 * i + f
            if purple(x):
                grid[y][i] = OWN
            elif rim(x):
                grid[y][i] = WHITE
            elif not LEFT <= x < RIGHT:
                grid[y][i] = 0
    for cy in range(3):
        for c in range(COL0, COL0 + COLS):
            layout.append(code([grid[cy * 8 + y][4 * c:4 * c + 4] for y in range(8)]))
    for c in range(COL0, COL0 + COLS):
        pipe = any(purple(2 * i + f) for i in range(4 * c, 4 * c + 4))
        layout.append(PIPE_CLASS if pipe else owner.get(c, PIPE_CLASS))
    layout += bytes(128 - 4 * COLS)

solid = code([[OWN] * 4] * 8)
above = code([[0] * 4] * 6 + [[WHITE] * 4] * 2)
below = code([[WHITE] * 4] * 2 + [[0] * 4] * 6)
screen, colour = bytearray(1000), bytearray([12] * 1000)
for top in (3, 8, 13):
    for c in range(LEFT // 8, RIGHT // 8):
        screen[40 * (top - 1) + c] = above
        screen[40 * (top + 3) + c] = below
for row, left in ((6, False), (7, False), (11, True), (12, True)):
    for c in range(3):
        screen[40 * row + ((LEFT - PIPE) // 8 if left else RIGHT // 8) + c] = solid

assert len(chars) <= 256, len(chars)
print("characters", len(chars))
sprite = G.sprite_bytes((line, fill))[0]
for name, data in (("chars", b"".join(chars)), ("layout", layout), ("screen", screen),
                   ("colour", colour), ("sprite", bytes(sprite))):
    with open("build/outline_%s.bin" % name, "wb") as out:
        out.write(data)
subprocess.run([os.path.abspath("tools/64tass/64tass.exe"), "-a", "-q", "experiments/outline.asm",
                "-o", "build/outline.prg", "-l", "build/outline.lbl"], check=True)
print("outline.prg", os.path.getsize("build/outline.prg"), "bytes")
