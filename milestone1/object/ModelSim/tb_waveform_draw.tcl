# Stop previous simulation
quit -sim

# Create work library if necessary
if {![file exists work]} {
    vlib work
}

# Compile Verilog source
vlog "../vga_demo.v"

# Compile testbench
vlog tb_waveform_draw.v

# Start simulation
vsim work.tb_waveform_draw

# Add waveforms
add wave -radix decimal sim:/tb_waveform_draw/waveform
add wave -radix decimal sim:/tb_waveform_draw/VGA_x
add wave -radix decimal sim:/tb_waveform_draw/VGA_y
add wave -radix hexadecimal sim:/tb_waveform_draw/VGA_color
add wave sim:/tb_waveform_draw/scan_active
add wave -radix decimal sim:/tb_waveform_draw/DUT/scan_id
add wave sim:/tb_waveform_draw/DUT/scan_restore
add wave -radix decimal sim:/tb_waveform_draw/DUT/displayed_selection

# Run simulation
run -all

# Zoom waveform
wave zoom full
