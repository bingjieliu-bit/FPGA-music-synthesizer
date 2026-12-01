module top(CLOCK_50, KEY, SW, PS2_CLK, PS2_DAT,
					LEDR, HEX0, HEX1, HEX2, HEX3, AUD_BCLK,
	AUD_ADCLRCK,
	AUD_DACLRCK, AUD_ADCDAT,AUD_XCK,
	FPGA_I2C_SDAT,

	AUD_DACDAT,

	FPGA_I2C_SCLK, 
   VGA_R,
 VGA_G,
  VGA_B,
VGA_HS,
 VGA_VS,
VGA_BLANK_N,
 VGA_SYNC_N,
 VGA_CLK);
   input CLOCK_50;
	input [0:0] KEY;
	input [4:0] SW;
	
	inout PS2_CLK;
	inout PS2_DAT;
	
	output [6:0] HEX0, HEX1, HEX2, HEX3;
	output [9:0] LEDR;

	wire [119:0] freq_data; // 12 note * 10 bit
	wire [11:0] active_note;
	wire [1:0] octave;
	wire [2:0] drum_trigger;
	wire [2:0] drums_held;
	wire [2:0] wave_selector;

	input				AUD_ADCDAT;

// Bidirectionals
inout				AUD_BCLK;
inout				AUD_ADCLRCK;
inout				AUD_DACLRCK;

inout				FPGA_I2C_SDAT;

// Outputs
output				AUD_XCK;
output				AUD_DACDAT;

output				FPGA_I2C_SCLK;

    output [7:0] VGA_R;
    output [7:0] VGA_G;
    output [7:0] VGA_B;
    output VGA_HS;
    output VGA_VS;
    output VGA_BLANK_N;
    output VGA_SYNC_N;
    output VGA_CLK;

keyboard_to_frequency K0(
    CLOCK_50, KEY, PS2_CLK, PS2_DAT,
    LEDR, HEX0, HEX1, HEX2, HEX3,
    active_note, freq_data, drum_trigger,
    drums_held, octave, wave_selector
);

audio A0(
	// Inputs
	CLOCK_50,
	KEY,
	drum_trigger,
	active_note,

	AUD_ADCDAT,

	// Bidirectionals
	AUD_BCLK,
	AUD_ADCLRCK,
	AUD_DACLRCK,

	FPGA_I2C_SDAT,

	// Outputs
	AUD_XCK,
	AUD_DACDAT,

	FPGA_I2C_SCLK,
	wave_selector,
	freq_data
);


vga_demo V0(
		CLOCK_50,
    KEY[0],
    active_note,
    wave_selector,
	 octave,
	 drums_held,


   VGA_R,
 VGA_G,
 VGA_B,
VGA_HS,
 VGA_VS,
VGA_BLANK_N,
 VGA_SYNC_N,
 VGA_CLK
);
endmodule
