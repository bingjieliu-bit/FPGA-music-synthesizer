module vga_demo (
    input wire CLOCK_50,
    input wire Resetn,
    input wire [11:0] notes,
    input wire [2:0] waveform_sele,
    input wire [1:0] octave,
    input wire [2:0] drum_trigger,

    output wire [7:0] VGA_R,
    output wire [7:0] VGA_G,
    output wire [7:0] VGA_B,
    output wire VGA_HS,
    output wire VGA_VS,
    output wire VGA_BLANK_N,
    output wire VGA_SYNC_N,
    output wire VGA_CLK
);

    //================================================
    // Drawing module outputs
    //================================================

    wire [9:0] note_x, drum_x, wave_x, octave_x;
    wire [8:0] note_y, drum_y, wave_y, octave_y;
    wire [8:0] note_color, drum_color, wave_color, octave_color;

    wire note_active, drum_active, wave_active, octave_active;

    // Pending updates
    wire note_pending, drum_pending;
    wire wave_pending, octave_pending;

    // Drawing enables
    reg note_enable;
    reg drum_enable;
    reg wave_enable;
    reg octave_enable;

    // Drawing bus
    wire [9:0] draw_x;
    wire [8:0] draw_y;
    wire [8:0] draw_color;
    wire draw_write;

    //================================================
    // Alternating turn control: Note / Drum
    //================================================

    reg note_turn;
    reg previous_note_active;
    reg previous_drum_active;

    always @(posedge CLOCK_50) begin
        if (!Resetn) begin
            note_turn <= 1'b1;
            previous_note_active <= 1'b0;
            previous_drum_active <= 1'b0;
        end
        else begin
            previous_note_active <= note_active;
            previous_drum_active <= drum_active;

            // A completed note scan hands the next turn to drum
            if (previous_note_active && !note_active)
                note_turn <= 1'b0;

            // A completed drum scan hands the next turn to note
            if (previous_drum_active && !drum_active)
                note_turn <= 1'b1;
        end
    end

    //================================================
    // Arbitration
    //================================================


always @(*) begin

    note_enable   = 1'b0;
    drum_enable   = 1'b0;
    wave_enable   = 1'b0;
    octave_enable = 1'b0;

    //================================================
    // 1. ACTIVE SCAN MUST ALWAYS FINISH
    //================================================
    if (note_active) begin
        note_enable = 1'b1;
    end

    else if (drum_active) begin
        drum_enable = 1'b1;
    end

    //================================================
    // 2. Note / Drum pending arbitration
    //================================================
    else if (note_pending && drum_pending) begin
        if (note_turn)
            note_enable = 1'b1;
        else
            drum_enable = 1'b1;
    end

    else if (note_pending) begin
        note_enable = 1'b1;
    end

    else if (drum_pending) begin
        drum_enable = 1'b1;
    end

    //================================================
    // 3. Waveform
    //================================================
    else if (wave_pending || wave_active) begin
        wave_enable = 1'b1;
    end

    //================================================
    // 4. Octave
    //================================================
    else if (octave_pending || octave_active) begin
        octave_enable = 1'b1;
    end

