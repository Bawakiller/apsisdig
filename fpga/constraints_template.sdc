# ==============================================================================
# File        : constraints_template.sdc
# Project     : Perancangan Portable Core INT8 Classifier Berbasis FSM
# Course      : Aplikasi Sistem Digital (ACK3DAB3)
# Description :
#   Timing and pin constraint template for `int8_classifier_fpga_wrapper`.
#   Adapt clock period, I/O delays, and physical pin assignments to match your
#   target FPGA toolchain and development board:
#     - Synopsys Design Constraints (.sdc) : Intel Quartus / Lattice / OpenFPGA
#     - Xilinx Design Constraints (.xdc)   : AMD/Xilinx Vivado (see comments)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Primary Board Clock Definition
# ------------------------------------------------------------------------------
# Example: 50 MHz board oscillator -> Period = 20.000 ns
# (For 100 MHz Basys-3/Arty A7, change -period to 10.000 and -waveform {0 5.0})
create_clock -name board_clk -period 20.000 -waveform {0.000 10.000} [get_ports {board_clk}]

# Clock uncertainty (jitter + margin)
set_clock_uncertainty -setup 0.250 [get_clocks {board_clk}]
set_clock_uncertainty -hold  0.100 [get_clocks {board_clk}]

# ------------------------------------------------------------------------------
# 2. Optional Generated Clock (Uncomment if a Vendor PLL/MMCM is instantiated)
# ------------------------------------------------------------------------------
# create_generated_clock -name sys_clk \
#     -source [get_ports {board_clk}] \
#     -divide_by 1 -multiply_by 1 \
#     [get_pins {u_pll/clk_out1}]

# ------------------------------------------------------------------------------
# 3. Asynchronous / Human-Interface Inputs & Outputs (False Paths)
# ------------------------------------------------------------------------------
# Pushbuttons and DIP switches are asynchronous to board_clk and passed through
# 2-FF synchronizers inside `int8_classifier_fpga_wrapper`.
set_false_path -from [get_ports {btn_rst_n}]
set_false_path -from [get_ports {btn_start}]
set_false_path -from [get_ports {btn_valid}]
set_false_path -from [get_ports {sw_data[*]}]

# LEDs and 7-segment display pins have no strict cycle-by-cycle I/O timing
set_false_path -to [get_ports {led_ready_in led_busy led_done led_class[*] led_pll_lock}]
set_false_path -to [get_ports {seg_n[*] an_n[*]}]

# ------------------------------------------------------------------------------
# 4. Synchronous I/O Delay Template (For core-only or synchronous bus tests)
# ------------------------------------------------------------------------------
# If constraining `int8_classifier_core` directly without the FPGA wrapper:
# set_input_delay  -clock board_clk -max 2.000 [get_ports {start valid_in data_in[*]}]
# set_input_delay  -clock board_clk -min 0.500 [get_ports {start valid_in data_in[*]}]
# set_output_delay -clock board_clk -max 2.000 [get_ports {ready_in busy done class_out[*]}]
# set_output_delay -clock board_clk -min 0.500 [get_ports {ready_in busy done class_out[*]}]

# ------------------------------------------------------------------------------
# 5. Physical Pin & I/O Standard Mapping Placeholders
# ------------------------------------------------------------------------------
# Replace `<PIN_XX>` with actual pin numbers from your board schematic/master XDC/QSF.
#
# === Vivado (.xdc) Example Syntax (Digilent Basys-3 / Arty A7, LVCMOS33) ===
# set_property -dict { PACKAGE_PIN <PIN_CLK>   IOSTANDARD LVCMOS33 } [get_ports {board_clk}]
# set_property -dict { PACKAGE_PIN <PIN_RST>   IOSTANDARD LVCMOS33 } [get_ports {btn_rst_n}]
# set_property -dict { PACKAGE_PIN <PIN_START> IOSTANDARD LVCMOS33 } [get_ports {btn_start}]
# set_property -dict { PACKAGE_PIN <PIN_VALID> IOSTANDARD LVCMOS33 } [get_ports {btn_valid}]
# set_property -dict { PACKAGE_PIN <PIN_SW0>   IOSTANDARD LVCMOS33 } [get_ports {sw_data[0]}]
# ... (repeat for sw_data[1] .. sw_data[7]) ...
# set_property -dict { PACKAGE_PIN <PIN_LED0>  IOSTANDARD LVCMOS33 } [get_ports {led_ready_in}]
# set_property -dict { PACKAGE_PIN <PIN_LED1>  IOSTANDARD LVCMOS33 } [get_ports {led_busy}]
# set_property -dict { PACKAGE_PIN <PIN_LED2>  IOSTANDARD LVCMOS33 } [get_ports {led_done}]
# set_property -dict { PACKAGE_PIN <PIN_LED3>  IOSTANDARD LVCMOS33 } [get_ports {led_class[0]}]
# set_property -dict { PACKAGE_PIN <PIN_LED4>  IOSTANDARD LVCMOS33 } [get_ports {led_class[1]}]
# set_property -dict { PACKAGE_PIN <PIN_LED5>  IOSTANDARD LVCMOS33 } [get_ports {led_pll_lock}]
# ... (map seg_n[6:0] and an_n[3:0]) ...
#
# === Intel Quartus (.qsf) Example Syntax (Terasic DE10-Lite, 3.3-V LVTTL) ===
# set_location_assignment PIN_<XX> -to board_clk
# set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to board_clk
# set_location_assignment PIN_<XX> -to btn_rst_n
# set_location_assignment PIN_<XX> -to sw_data[0]
# ... (repeat for all wrapper ports) ...
