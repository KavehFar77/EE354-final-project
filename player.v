`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// player.v  --  EE354 platformer: player position + physics
//
// Coordinates are SCREEN pixels: (0,0) = top-left of the visible 640x480 area.
// px, py = top-left corner of the player box.
//
// Physics runs once per "frame tick" (~60 times per second):
//   - BtnL / BtnR move left/right by WALK_SPEED pixels per tick
//   - Gravity adds +1 to vertical speed every tick (down is +)
//   - BtnU while standing on the ground = jump (vy = JUMP_SPEED, upward)
//   - Releasing BtnU early cuts the jump short (short hop vs. full jump)
//   - For now the "level" is just a flat floor at FLOOR_Y
//////////////////////////////////////////////////////////////////////////////////
module player #(
    parameter TICK_MAX   = 21'd1_666_666, // 100 MHz / 60 Hz  (make small for simulation)
    parameter PW         = 10'd32,        // player width  (pixels)
    parameter PH         = 10'd32,        // player height (pixels)
    parameter FLOOR_Y    = 10'd416,       // top of the ground
    parameter START_X    = 10'd64,
    parameter WALK_SPEED = 10'd3,         // pixels per tick
    parameter JUMP_SPEED = 6'sd12,        // initial upward speed (pixels per tick)
    parameter MAX_FALL   = 6'sd12,        // terminal fall speed
    parameter CUT_SPEED  = 6'sd4          // upward speed left after an early release
)(
    input  clk,            // 100 MHz
    input  reset,          // BtnC
    input  btnL, btnR, btnU,
    output reg [9:0] px,
    output reg [9:0] py,
    output reg facing_left,
    output reg on_ground,
    output frame_tick      // 1-clock pulse every frame (other modules can reuse it)
);

    // ---------------- synchronize the buttons (2 flip-flops each) ----------------
    reg [1:0] sL, sR, sU;
    always @(posedge clk) begin
        sL <= {sL[0], btnL};
        sR <= {sR[0], btnR};
        sU <= {sU[0], btnU};
    end
    wire left  = sL[1];
    wire right = sR[1];
    wire jump  = sU[1];

    // ---------------- ~60 Hz frame tick ----------------
    reg [20:0] tick_cnt;
    assign frame_tick = (tick_cnt == TICK_MAX);
    always @(posedge clk) begin
        if (reset || frame_tick) tick_cnt <= 0;
        else                     tick_cnt <= tick_cnt + 1;
    end

    // ---------------- physics ----------------
    localparam [9:0] GROUND_Y = FLOOR_Y - PH;    // py when standing on the floor
    localparam [9:0] MAX_X    = 10'd640 - PW;    // right edge limit

    reg signed [5:0]  vy;          // vertical speed, + = down
    reg               jump_prev;   // so holding BtnU doesn't auto-repeat jumps
    reg signed [11:0] y_next;      // temp (combinational)

    always @(*) begin
        y_next = $signed({2'b00, py}) + vy;
    end

    // power-up values (Vivado uses these as the FPGA's starting values)
    initial begin
        tick_cnt = 0; px = START_X; py = GROUND_Y; vy = 0;
        on_ground = 1'b1; facing_left = 1'b0; jump_prev = 1'b0;
        sL = 0; sR = 0; sU = 0;
    end

    always @(posedge clk) begin
        if (reset) begin
            px          <= START_X;
            py          <= GROUND_Y;
            vy          <= 0;
            on_ground   <= 1'b1;
            facing_left <= 1'b0;
            jump_prev   <= 1'b0;
        end
        else if (frame_tick) begin
            jump_prev <= jump;

            // ----- horizontal -----
            if (left && !right) begin
                facing_left <= 1'b1;
                px <= (px > WALK_SPEED) ? px - WALK_SPEED : 10'd0;
            end
            else if (right && !left) begin
                facing_left <= 1'b0;
                px <= (px + WALK_SPEED < MAX_X) ? px + WALK_SPEED : MAX_X;
            end

            // ----- vertical -----
            if (on_ground) begin
                if (jump && !jump_prev) begin       // new press -> jump
                    vy        <= -JUMP_SPEED;
                    on_ground <= 1'b0;
                end
                else
                    vy <= 0;
            end
            else begin
                // move by current speed
                if (y_next >= $signed({2'b00, GROUND_Y})) begin   // landed
                    py        <= GROUND_Y;
                    vy        <= 0;
                    on_ground <= 1'b1;
                end
                else if (y_next < 0) begin                        // hit top of screen
                    py <= 0;
                    vy <= 0;
                end
                else begin
                    py <= y_next[9:0];
                    // gravity, with early-release jump cut
                    if (!jump && vy < -CUT_SPEED) vy <= -CUT_SPEED;
                    else if (vy < MAX_FALL)       vy <= vy + 1;
                end
            end
        end
    end

endmodule
