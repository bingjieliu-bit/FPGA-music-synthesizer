`timescale 1ns/1ps

module tb_waveform_draw;
  reg Clock = 0;
  reg Resetn = 0;
  reg [2:0] waveform = 0;
  wire [9:0] VGA_x;
  wire [8:0] VGA_y, VGA_color;
  wire scan_active;

  waveform_draw DUT (
    .Clock(Clock), .Resetn(Resetn), .waveform(waveform),
    .VGA_x(VGA_x), .VGA_y(VGA_y), .VGA_color(VGA_color),
    .scan_active(scan_active)
  );

  always #10 Clock = ~Clock;


  // Simple behavioral ROM substitutes to allow simulation without Quartus IP.
  // The real ROMs are synchronous; these stubs provide deterministic colors.
  reg [8:0] circle_q = 9'h155;
  reg [8:0] background_q = 9'h022;
  always @(posedge Clock) begin
    circle_q <= 9'h155;
    background_q <= 9'h022;
  end

  task reset_dut;
    begin
      Resetn = 0;
      repeat (3) @(posedge Clock);
      Resetn = 1;
      @(posedge Clock);
    end
  endtask

  task wait_scan_done;
    integer timeout;
    begin
      timeout = 0;
      while (scan_active && timeout < 2000) begin
        @(posedge Clock);
        timeout = timeout + 1;
      end
      // Wait for the FSM to recognize the pending selection and start scanning.
      while (!scan_active && timeout < 2000) begin
        @(posedge Clock);
        timeout = timeout + 1;
      end
      while (scan_active && timeout < 2000) begin
        @(posedge Clock);
        timeout = timeout + 1;
      end
      if (timeout >= 2000) $display("ERROR: scan timeout at %0t", $time);
    end
  endtask

  task select_and_test;
    input [2:0] sel;
    input [9:0] expected_x;
    input [8:0] expected_y;
    input [5:0] width;
    input [4:0] height;
    integer timeout;
    begin
      waveform = sel;
      timeout = 0;
      // Wait until the new selector's draw scan begins (erase scan may happen first).
      while (!(scan_active && DUT.scan_id == (sel + 1) && !DUT.scan_restore) && timeout < 3000) begin
        @(posedge Clock); timeout = timeout + 1;
      end
      if (timeout >= 3000) begin
        $display("ERROR: selector %0d draw scan did not start", sel);
      end else begin
        #1;
        if (VGA_x !== expected_x || VGA_y !== expected_y)
          $display("ERROR: sel=%0d first pixel expected (%0d,%0d), got (%0d,%0d)", sel, expected_x, expected_y, VGA_x, VGA_y);
        else
          $display("PASS: selector %0d first pixel coordinate (%0d,%0d)", sel, VGA_x, VGA_y);
      end
      // Wait until FSM completes draw and records this selection.
      timeout = 0;
      while (DUT.displayed_selection != (sel + 1) && timeout < 3000) begin
        @(posedge Clock); timeout = timeout + 1;
      end
      if (timeout >= 3000)
        $display("ERROR: selector %0d scan did not complete (%0d x %0d)", sel, width, height);
      else
        $display("PASS: selector %0d completed scan (%0d x %0d)", sel, width, height);
    end
  endtask


  initial begin
    $dumpfile("waveform_draw.vcd");
    $dumpvars(0, tb_waveform_draw);
    reset_dut();

    // waveform input 0..3 maps to selector IDs 1..4 (bars).
    select_and_test(3'd0, 10'd390, 9'd28, 6'd60, 5'd10);
    select_and_test(3'd1, 10'd308, 9'd28, 6'd60, 5'd10);
    select_and_test(3'd2, 10'd554, 9'd28, 6'd60, 5'd10);
    select_and_test(3'd3, 10'd472, 9'd28, 6'd60, 5'd10);

    // waveform input 4,5 maps to circle selectors (Piano/Guitar).
    select_and_test(3'd4, 10'd426, 9'd118, 6'd22, 5'd22);
    select_and_test(3'd5, 10'd594, 9'd118, 6'd22, 5'd22);

    $display("TESTBENCH COMPLETE");
    #100;
    $finish;
  end
endmodule


// ROM stubs (module names used by waveform_draw in the source file).
module obj_circle22_mem (input [8:0] address, input clock, output reg [8:0] q);
  always @(posedge clock) q <= 9'h155;
endmodule
module background_mem (input [8:0] address, input clock, output reg [8:0] q);
  always @(posedge clock) q <= 9'h022;
endmodule
