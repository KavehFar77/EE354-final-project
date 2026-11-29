`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// camera.v  --  EE354 platformer: side-scrolling camera
// Keeps the player about 288 px from the left edge of the screen, and stops
// at the two ends of the 4096-px-wide level. cam_x = world x of the screen's left edge.
//////////////////////////////////////////////////////////////////////////////////
module camera(
    input  [11:0] px,
    output [11:0] cam_x
);
    localparam [11:0] LEAD  = 12'd288;
    localparam [11:0] MAX_C = 12'd3456;   // 4096 - 640
    assign cam_x = (px < LEAD)          ? 12'd0 :
                   (px - LEAD > MAX_C)  ? MAX_C : px - LEAD;
endmodule
