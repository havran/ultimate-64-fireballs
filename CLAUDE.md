# ultimate-64-fireballs: a colour matching game for a small child

## What this is
A very simple C64 game in **6502 assembly**: a stream of coloured balls runs through three rows joined by
pipes, the child slides the row of colours at the bottom (joystick left/right) and fires the middle one at
the stream (fire). Balls of the same colour pop. The target is a **stock 1 MHz PAL or NTSC C64**: no turbo, no REU, one SID.

## Working rules
- Reply in the user's language (Slovak or English). Code, comments, commit messages and docs in
  **English**. Be concise; say plainly what is verified and what is assumed.
- Label every number: **measured (ue2emu / VICE / real Ultimate)** or **estimate**. Do not claim
  something ran or looked right unless it was checked.
- **The player is a small child**: big friendly shapes, no reading needed to play, mistakes are
  forgiven, one button. When in doubt, choose the simpler rule.
- **Originality**: our own graphics, sound and melodies. Copy nothing from other games.
- Commit, push or release only when the user asks.
- Secrets: the Ultimate's network password is `ULTIMATE_PASSWORD` in the environment or in
  `E:\Retro Gaming\_commodore64_\_ultimate_64_development_\.env`. Never print or commit it.
- X64 IDE is not used in this project.

## Build
`pwsh -File build.ps1` runs `tools/gen_art.py` (writes `build/*.inc`) and assembles `main.asm`
with 64tass (`tools/64tass`) to `build/fireballs.prg` and `build/fireballs.lbl`.

## PAL / NTSC (required)
- Every feature must work on PAL and NTSC. Test both before calling a change done.
- Game logic runs 50 ticks a second on both (NTSC skips every 6th frame): count speeds and timers
  in logic ticks, never in frames.
- Raster IRQ lines below 262.

## Test machines (in this order)
1. **ue2emu**: an emulator of the Ultimate 64-II running the real firmware. Daily test; it gives
   pictures and takes joystick input. Show the user the pictures.
2. **VICE** (`_emulators_\GTK3VICE-3.10-win64\bin\x64sc.exe`): second opinion on VIC-II timing.
   Never run it without `-limitcycles`.
3. **Real Ultimate 64-II** (firmware 3.15a): the user watches and reports. It is the user's
   machine: do not run, stop or change anything on it without the user's request.

## ue2emu
- Folder `EMU` = `E:\Retro Gaming\_commodore64_\_emulators_\ue2emu-0.8.0-windows-x86_64`.
  Its `AI_OVLADANIE.md` (Slovak) describes REST and the control port.
- Rules: a ue2emu already running belongs to the user (REST on 8080): do not close it. Never share
  its `flash.bin`: copy it for your own instance and delete the copy afterwards. Keep every port on
  `127.0.0.1`. Stop only your own instance. Do not run `ue2emu install`.
- Own headless instance, run from `EMU` in the background:
  ```
  ue2emu.exe run --firmware firmware/update.ue2 --flash <scratch>/flash_claude.bin
    --roms firmware/roms --net user --hostfwd tcp:127.0.0.1:8091:80
    --control 127.0.0.1:6411 --headless
  ```
- REST: `POST /v1/runners:run_prg` with the PRG as `application/octet-stream`;
  `GET /v1/machine:readmem?address=0400&length=16` (address hex, length decimal).
- Control port (one TCP line per command, the answer ends in `ok` or `error ...`): `wait <ms>`,
  `c64screen`, `png <path>`, `joy 2 up+fire 500`, `joy-hold 2 right`, `joy-release 2`, `quit`.

- It runs this game at real speed (measured: `wait 5000` took 5.00 s).
- `python tools/playtest.py <folder> [--mode easy|medium|hard] [--ntsc] [--measure]` plays a whole game (about one
  minute), checks the rules and saves pictures. For PAL / NTSC and the three modes at once start six
  instances (own flash copy and ports each) and run six tests in parallel.

## The rows
- A ball in a row is one hires sprite (outline, pupils, mouth) over 3 x 3 multicolour characters (the
  fill). So 8 balls fit on a raster line. This was the user's idea; `experiments/` has the tests.
- Each row is moved by `$d016` in its own raster split, so a row must be horizontal and nothing else may
  stand on its raster lines. The bends are hidden in pipes.
- `tools/gen_art.py` makes the 12 pictures of a row (`row_tables`) and the way of the balls (`make_path`).
  190 of 192 characters are used.
- A tick first draws the rows ("commit"), before the beam comes to them. Only one row is drawn in full in
  a tick: `BEND` in `gen_art.py` sees to that.

## Branches
- `main`: three rows. `curved-tube`: the first version, a slanting tube of balls made of two sprites.

## Code
See the comments at the top of `main.asm` (memory map) and `src/irq.asm` (what happens at which line).
Measured in ue2emu at 1 MHz, from line 250: worst play tick PAL 224 of 312 lines, NTSC 226 of 263; rows
drawn after 64 lines at most, of 123 (PAL) and 74 (NTSC) that there are. There is little room left on NTSC.
