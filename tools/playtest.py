"""Play the game in a running ue2emu (or VICE) and check the rules.

    python tools/playtest.py <folder for pictures> [--mode easy|medium|hard] [--ntsc] [--measure] [--rest 8091] [--port 6411]
    python tools/playtest.py <folder for pictures> --vice 6520 [--mode ...] [--ntsc] [--measure]

Needs build/fireballs.prg and .lbl, and an instance started as CLAUDE.md says. Sends the PRG,
presses the joystick like a player would, reads the game's variables over REST. --measure takes
build/measure.prg (assembled with -D MEASURE=1) and reports the worst tick. --ntsc switches the
emulated machine to NTSC first (not saved). Several runs can go at once, each with its own instance.

--vice plays in a VICE with an MCP server (github.com/barryw/vice-mcp) on that port instead, started as
x64sc -default -mcpserver -mcpserverport 6520 -autostartprgmode 1 [-ntsc]. It runs frame by frame, as fast as it can.
"""
import argparse
import json
import os
import re
import socket
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


MODES = ("easy", "medium", "hard")


class Game:
    def __init__(self, args):
        name = "measure" if args.measure else "fireballs"
        self.pictures = args.pictures
        self.labels = {}
        with open(os.path.join(ROOT, "build", name + ".lbl")) as f:
            for line in f:
                m = re.match(r"(\w+)\s*=\s*(\$?)([0-9a-f]+)\s*$", line)
                if m:
                    self.labels[m.group(1)] = int(m.group(3), 16 if m.group(2) else 10)
        self.start(args, os.path.join(ROOT, "build", name + ".prg"))

    def start(self, args, path):
        self.rest = "http://127.0.0.1:%d/v1/" % args.rest
        if args.ntsc:
            urllib.request.urlopen(urllib.request.Request(
                self.rest + "configs/U64%20Specific%20Settings/System%20Mode?value=NTSC",
                method="PUT"), timeout=30).read()
        with open(path, "rb") as f:
            prg = f.read()
        req = urllib.request.Request(self.rest + "runners:run_prg", data=prg, method="POST",
                                     headers={"Content-Type": "application/octet-stream"})
        urllib.request.urlopen(req, timeout=30).read()
        self.sock = socket.create_connection(("127.0.0.1", args.port), timeout=120)
        self.stream = self.sock.makefile("rw", newline="\n")

    def cmd(self, line):
        self.stream.write(line + "\n")
        self.stream.flush()
        while True:
            answer = self.stream.readline().rstrip("\n")
            if answer == "ok":
                return
            if answer.startswith("error") or not answer:
                raise RuntimeError("%s: %s" % (line, answer))

    def wait(self, ms):
        self.cmd("wait %d" % ms)

    def joy(self, what, ms=60):
        self.cmd("joy 2 %s %d" % (what, ms))
        self.wait(40)

    def png(self, name):
        self.cmd("png " + os.path.join(self.pictures, name + ".png").replace("\\", "/"))

    def ask(self, method, what):
        """One REST request. Now and then ue2emu never answers one: say so and send it again."""
        for left in (3, 2, 1, 0):
            try:
                return urllib.request.urlopen(urllib.request.Request(self.rest + what, method=method), timeout=5).read()
            except TimeoutError:
                if not left:
                    raise
                print("note: no answer to %s, sent again" % what)

    def read(self, name, count=1):
        data = self.ask("GET", "machine:readmem?address=%04x&length=%d" % (self.labels[name], count))
        return data[0] if count == 1 else list(data)

    def write(self, name, value):
        self.ask("PUT", "machine:writemem?address=%04x&data=%02x" % (self.labels[name], value))

    def score(self):
        a, b, c = self.read("score", 3)
        return a * 100 + b * 10 + c

    def choose(self, colour):
        for _ in range(4):
            if self.read("sel") == colour:
                return
            self.joy("left")
        raise AssertionError("the colour does not change")

    def target(self):
        return self.read("ring", 32)[self.read("front")]

    def settle(self):
        """Wait until no ball flies and nothing pops."""
        for _ in range(60):
            if self.read("shot") == 0 and self.read("pop_n") == 0:
                return
            self.wait(40)
        raise AssertionError("the shot never ends")


