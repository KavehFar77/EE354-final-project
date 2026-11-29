`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// vga_bitchange.v  --  EE354 platformer: DRAWING ONLY
//
// For the pixel being drawn right now, pick its color. Layers, front to back:
//   text overlay > player > slimes > level tiles > clouds > sky
// Sprites are 16x16 and drawn 2x (32x32 on screen), so a sprite pixel = coord[4:1].
//////////////////////////////////////////////////////////////////////////////////
module vga_bitchange #(parameter N = 6)(
    input clk,
    input bright,
    input [9:0] hCount, vCount,
    input [11:0] cam_x,
    // player
    input [11:0] px,
    input [10:0] py,
    input facing_left, on_ground, moving, walk_frame,
    input hide_player,
    input [31:0] used,
    // enemies
    input [12*N-1:0] ex_bus,
    input [11*N-1:0] ey_bus,
    input [N-1:0] alive_bus, squish_bus, anim_bus,
    // game state (0 title, 1 play, 2 dead, 3 game over, 4 win)
    input [2:0] state,
    output reg [11:0] rgb
);
    // ---------- screen and world coordinates ----------
    wire [9:0]  x  = hCount - 10'd144;      // 0..639
    wire [9:0]  y  = vCount - 10'd35;       // 0..479
    wire [11:0] wx = cam_x + {2'b00, x};    // world x of this pixel

    // ---------- palette (32 colors, 0 = transparent) ----------
    function [11:0] pal(input [4:0] i);
        case (i)
            4'd1:  pal = 12'h112;  4'd2:  pal = 12'hFFF;  4'd3:  pal = 12'h531;  4'd4:  pal = 12'hA63;
            4'd5:  pal = 12'hDA6;  4'd6:  pal = 12'h4C3;  4'd7:  pal = 12'h282;  4'd8:  pal = 12'hFD2;
            4'd9:  pal = 12'hC81;  4'd10: pal = 12'h99A;  4'd11: pal = 12'h556;  4'd12: pal = 12'h3DE;
            4'd13: pal = 12'h25A;  4'd14: pal = 12'h93D;  4'd15: pal = 12'hD8F;
            // new slots 16-31: replace 12'h000 with the colors you want
            5'd16: pal = 12'hF00;  5'd17: pal = 12'hEC9;  5'd18: pal = 12'h000;  5'd19: pal = 12'h000;
            5'd20: pal = 12'h000;  5'd21: pal = 12'h000;  5'd22: pal = 12'h000;  5'd23: pal = 12'h000;
            5'd24: pal = 12'h000;  5'd25: pal = 12'h000;  5'd26: pal = 12'h000;  5'd27: pal = 12'h000;
            5'd28: pal = 12'h000;  5'd29: pal = 12'h000;  5'd30: pal = 12'h000;  5'd31: pal = 12'h000;
            default: pal = 12'h000;
        endcase
    endfunction

    // ---------- level tiles ----------
    wire [3:0] tile;
    wire [4:0] item;
    level_map lm(.col(wx[11:5]), .row({1'b0, y[8:5]}), .tile(tile), .item(item));
    reg  [3:0] tile_id;
    reg        tile_vis;
    always @(*) begin
        tile_vis = 1'b1;
        case (tile)
            4'd1: tile_id = 4'd7;                          // dirt
            4'd2: tile_id = 4'd6;                          // grass
            4'd3: tile_id = 4'd8;                          // brick
            4'd4: tile_id = used[item] ? 4'd10 : 4'd9;     // gem block (empty once hit)
            4'd5: tile_id = 4'd11;                         // stone
            4'd6: begin tile_id = 4'd12; tile_vis = !used[item]; end   // gem
            4'd7: tile_id = 4'd13;                         // pole
            4'd8: tile_id = 4'd14;                         // flag
            default: begin tile_id = 4'd0; tile_vis = 1'b0; end
        endcase
    end
    wire [4:0] tpix;
    sprite_rom tr(.id(tile_id), .sx(wx[4:1]), .sy(y[4:1]), .pix(tpix));

    // ---------- player ----------
    wire [11:0] pdx = wx - px;
    wire [10:0] pdy = {1'b0, y} - py;
    wire in_player = !hide_player && (wx >= px) && (pdx < 12'd32) && ({1'b0, y} >= py) && (pdy < 11'd32);
    wire [3:0] p_id = !on_ground ? 4'd3 : (moving ? (walk_frame ? 4'd1 : 4'd2) : 4'd0);
    wire [3:0] p_sx = facing_left ? 4'd15 - pdx[4:1] : pdx[4:1];
    wire [4:0] ppix;
    sprite_rom pr(.id(p_id), .sx(p_sx), .sy(pdy[4:1]), .pix(ppix));

    // ---------- enemies (first one covering this pixel) ----------
    reg        in_enemy;
    reg [3:0]  e_id, e_sx, e_sy;
    reg [11:0] edx, exi;
    reg [10:0] edy, eyi;
    integer i;
    always @(*) begin
        in_enemy = 1'b0; e_id = 4'd4; e_sx = 0; e_sy = 0;
        for (i = N - 1; i >= 0; i = i - 1) begin
            exi = ex_bus[12*i +: 12];
            eyi = ey_bus[11*i +: 11];
            edx = wx - exi;
            edy = {1'b0, y} - eyi;
            if ((alive_bus[i] || squish_bus[i]) && wx >= exi && edx < 12'd32 && {1'b0, y} >= eyi && edy < 11'd32) begin
                in_enemy = 1'b1;
                e_id = alive_bus[i] ? 4'd4 : 4'd5;
                e_sx = anim_bus[i] ? 4'd15 - edx[4:1] : edx[4:1];
                e_sy = edy[4:1];
            end
        end
    end
    wire [4:0] epix;
    sprite_rom er(.id(e_id), .sx(e_sx), .sy(e_sy), .pix(epix));

    // ---------- clouds (scroll at half speed for a parallax effect) ----------
    wire [11:0] cwx  = {2'b00, x} + {1'b0, cam_x[11:1]};
    wire [11:0] cwx2 = cwx + 12'd150;
    wire cloudA = (cwx[7:0]  < 8'd64) && (y >= 10'd40)  && (y < 10'd72);
    wire cloudB = (cwx2[7:0] < 8'd64) && (y >= 10'd104) && (y < 10'd136);
    wire [9:0] cy_rel = cloudA ? y - 10'd40 : y - 10'd104;
    wire [1:0] cpix;
    cloud_rom cr(.sx(cloudA ? cwx[5:1] : cwx2[5:1]), .sy(cy_rel[4:1]), .pix(cpix));
    wire in_cloud = (cloudA || cloudB) && (cpix != 2'd0);

    // ---------- text overlay (title / game over / win) ----------
    wire show_text = (state == 3'd0) || (state == 3'd3) || (state == 3'd4);
    wire [1:0] msg1 = (state == 3'd0) ? 2'd0 : (state == 3'd3) ? 2'd2 : 2'd3;
    wire band = show_text && (y >= 10'd136) && (y < 10'd264);
    // line 1 at y 156..183, line 2 ("PRESS UP") at y 212..239; letters are 32 px apart, 4x scale
    wire [3:0] len1, len2;
    wire [9:0] x01 = 10'd320 - {len1, 4'b0000};
    wire [9:0] x02 = 10'd320 - {len2, 4'b0000};
    wire [9:0] r1  = x - x01, r2 = x - x02;
    wire [9:0] yy1 = y - 10'd156, yy2 = y - 10'd212;
    wire on1, on2;
    text_rom t1(.msg(msg1), .idx(r1[8:5]), .frow(yy1[4:2]), .fcol(r1[4:2]), .bit_on(on1), .msg_len(len1));
    text_rom t2(.msg(2'd1), .idx(r2[8:5]), .frow(yy2[4:2]), .fcol(r2[4:2]), .bit_on(on2), .msg_len(len2));
    wire text1 = band && (y >= 10'd156) && (y < 10'd184) && (x >= x01) && (r1 < {len1, 5'b0}) && on1;
    wire text2 = band && (y >= 10'd212) && (y < 10'd240) && (x >= x02) && (r2 < {len2, 5'b0}) && on2;

    // ---------- pick the color ----------
    reg [11:0] scene;
    always @(*) begin
        if (in_player && ppix != 5'd0)               scene = pal(ppix);
        else if (in_enemy && epix != 5'd0)           scene = pal(epix);
        else if (tile_vis && tpix != 5'd0)           scene = pal(tpix);
        else if (in_cloud)                           scene = (cpix == 2'd1) ? 12'hFFF : 12'hCDE;
        else case (y[8:7])                           // sky gradient
            2'd0: scene = 12'h59E;  2'd1: scene = 12'h6AF;
            2'd2: scene = 12'h7BF;  default: scene = 12'h8CF;
        endcase

        if (~bright)              rgb = 12'h000;
        else if (text1 || text2)  rgb = (state == 3'd3) ? 12'hF44 : 12'hFE4;
        else if (band)            rgb = {1'b0, scene[11:9], 1'b0, scene[7:5], 1'b0, scene[3:1]}; // darken
        else                      rgb = scene;
    end
endmodule