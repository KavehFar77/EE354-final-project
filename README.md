# EE354 Final Project: FPGA Side-Scrolling Platformer

A side-scrolling platformer written in Verilog for the **Nexys A7-100T** (Artix-7 `xc7a100tcsg324-1`), drawn on a VGA monitor at 640×480. The player runs through a 4096-pixel-wide level, collects gems, hits blocks, stomps enemies and reaches the flag at the end.

Built on top of the EE354 VGA demo skeleton.

---

## Controls

| Input | Action |
|---|---|
| **BtnL / BtnR** | Walk left / right |
| **BtnD** (hold) | Sprint |
| **BtnU** | Jump (hold for a higher jump, tap for a short hop). Also starts / restarts the game |
| **BtnC** | Back to the title screen |
| **SSDs** | Gems collected |
| **LEDs 0–2** | Lives left (starts at 3) |

## Gameplay

- **Gems:** touch floating gems, or bump gem blocks from below.
- **Enemies:** stay still until they scroll onto the screen, then walk, turn around at walls, and fall off ledges and into pits. Land on top to stomp them (you bounce). Touching one from the side costs a life.
- **Pits:** falling in costs a life. You respawn at the start, and gem blocks reset.
- **Flag:** reach it to win.
- **Screens:** title → play → game over / win, with text overlays.

---

## File overview

### Design sources (add all of these to Vivado)

| File | What it does |
|---|---|
| `vga_top.v` | **Top module.** Connects the board pins (clock, buttons, VGA, SSDs, LEDs) to every other module and places the enemies in the level. |
| `display_controller.v` | **Screen timer** (from the course demo). Generates `hSync`/`vSync` and counts which pixel is being drawn (`hCount` 0–799, `vCount` 0–524). The visible area is hCount 144–783, vCount 35–515. |
| `player.v` | **Player physics.** Walking, sprinting, gravity, variable-height jumping, tile collision (floors, walls, ceilings), bumping blocks and collecting gems. Runs once per frame (~60 Hz) as a short multi-clock sequence. |
| `enemy.v` | **One enemy.** Wakes up when it scrolls into view, walks 1 px/frame, turns at walls, falls with gravity, and shows a squished frame when stomped. `vga_top.v` creates several of these. |
| `game_fsm.v` | **Game state machine.** TITLE / PLAY / DEAD / GAME OVER / WIN, lives, respawning, and the player-vs-enemy rules (stomp vs. hurt). |
| `camera.v` | **Side-scrolling camera.** Keeps the player near the left third of the screen and stops at both ends of the level. |
| `vga_bitchange.v` | **Drawing.** For every pixel it picks the color from the layers, front to back: text → player → enemies → level tiles → clouds → sky. Also holds the **color palette** (`pal` function). |
| `level_map.v` | **Level layout.** A 128 × 15 grid of 32×32-pixel tiles: ground, bricks, gem blocks, stone, gems, flag. Given a tile column/row it returns what's there. |
| `sprite_rom.v` | **All the 16×16 pixel art.** Player frames, enemy frames and level tiles, stored as a lookup table (see below). |
| `cloud_rom.v` | Cloud image for the parallax background. |
| `text_rom.v` | 5×7 font and the on-screen messages. |
| `counter.v` | Shows the gem count on the 7-segment displays (from the course demo). |

### Constraints

| File | What it does |
|---|---|
| `vga_demo.xdc` | Pin map. Ties each port in `vga_top.v` to a physical FPGA pin (100 MHz clock, buttons, VGA, SSDs, LEDs). |

---

## How the graphics work

### Coordinates
The level is **4096 px wide** ("world x"). The camera decides which 640 px are on screen:

```
world_x = cam_x + screen_x
```

For each pixel, `vga_bitchange.v` looks up the tile at `world_x`, then the sprite pixel inside that tile.

### Sprites
Every sprite is **16×16** and drawn at **2× scale** (32×32 on screen), so the pixel inside a sprite is `coordinate[4:1]`.

`sprite_rom.v` is one big `case` statement. Each line is one pixel:

```verilog
12'h0a5: pix = 4'd8;
//  │││        └── palette color number
//  ││└── column (sx, 0–F)
//  │└─── row    (sy, 0–F)
//  └──── sprite id (0–F)
```

Any pixel not listed falls to `default: pix = 0`, which is **transparent**, so whatever is behind it shows through.

