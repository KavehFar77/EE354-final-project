`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// enemy.v  --  EE354 platformer: a slime that walks, turns at walls, falls off edges
//
// - Waits frozen until it scrolls into view, then starts walking (1 px per frame).
// - Turns around when it bumps into a solid tile (or the end of the level).
// - Has gravity: walks off ledges and falls into pits (falling off the screen kills it).
// - When game_fsm pulses 'kill' (player landed on it), shows a squished sprite for
//   ~half a second, then disappears until the next respawn (reset).
//
// Once per frame a short sequence runs, one step per 100 MHz clock, using one level_map:
//   S_WALL  probe the tile just ahead            -> blocked? turn around : step forward
//   S_FLOOR probe the tile under the feet        -> solid? stand on it : fall
//////////////////////////////////////////////////////////////////////////////////
module enemy #(
    parameter START = 12'd50,       // starting world x
    parameter Y     = 11'd384,      // starting y (top of sprite); 384 = standing on the ground
    parameter DIR   = 1'b0          // 0 = start walking left, 1 = right
)(
    input clk,
    input reset,                    // respawn (level_reset)
    input frame_tick,
    input freeze,
    input kill,
    input [11:0] cam_x,             // to know when it comes into view
    output reg [11:0] ex,
    output reg [10:0] ey,
    output reg alive,
    output squished,
    output anim                     // wobble frame for the drawing
);
    localparam MAX_FALL = 6'sd12;
    localparam S_IDLE = 2'd0, S_WALL = 2'd1, S_FLOOR = 2'd2, S_LAND = 2'd3;

    reg dir;
    reg active;                     // 1 once it has been on screen
    reg [5:0] sq_t;                 // squish timer (frames)
    reg signed [5:0] vy;
    reg [1:0] st;
    reg [11:0] nx;
    reg [10:0] nfeet;               // where the feet would be after falling this frame
    assign squished = (sq_t != 6'd0);
    assign anim = ex[3];

    // one tile probe
    reg  [6:0] q_col;
    reg  [4:0] q_row;
    wire [3:0] t;
    wire [4:0] unused_item;
    level_map map(.col(q_col), .row(q_row), .tile(t), .item(unused_item), .qblk_mask());
    wire solid = (t >= 4'd1) && (t <= 4'd5);

    wire on_screen = (ex + 12'd32 > cam_x) && (ex < cam_x + 12'd640);

    initial begin ex = START; ey = Y; dir = DIR; alive = 1'b1; sq_t = 0; vy = 0; st = S_IDLE;
                  active = 1'b0; q_col = 0; q_row = 0; nx = START; nfeet = 0; end

    always @(posedge clk) begin
        if (reset) begin
            ex <= START; ey <= Y; dir <= DIR; alive <= 1'b1; sq_t <= 0; vy <= 0; st <= S_IDLE; active <= 1'b0;
        end else begin
            if (kill && alive) begin alive <= 1'b0; sq_t <= 6'd30; end

            case (st)
            S_IDLE:
                if (frame_tick) begin
                    if (sq_t != 0) sq_t <= sq_t - 6'd1;
                    if (on_screen) active <= 1'b1;
                    if (alive && !freeze && (active || on_screen)) begin
                        // probe the tile just ahead, at mid-height
                        if (dir) begin nx = ex + 12'd1; q_col <= (ex + 12'd1 + 12'd29) >> 5; end
                        else     begin nx = ex - 12'd1; q_col <= (ex - 12'd1 + 12'd2)  >> 5; end
                        q_row <= (ey + 11'd16) >> 5;
                        st <= S_WALL;
                    end
                end
            S_WALL: begin
                if (solid || (dir && ex >= 12'd4064) || (!dir && ex == 12'd0))
                    dir <= ~dir;                       // wall: turn around, don't move this frame
                else
                    ex <= nx;
                // next: probe below the feet (falling vy+1 this frame)
                nfeet = ey + 11'd31 + ((vy < MAX_FALL) ? vy + 6'sd1 : vy);
                q_col <= (ex + 12'd16) >> 5;
                q_row <= nfeet >> 5;
                st <= S_FLOOR;
            end
            S_FLOOR: begin
                if (solid) begin                       // standing on something
                    ey <= {q_row, 5'd0} - 11'd32;
                    vy <= 0;
                end else begin                         // falling
                    ey <= nfeet - 11'd31;
                    vy <= (vy < MAX_FALL) ? vy + 6'sd1 : vy;
                end
                st <= S_LAND;
            end
            S_LAND: begin
                if (ey >= 11'd480) alive <= 1'b0;      // fell into a pit (no squish animation)
                st <= S_IDLE;
            end
            endcase
        end
    end
endmodule