class ViceGame(Game):
    """The same game in VICE. The machine stands still between two commands."""

    def start(self, args, path):
        self.url = "http://127.0.0.1:%d/mcp" % args.vice
        self.rate = 59.826 if args.ntsc else 50.125     # frames a second
        self.call("execution.pause")
        self.call("autostart", path=path)
        self.wait(4000)                                 # the reset and the start

    def call(self, tool, **arguments):
        body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "vice." + tool, "params": arguments})
        answer = json.load(urllib.request.urlopen(urllib.request.Request(
            self.url, data=body.encode(), headers={"Content-Type": "application/json"}), timeout=60))
        if "error" in answer:
            raise RuntimeError("%s: %s" % (tool, answer["error"]))
        return answer["result"]

    def wait(self, ms):
        frames = max(1, round(ms * self.rate / 1000))
        while frames:
            n = min(frames, 100)
            self.call("frame.advance", frames=n)
            frames -= n

    def cmd(self, line):
        """The few commands of the ue2emu control port that the test uses."""
        what, *rest = line.split(" ", 1)
        if what == "joy":
            port, way, ms = rest[0].split()
            self.call("joystick.set", port=int(port), fire=way == "fire",
                      direction="center" if way == "fire" else way)
            self.wait(int(ms))
            self.call("joystick.set", port=int(port), fire=False, direction="center")
        elif what == "png":
            self.call("display.screenshot", path=os.path.abspath(rest[0]))
        elif what == "restore":
            self.call("keyboard.restore", pressed=True)
            self.wait(int(rest[0]))
            self.call("keyboard.restore", pressed=False)
        elif line in ("hold runstop", "release runstop"):
            self.call("keyboard.matrix", key="STOP", pressed=what == "hold")
        else:
            raise ValueError(line)

    def read(self, name, count=1):
        data = bytes.fromhex(self.call("memory.read", address="$%04x" % self.labels[name], size=count,
                                       encoding="hex")["data_hex"])
        return data[0] if count == 1 else list(data)

    def write(self, name, value):
        self.call("memory.write", address="$%04x" % self.labels[name], data=[value])


def check(what, ok, detail=""):
    print("%-52s %s %s" % (what, "ok" if ok else "FAILED", detail))
    if not ok:
        check.failed = True


check.failed = False


