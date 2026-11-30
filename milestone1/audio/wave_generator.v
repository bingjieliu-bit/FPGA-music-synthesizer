<<<<<<< HEAD

module wave_generator(clk, reset, sample_tick, key_on, phase, wave_selector,wave_out);
    input        clk;
    input       reset;
    input       sample_tick;
    input       key_on;

	 
	 
	input [31:0] phase;
	input [2:0] wave_selector;
	output reg signed [15:0] wave_out;
	
	wire signed [15:0] sine_wave;
	wire signed [15:0] square_wave;
	wire signed [15:0] triangle_wave;
	wire signed [15:0] saw_wave;
	wire signed [15:0] piano_wave;
	wire signed [15:0] guitar_wave;
	
	sine_generator G0(phase, sine_wave);
	square_generator G1(phase, square_wave);
	triangle_generator G2(phase, triangle_wave);
	sawtooth_generator G3(phase, saw_wave);
	piano_generator G4(clk, reset, sample_tick, key_on, phase,piano_wave);
	guitar_generator G5(clk, reset, sample_tick, key_on, phase,guitar_wave);
	
	always @(*)
		begin
		case(wave_selector)
			3'b000:wave_out = square_wave;
			3'b001:wave_out= sine_wave;
			3'b010:wave_out = triangle_wave;
			3'b011: wave_out = saw_wave;
			
			3'b100:wave_out = piano_wave;
			3'b101:wave_out=guitar_wave;
			
			default:wave_out = 16'sd0;
		endcase
		end
	
endmodule

/*reference: https://miscircuitos.com/sinus-wave-generation-with-verilog-using-vivado-for-a-fpga/
reference the idea of getting pre-calculated sine values and how to read from table"sine1024.hex"*/

module sine_generator(phase,sine_wave);
	input [31:0] phase;
	output signed [15:0] sine_wave;
	
	reg signed [15:0] sine_rom[0:1023];
	initial begin
		$readmemh("sine1024.hex",sine_rom);
	end
	
	wire [9:0] address;
	assign address = phase[31:22];
	assign sine_wave = sine_rom[address];
endmodule

module square_generator(phase,square_wave);
	input [31:0] phase;
	 output signed [15:0] square_wave;

	assign square_wave = phase[31] ? 16'sd23170 : -16'sd23170;

	
endmodule

