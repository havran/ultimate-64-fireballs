"""Draw all graphics of the game and write them as 64tass includes into build/.

    python tools/gen_art.py

sprites.inc  the ball frames, two sprites a frame: hires outline, multicolour fill
chars.inc    characters 64-255 (0-63 are copied from the character ROM at start)
map.inc      the playing screen: 1000 screen codes, 1000 colours
notes.inc    SID frequencies of 96 notes (PAL clock)
path.inc     the way of the balls through the tube; const.inc its constants
"""
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")

W, H = 24, 21           # sprite size
CX, CY = 11.5, 10.0     # centre of the ball
RX, RY = 12.0, 10.5

# multicolour fill values: 1 = $d025 white, 2 = the ball's colour, 3 = $d026 pink
WHITE, BODY, PINK = 1, 2, 3


# ---------------------------------------------------------------- sprites

def inside(x, y, grow=0.0):
    return ((x - CX) / (RX + grow)) ** 2 + ((y - CY) / (RY + grow)) ** 2 <= 1.0


def ball(eyes="open", mouth="smile"):
    line = [[0] * W for _ in range(H)]          # hires, black
    fill = [[0] * (W // 2) for _ in range(H)]   # multicolour pixel pairs
    for y in range(H):
        for x in range(W):
            if inside(x, y) and not inside(x, y, -1.8):
                line[y][x] = 1
        for p in range(W // 2):
            if inside(2 * p, y, -0.6) and inside(2 * p + 1, y, -0.6):
                fill[y][p] = BODY
    # shine, top left
    for y, p in ((3, 3), (3, 4), (4, 2), (4, 3), (5, 2)):
        fill[y][p] = WHITE
    # eyes: two white ovals, 4 wide, with pupils
    if eyes == "open":
        for left in (3, 7):                     # pairs
            for y in range(6, 12):
                for p in (left, left + 1):
                    fill[y][p] = WHITE
        for left in (8, 14):
            for y in range(8, 11):
                for x in (left, left + 1):
                    line[y][x] = 1
    else:                                       # closed: ^ ^
        for left in (6, 14):
            for x, y in ((0, 10), (1, 9), (2, 9), (3, 10)):
                line[y][left + x] = 1
                line[y - 1][left + x] = 1
    # cheeks
    for p in (2, 9):
        fill[12][p] = fill[13][p] = PINK
    # mouth
    if mouth == "smile":
        for x, y in ((7, 13), (8, 14), (9, 15), (10, 15), (11, 15), (12, 15),
                     (13, 15), (14, 15), (15, 14), (16, 13)):
            line[y][x] = 1
            line[y + 1][x] = 1
    else:                                       # wide open
        for y, x0, x1 in ((13, 8, 15), (14, 8, 15), (15, 9, 14), (16, 9, 14), (17, 10, 13)):
            for x in range(x0, x1 + 1):
                line[y][x] = 1
    return line, fill


def burst(step):
    """Four steps: star, ring, drops, sparks."""
    line = [[0] * W for _ in range(H)]
    fill = [[0] * (W // 2) for _ in range(H)]
    for y in range(H):
        for x in range(W):
            dx, dy = (x - CX) / RX, (y - CY) / RY
            r, a = math.hypot(dx, dy), math.atan2(dy, dx)
            spike = 0.5 + 0.5 * math.cos(8 * a)
            p = x // 2
            if step == 0 and r < 0.62 + 0.38 * spike:
                fill[y][p] = WHITE if r < 0.38 else BODY
            elif step == 1 and 0.42 < r < 0.68 + 0.32 * spike:
                fill[y][p] = BODY if r > 0.6 else WHITE
            elif step == 2 and 0.66 < r < 0.98 and spike > 0.55:
                fill[y][p] = BODY
            elif step == 3 and 0.84 < r < 1.0 and spike > 0.9:
                fill[y][p] = BODY
            # white sparks between the spikes, hires
            if step in (1, 2) and spike < 0.03 and 0.55 + 0.15 * step < r < 0.75 + 0.15 * step:
                line[y][x] = 1
    return line, fill


def sprite_bytes(frame):
    line, fill = frame
    a, b = [], []
    for y in range(H):
        for c in range(3):
            a.append(sum(line[y][c * 8 + i] << (7 - i) for i in range(8)))
            b.append(sum(fill[y][c * 4 + i] << (6 - 2 * i) for i in range(4)))
    return a + [0] + b + [0]


FRAMES = [
    ball(),                                 # 0 normal
    ball(eyes="closed"),                    # 1 blink
    ball(mouth="open"),                     # 2 flying, laughing
    burst(0), burst(1), burst(2), burst(3)  # 3-6
]


# ---------------------------------------------------------------- the tube

PITCH = 12              # path units between two balls; a unit is 2 pixels
SLOPE = 19.0            # degrees: how flat the tube may be. Four balls fit on a raster line, so
                        # ball n + 4 must be well below ball n (checked in make_path)
START = (4.0, 44.0)     # sprite position at the left edge of the screen
LANE_X, LAST_Y = 172.0, 173.0   # the end of the tube, above the middle ball
SHOT_Y = 209.0          # the path goes on down to the middle ball
TURN, BEND = 22.0, 20.0 # radius of the turn on the right and of the last bend
STRAIGHT = 4.0          # straight down before the end


def make_path():
    """Slanting to the right, a turn, slanting to the left, a bend, straight down."""
    a = math.radians(SLOPE)
    drop = LAST_Y - START[1] - STRAIGHT - 2 * TURN * math.cos(a) - BEND * math.cos(a)
    total = drop / math.sin(a)
    diff = (LANE_X - START[0] + BEND * (1 - math.sin(a))) / math.cos(a)
    right, left = (total + diff) / 2, (total - diff) / 2
    if left < 0:                        # no room for the way back
        left, right = 0.0, diff
    legs = ((right, SLOPE, SLOPE),
            (math.radians(180 - 2 * SLOPE) * TURN, SLOPE, 180 - SLOPE),
            (left, 180 - SLOPE, 180 - SLOPE),
            (math.radians(90 - SLOPE) * BEND, 180 - SLOPE, 90.0))
    x, y = START
    fine = [START]                      # a point every 1/20 pixel
    for length, a0, a1 in legs:
        n = int(round(length * 20))
        for i in range(n):
            a = math.radians(a0 + (a1 - a0) * (i + 0.5) / n)
            x, y = x + length / n * math.cos(a), y + length / n * math.sin(a)
            fine.append((x, y))
    assert abs(x - LANE_X) < 0.5 and y <= LAST_Y, "the tube ends at %.1f, %.1f" % (x, y)
    while y < SHOT_Y:
        y += 0.05
        fine.append((LANE_X, y))
    # whole units, so that one of them is the end of the tube
    last = next(i for i, p in enumerate(fine) if p[1] >= LAST_Y and p[0] == LANE_X)
    units = fine[last % 40::40]
    gaps = [b[1] - a[1] for a, b in zip(units, units[4 * PITCH:]) if b[1] < SHOT_Y - 12]
    assert min(gaps) >= 30, "tube too flat: %.1f lines for four balls" % min(gaps)
    return units, last // 40, min(gaps)


# ---------------------------------------------------------------- characters

class Chars:
    """Character codes 64-255: 128-143 are the quadrant blocks, the rest is given out."""

    def __init__(self):
        self.free = [c for c in range(64, 256) if not 128 <= c < 144]
        self.data = {}
        self.codes = {bytes(8): 32}         # empty: the ROM's space
        for n in range(16):
            top = (0xF0 if n & 8 else 0) | (0x0F if n & 4 else 0)
            low = (0xF0 if n & 2 else 0) | (0x0F if n & 1 else 0)
            self.data[128 + n] = bytes([top] * 4 + [low] * 4)

    def code(self, pattern):
        pattern = bytes(pattern)
        if pattern not in self.codes:
            c = self.free.pop(0)
            self.codes[pattern] = c
            self.data[c] = pattern
        return self.codes[pattern]


chars = Chars()
screen = [32] * 1000
colour = [1] * 1000


def put(col, row, pattern, col_value):
    screen[row * 40 + col] = chars.code(pattern)
    colour[row * 40 + col] = col_value


def draw_shape(test, col_value, cols, rows):
    """Cells whose pixels satisfy test(x, y) become hires characters of one colour."""
    for row in rows:
        for col in cols:
            pattern = [sum(test(col * 8 + i, row * 8 + y) << (7 - i) for i in range(8))
                       for y in range(8)]
            if any(pattern):
                put(col, row, pattern, col_value)


def cloud(x0, y0):
    blobs = ((14, 18, 12), (30, 12, 13), (46, 17, 11), (57, 21, 8))

    def test(x, y):
        x, y = x - x0, y - y0
        return y < 25 and (y > 16 and 8 <= x <= 60) or y < 25 and any((x - bx) ** 2 + (y - by) ** 2 < r * r for bx, by, r in blobs)
    draw_shape(test, 1, range(40), range(25))


def hills(x, y):
    """Two round hills that end at the edges of the screen, level ground between them."""
    top = 192
    for middle, half, height in ((46, 46, 25), (275, 44, 21)):
        if abs(x - middle) < half:
            top -= height * (0.5 + 0.5 * math.cos(math.pi * (x - middle) / half))
    return y >= top


def hills_cut(x, y):
    """Solid ground, a little grass at its edge."""
    return hills(x, y + (x % 8 in (1, 6)) * 2)


def mouth():
    """The pipe the tube comes out of, at the left edge. Multicolour: 2 = $d023 black, 3 = the
    cell's colour. No 1: that counts as background, and the balls must pass behind the pipe."""
    for row in range(5):
        for col in range(4):
            pattern = []
            for y in range(row * 8, row * 8 + 8):
                byte = 0
                for x in range(col * 4, col * 4 + 4):
                    low, rim = (37, True) if x >= 11 else (31, False)
                    if y > low:
                        v = 0
                    elif y == low or x in (11, 15) or rim and y == 0:
                        v = 2
                    else:
                        shade = y - (low - 9)           # darker at the bottom
                        v = 2 if (x + y) % 2 == 0 and (shade > 4 or shade > 0 and y % 2) else 3
                    byte = byte << 2 | v
                pattern.append(byte)
            if any(pattern):
                put(col, row, pattern, 8 + 4)


def tube(units):
    """White rails on both sides of the way, 13.5 to 15.5 pixels from its middle."""
    near, far = set(), set()
    for sx, sy in units:
        cx, cy = sx - 24 + 11.5, sy - 50 + 10.0
        for y in range(max(0, int(cy) - 17), min(144, int(cy) + 18)):
            for x in range(max(0, int(cx) - 17), int(cx) + 18):
                d = math.hypot(x - cx, y - cy)
                if d < 13.5:
                    near.add((x, y))
                elif d < 15.5:
                    far.add((x, y))
    rails = far - near
    draw_shape(lambda x, y: (x, y) in rails, 1, range(40), range(18))


HEART = """
..####....####..
.######..######.
################
################
################
################
################
.##############.
.##############.
..############..
...##########...
....########....
.....######.....
......####......
.......##.......
................
""".split()


def heart_codes(full):
    def on(x, y):
        if not (0 <= x < 16 and 0 <= y < 16) or HEART[y][x] != "#":
            return False
        if full:
            return not (3 <= x <= 4 and 2 <= y <= 4)        # a shine
        return any(not (0 <= x + a < 16 and 0 <= y + b < 16) or HEART[y + b][x + a] != "#"
                   for a, b in ((-1, 0), (1, 0), (0, -1), (0, 1)))
    return [chars.code([sum(on(c * 8 + i, r * 8 + y) << (7 - i) for i in range(8))
                        for y in range(8)])
            for r in range(2) for c in range(2)]


def build_map(units):
    """Returns the first character code of the tube: the title screen goes without it."""
    cloud(124, 4)
    cloud(236, 84)
    draw_shape(hills_cut, 5, range(40), range(19, 25))
    first = chars.free[0]
    chars.codes = {bytes(8): 32}        # no sharing with the landscape
    tube(units)
    mouth()
    for col in range(17, 23):
        put(col, 18, [0, 0, 0x7E, 0x7E, 0x7E, 0, 0, 0], 2)
    return first


# ---------------------------------------------------------------- output

def rows(data, per_line=16):
    return "".join("    .byte " + ",".join("$%02x" % v for v in data[i:i + per_line]) + "\n"
                   for i in range(0, len(data), per_line))


def write(name, text):
    with open(os.path.join(BUILD, name), "w", newline="\n") as f:
        f.write("; written by tools/gen_art.py\n" + text)


def main():
    os.makedirs(BUILD, exist_ok=True)
    write("sprites.inc", "".join(rows(sprite_bytes(f)) for f in FRAMES))
    full, empty = heart_codes(True), heart_codes(False)
    units, last, gap = make_path()
    first = build_map(units)
    seen = next(i for i, p in enumerate(units) if round(p[0]) > 31)     # out of the pipe
    hidden = next(i for i in range(last % PITCH, last, PITCH) if i + PITCH >= seen)
    constants = {"PITCH": PITCH, "LAST": last, "VISIBLE": seen, "HIDDEN": hidden,
                 "SHOT_S": len(units) - 1, "MAXBALLS": (last + PITCH - seen) // PITCH + 1,
                 "TUBE_FIRST": first}
    write("path.inc", "path_x:\n" + rows([round(p[0]) for p in units]) +
          "path_y:\n" + rows([round(p[1]) for p in units]))
    write("const.inc", "".join("%s = %d\n" % c for c in constants.items()))
    print("tube: %d units, %d balls at most, four balls take %.1f lines or more"
          % (last, constants["MAXBALLS"], gap))
    write("chars.inc", "".join(rows(chars.data.get(c, bytes(8)), 8) for c in range(64, 256)))
    write("map.inc", "map_screen:\n" + rows(screen, 40) + "map_colour:\n" + rows(colour, 40))
    hz = [440.0 * 2 ** ((n - 57) / 12.0) for n in range(96)]
    sid = [min(65535, round(f * 16777216 / 985248)) for f in hz]
    write("notes.inc", "note_lo:\n" + rows([v & 255 for v in sid]) +
          "note_hi:\n" + rows([v >> 8 for v in sid]) +
          "heart_full:\n" + rows(full) + "heart_empty:\n" + rows(empty))
    print("characters used: %d of 192" % len(chars.data))


if __name__ == "__main__":
    main()