def main():
    p = argparse.ArgumentParser()
    p.add_argument("pictures")
    p.add_argument("--mode", choices=MODES, default="easy")
    p.add_argument("--ntsc", action="store_true")
    p.add_argument("--measure", action="store_true")
    p.add_argument("--rest", type=int, default=8091)
    p.add_argument("--port", type=int, default=6411)
    p.add_argument("--vice", type=int, metavar="PORT")
    args = p.parse_args()
    os.makedirs(args.pictures, exist_ok=True)       # ue2emu makes the folder itself, VICE does not
    g = ViceGame(args) if args.vice else Game(args)
    tag = ("ntsc_" if args.ntsc else "pal_") + args.mode
    g.wait(6000)
    check("the game sees " + ("NTSC" if args.ntsc else "PAL"), g.read("ntsc") == args.ntsc)
    check("title screen", g.read("state") == 0)
    mode = MODES.index(args.mode)
    for _ in range(mode):
        g.joy("right")
    check(args.mode + " chosen", g.read("mode") == mode)
    g.png(tag + "_1_title")
    g.joy("fire")
    check("fire starts the game", g.read("state") == 1)

    # RUN/STOP + RESTORE, with a ball in the air
    g.wait(1500)
    g.joy("fire")
    g.cmd("restore 60")
    g.wait(100)
    check("RESTORE alone does nothing", g.read("state") == 1)
    g.cmd("hold runstop")
    g.wait(100)
    check("RUN/STOP alone does nothing", g.read("state") == 1)
    g.cmd("restore 60")
    g.cmd("release runstop")
    g.wait(600)
    check("both go back to the title", g.read("state") == 0 and g.read("mode") == mode)
    g.png(tag + "_1_restore")
    g.joy("fire")
    check("a new game starts", g.read("state") == 1 and g.read("hearts") == 3 and g.score() == 0)
    g.wait(2500)
    g.png(tag + "_2_start")

    # the row of colours goes the way of the stick, the middle one is chosen
    before = g.read("sel")
    g.cmd("joy 2 right 40")
    g.png(tag + "_2_slide")
    g.wait(300)
    check("right brings the colour on the left", g.read("sel") == (before - 1) % 3
          and g.read("slide") == 0)
    g.joy("left")
    g.wait(300)
    check("left brings it back", g.read("sel") == before)

    # the right colour pops
    for n in range(6):
        before = g.score()
        g.choose(g.target())
        g.joy("fire")
        if n == 0:
            g.wait(40)
            g.png(tag + "_3_shot")
        for _ in range(30):
            if g.read("pop_n"):
                break
            g.wait(20)
        if n < 2:
            g.wait(100)
            g.png(tag + "_4_pop%d" % n)
        g.settle()
        got = g.score() - before
        check("right colour, shot %d" % (n + 1), got >= 1, "+%d" % got)
        g.wait(500)

    # speed: EASY never faster, MEDIUM every 10 balls, HARD every 25
    first = (12, 0, 4)[mode]
    every, by = ((10, 0), (10, 1), (25, 2))[mode]
    want = first + g.score() // every * by
    check("speed after %d balls" % g.score(), g.read("level") == want, "level %d" % g.read("level"))
    g.write("popped", every - 1)
    before = g.read("level")
    g.choose(g.target())
    g.joy("fire")
    g.wait(900)
    g.settle()
    check("one ball before the limit, then past it", g.read("level") == before + by,
          "level %d -> %d" % (before, g.read("level")))
    g.wait(500)

    # a wrong colour
    before, front, fs = g.score(), g.read("front"), g.read("fn")
    wrong = (g.target() + 1) % 3
    g.choose(wrong)
    g.joy("fire")
    for _ in range(30):
        if g.read("shot") in (0, 2):
            break
        g.wait(20)
    g.wait(100)
    g.png(tag + "_5_wrong")
    g.settle()
    check("wrong colour gives no points", g.score() == before)
    if args.mode == "hard":
        check("wrong colour stays in the stream", g.read("front") == (front - 1) & 31
              and g.target() == wrong, "place %d -> %d" % (fs, g.read("fn")))
    else:
        check("wrong colour leaves the stream alone", g.read("front") == front)

    # without a shot the stream reaches the line: three hearts, then the end
    g.write("level", 11)                # the fastest, to save time
    hearts = [g.read("hearts")]
    for _ in range(400):
        g.wait(150)
        if g.read("hearts") != hearts[-1]:
            hearts.append(g.read("hearts"))
            if len(hearts) == 2:
                g.png(tag + "_6_heart")
        if g.read("state") == 2:
            break
        if g.read("fn") == g.labels["LAST"] and g.read("glide") == 0 and len(hearts) == 1:
            g.png(tag + "_6_line")
    check("three hearts, then the end", hearts == [3, 2, 1, 0] and g.read("state") == 2, str(hearts))
    g.wait(1500)
    g.png(tag + "_7_end")
    best = g.read("best", 3)
    check("the best score is kept", best == g.read("score", 3), str(best))
    g.joy("fire")
    check("fire goes back to the title", g.read("state") == 0)
    g.wait(500)
    g.png(tag + "_8_title")
    if args.measure:
        lines, worst = 263 if args.ntsc else 312, 2 * g.read("m_worst")
        check("every play tick fits its frame", g.read("m_late") == 0,
              "worst %d of %d lines" % (worst, lines))
        for what, name, line in (("the first row is", "m_row1", 59), ("the rows are", "m_draw", 107)):
            drawn, limit = 2 * g.read(name), lines - 250 + line
            check(what + " drawn before the beam comes", drawn < limit, "%d of %d lines" % (drawn, limit))
    return 1 if check.failed else 0


if __name__ == "__main__":
    sys.exit(main())