end

    //================================================
    // Note drawing
    //================================================

    note_draw ND (
        .Clock(CLOCK_50),
        .Resetn(Resetn),
        .scan_enable(note_enable),
        .notes(notes),
        .VGA_x(note_x),
        .VGA_y(note_y),
        .VGA_color(note_color),
        .scan_active(note_active),
        .scan_pending(note_pending)
    );

    //================================================
    // Drum drawing
    //================================================

    drum_draw DD (
        .Clock(CLOCK_50),
        .Resetn(Resetn),
        .scan_enable(drum_enable),
        .drum(drum_trigger),
        .VGA_x(drum_x),
        .VGA_y(drum_y),
        .VGA_color(drum_color),
        .scan_active(drum_active),
        .scan_pending(drum_pending)
    );

    //================================================
    // Waveform drawing
    //================================================

    waveform_draw WD (
        .Clock(CLOCK_50),
        .Resetn(Resetn),
        .scan_enable(wave_enable),
        .waveform(waveform_sele),
        .VGA_x(wave_x),
        .VGA_y(wave_y),
        .VGA_color(wave_color),
        .scan_active(wave_active),
        .scan_pending(wave_pending)
    );

    //================================================
    // Octave drawing
    //================================================

    octave_draw OD (
        .Clock(CLOCK_50),
        .Resetn(Resetn),
        .scan_enable(octave_enable),
        .octave(octave),
        .VGA_x(octave_x),
        .VGA_y(octave_y),
        .VGA_color(octave_color),
        .scan_active(octave_active),
        .scan_pending(octave_pending)
    );

    //================================================
    // VGA drawing bus priority
    //
    // Note > Drum > Waveform > Octave
    //================================================

    assign draw_x =
        note_active   ? note_x   :
        drum_active   ? drum_x   :
        wave_active  ? wave_x  :
        octave_x;

    assign draw_y =
        note_active   ? note_y   :
        drum_active   ? drum_y   :
        wave_active  ? wave_y  :
        octave_y;

    assign draw_color =
        note_active   ? note_color   :
        drum_active   ? drum_color   :
        wave_active  ? wave_color  :
        octave_color;

    assign draw_write =
        note_active |
        drum_active |
        wave_active |
        octave_active;

    //================================================
    // VGA Adapter
    //================================================

    vga_adapter VGA (
        .resetn(Resetn),
        .clock(CLOCK_50),
        .color(draw_color),
        .x(draw_x),
        .y(draw_y),
        .write(draw_write),

        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK)
    );

    defparam VGA.BACKGROUND_IMAGE = "./MIF/bmp_640_9.mif";

endmodule

