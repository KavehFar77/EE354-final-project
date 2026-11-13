`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// vga_bitchange.v  --  EE354 platformer: DRAWING ONLY
//
// For the pixel currently being drawn, pick its color.
// Converts hCount/vCount into screen coordinates (x, y) where (0,0) is the
// top-left visible pixel, so it matches the coordinates player.v uses.
//
// Step 1 (now): sky, flat ground, player as a colored box.
// Later: tiles, enemies, sprites.
//////////////////////////////////////////////////////////////////////////////////
module vga_bitchange(
    input clk,
    input bright,
    input [9:0] hCount, vCount,
    input [9:0] px, py,           // player top-left (screen pixels)
    input facing_left,
    output reg [11:0] rgb,
    output [15:0] score
    );

    parameter BLACK  = 12'h000;
    parameter SKY    = 12'h59F;   // light blue
    parameter GROUND = 12'hA52;   // brown
    parameter GRASS  = 12'h3B3;   // green strip on top of ground
    parameter PLAYER = 12'hE22;   // red body
    parameter EYE    = 12'hFFF;   // white "eye" so you can see which way it faces

    parameter PW      = 10'd32;
    parameter PH      = 10'd32;
    parameter FLOOR_Y = 10'd416;

    // visible area starts at hCount = 144, vCount = 35
    wire [9:0] x = hCount - 10'd144;
    wire [9:0] y = vCount - 10'd35;

    wire playerZone = (x >= px) && (x < px + PW) && (y >= py) && (y < py + PH);

    // a small 6x6 eye near the top, on the side the player is facing
    wire [9:0] eye_x = facing_left ? px + 10'd6 : px + 10'd20;
    wire eyeZone = playerZone && (x >= eye_x) && (x < eye_x + 10'd6) &&
                   (y >= py + 10'd6) && (y < py + 10'd12);

    wire grassZone  = (y >= FLOOR_Y) && (y < FLOOR_Y + 10'd6);
    wire groundZone = (y >= FLOOR_Y);

    always @(*) begin
        if (~bright)         rgb = BLACK;
        else if (eyeZone)    rgb = EYE;
        else if (playerZone) rgb = PLAYER;
        else if (grassZone)  rgb = GRASS;
        else if (groundZone) rgb = GROUND;
        else                 rgb = SKY;
    end

    assign score = 16'd0;   // coins/score come later

endmodule