| id | Sprite | id | Sprite |
|---|---|---|---|
| 0 | player idle | 8 | brick |
| 1 | player walk 1 | 9 | gem block |
| 2 | player walk 2 | 10 | used block |
| 3 | player jump | 11 | stone |
| 4 | enemy | 12 | gem |
| 5 | enemy squished | 13 | pole |
| 6 | grass | 14 | flag |
| 7 | dirt | | |

The player sprite is chosen every frame: in the air → 3, walking → alternates 1 and 2, standing → 0. It's mirrored when facing left.

### Palette
Sprites store **color numbers**, not colors. The `pal` function in `vga_bitchange.v` turns each number into a 12-bit color (4 bits each of R, G, B):

```verilog
4'd3: pal = 12'h531;   // number 3 → dark brown
```

The palette is **5 bits wide (32 slots)**. Slots 1–15 are the original game colors used by the level, and slots 16–31 were added for extra sprite colors. Number 0 is always transparent.

---

## Making the sprites: sprite ROM editor

The sprites were drawn in a browser-based **Sprite ROM Editor** made for this project. You paint a 16×16 frame, and it outputs Verilog in the same `12'h{frame,row,col}` address format `sprite_rom.v` uses. Index 0 is transparent and skipped. Work saves automatically in the browser.


<img width="2520" height="1790" alt="image" src="https://github.com/user-attachments/assets/3adcd97f-b294-4653-ab9b-0ee217cda94e" />


**Editor features**
- **Frame selector** (`Frame 0 (0x0)`, `Frame 1 (0x1)` …): the frame number becomes the first hex digit of each address, which is the sprite id.
- **16×16 grid** with column labels `0`–`f`, matching the `sx` digit in the address.
- **Tools:** Pen, Fill and Pick (eyedropper).
- **Frame edits:** Copy frame / Paste frame (start the next animation frame from the last one), Flip ↔ (mirror horizontally), Clear, Undo.
- **Palette panel:** numbered swatches with their 12-bit values (e.g. `3 · red 12'hD22`). Click a swatch to select it, or edit its color.
- **Preview:** shows the frame at full and actual size.
- **Verilog output:**
  - **Copy ROM (all frames):** every painted pixel as `12'hXYZ: pix = 4'dN;` lines, grouped by frame.
  - **Copy palette module:** the editor's palette as Verilog.
- **Import:** paste existing `12'h…: pix = 4'd…;` lines to load them back into the matching frames for editing.


<img width="2572" height="1586" alt="image" src="https://github.com/user-attachments/assets/b5314786-b8e5-4691-8ce3-22ac0e0156b5" />


**Workflow**
1. Choose the **frame** (= sprite id) to draw.
2. Paint it on the grid. Slot 0 is transparent.
3. Use **Copy frame → Paste frame** + edits to build the next animation frame.
4. Click **Copy ROM (all frames)**.
5. Paste the `12'h…` lines into `sprite_rom.v`, inside the `case` and before the single `default:` line. Use only the pixel lines, since the editor's own `module`/`case (addr)` wrapper doesn't match the game's `{id, sy, sx}` ports.
6. Match the colors: the ROM only stores numbers, so each number's color in `vga_bitchange.v`'s `pal` function must match the editor's palette.
7. To tweak existing sprites, paste their lines into **Import**, edit, and export again.

**Gotchas we hit**
- **One `default:` per `case`.** Pasting several frames, each with its own `default`, gives `[Synth 8-1875] default case should appear only once`.
- **The id digit decides the frame, not the comment.** Frames placed at the wrong id show up in the wrong pose (for example, the jump frame while walking).
- **The editor palette and the game palette must match.** The ROM only stores numbers, and the colors come from `pal`.
- **Only one file may define `module sprite_rom`.** A leftover copy in the Vivado project causes duplicate-module errors.

---

## Building

1. Create a Vivado RTL project with part **`xc7a100tcsg324-1`**.
2. Add every `.v` file above as a **design source** and `vga_demo.xdc` as a **constraint**.
3. Set **`vga_top`** as top.
4. **Generate Bitstream**, then **Open Hardware Manager → Auto Connect → Program Device**.

Tip: set Synthesis and Implementation strategies to **Flow_RuntimeOptimized** to cut build time. The sprite and level ROMs are large `case` statements.

---

## Team

<!-- TODO: add names -->