module triangle_generator(phase, triangle_wave);
    input [31:0] phase;
    output reg signed [15:0] triangle_wave;

    wire [14:0] ramp;
    assign ramp = phase[29:15];

    always @(*) begin
        case (phase[31:30])
            2'b00: triangle_wave =  $signed({1'b0, ramp});        // 0 -> +32767
            2'b01: triangle_wave =  16'sd32767 - $signed({1'b0, ramp}); // +32767 -> 0
            2'b10: triangle_wave = -$signed({1'b0, ramp});         // 0 -> -32767
            2'b11: triangle_wave = -16'sd32767 + $signed({1'b0, ramp}); // -32767 -> 0
        endcase
    end
endmodule

module sawtooth_generator(phase, sawtooth_wave);
    input [31:0] phase;
    output signed [15:0] sawtooth_wave;

    wire [14:0] ramp;
    assign ramp = phase[30:16];

    assign sawtooth_wave = phase[31] ? (-16'sd32767 + $signed({1'b0, ramp})) : $signed({1'b0, ramp});
                            
endmodule

module piano_generator (
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_tick,
    input  wire               key_on,
    input  wire        [31:0] phase,
    output wire signed [15:0] piano_wave
);

    // ---------------- table ROM: 1 M10K, 2 read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("piano_tables.hex", rom);

    reg  [8:0]  addr_a, addr_b;
    reg  [15:0] q_a, q_b;
    always @(posedge clk) begin
        q_a <= rom[addr_a];
        q_b <= rom[addr_b];
    end

    // ---------------- state ----------------
    localparam [2:0] S_IDLE = 3'd0, S_ATTACK = 3'd1, S_DECAY1 = 3'd2,
                     S_DECAY2 = 3'd3, S_RELEASE = 3'd4;

    reg  [2:0]  stage;
    reg         key_on_d, note_start, tick_d;
    reg  [31:0] phase_prev, inc, phase2;
    reg  [31:0] env;        // volume, 0 .. 2^31-1
    reg  [23:0] bright;     // brightness, 0 .. 2^24-1
    reg  [2:0]  step;
    reg  signed [15:0] b1, m1, b2, m2, bri_s, mel_s, tone, out_q;

    localparam [31:0] PEAK      = 32'h7FFF_FFFF;
    localparam [31:0] ATK_DONE  = 32'h7C00_0000;   // 97 %
    localparam [31:0] KNEE      = 32'h2666_6666;   // 30 % (-10 dB)

    // pitch range from phase increment: >= 375 Hz "high", >= 187 Hz "mid"
    wire hi  = |inc[31:25];
    wire mid = inc[24];

    // decay time constant: tau = 2^k samples (2^12 = 85 ms ... 2^18 = 5.5 s)
    reg [4:0] k;
    always @(*) begin
        case (stage)
            S_DECAY1: k = hi ? 5'd13 : 5'd14;
            S_DECAY2: k = hi ? 5'd16 : (mid ? 5'd17 : 5'd18);
            default:  k = 5'd12;                       // release (damper)
        endcase
    end

    wire [31:0] inc_now = phase - phase_prev;
    wire [31:0] env_dn  = (env >> k) + 32'd1;
    wire [31:0] env_dec = (env > env_dn) ? env - env_dn : 32'd0;
    wire [31:0] env_att = env + ((PEAK - env) >> 5);   // ~0.7 ms time constant
    wire [23:0] bri_dn  = (bright >> 13) + 24'd1;     // ~0.17 s
    wire [23:0] bri_dec = (bright > bri_dn) ? bright - bri_dn : 24'd0;

    // ---------------- arithmetic ----------------
    // two strings: 7/8 main + 1/8 detuned (gentle beating)
    wire signed [18:0] bsum = 7 * $signed({{3{b1[15]}}, b1}) + $signed({{3{b2[15]}}, b2});
    wire signed [18:0] msum = 7 * $signed({{3{m1[15]}}, m1}) + $signed({{3{m2[15]}}, m2});
    // crossfade mellow -> bright by "bright"
    wire signed [16:0] diff = $signed({bri_s[15], bri_s}) - $signed({mel_s[15], mel_s});
    wire signed [33:0] p1   = diff * $signed({1'b0, bright[23:8]});
    wire signed [16:0] tone_n = $signed({mel_s[15], mel_s}) + p1[32:16];
    // volume
    wire signed [32:0] p2   = tone * $signed({1'b0, env[30:15]});

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            stage <= S_IDLE;  key_on_d <= 1'b0;  note_start <= 1'b0;  tick_d <= 1'b0;
            phase_prev <= 32'd0;  inc <= 32'd0;  phase2 <= 32'd0;
            env <= 32'd0;  bright <= 24'd0;  step <= 3'd0;
            addr_a <= 9'd0;  addr_b <= 9'd256;
            b1 <= 16'sd0; m1 <= 16'sd0; b2 <= 16'sd0; m2 <= 16'sd0;
            bri_s <= 16'sd0; mel_s <= 16'sd0; tone <= 16'sd0; out_q <= 16'sd0;
        end
        else begin
            key_on_d <= key_on;
            tick_d   <= sample_tick;      // NCO phase is updated by now

            // ---------- once per audio sample ----------
            if (tick_d) begin
                phase_prev <= phase;
                if (inc_now != 32'd0) inc <= inc_now;

                if (note_start) begin
                    note_start <= 1'b0;
                    stage      <= S_ATTACK;
                    bright     <= 24'hFF_FFFF;
                    phase2     <= phase;                       // strings start together
                end
                else begin
                    phase2 <= phase2 + inc_now + (inc_now >> 9);    // +3.4 cents (C4 beats ~0.5 Hz)
                    bright <= bri_dec;


                    case (stage)
                        S_ATTACK: begin
                            env <= env_att;
                            if (env_att >= ATK_DONE) stage <= S_DECAY1;
                        end
                        S_DECAY1: begin
                            env <= env_dec;
                            if (env_dec < KNEE) stage <= S_DECAY2;
                        end
                        S_DECAY2:  env <= env_dec;
                        S_RELEASE: begin
                            env <= env_dec;
                            if (env_dec == 32'd0) stage <= S_IDLE;
                        end
                        default:   env <= 32'd0;
                    endcase

                    // key let go -> damper (overrides any stage change above)
                    if (!key_on && stage != S_IDLE && stage != S_RELEASE)
                        stage <= S_RELEASE;
                end
                step <= 3'd1;
            end

            // new key press (checked every clock, used at next sample)
            if (key_on && !key_on_d) note_start <= 1'b1;

            // ---------- sample pipeline ----------
            case (step)
                3'd1: begin addr_a <= {1'b0, phase[31:24]};  addr_b <= {1'b1, phase[31:24]};  step <= 3'd2; end
                3'd2: begin addr_a <= {1'b0, phase2[31:24]}; addr_b <= {1'b1, phase2[31:24]}; step <= 3'd3; end
                3'd3: begin b1 <= q_a; m1 <= q_b; step <= 3'd4; end
                3'd4: begin b2 <= q_a; m2 <= q_b; step <= 3'd5; end
                3'd5: begin bri_s <= bsum[18:3]; mel_s <= msum[18:3]; step <= 3'd6; end
                3'd6: begin tone <= tone_n[15:0]; step <= 3'd7; end
                3'd7: begin out_q <= p2[31:16]; step <= 3'd0; end
                default: ;
            endcase
        end
    end

    assign piano_wave = out_q;

endmodule

module guitar_generator (
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_tick,
    input  wire               key_on,
    input  wire        [31:0] phase,
    output wire signed [15:0] guitar_wave
);

    // ---------------- combined ROM: 1 M10K, two read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("guitar_combo.hex", rom);

    reg [7:0]  env_addr;
    reg [15:0] wave_q, env_q;
    always @(posedge clk) wave_q <= rom[{1'b0, phase[31:24]}];  // waveform
    always @(posedge clk) env_q  <= rom[{1'b1, env_addr}];      // envelope

    // ---------------- envelope timing: 1 point per 4 ms ----------------
    reg [7:0] div;
    reg       key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            key_on_d <= 1'b0;
            env_addr <= 8'd0;
            div      <= 8'd0;
        end
        else begin
            key_on_d <= key_on;
            if ((key_on && !key_on_d) || !key_on) begin   // new pluck or released
                env_addr <= 8'd0;
                div      <= 8'd0;
            end
            else if (sample_tick) begin
                if (div == 8'd191) begin
                    div <= 8'd0;
                    if (env_addr != 8'd255) env_addr <= env_addr + 8'd1;
                end
                else
                    div <= div + 8'd1;
            end
        end
    end

    // ---------------- envelope smoothing (one-pole, ~0.3 ms) ----------------
    reg  [15:0] env_s;
    wire signed [16:0] env_diff = $signed({1'b0, env_q}) - $signed({1'b0, env_s});

    always @(posedge clk or posedge reset) begin
        if (reset)
            env_s <= 16'd0;
        else if (!key_on)
            env_s <= 16'd0;
        else if (sample_tick)
            env_s <= env_s + {{4{env_diff[16]}}, env_diff[15:4]};   // += diff/16
    end

    // ---------------- waveform x envelope ----------------
    wire signed [32:0] product = $signed(wave_q) * $signed({1'b0, env_s});

    reg signed [15:0] out_q;
    always @(posedge clk)
        out_q <= key_on ? product[30:15] : 16'sd0;

    assign guitar_wave = out_q;

endmodule






	
module wave_adder (w0,w1,w2,w3,w4,w5,w6,w7,w8,w9,w10,w11,count, final_wave);
	input signed [15:0] w0,w1,w2,w3,w4,w5,w6,w7,w8,w9,w10,w11;
	input [3:0] count;
	output reg signed[15:0] final_wave;
	reg signed [19:0] sum;
	reg signed [19:0] divisor;
	always @(*) begin

		  
		 sum = {{4{w0[15]}},w0} +
				{{4{w1[15]}},w1} +
				{{4{w2[15]}},w2} +
				{{4{w3[15]}},w3} +
				{{4{w4[15]}},w4} +
				{{4{w5[15]}},w5} +
				{{4{w6[15]}},w6} +
				{{4{w7[15]}},w7} +
				{{4{w8[15]}},w8} +
				{{4{w9[15]}},w9} +
				{{4{w10[15]}},w10} +
				{{4{w11[15]}},w11};
			   divisor = {16'd0, count};
		   if (count != 4'd0)
            final_wave = sum / divisor;
        else
            final_wave = 16'sd0;

	end
endmodule
=======

module wave_generator(clk, reset, sample_tick, key_on, phase, wave_selector,wave_out);
    input        clk;
    input       reset;
    input       sample_tick;
    input       key_on;

	 
	 
	input [31:0] phase;
	input [2:0] wave_selector;
	output reg signed [15:0] wave_out;
	
	wire signed [15:0] sine_wave;
	wire signed [15:0] square_wave;
	wire signed [15:0] triangle_wave;
	wire signed [15:0] saw_wave;
	wire signed [15:0] piano_wave;
	wire signed [15:0] guitar_wave;
	
	sine_generator G0(phase, sine_wave);
	square_generator G1(phase, square_wave);
	triangle_generator G2(phase, triangle_wave);
	sawtooth_generator G3(phase, saw_wave);
	piano_generator G4(clk, reset, sample_tick, key_on, phase,piano_wave);
	guitar_generator G5(clk, reset, sample_tick, key_on, phase,guitar_wave);
	
	always @(*)
		begin
		case(wave_selector)
			3'b000:wave_out = square_wave;
			3'b001:wave_out= sine_wave;
			3'b010:wave_out = triangle_wave;
			3'b011: wave_out = saw_wave;
			
			3'b100:wave_out = piano_wave;
			3'b101:wave_out=guitar_wave;
			
			default:wave_out = 16'sd0;
		endcase
		end
	
endmodule

/*reference: https://miscircuitos.com/sinus-wave-generation-with-verilog-using-vivado-for-a-fpga/
reference the idea of getting pre-calculated sine values and how to read from table"sine1024.hex"*/

module sine_generator(phase,sine_wave);
	input [31:0] phase;
	output signed [15:0] sine_wave;
	
	reg signed [15:0] sine_rom[0:1023];
	initial begin
		$readmemh("sine1024.hex",sine_rom);
	end
	
	wire [9:0] address;
	assign address = phase[31:22];
	assign sine_wave = sine_rom[address];
endmodule

module square_generator(phase,square_wave);
	input [31:0] phase;
	 output signed [15:0] square_wave;

	assign square_wave = phase[31] ? 16'sd23170 : -16'sd23170;

	
endmodule

module triangle_generator(phase, triangle_wave);
    input [31:0] phase;
    output reg signed [15:0] triangle_wave;

    wire [14:0] ramp;
    assign ramp = phase[29:15];

    always @(*) begin
        case (phase[31:30])
            2'b00: triangle_wave =  $signed({1'b0, ramp});        // 0 -> +32767
            2'b01: triangle_wave =  16'sd32767 - $signed({1'b0, ramp}); // +32767 -> 0
            2'b10: triangle_wave = -$signed({1'b0, ramp});         // 0 -> -32767
            2'b11: triangle_wave = -16'sd32767 + $signed({1'b0, ramp}); // -32767 -> 0
        endcase
    end
endmodule

module sawtooth_generator(phase, sawtooth_wave);
    input [31:0] phase;
    output signed [15:0] sawtooth_wave;

    wire [14:0] ramp;
    assign ramp = phase[30:16];

    assign sawtooth_wave = phase[31] ? (-16'sd32767 + $signed({1'b0, ramp})) : $signed({1'b0, ramp});
                            
endmodule

module piano_generator (
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_tick,
    input  wire               key_on,
    input  wire        [31:0] phase,
    output wire signed [15:0] piano_wave
);

<<<<<<< HEAD
    // ---------------- table ROM: 1 M10K, 2 read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("piano_tables.hex", rom);

    reg  [8:0]  addr_a, addr_b;
    reg  [15:0] q_a, q_b;
    always @(posedge clk) begin
        q_a <= rom[addr_a];
        q_b <= rom[addr_b];
    end

    // ---------------- state ----------------
    localparam [2:0] S_IDLE = 3'd0, S_ATTACK = 3'd1, S_DECAY1 = 3'd2,
                     S_DECAY2 = 3'd3, S_RELEASE = 3'd4;

    reg  [2:0]  stage;
    reg         key_on_d, note_start, tick_d;
    reg  [31:0] phase_prev, inc, phase2;
    reg  [31:0] env;        // volume, 0 .. 2^31-1
    reg  [23:0] bright;     // brightness, 0 .. 2^24-1
    reg  [2:0]  step;
    reg  signed [15:0] b1, m1, b2, m2, bri_s, mel_s, tone, out_q;

    localparam [31:0] PEAK      = 32'h7FFF_FFFF;
    localparam [31:0] ATK_DONE  = 32'h7C00_0000;   // 97 %
    localparam [31:0] KNEE      = 32'h2666_6666;   // 30 % (-10 dB)

    // pitch range from phase increment: >= 375 Hz "high", >= 187 Hz "mid"
    wire hi  = |inc[31:25];
    wire mid = inc[24];

    // decay time constant: tau = 2^k samples (2^12 = 85 ms ... 2^18 = 5.5 s)
    reg [4:0] k;
    always @(*) begin
        case (stage)
            S_DECAY1: k = hi ? 5'd13 : 5'd14;
            S_DECAY2: k = hi ? 5'd16 : (mid ? 5'd17 : 5'd18);
            default:  k = 5'd12;                       // release (damper)
        endcase
    end

    wire [31:0] inc_now = phase - phase_prev;
    wire [31:0] env_dn  = (env >> k) + 32'd1;
    wire [31:0] env_dec = (env > env_dn) ? env - env_dn : 32'd0;
    wire [31:0] env_att = env + ((PEAK - env) >> 5);   // ~0.7 ms time constant
    wire [23:0] bri_dn  = (bright >> 13) + 24'd1;     // ~0.17 s
    wire [23:0] bri_dec = (bright > bri_dn) ? bright - bri_dn : 24'd0;

    // ---------------- arithmetic ----------------
    // two strings: 7/8 main + 1/8 detuned (gentle beating)
    wire signed [18:0] bsum = 7 * $signed({{3{b1[15]}}, b1}) + $signed({{3{b2[15]}}, b2});
    wire signed [18:0] msum = 7 * $signed({{3{m1[15]}}, m1}) + $signed({{3{m2[15]}}, m2});
    // crossfade mellow -> bright by "bright"
    wire signed [16:0] diff = $signed({bri_s[15], bri_s}) - $signed({mel_s[15], mel_s});
    wire signed [33:0] p1   = diff * $signed({1'b0, bright[23:8]});
    wire signed [16:0] tone_n = $signed({mel_s[15], mel_s}) + p1[32:16];
    // volume
    wire signed [32:0] p2   = tone * $signed({1'b0, env[30:15]});

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            stage <= S_IDLE;  key_on_d <= 1'b0;  note_start <= 1'b0;  tick_d <= 1'b0;
            phase_prev <= 32'd0;  inc <= 32'd0;  phase2 <= 32'd0;
            env <= 32'd0;  bright <= 24'd0;  step <= 3'd0;
            addr_a <= 9'd0;  addr_b <= 9'd256;
            b1 <= 16'sd0; m1 <= 16'sd0; b2 <= 16'sd0; m2 <= 16'sd0;
            bri_s <= 16'sd0; mel_s <= 16'sd0; tone <= 16'sd0; out_q <= 16'sd0;
        end
        else begin
            key_on_d <= key_on;
            tick_d   <= sample_tick;      // NCO phase is updated by now

            // ---------- once per audio sample ----------
            if (tick_d) begin
                phase_prev <= phase;
                if (inc_now != 32'd0) inc <= inc_now;

                if (note_start) begin
                    note_start <= 1'b0;
                    stage      <= S_ATTACK;
                    bright     <= 24'hFF_FFFF;
                    phase2     <= phase;                       // strings start together
                end
                else begin
                    phase2 <= phase2 + inc_now + (inc_now >> 9);    // +3.4 cents (C4 beats ~0.5 Hz)
                    bright <= bri_dec;


                    case (stage)
                        S_ATTACK: begin
                            env <= env_att;
                            if (env_att >= ATK_DONE) stage <= S_DECAY1;
                        end
                        S_DECAY1: begin
                            env <= env_dec;
                            if (env_dec < KNEE) stage <= S_DECAY2;
                        end
                        S_DECAY2:  env <= env_dec;
                        S_RELEASE: begin
                            env <= env_dec;
                            if (env_dec == 32'd0) stage <= S_IDLE;
                        end
                        default:   env <= 32'd0;
                    endcase

                    // key let go -> damper (overrides any stage change above)
                    if (!key_on && stage != S_IDLE && stage != S_RELEASE)
                        stage <= S_RELEASE;
                end
                step <= 3'd1;
            end

            // new key press (checked every clock, used at next sample)
            if (key_on && !key_on_d) note_start <= 1'b1;

            // ---------- sample pipeline ----------
            case (step)
                3'd1: begin addr_a <= {1'b0, phase[31:24]};  addr_b <= {1'b1, phase[31:24]};  step <= 3'd2; end
                3'd2: begin addr_a <= {1'b0, phase2[31:24]}; addr_b <= {1'b1, phase2[31:24]}; step <= 3'd3; end
                3'd3: begin b1 <= q_a; m1 <= q_b; step <= 3'd4; end
                3'd4: begin b2 <= q_a; m2 <= q_b; step <= 3'd5; end
                3'd5: begin bri_s <= bsum[18:3]; mel_s <= msum[18:3]; step <= 3'd6; end
                3'd6: begin tone <= tone_n[15:0]; step <= 3'd7; end
                3'd7: begin out_q <= p2[31:16]; step <= 3'd0; end
                default: ;
            endcase
        end
    end

    assign piano_wave = out_q;

endmodule

module guitar_generator (
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_tick,
    input  wire               key_on,
    input  wire        [31:0] phase,
    output wire signed [15:0] guitar_wave
);

    // ---------------- combined ROM: 1 M10K, two read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("guitar_combo.hex", rom);

    reg [7:0]  env_addr;
    reg [15:0] wave_q, env_q;
    always @(posedge clk) wave_q <= rom[{1'b0, phase[31:24]}];  // waveform
    always @(posedge clk) env_q  <= rom[{1'b1, env_addr}];      // envelope

    // ---------------- envelope timing: 1 point per 4 ms ----------------
=======
    // ---------------- combined ROM: 1 M10K, two read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("piano_combo.hex", rom);

    reg [7:0]  env_addr;
    reg [15:0] wave_q, env_q;
    always @(posedge clk) wave_q <= rom[{1'b0, phase[31:24]}];  // waveform
    always @(posedge clk) env_q  <= rom[{1'b1, env_addr}];      // envelope

    // ---------------- envelope timing: 1 point per 4 ms ----------------
    // 4 ms = 192 samples at 48 kHz
>>>>>>> adadef8d1e0f3de76b60712cfb92a296ed50261c
    reg [7:0] div;
    reg       key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            key_on_d <= 1'b0;
            env_addr <= 8'd0;
            div      <= 8'd0;
        end
        else begin
            key_on_d <= key_on;
<<<<<<< HEAD
=======
            if ((key_on && !key_on_d) || !key_on) begin   // new note or released
                env_addr <= 8'd0;
                div      <= 8'd0;
            end
            else if (sample_tick) begin
                if (div == 8'd191) begin
                    div <= 8'd0;
                    if (env_addr != 8'd255) env_addr <= env_addr + 8'd1;
                end
                else
                    div <= div + 8'd1;
            end
        end
    end

    // ---------------- envelope smoothing (one-pole, ~0.3 ms) ----------------
    reg  [15:0] env_s;
    wire signed [16:0] env_diff = $signed({1'b0, env_q}) - $signed({1'b0, env_s});

    always @(posedge clk or posedge reset) begin
        if (reset)
            env_s <= 16'd0;
        else if (!key_on)
            env_s <= 16'd0;
        else if (sample_tick)
            env_s <= env_s + {{4{env_diff[16]}}, env_diff[15:4]};   // += diff/16
    end

    // ---------------- waveform x envelope ----------------
    wire signed [32:0] product = $signed(wave_q) * $signed({1'b0, env_s});

    reg signed [15:0] out_q;
    always @(posedge clk)
        out_q <= key_on ? product[30:15] : 16'sd0;

    assign piano_wave = out_q;

endmodule


module guitar_generator (
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_tick,
    input  wire               key_on,
    input  wire        [31:0] phase,
    output wire signed [15:0] guitar_wave
);

    // ---------------- combined ROM: 1 M10K, two read ports ----------------
    (* romstyle = "M10K" *) reg [15:0] rom [0:511];
    initial $readmemh("guitar_combo.hex", rom);

    reg [7:0]  env_addr;
    reg [15:0] wave_q, env_q;
    always @(posedge clk) wave_q <= rom[{1'b0, phase[31:24]}];  // waveform
    always @(posedge clk) env_q  <= rom[{1'b1, env_addr}];      // envelope

    // ---------------- envelope timing: 1 point per 4 ms ----------------
    reg [7:0] div;
    reg       key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            key_on_d <= 1'b0;
            env_addr <= 8'd0;
            div      <= 8'd0;
        end
        else begin
            key_on_d <= key_on;
>>>>>>> adadef8d1e0f3de76b60712cfb92a296ed50261c
            if ((key_on && !key_on_d) || !key_on) begin   // new pluck or released
                env_addr <= 8'd0;
                div      <= 8'd0;
            end
            else if (sample_tick) begin
                if (div == 8'd191) begin
                    div <= 8'd0;
                    if (env_addr != 8'd255) env_addr <= env_addr + 8'd1;
                end
                else
                    div <= div + 8'd1;
            end
        end
    end

    // ---------------- envelope smoothing (one-pole, ~0.3 ms) ----------------
    reg  [15:0] env_s;
    wire signed [16:0] env_diff = $signed({1'b0, env_q}) - $signed({1'b0, env_s});

    always @(posedge clk or posedge reset) begin
        if (reset)
            env_s <= 16'd0;
        else if (!key_on)
            env_s <= 16'd0;
        else if (sample_tick)
            env_s <= env_s + {{4{env_diff[16]}}, env_diff[15:4]};   // += diff/16
    end

    // ---------------- waveform x envelope ----------------
    wire signed [32:0] product = $signed(wave_q) * $signed({1'b0, env_s});

    reg signed [15:0] out_q;
    always @(posedge clk)
        out_q <= key_on ? product[30:15] : 16'sd0;

    assign guitar_wave = out_q;

endmodule






	
module wave_adder (w0,w1,w2,w3,w4,w5,w6,w7,w8,w9,w10,w11,count, final_wave);
	input signed [15:0] w0,w1,w2,w3,w4,w5,w6,w7,w8,w9,w10,w11;
	input [3:0] count;
	output reg signed[15:0] final_wave;
	reg signed [19:0] sum;
	reg signed [19:0] divisor;
	always @(*) begin

		  
		 sum = {{4{w0[15]}},w0} +
				{{4{w1[15]}},w1} +
				{{4{w2[15]}},w2} +
				{{4{w3[15]}},w3} +
				{{4{w4[15]}},w4} +
				{{4{w5[15]}},w5} +
				{{4{w6[15]}},w6} +
				{{4{w7[15]}},w7} +
				{{4{w8[15]}},w8} +
				{{4{w9[15]}},w9} +
				{{4{w10[15]}},w10} +
				{{4{w11[15]}},w11};
			   divisor = {16'd0, count};
		   if (count != 4'd0)
            final_wave = sum / divisor;
        else
            final_wave = 16'sd0;

	end
endmodule
>>>>>>> 44d751e72db3d549a06cf40c879edd0e5a61c943
