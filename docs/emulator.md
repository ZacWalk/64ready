# The emulator page

One page at `/` holds one C64 and four modes. Changing mode never reloads the
page or restarts the C64: a game keeps running while you read a BASIC lesson.

| Mode | Address | For |
|------|---------|-----|
| **BASIC** | `/` or `/#basic` | Step-by-step lessons and samples in BASIC V2. |
| **ASSEMBLY** | `/#asm` | Assemble 6502 code, run it as `SYS` would, or step through it. |
| **GAMES** | `/#games` | Five complete games. Play one, then change its source and run your version. |
| **LOAD** | `/#load` | Your own disks, tapes, programs and cartridges. |

`#basic=helloWorld` or `#games=rat72` opens a program. A game opened this way
starts muted, because browsers only play sound after a click. Share links from
an editor's **File** menu keep the mode (`#asm&z=...`). `/asm` and
`/games` are the same page, opened in those modes.

A mode's own Run decides when the C64 starts fresh. Numbered BASIC listings
and games run on a freshly reset C64. ASSEMBLY and BASIC runs also reset first
when a game, a loaded program or a cartridge has taken the machine over.
Typing on the screen, or BASIC's direct mode, keeps the machine as it is.

## The machine

- **Toolbar**: Pause, Turbo, CRT look, Snapshot, Cinema and Full screen.
  - **Cinema** makes the screen as big as the window, on a dark surround, with
    the modes below it. It is remembered.
  - **Full screen** shows a visible **Close** button so you never have to guess
    at holding Esc. On widescreen displays, the controls and monitor sit in the
    margin beside the 4:3 picture rather than covering it, and **Hide monitor**
    / **Show monitor** collapses the side panel to centre the C64 screen with
    just **Show monitor** and **Close** visible. On narrower screens, controls
    appear when the pointer moves. Where the browser allows it, a short Esc is
    RUN/STOP and holding Esc leaves full screen.
- **Monitor** (under the screen, and beside it in widescreen full screen):
  - **Off**: hides the monitor so the focus stays on the screen.
  - **BASIC**: live "Inside the program" view — current line, hot-line time
    profile, variables and arrays, and BASIC memory layout.
  - **6510 & Memory**: registers, flags, next disassembled instruction,
    cycles and a live 64-byte memory dump.
  - **Screen**: point at the screen to see the character under the pointer,
    its screen/colour RAM addresses, the POKEs that change it and its sprite
    coordinates (needs a pointer that can hover).
  - Each mode starts with the monitor that fits its task (BASIC opens
    **BASIC**, ASSEMBLY opens **6510 & Memory**, GAMES and LOAD start
    **Off**) and remembers any change you make for that mode. Step always
    opens **6510 & Memory**; narrow screens start with every mode **Off**.

## Keys and joysticks

- **Keys: C64 | Editor** shows where your typing goes. Click the screen to type
  on the C64; Esc in an editor hands the keyboard back to the C64.
- On the C64, Esc is RUN/STOP, Home is CLR/HOME, Alt is C= and Page Up is
  RESTORE. Ctrl+V types the clipboard.
- **Joystick: Off | Port 1 | Port 2**. The arrow keys or the number pad move
  (7, 9, 1 and 3 are diagonals) and Space or 0 fires; other keys still type.
  Each mode keeps its own choice for the visit: GAMES and LOAD start on port 2,
  BASIC and ASSEMBLY with none.
- **Key strip**: the keys a PC keyboard lacks.
  - RUN/STOP and RESTORE, and STOP+RESTORE, which presses both together and
    stops most programs.
  - F1, F3, F5 and F7; on a C64, F2-F8 are these with SHIFT.
  - SPACE, RETURN and C=.
- **Gamepads**: the first is the chosen joystick (port 2 when none is
  chosen), a second plays on the other port. The d-pad or left stick moves and
  A or B fires. X is SPACE, Y is RETURN, Start is F1 and Back is RUN/STOP.

## Editing and running

- **BASIC** runs the text in the editor. A numbered program loads on a fresh
  C64; **RUN** on the screen runs it again without a reset. Direct-mode lines
  run in the current machine.
  - As on a C64, lines are sorted, a repeated number replaces the earlier
    line, and a bare number deletes it.
  - In strings, `{CLR}`, `{RED}`, `{RVS ON}`, `{3 DOWN}` and `{147}` become
    PETSCII control codes.
- **Inside the program**, in the Monitor dock's **BASIC** view under the
  screen, reads BASIC's own bookkeeping while a program runs:
  - the line it is on;
  - where the time goes, per line;
  - the variables and arrays;
  - how its memory is divided.
- **ASSEMBLY**:
  - **Run** starts the code as `SYS` would. **Step** runs one instruction at a
    time, and **Pause** then Step continues a running program from where it is.
  - A normal `RTS` ends the program without a reset, and so does a `BRK`.
  - **Stop** returns to BASIC with a cold reset, which also recovers from a
    halted CPU or banked-out ROM.
- Errors are marked in the gutter and the status bar. The assembler checks as
  you type.
- **File** menu:
  - Opens `.bas`, `.asm`, `.txt` and BASIC `.prg` files.
  - Saves the source or a runnable `.prg`.
  - Copies a share link that holds the whole program.
  Edits are kept as a draft in this browser and come back on the next visit.

## LOAD

Drop a file on the LOAD panel, or choose one, to look inside it. Drop it on
the screen to insert it and run it straight away. Files stay in the browser;
nothing is uploaded.