//octave drawm
module octave_draw(Clock, Resetn, scan_enable, octave, VGA_x, VGA_y, VGA_color, scan_active, scan_pending);

    input Clock;
    input Resetn;
    input scan_enable;
    input [1:0] octave;
    output scan_pending;

    output reg [9:0] VGA_x;
    output reg [8:0] VGA_y;
    output reg [8:0] VGA_color;
    output reg scan_active;

    // Selected and background colors
    localparam OCTAVE_GREEN = 9'b011_111_011;
    localparam OCTAVE_BACKGROUND = 9'b000_000_001;

    reg [1:0] displayed_selection;
    reg [1:0] desired_selection;

    // Update desired octave
    always @(posedge Clock) begin
        if (!Resetn)
            desired_selection <= 2'b00;
        else
            desired_selection <= octave;
    end

    assign scan_pending = (displayed_selection != desired_selection);

    reg scan_restore;
    reg [1:0] scan_id;

    reg [4:0] XC;       // 0-19
    reg [4:0] YC;       // 0-19
    reg [4:0] scan_width;
    reg [4:0] scan_height;

    reg [9:0] selection_x;
    reg [8:0] selection_y;

    // Determine position of the octave indicator
    always @(*) begin
        selection_x = 10'd0;
        selection_y = 9'd0;

        scan_width  = 5'd20;
        scan_height = 5'd20;

        case (scan_id)
            2'b01: begin
                selection_x = 10'd342;  // Octave 3
                selection_y = 9'd206;
            end

            2'b00: begin
                selection_x = 10'd452;  // Octave 4
                selection_y = 9'd206;
            end

            2'b10: begin
                selection_x = 10'd562;  // Octave 5
                selection_y = 9'd206;
            end

            default: begin
                selection_x = 10'd0;
                selection_y = 9'd0;
                scan_width  = 5'd0;
                scan_height = 5'd0;
            end
        endcase
    end

    reg [8:0] pixel_color;

    // Pixel output
    always @(*) begin
        VGA_x = 10'd0;
        VGA_y = 9'd0;
        VGA_color = 9'd0;
        pixel_color = 9'd0;

        if (scan_active) begin
            VGA_x = selection_x + XC;
            VGA_y = selection_y + YC;

            if (scan_restore)
                pixel_color = OCTAVE_BACKGROUND;
            else
                pixel_color = OCTAVE_GREEN;

            VGA_color = pixel_color;
        end
    end

    // Octave selection scan FSM
    always @(posedge Clock) begin
        if (!Resetn) begin
            scan_active <= 1'b0;
            scan_restore <= 1'b0;

            scan_id <= 2'b00;
            XC <= 5'd0;
            YC <= 5'd0;

            displayed_selection <= 2'b00;

        end else begin

            if (!scan_active) begin
                XC <= 5'd0;
                YC <= 5'd0;

                if (displayed_selection != desired_selection) begin

                    // Erase previous octave indicator
                    if (displayed_selection != 2'b11) begin
                        scan_id <= displayed_selection;
                        scan_restore <= 1'b1;
                    end

                    // Draw new octave indicator
                    else if (desired_selection != 2'b11) begin
                        scan_id <= desired_selection;
                        scan_restore <= 1'b0;
                    end

                    scan_active <= 1'b1;
                end

            end else begin

                // Finished scanning the 20x20 square
                if ((XC == scan_width - 1) &&
                    (YC == scan_height - 1)) begin

                    scan_active <= 1'b0;
                    XC <= 5'd0;
                    YC <= 5'd0;

                    if (scan_restore)
                        displayed_selection <= 2'b11;
                    else
                        displayed_selection <= scan_id;

                end

                else if (XC == scan_width - 1) begin
                    XC <= 5'd0;
                    YC <= YC + 1'b1;
                end

                else if (scan_enable) begin
                    XC <= XC + 1'b1;
                end
            end
        end
    end

endmodule


//waveform draw
module waveform_draw (Clock, Resetn, scan_enable, waveform, VGA_x,VGA_y,VGA_color,scan_active,scan_pending);
    input Clock;
    input Resetn;
    input scan_enable;
    input [2:0] waveform;
    output scan_pending;
    output reg [9:0] VGA_x;
    output reg [8:0] VGA_y;
    output reg [8:0] VGA_color;
    output reg scan_active;


    localparam BAR_BACKGROUND = 9'b000_000_000;
	 
	reg [2:0] displayed_selection;
	reg [2:0] desired_selection;
	
		//reset 
	always @(posedge Clock) begin
		 if (!Resetn) begin
			  desired_selection <= 3'd0;
		 end
		 else begin
			  case (waveform)
					3'b000: desired_selection <= 3'd1; // Square
					3'b001: desired_selection <= 3'd2; // Sine
					3'b010: desired_selection <= 3'd3; // Triangle
					3'b011: desired_selection <= 3'd4; // Saw
					3'b100: desired_selection <= 3'd5; // Piano
					3'b101: desired_selection <= 3'd6; // Guitar

					// No waveform selected
					3'b110,
					3'b111: desired_selection <= 3'd0;

					default: desired_selection <= 3'd0;
			  endcase
		 end
	end
		 

    assign scan_pending = (displayed_selection != desired_selection);

    reg scan_restore; 
    reg [2:0] scan_id;
    reg [5:0] XC;//counterX
    reg [4:0] YC;//counterY
    reg [5:0] scan_width;
    reg [4:0] scan_height;
    reg selection_is_circle;

    reg [9:0] selection_x;
    reg [8:0] selection_y;
    always @(*) begin
        selection_x = 10'd0;
        selection_y = 9'd0;
        scan_width = 6'd60; //for basic waves
        scan_height = 5'd10;
        selection_is_circle = 1'b0;
        case (scan_id)
            3'd1: begin selection_x=10'd390; selection_y=9'd28; end // Square
            3'd2: begin selection_x=10'd308; selection_y=9'd28; end // Sine
            3'd3: begin selection_x=10'd554; selection_y=9'd28; end // Triangle
            3'd4: begin selection_x=10'd472; selection_y=9'd28; end // Saw
            3'd5: begin selection_x=10'd426; selection_y=9'd118; scan_width=6'd22; scan_height=5'd22; selection_is_circle=1'b1; end // Piano
            3'd6: begin selection_x=10'd594; selection_y=9'd118; scan_width=6'd22; scan_height=5'd22; selection_is_circle=1'b1; end // Guitar
            default: begin selection_x=10'd0; selection_y=9'd0;scan_width  = 6'd0;scan_height = 5'd0;end
        endcase
    end


    wire [8:0] circle_address = (YC * 22) + XC;
    wire [8:0] circle_color, background_color;
    obj_circle22_mem CROM (.address(circle_address), .clock(Clock), .q(circle_color));
    background_mem BROM (.address(circle_address), .clock(Clock), .q(background_color));
	


    reg [8:0] pixel_color;
	reg bar_border;
    always @(*) begin
        VGA_x = 10'd0;
        VGA_y = 9'd0;
        VGA_color = 9'd0;
        pixel_color = 9'd0;
		  bar_border = 1'b0;

        if (scan_active) begin
            VGA_x = selection_x + XC;
            VGA_y = selection_y + YC;

            if (selection_is_circle) begin
                if (scan_restore) begin
                    pixel_color = background_color;
                end 
					 else begin
                    pixel_color = circle_color;
                end
            end 
				else begin
                if (scan_restore) begin
                    pixel_color = BAR_BACKGROUND;
                end 
					 else begin
						 bar_border = (XC<2)||(XC>58)||(YC<2)||(YC>=8);
                    pixel_color = bar_border ? 9'h12F : 9'b011_111_011;//green(109, 255, 109)
                end
            end

            VGA_color = pixel_color;
        end
    end


  
    
    // Waveform scan FSM
    always @(posedge Clock) begin
        if (!Resetn) begin
            scan_active <= 1'b0;
            scan_restore <= 1'b0;
            scan_id <= 3'd0;
            XC <= 6'd0;
            YC <= 5'd0;
            displayed_selection <= 3'd0;
        end else begin
            if (!scan_active) begin
                XC <= 6'd0;
                YC <= 5'd0;

                if (displayed_selection != desired_selection) begin
                    if (displayed_selection != 0) begin
                        scan_id <= displayed_selection;
                        scan_restore <= 1'b1; // erase old selector
                    end 
						  else if (desired_selection != 0) begin
                        scan_id <= desired_selection;
                        scan_restore <= 1'b0; // draw new selector
                    end

                    scan_active <= 1'b1;
                end
            end 
				else begin
                if ((XC == scan_width-1) &&(YC == scan_height-1)) begin

                    scan_active <= 1'b0;
                    XC <= 6'd0;
                    YC <= 5'd0;

                    if (scan_restore)
                        displayed_selection <= 3'd0;
                    else
                        displayed_selection <= scan_id;

                end 
					 else if (XC == scan_width-1) begin
                    XC <= 6'd0;
                    YC <= YC + 1'b1;
                end 
					 else if (scan_enable) begin
                    XC <= XC + 1'b1;
                end
            end
        end
    end

endmodule

//note draw
module note_draw (Clock, Resetn, scan_enable, notes, VGA_x, VGA_y, VGA_color,scan_active,scan_pending);
    input Clock;
    input Resetn;
    input scan_enable;
    input [11:0] notes;
    output scan_pending;
    output reg [9:0] VGA_x;
    output reg [8:0] VGA_y;
    output reg [8:0] VGA_color;
    output reg scan_active;

  
    localparam WHITE_KEY_BACKGROUND = 9'b011_011_100;
	
	 
    reg [11:0] displayed_notes;
    reg [11:0] desired_notes;
    always @(posedge Clock) begin
        if (!Resetn) begin
            desired_notes <= 12'b0;
        end else begin
            desired_notes <= notes;
        end
    end



    reg scan_restore;
    reg [3:0] scan_id;
    reg [5:0] XC;
    reg [4:0] YC;

    reg note_mismatch;
    reg [3:0] next_note;
    always @(*) begin
        note_mismatch = 1'b1;
        next_note = 4'd0;
        if      (desired_notes[0]  != displayed_notes[0])  next_note = 4'd0;
        else if (desired_notes[1]  != displayed_notes[1])  next_note = 4'd1;
        else if (desired_notes[2]  != displayed_notes[2])  next_note = 4'd2;
        else if (desired_notes[3]  != displayed_notes[3])  next_note = 4'd3;
        else if (desired_notes[4]  != displayed_notes[4])  next_note = 4'd4;
        else if (desired_notes[5]  != displayed_notes[5])  next_note = 4'd5;
        else if (desired_notes[6]  != displayed_notes[6])  next_note = 4'd6;
        else if (desired_notes[7]  != displayed_notes[7])  next_note = 4'd7;
        else if (desired_notes[8]  != displayed_notes[8])  next_note = 4'd8;
        else if (desired_notes[9]  != displayed_notes[9])  next_note = 4'd9;
        else if (desired_notes[10] != displayed_notes[10]) next_note = 4'd10;
        else if (desired_notes[11] != displayed_notes[11]) next_note = 4'd11;
        else note_mismatch = 1'b0;
    end

    assign scan_pending = note_mismatch;

    reg [9:0] note_x; 
    reg [8:0] note_y;
    reg note_is_black;
    wire [5:0] note_width = note_is_black ? 6'd22 : 6'd44;
    wire [4:0] note_height = note_is_black ? 5'd22 : 5'd20;
    always @(*) begin
        note_x = 10'd18;
        note_y = 9'd394;
        note_is_black = 1'b0;
        case (scan_id)
            4'd0:  begin note_x=10'd18;  note_is_black=0; end // C
            4'd1:  begin note_x=10'd70;  note_y=9'd346; note_is_black=1; end // C#
            4'd2:  begin note_x=10'd98;  note_is_black=0; end // D
            4'd3:  begin note_x=10'd150; note_y=9'd346; note_is_black=1; end // D#
            4'd4:  begin note_x=10'd178;  note_is_black=0; end // E
            4'd5:  begin note_x=10'd258;  note_is_black=0; end // F
            4'd6:  begin note_x=10'd310; note_y=9'd346; note_is_black=1; end // F#
            4'd7:  begin note_x=10'd338;  note_is_black=0; end // G
            4'd8:  begin note_x=10'd390; note_y=9'd346; note_is_black=1; end // G#
            4'd9:  begin note_x=10'd418;  note_is_black=0; end // A
            4'd10: begin note_x=10'd470; note_y=9'd346; note_is_black=1; end // A#
            4'd11: begin note_x=10'd498;  note_is_black=0; end // B
            default: begin note_x=10'd18; note_y=9'd394; note_is_black=0; end
        endcase
    end


    wire [8:0] circle_address = (YC * 22) + XC;
    wire [9:0] rect44_address = (YC * 44) + XC;
    wire [8:0] circle_color, rect44_color, background_color;
    obj_circle22_mem CROM (.address(circle_address), .clock(Clock), .q(circle_color));
    obj_rect44x20_mem RROM (.address(rect44_address), .clock(Clock), .q(rect44_color));
    background_mem BROM (.address(circle_address), .clock(Clock), .q(background_color));

	reg [8:0] pixel_color;

	always @(*) begin
		 VGA_x = 10'd0;
		 VGA_y = 9'd0;
		 VGA_color = 9'd0;
		 pixel_color = 9'd0;

		 if (scan_active) begin
			  VGA_x = note_x + XC;
			  VGA_y = note_y + YC;

			  if (note_is_black) begin
					if (scan_restore)
						 pixel_color = background_color;
					else
						 pixel_color = circle_color;
			  end
			  else begin
					if (scan_restore)
						 pixel_color = WHITE_KEY_BACKGROUND;
					else
						 pixel_color = rect44_color;
			  end

			  VGA_color = pixel_color;
		 end
	end

	//FSM
    always @(posedge Clock) begin
        if (!Resetn) begin
            scan_active <= 1'b0;
            scan_restore <= 1'b0;
            scan_id <= 4'd0;
            XC <= 6'd0;
            YC <= 5'd0;
            displayed_notes <= 12'b0;
        end 
		  else begin
            if (!scan_active) begin
                XC <= 6'd0;
                YC <= 5'd0;
                if (note_mismatch) begin
                    scan_id <= next_note;
                    scan_restore <= ~desired_notes[next_note];
                    scan_active <= 1'b1;
                end
            end 
				else begin
                if ((XC == note_width-1) && (YC == note_height-1)) begin
                    scan_active <= 1'b0;
                    XC <= 6'd0;
                    YC <= 5'd0;
                    displayed_notes[scan_id] <= ~scan_restore;
                end 
					 else if (XC == note_width-1) begin
                    XC <= 6'd0;
                    YC <= YC + 1'b1;
                end 
					 else if (scan_enable) begin
                    XC <= XC + 1'b1;
                end
            end
        end
    end
endmodule

module drum_draw(Clock, Resetn, scan_enable, drum, VGA_x, VGA_y, VGA_color, scan_active, scan_pending);

    input Clock;
    input Resetn;
    input scan_enable;
    input [2:0] drum;
    output scan_pending;

    output reg [9:0] VGA_x;
    output reg [8:0] VGA_y;
    output reg [8:0] VGA_color;
    output reg scan_active;

    // Colors
    localparam DRUM_GREEN = 9'b011_111_011;
    localparam DRUM_BACKGROUND = 9'b011_011_100;

    reg [2:0] displayed_drums;
    reg [2:0] desired_drums;

    // Update desired drum selection
    always @(posedge Clock) begin
        if (!Resetn)
            desired_drums <= 3'b000;
        else
            desired_drums <= drum;
    end

    // Scan control
    reg scan_restore;
    reg [1:0] scan_id;

    reg [3:0] XC;  // 0-13
    reg [3:0] YC;  // 0-13

    reg drum_mismatch;
    reg [1:0] next_drum;

    // Find the first drum whose displayed state differs from desired state
    always @(*) begin
        drum_mismatch = 1'b1;
        next_drum = 2'd0;

        if (desired_drums[0] != displayed_drums[0])
            next_drum = 2'd0;  // Kick
        else if (desired_drums[1] != displayed_drums[1])
            next_drum = 2'd1;  // Snare
        else if (desired_drums[2] != displayed_drums[2])
            next_drum = 2'd2;  // Hi-hat
        else
            drum_mismatch = 1'b0;
    end

    assign scan_pending = drum_mismatch;

    // Drum indicator position    // Drum indicator position
    reg [9:0] drum_x;
    reg [8:0] drum_y;

    wire [3:0] drum_width = 4'd14;
    wire [3:0] drum_height = 4'd14;

    always @(*) begin
        drum_x = 10'd0;
        drum_y = 9'd110;

        case (scan_id)
            2'd0: begin
                drum_x = 10'd140; // Kick
                drum_y = 9'd110;
            end

            2'd1: begin
                drum_x = 10'd226;  // Snare
                drum_y = 9'd110;
            end

            2'd2: begin
                drum_x = 10'd52;   // Hi-hat / Cymbal
                drum_y = 9'd110;
            end

            default: begin
                drum_x = 10'd0;
                drum_y = 9'd0;
            end
        endcase
    end

    // Pixel color output
    reg [8:0] pixel_color;

    always @(*) begin
        VGA_x = 10'd0;
        VGA_y = 9'd0;
        VGA_color = 9'd0;
        pixel_color = 9'd0;

        if (scan_active) begin
            VGA_x = drum_x + XC;
            VGA_y = drum_y + YC;

            if (scan_restore)
                pixel_color = DRUM_BACKGROUND;
            else
                pixel_color = DRUM_GREEN;

            VGA_color = pixel_color;
        end
    end

    // Drum selection scan FSM
    always @(posedge Clock) begin
        if (!Resetn) begin
            scan_active <= 1'b0;
            scan_restore <= 1'b0;

            scan_id <= 2'd0;
            XC <= 4'd0;
            YC <= 4'd0;

            displayed_drums <= 3'b000;
        end
        else begin

            if (!scan_active) begin
                XC <= 4'd0;
                YC <= 4'd0;

                if (drum_mismatch) begin
                    scan_id <= next_drum;

                    // Erase old indicator if drum is turned off,
                    // otherwise draw the new green indicator
                    scan_restore <= ~desired_drums[next_drum];

                    scan_active <= 1'b1;
                end
            end

            else begin

                // Finished scanning the 14x14 indicator
                if ((XC == drum_width-1) &&
                    (YC == drum_height-1)) begin

                    scan_active <= 1'b0;
                    XC <= 4'd0;
                    YC <= 4'd0;

                    displayed_drums[scan_id] <= ~scan_restore;
                end

                else if (XC == drum_width-1) begin
                    XC <= 4'd0;
                    YC <= YC + 1'b1;
                end

                else if (scan_enable) begin
                    XC <= XC + 1'b1;
                end
            end
        end
    end

endmodule
