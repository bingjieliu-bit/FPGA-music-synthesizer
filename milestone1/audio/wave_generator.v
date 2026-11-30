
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
    input  wire        clk,
    input  wire        reset,
    input  wire        sample_tick,
    input  wire        key_on,
    input  wire [31:0] phase,
    output wire signed [15:0] piano_wave
);

    // =========================================================
    // 512-SAMPLE PIANO WAVEFORM ROM
    // =========================================================
    reg signed [15:0] piano_rom [0:511];

    initial
        $readmemh("piano512.hex", piano_rom);

    wire [8:0] wave_address = phase[31:23];

    wire signed [15:0] raw_piano_wave =
        piano_rom[wave_address];


    // =========================================================
    // KEY PRESS DETECTION
    // =========================================================
    reg key_on_d;

    wire key_pressed = key_on & ~key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset)
            key_on_d <= 1'b0;
        else
            key_on_d <= key_on;
    end


    // =========================================================
    // ENVELOPE COUNTERS
    // =========================================================
    reg [5:0] ms_divider;
    reg [11:0] note_age;

    reg [7:0] envelope;

    // 48 sample ticks = 1 ms (assuming 48 kHz sample rate)
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            ms_divider <= 0;
            note_age   <= 0;
            envelope   <= 8'd255;
        end

        else if (sample_tick) begin

            // Restart envelope on new key press
            if (key_pressed) begin
                ms_divider <= 0;
                note_age   <= 0;
                envelope   <= 8'd255;
            end

            // Key released
            else if (!key_on) begin
                ms_divider <= 0;
                note_age   <= 0;
                envelope   <= 0;
            end

            // Count milliseconds
            else if (ms_divider == 47) begin
                ms_divider <= 0;

                if (note_age < 12'd3000)
                    note_age <= note_age + 1'b1;

                // ---------------------------------------------
                // STAGE 1: FAST INITIAL DECAY
                // 0 - 40 ms
                // ---------------------------------------------
                if (note_age < 40) begin
                    if (envelope > 3)
                        envelope <= envelope - 3;
                    else
                        envelope <= 0;
                end

                // ---------------------------------------------
                // STAGE 2: MEDIUM DECAY
                // 40 - 250 ms
                // ---------------------------------------------
                else if (note_age < 250) begin
                    if ((note_age[0] == 1'b0) && (envelope > 0))
                        envelope <= envelope - 1'b1;
                end

                // ---------------------------------------------
                // STAGE 3: SLOW DECAY
                // 250 - 1500 ms
                // ---------------------------------------------
                else if (note_age < 1500) begin
                    if (note_age[3:0] == 4'd0) begin
                        if (envelope > 0)
                            envelope <= envelope - 1'b1;
                    end
                end

                // ---------------------------------------------
                // STAGE 4: LONG TAIL
                // 1500 - 3000 ms
                // ---------------------------------------------
                else begin
                    if (note_age[5:0] == 6'd0) begin
                        if (envelope > 0)
                            envelope <= envelope - 1'b1;
                    end
                end
            end

            else begin
                ms_divider <= ms_divider + 1'b1;
            end
        end
    end


    // =========================================================
    // APPLY ENVELOPE
    // =========================================================
    wire signed [24:0] multiplied_wave;

    assign multiplied_wave =
        raw_piano_wave * $signed({1'b0, envelope});

    assign piano_wave =
        key_on ? (multiplied_wave >>> 8) : 16'sd0;

endmodule

module guitar_generator (
    input  wire        clk,
    input  wire        reset,
    input  wire        sample_tick,
    input  wire        key_on,
    input  wire [31:0] phase,
    output wire signed [15:0] guitar_wave
);

    // =========================================================
    // 512-SAMPLE GUITAR WAVEFORM ROM
    // =========================================================
    reg signed [15:0] guitar_rom [0:511];

    initial
        $readmemh("guitar512.hex", guitar_rom);

    wire [8:0] wave_address = phase[31:23];

    wire signed [15:0] raw_guitar_wave =
        guitar_rom[wave_address];


    // =========================================================
    // KEY PRESS DETECTION
    // =========================================================
    reg key_on_d;

    wire key_pressed = key_on & ~key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset)
            key_on_d <= 1'b0;
        else
            key_on_d <= key_on;
    end


    // =========================================================
    // GUITAR ENVELOPE
    // =========================================================
    reg [5:0] ms_divider;
    reg [11:0] note_age;

    reg [7:0] envelope;

    // 48 sample ticks = 1 ms at 48 kHz
    always @(posedge clk or posedge reset) begin

        if (reset) begin
            ms_divider <= 0;
            note_age   <= 0;
            envelope   <= 0;
        end

        else if (sample_tick) begin

            // New pluck: reset envelope
            if (key_pressed) begin
                ms_divider <= 0;
                note_age   <= 0;
                envelope   <= 8'd255;
            end

            // Key released
            else if (!key_on) begin
                ms_divider <= 0;
                note_age   <= 0;
                envelope   <= 0;
            end

            // 1 ms timing
            else if (ms_divider == 47) begin
                ms_divider <= 0;

                if (note_age < 3000)
                    note_age <= note_age + 1'b1;

                // ---------------------------------------------
                // STAGE 1: PLUCK / INITIAL DECAY
                // 0 - 25 ms
                // Rapidly reduce amplitude
                // ---------------------------------------------
                if (note_age < 25) begin
                    if (envelope > 4)
                        envelope <= envelope - 4;
                    else
                        envelope <= 0;
                end

                // ---------------------------------------------
                // STAGE 2: EARLY DECAY
                // 25 - 300 ms
                // Reduce amplitude every 4 ms
                // ---------------------------------------------
                else if (note_age < 300) begin
                    if (note_age[1:0] == 2'b00) begin
                        if (envelope > 0)
                            envelope <= envelope - 1'b1;
                    end
                end

                // ---------------------------------------------
                // STAGE 3: SUSTAINING STRING DECAY
                // 300 - 2000 ms
                // Reduce amplitude every 16 ms
                // ---------------------------------------------
                else if (note_age < 2000) begin
                    if (note_age[3:0] == 4'b0000) begin
                        if (envelope > 0)
                            envelope <= envelope - 1'b1;
                    end
                end

                // ---------------------------------------------
                // STAGE 4: LONG TAIL
                // 2000 - 3000 ms
                // Reduce amplitude every 64 ms
                // ---------------------------------------------
                else begin
                    if (note_age[5:0] == 6'b000000) begin
                        if (envelope > 0)
                            envelope <= envelope - 1'b1;
                    end
                end

            end

            else begin
                ms_divider <= ms_divider + 1'b1;
            end
        end
    end


    // =========================================================
    // APPLY GUITAR ENVELOPE
    // =========================================================
    wire signed [24:0] multiplied_wave;

    assign multiplied_wave =
        raw_guitar_wave * $signed({1'b0, envelope});

    assign guitar_wave =
        key_on ? (multiplied_wave >>> 8) : 16'sd0;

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
