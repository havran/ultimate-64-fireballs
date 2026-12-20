"""Draw all graphics of the game and write them as 64tass includes into build/.

    python tools/gen_art.py

sprites.inc  the ball frames: pairs of hires outline and multicolour fill, then single ones
chars.inc    the characters; the letters and digits in use are copied from the character ROM at start
map.inc      two screens, the game and the title: 1000 screen codes, 1000 colours each
rows.inc     the characters of a row of balls for each of its 12 places (the fill of the balls)
notes.inc    SID frequencies of 96 notes (PAL clock)
path.inc     the way of the balls; const.inc the constants of the rows
"""
import math
import os
import re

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


def ball(eyes="open", mouth="smile", look=0):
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
                for x in (left + look, left + look + 1):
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
    """Four steps: star, ring, drops, sparks. Only the fill: in a row a ball has one sprite."""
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
            # white sparks between the spikes
            if step in (1, 2) and spike < 0.06 and 0.55 + 0.15 * step < r < 0.75 + 0.15 * step:
                fill[y][p] = WHITE
    return line, fill


def sprite_bytes(frame):
    """The outline and the fill, 64 bytes each."""
    line, fill = frame
    a, b = [], []
    for y in range(H):
        for c in range(3):
            a.append(sum(line[y][c * 8 + i] << (7 - i) for i in range(8)))
            b.append(sum(fill[y][c * 4 + i] << (6 - 2 * i) for i in range(4)))
    return a + [0], b + [0]


PAIRS = [ball(), ball(eyes="closed"), ball(mouth="open")]
SPRITES = [half for frame in PAIRS for half in sprite_bytes(frame)]     # 0-5
SPRITES.append(sprite_bytes(ball(look=-2))[0])                          # 6: looks aside
SPRITES += [sprite_bytes(burst(n))[1] for n in range(4)]                # 7-10

# A ball that runs down behind the glass of a bend: the VIC cannot start its sprite anywhere (those of
# the rows above and below are too near), so the sprite stands still and its picture moves.
GLASS = 24              # places in the glass: the ball is 24 - 2 * place lines above the middle
GLASS_FRAMES = {}       # (what, place): frame; what = outline, fill, four steps of the burst


def moved(half, down):
    lines = [half[3 * y:3 * y + 3] if 0 <= y < H else [0, 0, 0] for y in range(-down, H - down)]
    return sum(lines, []) + [0]


