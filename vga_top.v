`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// vga_top.v  --  EE354 platformer "Bolt Run" (built on the EE354 VGA demo)
//
// Controls: BtnL/BtnR walk, BtnD (hold) sprint, BtnU jump (hold = higher) / start, BtnC back to title.
// SSDs: gems collected.   LEDs 0-2: lives left.
//////////////////////////////////////////////////////////////////////////////////
module vga_top #(parameter TICK_MAX = 21'd1_666_666) (
	input ClkPort,
	input BtnC,      // reset to title
	input BtnU,      // jump / start
	input BtnL,      // left
	input BtnR,      // right
	input BtnD,      // sprint (hold)

	//VGA signal
	output hSync, vSync,
	output [3:0] vgaR, vgaG, vgaB,

	//SSG signal
	output An0, An1, An2, An3, An4, An5, An6, An7,
	output Ca, Cb, Cc, Cd, Ce, Cf, Cg, Dp,

	// lives
	output Ld0, Ld1, Ld2,

	output QuadSpiFlashCS
	);

	localparam N = 6;   // number of slimes

	wire bright;
	wire [9:0] hc, vc;
	wire [6:0] ssdOut;
	wire [3:0] anode;
	wire [11:0] rgb;

	// ---------------- player ----------------
	wire [11:0] px;
	wire [10:0] py;
	wire signed [5:0] vy;
	wire facing_left, on_ground, moving, walk_frame, frame_tick, jump_btn;
	wire [31:0] used;
	wire [15:0] coins;
	wire game_reset, level_reset, freeze, bounce, blink;
	wire [2:0] state;
	wire [1:0] lives;
	wire [N-1:0] kill, alive_bus, squish_bus, anim_bus;
	wire [12*N-1:0] ex_bus;
	wire [11*N-1:0] ey_bus;
	wire [11:0] cam_x;

	display_controller dc(.clk(ClkPort), .hSync(hSync), .vSync(vSync), .bright(bright), .hCount(hc), .vCount(vc));

	player #(.TICK_MAX(TICK_MAX)) p1(
		.clk(ClkPort), .game_reset(game_reset), .level_reset(level_reset), .freeze(freeze), .bounce(bounce),
		.btnL(BtnL), .btnR(BtnR), .btnU(BtnU), .btnD(BtnD),
		.px(px), .py(py), .vy(vy), .facing_left(facing_left), .on_ground(on_ground), .moving(moving),
		.walk_frame(walk_frame), .used(used), .coins(coins), .frame_tick(frame_tick), .jump_btn(jump_btn));

	camera cam(.px(px), .cam_x(cam_x));

	// ---------------- slimes: START is WORLD x (tile column * 32). They wake up when they scroll into view ----------------
	enemy #(.START(12'd1000), .Y(11'd384), .DIR(1'b0)) e0(
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[0]),
		.ex(ex_bus[0*12 +: 12]), .ey(ey_bus[0*11 +: 11]), .alive(alive_bus[0]), .squished(squish_bus[0]), .anim(anim_bus[0]));
	enemy #(.START(12'd1200), .Y(11'd384), .DIR(1'b1)) e1(
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[1]),
		.ex(ex_bus[1*12 +: 12]), .ey(ey_bus[1*11 +: 11]), .alive(alive_bus[1]), .squished(squish_bus[1]), .anim(anim_bus[1]));
	enemy #(.START(12'd2100), .Y(11'd256), .DIR(1'b0)) e2(   // on the brick platform
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[2]),
		.ex(ex_bus[2*12 +: 12]), .ey(ey_bus[2*11 +: 11]), .alive(alive_bus[2]), .squished(squish_bus[2]), .anim(anim_bus[2]));
	enemy #(.START(12'd2300), .Y(11'd384), .DIR(1'b0)) e3(
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[3]),
		.ex(ex_bus[3*12 +: 12]), .ey(ey_bus[3*11 +: 11]), .alive(alive_bus[3]), .squished(squish_bus[3]), .anim(anim_bus[3]));
	enemy #(.START(12'd3000), .Y(11'd384), .DIR(1'b1)) e4(
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[4]),
		.ex(ex_bus[4*12 +: 12]), .ey(ey_bus[4*11 +: 11]), .alive(alive_bus[4]), .squished(squish_bus[4]), .anim(anim_bus[4]));
	enemy #(.START(12'd3300), .Y(11'd384), .DIR(1'b0)) e5(
		.clk(ClkPort), .reset(level_reset), .frame_tick(frame_tick), .freeze(freeze), .cam_x(cam_x), .kill(kill[5]),
		.ex(ex_bus[5*12 +: 12]), .ey(ey_bus[5*11 +: 11]), .alive(alive_bus[5]), .squished(squish_bus[5]), .anim(anim_bus[5]));

	game_fsm #(.N(N)) fsm(
		.clk(ClkPort), .reset(BtnC), .frame_tick(frame_tick), .jump_btn(jump_btn),
		.px(px), .py(py), .vy(vy), .ex_bus(ex_bus), .ey_bus(ey_bus), .alive_bus(alive_bus),
		.state(state), .game_reset(game_reset), .level_reset(level_reset), .freeze(freeze),
		.bounce(bounce), .kill(kill), .lives(lives), .blink(blink));

	vga_bitchange #(.N(N)) vbc(
		.clk(ClkPort), .bright(bright), .hCount(hc), .vCount(vc), .cam_x(cam_x),
		.px(px), .py(py), .facing_left(facing_left), .on_ground(on_ground), .moving(moving),
		.walk_frame(walk_frame), .hide_player(blink), .used(used),
		.ex_bus(ex_bus), .ey_bus(ey_bus), .alive_bus(alive_bus), .squish_bus(squish_bus), .anim_bus(anim_bus),
		.state(state), .rgb(rgb));

	counter cnt(.clk(ClkPort), .displayNumber(coins), .anode(anode), .ssdOut(ssdOut));

	assign {Ld2, Ld1, Ld0} = (lives == 2'd3) ? 3'b111 : (lives == 2'd2) ? 3'b011 : (lives == 2'd1) ? 3'b001 : 3'b000;

	assign Dp = 1;
	assign {Ca, Cb, Cc, Cd, Ce, Cf, Cg} = ssdOut[6 : 0];
	assign {An7, An6, An5, An4, An3, An2, An1, An0} = {4'b1111, anode};

	assign vgaR = rgb[11 : 8];
	assign vgaG = rgb[7  : 4];
	assign vgaB = rgb[3  : 0];

	// disable memory port
	assign {QuadSpiFlashCS} = 1'b1;

endmodule
