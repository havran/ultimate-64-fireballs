# ultimate-64-fireballs

A very simple colour matching game for a small child, for a stock **Commodore 64** (PAL or NTSC)
and the C64 Ultimate. Written in 6502 assembly.

**[Download the game](https://github.com/havran/ultimate-64-fireballs/releases/latest)** (one PRG file)

![The game](docs/stream.png)

Balls run through three rows joined by pipes with a glass window in each bend, up to
22 of them in view. Joystick in port 2:

- **left / right**: slide the row of colours; the big ball in the middle is the chosen one
- **fire**: send it up. If it has the colour of the first ball, that ball and all its neighbours
  of the same colour pop. One point a ball.

**RUN/STOP + RESTORE** goes back to the title screen at any time; the best score stays.

The stream never ends. When it reaches the line it costs one of three hearts. On the title screen
left / right picks the mode:

| Mode | Start, one step | Faster | A wrong ball |
| --- | --- | --- | --- |
| **EASY** | 4.5 s | never | rolls back |
| **MEDIUM** | 2.2 s | a little, every 10 balls | rolls back |
| **HARD** | 1.4 s | more, every 25 balls | stays in the stream |

The fastest step takes 0.64 s.

## Build

`python build.py` writes `build/fireballs.prg`. It needs Python 3; 64tass is in `tools/` for Windows, on Linux install it
(Debian: `apt install 64tass`).
Start it with `RUN`, or send it to the Ultimate.

| File | What |
| --- | --- |
| `main.asm` | memory map, variables, start, main loop |
| `src/play.asm` | the rules, the stream, the shot; the modes and speeds in `waits` and below it |
| `src/irq.asm` | raster interrupts: sprites and scroll of the rows, 50 Hz tick; drawing the rows |
| `src/title.asm`, `src/gfx.asm`, `src/sound.asm` | title and end, screen, sounds |
| `tools/gen_art.py` | draws the balls, the pipes and the landscape |
| `tools/playtest.py` | plays the game in ue2emu or VICE and checks the rules |
| `experiments/` | small programs that tried ways to show more balls side by side |

The branch `curved-tube` keeps the first version: a slanting tube with 11 balls.

## Licence

MIT, see [LICENSE](LICENSE). The assembler in `tools/64tass` is a separate program under its own licences (GPL and
others, in that folder).
