`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// game_fsm.v  --  EE354 platformer: game states, lives, player-vs-enemy rules
//
//   TITLE --BtnU--> PLAY --fell in pit / touched slime--> DEAD --(2 s)--> PLAY (lives left)
//                     |                                              \--> OVER (no lives)
//                     \--reached the flag--> WIN
//   OVER / WIN --BtnU--> PLAY (new game)        BtnC at any time --> TITLE
//
// Stomp rule: if the player is falling and its feet are in the top half of a slime,
// the slime is squished and the player bounces. Any other touch = player dies.
//////////////////////////////////////////////////////////////////////////////////
module game_fsm #(
    parameter N      = 6,           // number of enemies
    parameter FLAG_X = 12'd3828     // player px at which the level is won
)(
    input clk,
    input reset,                    // BtnC
    input frame_tick,
    input jump_btn,
    input [11:0] px,
    input [10:0] py,
    input signed [5:0] vy,
    input [12*N-1:0] ex_bus,
    input [11*N-1:0] ey_bus,
    input [N-1:0] alive_bus,
    output reg [2:0] state,
    output reg game_reset,
    output reg level_reset,
    output freeze,
    output reg bounce,
    output reg [N-1:0] kill,
    output reg [1:0] lives,
    output blink                    // player flashes while dead
);
    localparam TITLE = 3'd0, PLAY = 3'd1, DEAD = 3'd2, OVER = 3'd3, WIN = 3'd4;

    reg jprev;
    reg [6:0] timer;
    wire jedge = jump_btn && !jprev;
    assign freeze = (state != PLAY);
    assign blink  = (state == DEAD) && timer[3];

    // player vs. each enemy (combinational)
    reg [N-1:0] stomp, hurt;
    integer i;
    reg [11:0] exi;
    reg [10:0] eyi;
    always @(*) begin
        for (i = 0; i < N; i = i + 1) begin
            exi = ex_bus[12*i +: 12];
            eyi = ey_bus[11*i +: 11];
            if (alive_bus[i] &&
                (px + 4 < exi + 28) && (px + 28 > exi + 4) &&
                (py < eyi + 32) && (py + 32 > eyi + 10)) begin
                stomp[i] = (vy > 0) && (py + 31 < eyi + 20);
                hurt[i]  = !stomp[i];
            end else begin
                stomp[i] = 1'b0; hurt[i] = 1'b0;
            end
        end
    end

    initial begin state = TITLE; lives = 2'd3; timer = 0; jprev = 0;
                  game_reset = 0; level_reset = 0; bounce = 0; kill = 0; end

    always @(posedge clk) begin
        game_reset <= 1'b0; level_reset <= 1'b0; bounce <= 1'b0; kill <= 0;
        if (reset) begin
            state <= TITLE; lives <= 2'd3; game_reset <= 1'b1; level_reset <= 1'b1;
        end
        else if (frame_tick) begin
            jprev <= jump_btn;
            case (state)
            TITLE: if (jedge) state <= PLAY;
            PLAY: begin
                if (py >= 11'd480 || |hurt) begin            // fell in a pit or touched a slime
                    lives <= lives - 2'd1;
                    timer <= 7'd120;
                    state <= DEAD;
                end
                else if (px >= FLAG_X) state <= WIN;
                else if (|stomp) begin kill <= stomp; bounce <= 1'b1; end
            end
            DEAD: begin
                timer <= timer - 7'd1;
                if (timer == 7'd1) begin
                    if (lives == 2'd0) state <= OVER;
                    else begin level_reset <= 1'b1; state <= PLAY; end
                end
            end
            OVER, WIN: if (jedge) begin
                lives <= 2'd3; game_reset <= 1'b1; level_reset <= 1'b1; state <= PLAY;
            end
            default: state <= TITLE;
            endcase
        end
    end
endmodule