def glass_frames():
    looks = (SPRITES[0], SPRITES[1], SPRITES[7], SPRITES[8])
    for what, frame in enumerate((0, 1, 7, 8, 9, 10)):
        GLASS_FRAMES[what, GLASS // 2] = frame
    for place in range(GLASS):
        down = 2 * place - GLASS
        if down and abs(down) < H:
            for what, half in enumerate(looks):     # no room for the last two steps
                GLASS_FRAMES[what, place] = len(SPRITES)
                SPRITES.append(moved(half, down))


glass_frames()
assert 0x2800 + 64 * len(SPRITES) <= 0x4000, "the VIC sees only 16 KB"


# ---------------------------------------------------------------- the three rows
# Pixels of the screen. The balls come from the left, run through a row, vanish in a pipe and come
# back in the next row. The last row is shorter: it ends above the middle ball.

PITCH = 12              # places between two balls; a place is 2 pixels
TOPS = (1, 7, 13)       # first character row of each row of balls
LEFT, RIGHT = 32, 200   # the window between the pipes: 7 balls
END = 176               # right end of the last row
PIPE = 24               # width of a pipe; its inner 8 pixels are the white rim
COLS = 28               # columns 0 to 27 are drawn again when a row moves
LANE = 148              # left edge of the last place and of the fired ball
SHOT_Y = 209            # sprite line of the middle ball
BEND = (24, 26)         # places in the two bends: 24 to run down one row, behind glass in the middle.
                        # With the two more the rows reach a new column on different ticks, so only
                        # one is drawn in full in a tick


def make_path():
    """Sprite positions of all places; the places where the rows begin; the last place."""
    ys = [50 + 8 * top for top in TOPS]
    in_x, out_x = LEFT, RIGHT + 24              # hidden behind the left / right pipe
    assert ys[1] - ys[0] == ys[2] - ys[1] == 2 * GLASS
    units = [(in_x + 2 * n, ys[0]) for n in range(96)]
    units += [(out_x, ys[0] + 2 * min(n, GLASS)) for n in range(BEND[0])]
    second = len(units)
    units += [(out_x - 2 * n, ys[1]) for n in range(96)]
    units += [(in_x, ys[1] + 2 * min(n, GLASS)) for n in range(BEND[1])]
    third = len(units)
    units += [(x, ys[2]) for x in range(in_x, LANE + 24, 2)]
    last = len(units)
    units += [(LANE + 24, y) for y in range(ys[2], SHOT_Y + 1, 2)]
    assert last % PITCH == 0 and second % PITCH == 0, "the stream must rest at whole places"
    return units, second, third, last


# ---------------------------------------------------------------- characters

def letters():
    """Codes of the ROM's characters that the game shows: digits and what its texts need."""
    with open(os.path.join(ROOT, "src", "title.asm")) as f:
        text = "".join(re.findall(r'\.text "([^"]*)"', f.read())) + " 0123456789O"     # O: see main.asm
    return sorted({ord(c) - 64 if c.isalpha() else ord(c) for c in text})


class Chars:
    """Character codes: 128-143 are the quadrant blocks, the rest but the letters is given out."""

    def __init__(self):
        self.letters = letters()
        self.free = [c for c in range(256) if not 128 <= c < 144 and c not in self.letters]
        self.data = {}
        self.codes = {bytes(8): 32}         # empty: the ROM's space
        for n in range(16):
            top = (0xF0 if n & 8 else 0) | (0x0F if n & 4 else 0)
            low = (0xF0 if n & 2 else 0) | (0x0F if n & 1 else 0)
            self.data[128 + n] = bytes([top] * 4 + [low] * 4)
            self.codes.setdefault(self.data[128 + n], 128 + n)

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


def cloud(x0, y0, rows=range(25)):
    blobs = ((14, 18, 12), (30, 12, 13), (46, 17, 11), (57, 21, 8))

    def test(x, y):
        if y < 0:
            return False
        x, y = x - x0, y - y0
        return y < 25 and (y > 16 and 8 <= x <= 60) or y < 25 and any((x - bx) ** 2 + (y - by) ** 2 < r * r for bx, by, r in blobs)
    draw_shape(test, 1, range(40), rows)


def hills(x, y):
    """Two round hills that end at the edges of the screen, level ground between them."""
    top = 194                           # see ev_ground in src/irq.asm
    for middle in (46, 270):            # 224 apart: they share their characters
        if abs(x - middle) < 46:
            top -= 22 * (0.5 + 0.5 * math.cos(math.pi * (x - middle) / 46))
    return y >= top


def hills_cut(x, y):
    """Solid ground, a little grass at its edge."""
    return hills(x, y + (x % 8 in (1, 6)) * 2)


# colour values of multicolour characters
PINK_C, WHITE_C, OWN_C = 1, 2, 3        # $d022, $d023, the colour RAM
GREEN, PURPLE = 8 + 5, 8 + 4            # colours of the pipes


# x, first and last line, colour
PIPES = ((8, 8 * TOPS[0] - 6, 8 * TOPS[0] + 29, GREEN), (RIGHT, 8 * TOPS[0] - 6, 8 * TOPS[1] + 29, PURPLE),
         (8, 8 * TOPS[1] - 6, 8 * TOPS[2] + 29, PURPLE), (END, 8 * TOPS[2] - 6, 8 * TOPS[2] + 29, PURPLE))
ARC = 8                 # radius of the corners of the windows
TURN = 12               # of the last corner, above the line
FILLET = 8              # and where a row turns into a bend, on the inner side
ROUND = 18              # radius of their outer corners; more needs too many characters


def pipe_body(x, y):
    """The pipes without their rims: round at the outer corners, with a shine that follows the edge."""
    for x0, y0, y1, _ in PIPES:
        if x0 <= x < x0 + PIPE and y0 <= y <= y1:
            side = (x - x0 if x0 < 100 else x0 + PIPE - 2 - x) + 1      # from the outer side
            end = min(y - y0, y1 - y) + 0.5                             # from the top or bottom
            deep = side
            if side < ROUND and end < ROUND:
                deep = ROUND - math.hypot(ROUND - side, ROUND - end)
            return 0 if deep < 0 else WHITE_C if 4 <= deep < 6 else OWN_C
    return 0


def pipe_pixel(x, y, n):
    """The pipes beside row n: the body, then the rim."""
    right = END if n == 2 else RIGHT
    d = LEFT - 1 - x if x < LEFT else x - right         # from the window outwards
    if not 0 <= d < PIPE:
        return None
    return WHITE_C if d < 8 else pipe_body(x, 8 * TOPS[n] + y)


def cell(grid, x, y):
    return [sum(grid(x + 2 * p, y + n) << (6 - 2 * p) for p in range(4)) for n in range(8)]


def draw_pipes():
    """The lines between the rows of balls; the rows themselves are drawn by the game."""
    glass = ((RIGHT, 8 * TOPS[0] + 24), (8, 8 * TOPS[1] + 24))      # 24 lines between two rows

    def pixel(x, y):
        for x0, y0 in glass:
            # a round window in the pipe, as wide as a ball; its white edge bulges a little
            dx = max(abs(x + 1 - x0 - 12) - (12 - ARC), 0)
            dy = max(abs(y + 0.5 - y0 - 11.5) - (10.5 - ARC), 0)
            if y0 <= y < y0 + 24:
                out = math.hypot(dx, dy) - ARC
                if out <= 2:
                    return 0 if out <= 0 else WHITE_C
                # a small arc where the line below or above a row turns into the bend
                inner = x0 - x - 2 if x0 > 100 else x - x0 - PIPE       # from the edge of the window
                end = min(y - y0, y0 + 23 - y)
                if -ARC <= inner < 2 + FILLET and end < 2 + FILLET and \
                        math.hypot(inner - 1 - FILLET, end - 1.5 - FILLET) > FILLET:
                    return WHITE_C
        dx, dy = x + 1 - (LANE - 4 - TURN), 8 * TOPS[2] + 24 + TURN - y - 0.5
        if dx > 0 and 0 < dy <= TURN and x < LANE - 4:                          # the turn down to the line
            return WHITE_C if TURN - 2 < math.hypot(dx, dy) <= TURN else 0
        for n, top in enumerate(TOPS):
            right = END if n == 2 else RIGHT
            in_rim = LEFT - 8 <= x < LEFT or right <= x < right + 8
            if in_rim and top * 8 - 4 <= y < top * 8 + 28:
                return WHITE_C
            if LEFT <= x < (LANE - 4 if n == 2 else right) and y - top * 8 in (-2, -1, 24, 25) \
                    or n == 2 and LEFT <= x < right and y - top * 8 in (-2, -1):
                return WHITE_C
        if 130 <= y < 144 and x in (LANE - 6, END):                     # into the last row
            return WHITE_C
        for n in range(len(TOPS)):                                      # no body beside the rims
            right = END if n == 2 else RIGHT
            if LEFT - 8 <= x < LEFT or right <= x < right + 8:
                return 0
        return pipe_body(x, y)

    for row in (0, 4, 5, 6, 10, 11, 12, 16, 17):
        for col in range(COLS + 1):
            pattern = cell(pixel, col * 8, row * 8)
            if any(pattern):
                green = col < 4 and row < 6
                put(col, row, pattern, GREEN if green else PURPLE)


def row_tables():
    """What a row of balls looks like at its 12 places: 3 lines of characters, the ball each column
    belongs to (8, 9: the pipes), the characters without a ball. Returns them for each row: their
    pipes differ. The outline of a ball is a sprite (src/irq.asm)."""
    line, fill = ball()
    conv = {0: 0, WHITE: WHITE_C, BODY: OWN_C, PINK: PINK_C}
    tables = []
    for n in range(len(TOPS)):
        right = END if n == 2 else RIGHT
        blocks = []
        for place in range(PITCH):
            shift = 2 * place % 8               # what $d016 adds
            balls, owner = {}, {}
            for j in range(8):
                x0 = LEFT - 24 + 2 * place + 24 * j
                for c in range(3):
                    owner[(x0 - shift) // 8 + c] = j
                # the sprites of the cut balls at both ends are behind the characters: leave holes
                # where they are black
                behind = j == 0 or j == 7
                for y in range(H):
                    for p in range(12):
                        black = behind and line[y][2 * p] and line[y][2 * p + 1]
                        balls[x0 + 2 * p, y + 1] = 0 if black else conv[fill[y][p]]

            def empty(x, y):
                return pipe_pixel(x, 12, n) or 0        # only rims and sky: the same in all lines

            def full(x, y):
                pipe = pipe_pixel(x, y, n)
                if pipe is not None:
                    return pipe
                return balls.get((x, y), 0) if LEFT <= x < right else 0

            xs = [8 * c + shift for c in range(COLS)]
            for r in range(3):
                blocks += [chars.code(cell(full, x, 8 * r)) for x in xs]
            for c, x in enumerate(xs):
                own = any(pipe_pixel(x + p, 12, n) == OWN_C for p in range(0, 8, 2))
                side = 8 if x < LEFT else 9
                blocks.append(side if own else owner.get(c, side))
            blocks += [chars.code(cell(empty, x, 0)) for x in xs]
        tables.append(blocks)
    return tables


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


def build_map(game):
    """The landscape; with the pipes for the game. Returns screen codes and colours."""
    screen[:] = [32] * 1000
    colour[:] = [1] * 1000
    draw_shape(hills_cut, 5, range(40), range(19, 25))
    if game:
        cloud(236, 79, range(10, 13))       # between two rows: what stands beside one moves with it
        cloud(12, 135)
        draw_pipes()
        for col in range(17, 23):
            put(col, 18, [0x7E, 0x7E, 0x7E, 0, 0, 0, 0, 0], 2)
    else:
        cloud(124, 7)
        cloud(236, 87)
    return list(screen), list(colour)


# ---------------------------------------------------------------- output

def rows(data, per_line=16):
    return "".join("    .byte " + ",".join("$%02x" % v for v in data[i:i + per_line]) + "\n"
                   for i in range(0, len(data), per_line))


def write(name, text):
    with open(os.path.join(BUILD, name), "w", newline="\n") as f:
        f.write("; written by tools/gen_art.py\n" + text)


def main():
    os.makedirs(BUILD, exist_ok=True)
    write("sprites.inc", "".join(rows(half) for half in SPRITES))
    full, empty = heart_codes(True), heart_codes(False)
    units, second, third, last = make_path()
    maps = build_map(True) + build_map(False)
    tables = row_tables()
    constants = {"PITCH": PITCH, "LAST": last // PITCH, "SECOND": second, "THIRD": third,
                 "SHOT_S": len(units) - 1, "LEFT": LEFT, "COLS": COLS,
                 "BEND_1": 96, "BEND_2": second + 96, "GLASS": GLASS, "GLASS_R": RIGHT + 24, "GLASS_L": LEFT}
    write("path.inc", "path_x:\n" + rows([p[0] for p in units]) + "path_y:\n" + rows([p[1] for p in units]))
    write("const.inc", "".join("%s = %d\n" % c for c in constants.items()))
    write("rows.inc", "".join("look_%d:\n%s" % (n + 1, rows(t, COLS)) for n, t in enumerate(tables)) +
          "".join("%s:\n%s" % (name, rows([0xA0 + GLASS_FRAMES[what, n] if (what, n) in GLASS_FRAMES else 0
                                           for what in kinds for n in range(GLASS)], GLASS))
                  for name, kinds in (("glass_line", (0,)), ("glass_fill", (1,)), ("glass_burst", (2, 3, 4, 5)))))
    write("chars.inc", "".join(rows(chars.data.get(c, bytes(8)), 8) for c in range(256)))
    write("map.inc", "".join("%s:\n%s" % (n, rows(m, 40)) for n, m in
                             zip(("game_screen", "game_colour", "title_screen", "title_colour"), maps)))
    hz = [440.0 * 2 ** ((n - 57) / 12.0) for n in range(96)]
    sid = [min(65535, round(f * 16777216 / 985248)) for f in hz]
    write("notes.inc", "note_lo:\n" + rows([v & 255 for v in sid]) +
          "note_hi:\n" + rows([v >> 8 for v in sid]) +
          "rom_codes:\n" + rows(chars.letters) + "rom_count = * - rom_codes\n" +
          "heart_full:\n" + rows(full) + "heart_empty:\n" + rows(empty))
    print("characters left: %d" % len(chars.free))


if __name__ == "__main__":
    main()