| File | Goes |
|------|------|
| `.d64` | In drive 8 (35, 40 or 42 tracks; a copy cut short is filled out with empty sectors) |
| `.lnx`, zipcode | Unpacked to a disk in drive 8. A zipcode disk is four files, `1!name` to `4!name`: drop all four, or a `.zip` of them |
| `.g64` | Decoded to a disk in drive 8, if it has no copy protection |
| `.d71`, `.d81`, `.t64` | In drive 8, read only |
| `.tap` | In the cassette deck |
| `.prg`, `.p00` | On a blank disk of its own, in drive 8 |
| `.crt` | Into the cartridge port; the C64 restarts with it |
| `.zip` | Its best file goes in; the others go on the shelf |

A damaged file in a `.zip` does not stop the others. NIB, D80 and
other formats the emulator cannot read are named in the message.

- **The directory** is drawn in the C64's own font, with buttons beside each
  file:
  - **Run** types `LOAD"NAME",8,1` and `RUN` on a fresh C64. It is offered
    for programs that load at `$0801`, the start of BASIC, or that load lower
    and put a BASIC line there.
  - **Load** only loads, and says how to start what it loaded.
- **Drive buttons**:
  - **Run first program** types `LOAD"*",8,1` and `RUN`.
  - **LOAD"$"** lists the disk on the C64 itself.
  - **.d64** downloads the disk, including anything saved to it.
  - **Eject** empties the drive.
- **Tape buttons**:
  - **Load and run** rewinds, types `LOAD` and `RUN`, and presses PLAY when the
    C64 asks.
  - **Play**, **Rewind** and the position slider are for a `LOAD` you type
    yourself, a tape with several programs, or a game that loads its next level.
    For the other side of a tape, open it from the shelf: the C64 carries on.
- **Saving**: programs that `SAVE` to a disk stay on it, and the shelf keeps the
  changed disk. A disk made for a program file, or the built-in disk, becomes
  a disk of your own the first time something is saved to it.
- **Shelf**: the last 24 files you opened, kept in this browser. The disk left
  in the drive goes back in on your next visit. The 64READY disk is always
  first.
- **Machine**:
  - PAL (50 frames a second) or NTSC (60); changing it restarts the C64.
  - A 6581 or 8580 SID.
  - Warp speed while a disk or tape loads. Turn it off to hear a loader's music
    as it should be.

### The 64READY disk

`web/static/disks/64ready.d64` holds the site's own programs, so they load the
way C64 owners loaded everything: by name, from a disk.

- **MENU** comes first, so Run first program starts it. It lists the games and
  loads the one you pick; a `LOAD` inside a program runs what it loaded.
- **The games** each sit behind a `10 SYS 2064` line, so `LOAD"ROCKFALL",8,1`
  and `RUN` starts them.
- **The numbered BASIC samples** follow, teaching comments and all.

[gen_demo_disk.py](../tools/gen_demo_disk.py) builds it with the site's own
assembler, tokenizer and disk code. Rebuild it with `.\dd.ps1 gen` after
changing a game or a sample; a test checks that the published disk is current.

### The cassette deck

A `.tap` file records every pulse on a tape, and the deck plays them to the C64
at the right moments. The KERNAL and the game's own fast loader do the reading,
so most turbo tapes work. The motor and the PLAY switch are connected; the
write line is not, so `SAVE` to tape writes nothing.

### The disk drive

Drive 8 is a 1541 emulated at the KERNAL's level. While the KERNAL ROM is
mapped in, the drive takes over the KERNAL's eight serial-bus routines:

- TALK, LISTEN, SECOND and TKSA;
- CIOUT and ACPTR;
- UNTLK and UNLSN.

Everything that goes through the KERNAL works, with the 1541's own messages
(`62,FILE NOT FOUND,00,00`):

- `LOAD`, `SAVE` and `LOAD"$"`;
- `OPEN`, `CLOSE`, `GET#`, `PRINT#` and `INPUT#`;
- the command channel: `I`, `V`, `S:`, `R:`, `N:`, `C:` and `UJ`.

The drive's own 6502 is not emulated. Fastloaders and protection that run code
inside the drive fail, and so do:

- `M-`, `B-` and `U1` commands;
- REL files and `#` buffers;
- drives other than 8.

## Teaching comments

The site's programs teach in their comments, and the editor draws them as
cards beside the code. Full-line comments use the convention: `;` in assembly,
real `REM` lines in BASIC.

| Comment | Means |
|---------|-------|
| `== Title ==` | Starts a concept card |
| `TRY:` | Something to change, then run again |
| `WATCH:` | What to look at while it runs |
| `NOTE:` | A gotcha, a quirk, or the reason behind something |

The comment lines that follow continue the card or callout until an empty
comment, another heading or tag, or a line of code. A rule of `=` signs is not
a heading, so programs use `; ----` for rules.

Inside comments the editor marks addresses, values, mnemonics and keywords.
An address is any `$D020`. In BASIC, a decimal also counts:

- after `POKE`, `PEEK(`, `SYS` or `WAIT`;
- otherwise, from 1024 up, unless it is a year from 1970 to 1999;
- never as a count, factor or line number (after `TO`, `STEP`, `*`, `/`,
  `GOTO`, or the word "line").

The **explain line** under each editor describes whatever is under the
pointer or at the caret:

- a mnemonic with its flags, or a directive or register;
- a BASIC keyword with its syntax, or a variable;
- a control code such as `{CLR}`, or a teaching tag;
- a value or an address.

Address descriptions come from `web/static/js/lab/address-help.json`. It is
built by [gen_address_help.py](../tools/gen_address_help.py) from the memory
map and hand-written notes for beginners.
