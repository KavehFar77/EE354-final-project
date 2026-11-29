`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// player.v  --  EE354 platformer: player movement, physics, tile collision, gems
// BtnL/BtnR walk, BtnD (held) sprint, BtnU jump (hold for a higher jump)
//
// WORLD coordinates: px = 0..4095 across the whole level, py = 0..479 down the screen.
// (px, py) is the top-left of the 32x32 player box. The hitbox is 24 wide (px+4 .. px+27).
//
// Once per frame (~60 Hz) a short sequence runs, one step per 100 MHz clock:
//   S_H1/S_H2  move left/right, stop at solid tiles
//   S_V1/S_V2  jump / gravity, land on tiles, bump gem blocks with your head
//   S_COIN     pick up a gem the player's center is touching
// Each "probe" asks level_map which tile is at a point; the answer is ready the next clock.
//////////////////////////////////////////////////////////////////////////////////
module player #(
    parameter TICK_MAX = 21'd1_666_666,  // 100 MHz / 60 Hz (small number for simulation)
    parameter START_X  = 12'd64,
    parameter START_Y  = 11'd384,
    parameter WALK     = 12'd3,          // pixels per frame
    parameter RUN      = 12'd5,          // pixels per frame while BtnD (sprint) is held
    parameter JUMP     = 6'sd13,         // jump: start speed upward. Holding BtnU while rising
                                         // halves gravity: hold = ~185 px high, tap = ~50 px
    parameter CUT      = 6'sd5,          // release jump early -> speed cut to this
    parameter BOUNCE   = 6'sd10,         // bounce off a stomped enemy
    parameter MAX_FALL = 6'sd15,         // terminal fall speed (must stay < 32)
    parameter MAX_X    = 12'd4064        // 4096 - 32
)(
    input clk,
    input game_reset,     // new game: clear gems + coin count
    input level_reset,    // respawn at start
    input freeze,         // 1 = don't move (title screen, dead, etc.)
    input bounce,         // pulse from game_fsm: player stomped an enemy
    input btnL, btnR, btnU,
    input btnD,           // sprint
    output reg [11:0] px,
    output reg [10:0] py,
    output reg signed [5:0] vy,
    output reg facing_left,
    output reg on_ground,
    output reg moving,
    output walk_frame,
    output reg [31:0] used,       // 1 = gem collected / gem block already hit
    output reg [15:0] coins,
    output frame_tick,
    output jump_btn               // synchronized BtnU (game_fsm uses it too)
);
    // ---------- button synchronizers ----------
    reg [1:0] sL, sR, sU, sD;
    always @(posedge clk) begin sL <= {sL[0], btnL}; sR <= {sR[0], btnR}; sU <= {sU[0], btnU}; sD <= {sD[0], btnD}; end
    wire left = sL[1], right = sR[1], jump = sU[1], run = sD[1];
    wire [11:0] speed = run ? RUN : WALK;
    assign jump_btn = jump;

    // ---------- ~60 Hz frame tick ----------
    reg [20:0] tick_cnt;
    assign frame_tick = (tick_cnt == TICK_MAX);
    always @(posedge clk) tick_cnt <= frame_tick ? 21'd0 : tick_cnt + 21'd1;

    // ---------- tile probes ----------
    reg  [6:0] qa_col, qb_col;
    reg  [4:0] qa_row, qb_row;
    wire [3:0] ta, tb, tc;
    wire [4:0] ia, ib, ic;
    wire [11:0] cx = px + 12'd16;
    wire [10:0] cy = py + 11'd16;
    wire [31:0] qblk_mask;
    level_map mapA(.col(qa_col), .row(qa_row), .tile(ta), .item(ia), .qblk_mask(qblk_mask));
    level_map mapB(.col(qb_col), .row(qb_row), .tile(tb), .item(ib));
    level_map mapC(.col(cx[11:5]), .row(cy[9:5] | {5{cy[10]}}), .tile(tc), .item(ic)); // center (gems)

    localparam T_QBLK = 4'd4, T_COIN = 4'd6;
    wire solidA = (ta >= 4'd1) && (ta <= 4'd5);
    wire solidB = (tb >= 4'd1) && (tb <= 4'd5);

    // ---------- sequencer ----------
    localparam S_IDLE = 3'd0, S_H1 = 3'd1, S_H2 = 3'd2, S_V1 = 3'd3, S_V2 = 3'd4, S_COIN = 3'd5;
    reg [2:0]  st;
    reg [11:0] nx;
    reg signed [12:0] ny;
    reg signed [5:0]  vn;
    reg jump_prev, jump_edge, bounce_pend;
    reg grav_phase;   // toggles every frame; used to halve gravity while holding jump
    reg [3:0] walk_cnt;
    assign walk_frame = walk_cnt[2];

    // combinational helpers for S_V1
    reg signed [5:0]  v_c;
    reg signed [12:0] ny_c;
    always @(*) begin
        v_c = vy;
        if (bounce_pend)                v_c = -BOUNCE;
        else if (on_ground && jump_edge) v_c = -JUMP;
        else begin
            if (!jump && v_c < -CUT) v_c = -CUT;
            // gravity: while rising with BtnU held, only every other frame (= floatier, higher jump)
            if (v_c < MAX_FALL && !(jump && v_c < 0 && grav_phase)) v_c = v_c + 6'sd1;
        end
        ny_c = $signed({2'b00, py}) + v_c;
        if (ny_c < 0)    ny_c = 0;
        if (ny_c > 700)  ny_c = 700;    // fell in a pit: stop counting (game_fsm handles death)
    end

    initial begin
        px = START_X; py = START_Y; vy = 0; on_ground = 1; facing_left = 0; moving = 0;
        used = 0; coins = 0; st = S_IDLE; tick_cnt = 0; jump_prev = 0; jump_edge = 0;
        bounce_pend = 0; walk_cnt = 0; sL = 0; sR = 0; sU = 0; sD = 0; grav_phase = 0;
        qa_col = 0; qb_col = 0; qa_row = 0; qb_row = 0;
    end

    always @(posedge clk) begin
        if (bounce) bounce_pend <= 1'b1;

        if (game_reset) begin used <= 0; coins <= 0; end

        if (level_reset) begin
            if (!game_reset) used <= used & ~qblk_mask;   // died: gem blocks come back (gems stay collected)
            px <= START_X; py <= START_Y; vy <= 0; on_ground <= 1'b1;
            facing_left <= 1'b0; moving <= 1'b0; bounce_pend <= 1'b0; st <= S_IDLE;
        end
        else case (st)
        S_IDLE:
            if (frame_tick) begin
                jump_edge <= jump && !jump_prev;
                jump_prev <= jump;
                if (!freeze) st <= S_H1;
            end
        S_H1: begin   // where do we want to go horizontally?
            moving <= left ^ right;
            if (left && !right) begin
                facing_left <= 1'b1;
                nx = (px > speed) ? px - speed : 12'd0;
                qa_col <= (nx + 12'd4) >> 5;  qb_col <= (nx + 12'd4) >> 5;
            end else if (right && !left) begin
                facing_left <= 1'b0;
                nx = (px + speed < MAX_X) ? px + speed : MAX_X;
                qa_col <= (nx + 12'd27) >> 5; qb_col <= (nx + 12'd27) >> 5;
            end else
                nx = px;
            qa_row <= (py + 11'd2)  >> 5;
            qb_row <= (py + 11'd29) >> 5;
            st <= (left ^ right) ? S_H2 : S_V1;
            if (left ^ right) walk_cnt <= walk_cnt + (run ? 4'd2 : 4'd1);   // legs move faster when sprinting
        end
        S_H2: begin   // blocked by a wall?
            if (solidA || solidB) begin
                if (facing_left) px <= {qa_col + 7'd1, 5'd0} - 12'd4;
                else             px <= {qa_col, 5'd0} - 12'd28;
            end else
                px <= nx;
            st <= S_V1;
        end
        S_V1: begin   // jump / gravity: probe feet (falling) or head (rising)
            bounce_pend <= 1'b0;
            jump_edge   <= 1'b0;
            grav_phase  <= ~grav_phase;
            vn <= v_c;
            ny <= ny_c;
            qa_col <= (px + 12'd4)  >> 5;
            qb_col <= (px + 12'd27) >> 5;
            if (v_c > 0) begin qa_row <= (ny_c + 13'sd31) >>> 5; qb_row <= (ny_c + 13'sd31) >>> 5; end
            else         begin qa_row <= ny_c >>> 5;             qb_row <= ny_c >>> 5;             end
            st <= S_V2;
        end
        S_V2: begin
            if (vn > 0) begin                       // moving down
                if (solidA || solidB) begin
                    py <= {qa_row, 5'd0} - 11'd32; vy <= 0; on_ground <= 1'b1;
                end else begin
                    py <= ny[10:0]; vy <= vn; on_ground <= 1'b0;
                end
            end else begin                          // moving up (or at the peak)
                on_ground <= 1'b0;
                if (solidA || solidB) begin
                    py <= {qa_row + 5'd1, 5'd0}; vy <= 0;
                    // bumped a gem block from below -> it pays out one gem
                    if (ta == T_QBLK && !used[ia])      begin used[ia] <= 1'b1; coins <= coins + 16'd1; end
                    else if (tb == T_QBLK && !used[ib]) begin used[ib] <= 1'b1; coins <= coins + 16'd1; end
                end else begin
                    py <= ny[10:0]; vy <= vn;
                end
            end
            st <= S_COIN;
        end
        S_COIN: begin
            if (tc == T_COIN && !used[ic]) begin used[ic] <= 1'b1; coins <= coins + 16'd1; end
            st <= S_IDLE;
        end
        default: st <= S_IDLE;
        endcase
    end
endmodule
