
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
	//wire signed [15:0] guitar_wave;
	
	sine_generator G0(phase, sine_wave);
	square_generator G1(phase, square_wave);
	triangle_generator G2(phase, triangle_wave);
	sawtooth_generator G3(phase, saw_wave);
	piano_generator G4(clk, reset, sample_tick, key_on, phase,piano_wave);
	//guitar_generator G5(clk, reset, sample_tick, key_on, phase,guitar_wave);
	
	always @(*)
		begin
		case(wave_selector)
			3'b000:wave_out = square_wave;
			3'b001:wave_out= sine_wave;
			3'b010:wave_out = triangle_wave;
			3'b011: wave_out = saw_wave;
			
			3'b100:wave_out = piano_wave;
			//3'b101:wave_out=guitar_wave;
			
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

    // =====================================================
    // 1. Piano waveform ROM (1024 samples)
    // =====================================================
    reg signed [15:0] piano_rom [0:1023];

    initial begin
        $readmemh("piano1024.hex", piano_rom);
    end

    wire [9:0] wave_address;
    assign wave_address = phase[31:22];

    wire signed [15:0] raw_piano_wave;
    assign raw_piano_wave = piano_rom[wave_address];


    // =====================================================
    // 2. Piano envelope ROM (1024 volume values)
    // =====================================================
    reg [15:0] piano_env_rom [0:1023];

    initial begin
        $readmemh("piano_env.hex", piano_env_rom);
    end

    reg [9:0] envelope_address;
    wire [15:0] envelope_value;

    assign envelope_value = piano_env_rom[envelope_address];


    // =====================================================
    // 3. Note age counter
    //    48 audio samples = 1 ms at 48 kHz
    // =====================================================
    reg [5:0] ms_divider;

    reg key_on_d;
    wire key_pressed = key_on & ~key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            key_on_d <= 1'b0;
        end
        else begin
            key_on_d <= key_on;
        end
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            envelope_address <= 10'd0;
            ms_divider      <= 6'd0;
        end

        else if (sample_tick) begin

            // New note: restart envelope
            if (key_pressed) begin
                envelope_address <= 10'd0;
                ms_divider      <= 6'd0;
            end

            // Key released: stop sound and reset envelope
            else if (!key_on) begin
                envelope_address <= 10'd0;
                ms_divider      <= 6'd0;
            end

            // Key held: advance envelope every 1 ms
            else if (ms_divider == 6'd47) begin
                ms_divider <= 6'd0;

                if (envelope_address < 10'd1023)
                    envelope_address <= envelope_address + 10'd1;
            end

            else begin
                ms_divider <= ms_divider + 6'd1;
            end
        end
    end


    // =====================================================
    // 4. Multiply waveform by envelope
    // =====================================================
    wire signed [31:0] multiplied_wave;

    assign multiplied_wave =
        raw_piano_wave * $signed({1'b0, envelope_value});


    // =====================================================
    // 5. Final piano output
    // =====================================================
    assign piano_wave = key_on ?
                       multiplied_wave >>> 15 :
                       16'sd0;

endmodule

/*
module guitar_generator (
    input  wire        clk,
    input  wire        reset,
    input  wire        sample_tick,
    input  wire        key_on,
    input  wire [31:0] phase,
    output wire signed [15:0] guitar_wave
);

    // =====================================================
    // 1. Guitar waveform ROM
    // =====================================================
    reg signed [15:0] guitar_rom [0:1023];

    initial begin
        $readmemh("guitar1024.hex", guitar_rom);
    end

    wire [9:0] wave_address;
    assign wave_address = phase[31:22];

    wire signed [15:0] raw_guitar_wave;
    assign raw_guitar_wave = guitar_rom[wave_address];


    // =====================================================
    // 2. Guitar envelope ROM
    // =====================================================
    reg [15:0] guitar_env_rom [0:1023];

    initial begin
        $readmemh("guitar_env.hex", guitar_env_rom);
    end

    reg [9:0] envelope_address;
    wire [15:0] envelope_value;

    assign envelope_value = guitar_env_rom[envelope_address];


    // =====================================================
    // 3. Envelope timing and key detection
    //    48 samples = 1 ms at 48 kHz
    // =====================================================
    reg [5:0] ms_divider;
    reg key_on_d;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            key_on_d        <= 1'b0;
            envelope_address <= 10'd0;
            ms_divider      <= 6'd0;
        end
        else begin
            // Detect key state every FPGA clock
            key_on_d <= key_on;

            // New key press: restart guitar pluck
            if (key_on && !key_on_d) begin
                envelope_address <= 10'd0;
                ms_divider      <= 6'd0;
            end

            // Key released: silence and reset envelope
            else if (!key_on) begin
                envelope_address <= 10'd0;
                ms_divider      <= 6'd0;
            end

            // Advance envelope only on audio sample ticks
            else if (sample_tick) begin
                if (ms_divider == 6'd47) begin
                    ms_divider <= 6'd0;

                    if (envelope_address < 10'd1023)
                        envelope_address <= envelope_address + 10'd1;
                end
                else begin
                    ms_divider <= ms_divider + 6'd1;
                end
            end
        end
    end


    // =====================================================
    // 4. Waveform x envelope
    // =====================================================
    wire signed [31:0] multiplied_wave;

    assign multiplied_wave =
        raw_guitar_wave * $signed({1'b0, envelope_value});


    // =====================================================
    // 5. Final guitar output
    // =====================================================
    assign guitar_wave = key_on ?
                        multiplied_wave >>> 15 :
                        16'sd0;

endmodule

*/

	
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
