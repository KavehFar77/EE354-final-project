# EE354 Final Project: Platformer Game (Nexys A7)

**Demo:** in lab section, Dec 3–5. Write-up due after (details TBA).
**Grading:** holistic, out of 10 (up to 12 with extra credit) based on how impressive and complete it is.

---

## How the VGA demo works

The monitor draws one pixel at a time, left to right and top to bottom, about 60 times a second. For the pixel being drawn right now, the FPGA outputs its color. Change the colors over time and things move.

| File | What it does |
|---|---|
| `vga_top.v` | Top module. Connects the board pins to the other modules. |
| `display_controller.v` | Screen timer. Tracks the current pixel (`hCount` 0–799, `vCount` 0–524) and sends hSync/vSync to the monitor. |
| `vga_bitchange.v` | Picks the color of each pixel. This is the game's drawing code. |
| `counter.v` | Shows a number (score/coins) on the 7-segment displays. |
| `vga_demo.xdc` | Pin map. Ties each port name to a physical pin on the board. |

**Key fact:** the visible 640×480 area is **hCount 144–783, vCount 35–515**. So screen pixel (0,0) is at hCount = 144, vCount = 35. Our code converts to screen coordinates with `x = hCount - 144`, `y = vCount - 35`.

---

## Game plan: which part goes in which file

**Keep as is**
- `display_controller.v`: screen timer
- `counter.v`: coins/score on the SSDs (we'll replace its `/` and `%` logic later, since it's slow to build)

**Change**
- `vga_top.v`: connects new modules, adds buttons
- `vga_demo.xdc`: uncomment the button pins we use
- `vga_bitchange.v`: drawing only (player, enemies, tiles, sky)

**New files**
| File | Job | Status |
|---|---|---|
| `player.v` | Position, gravity, jump, left/right movement | ✅ Done |
| `level_map.v` | Level layout as a grid of 32×32 tiles (ground, bricks, pipes, coins, empty) | Next |
| `collision.v` | Landing on tiles, hitting walls, bumping blocks from below | Next |
| `camera.v` | Scroll offset that follows the player | To do |
| `enemy.v` | Walking enemies; stomp from above, die from the side | To do |
| `game_fsm.v` | TITLE → PLAY → DEAD / WIN, lives, reset | To do |
| `sprite_rom.v` | Images for player, enemies, tiles (from the course's sprite script) | To do |

**Build order:** player → level map + collision → camera/scrolling → enemies → game FSM → sprites.

**Character art:** original hero and enemies (no Nintendo sprites).

---

## Timeline

- **Week 1 (now – Nov 19):** player moving and jumping on a flat floor ✅, then start the level
- **Week 2 (Nov 19 – 26):** tile-map level, collision with platforms, side scrolling (try to finish before Thanksgiving)
- **Week 3 (Nov 26 – Dec 2):** enemies, coins + score on SSDs, sprites, title/game-over screens
- **Extra credit ideas:** walk animations, sound effects (mono audio jack), multiple levels

---

## Current status: player step

**Controls**
- **BtnL / BtnR:** walk left/right (3 px per frame, ~180 px/s)
- **BtnU:** jump. Hold for a full jump (~78 px), tap for a short hop (~43 px)
- **BtnC:** reset player to the start

**What you see:** blue sky, green/brown ground, player as a red 32×32 box with a white eye on the side it faces.

**Tuning:** walk speed, jump strength and fall speed are parameters at the top of `player.v` (`WALK_SPEED`, `JUMP_SPEED`, `MAX_FALL`, `CUT_SPEED`).

**Simulation:** `player_tb.v` tests walking, full jump, short hop, no auto-repeat when holding jump, and the screen edges. All checks passed.

---

## Vivado setup

1. New RTL project, part **`xc7a100tcsg324-1`** (Nexys A7-100T). Check it under Project Summary → Part.
2. Add sources:
   - **Design:** `vga_top.v`, `player.v`, `vga_bitchange.v`, `counter.v`, `display_controller.v`
   - **Constraints:** `vga_demo.xdc`
   - **Simulation only:** `player_tb.v`
3. Right-click `vga_top` → **Set as Top**.
4. Click **Generate Bitstream** (it runs synthesis and implementation automatically).
5. **Open Hardware Manager → Open Target → Auto Connect**, then **Program Device**.

**Faster builds**
- Tools → Settings → Synthesis and Implementation → Strategy: **Flow_RuntimeOptimized**
- Set **Number of jobs** to the max when launching runs
- Keep the project in a short local path (e.g. `C:\xilinx_projects\vga_platformer`), not OneDrive/Desktop
- Test logic in simulation first; bitstreams take minutes

**Troubleshooting**
- *"IO clock placer failed"*: usually the wrong part number. Check it's `xc7a100tcsg324-1`.
- *Hardware Manager says unconnected / nothing under localhost*: board power ON, cable in the **PROG/UART** port, try another micro-USB cable (some are charge-only), unplug/replug, then right-click localhost → Refresh Target.
