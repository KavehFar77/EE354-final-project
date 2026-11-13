`timescale 1ns / 1ps
// player_tb.v -- quick behavioral test of player.v
// Uses a tiny TICK_MAX so one "frame" is 10 clocks instead of 1.6 million.
module player_tb;
    reg clk = 0, reset = 1, btnL = 0, btnR = 0, btnU = 0;
    wire [9:0] px, py;
    wire facing_left, on_ground, frame_tick;

    player #(.TICK_MAX(21'd9)) dut(.clk(clk), .reset(reset), .btnL(btnL), .btnR(btnR), .btnU(btnU),
        .px(px), .py(py), .facing_left(facing_left), .on_ground(on_ground), .frame_tick(frame_tick));

    always #5 clk = ~clk;

    integer frame = 0;
    integer min_y;
    always @(posedge clk) if (frame_tick) frame = frame + 1;

    task wait_frames(input integer n);
        integer i;
        begin for (i = 0; i < n; i = i + 1) @(posedge frame_tick); @(negedge clk); end
    endtask

    initial begin
        #25 reset = 0;
        $display("start:            px=%0d py=%0d on_ground=%b", px, py, on_ground);

        btnR = 1; wait_frames(20); btnR = 0;
        $display("after 20 R frames: px=%0d (expect 64+60=124) facing_left=%b", px, facing_left);

        btnL = 1; wait_frames(5); btnL = 0;
        $display("after 5 L frames:  px=%0d (expect 109) facing_left=%b", px, facing_left);

        // full jump: hold U
        btnU = 1; min_y = 999;
        repeat (40) begin wait_frames(1); if (py < min_y) min_y = py; end
        $display("full jump: peak py=%0d (rise=%0d px), landed py=%0d on_ground=%b", min_y, 384-min_y, py, on_ground);

        // still holding U -> should NOT jump again
        wait_frames(5);
        $display("holding U on ground: py=%0d on_ground=%b (expect 384, 1)", py, on_ground);
        btnU = 0; wait_frames(2);

        // short hop: tap U for 3 frames
        btnU = 1; wait_frames(3); btnU = 0; min_y = 999;
        repeat (40) begin wait_frames(1); if (py < min_y) min_y = py; end
        $display("short hop: peak py=%0d (rise=%0d px), landed py=%0d", min_y, 384-min_y, py);

        // walk into left wall
        btnL = 1; wait_frames(60); btnL = 0;
        $display("left wall: px=%0d (expect 0)", px);
        btnR = 1; wait_frames(250); btnR = 0;
        $display("right wall: px=%0d (expect 608)", px);
        $finish;
    end
endmodule
