// =============================================================================
// Module      : int8_classifier_fpga_wrapper
// Project     : Perancangan Portable Core INT8 Classifier Berbasis FSM
// Course      : Aplikasi Sistem Digital (ACK3DAB3)
// Description :
//   Board-level FPGA wrapper that instantiates the portable
//   `int8_classifier_core` without modifying the core RTL or its port interface.
//
//   All board-specific logic lives here:
//     - Clock / PLL placeholder (e.g., Xilinx MMCM / Intel ALTPLL / Gowin rPLL)
//     - Reset synchronizer for external pushbutton reset
//     - 2-FF input synchronizers and rising-edge detectors for board buttons
//     - DIP switch mapping to signed INT8 `data_in`
//     - Status LEDs and 7-segment display decoder for `class_out`
//
//   Target Board Adaptation Notes:
//     - Adjust `CLK_FREQ_HZ` and `DEBOUNCE_CYCLES` to match your board oscillator
//       (e.g., 100 MHz on Digilent Basys-3 / Arty A7, 50 MHz on Terasic DE10-Lite,
//       or 27 MHz on Sipeed Tang Nano 9K).
//     - Adjust 7-segment polarity (`seg_n`, `an_n`) if your board uses
//       common-cathode instead of common-anode displays.
// =============================================================================

`timescale 1ns/1ps

module int8_classifier_fpga_wrapper #(
    parameter int CLK_FREQ_HZ     = 50_000_000,       // Example: 50 MHz board clock
    parameter int DEBOUNCE_CYCLES = CLK_FREQ_HZ / 100 // ~10 ms debounce window (reduce for sim)
) (
    // Board Clock & Reset Pins (map in XDC / QSF / SDC)
    input  logic       board_clk,
    input  logic       btn_rst_n,     // Active-low reset button (add pull-up in constraint)

    // Board User Inputs (Pushbuttons & DIP Switches)
    input  logic       btn_start,     // Pushbutton to start / restart transaction
    input  logic       btn_valid,     // Pushbutton to latch 1 INT8 element from switches
    input  logic [7:0] sw_data,       // 8-bit DIP switch representing signed INT8

    // Board Status Outputs (LEDs & 7-Segment Display)
    output logic       led_ready_in,  // High when core is waiting for next INT8 input
    output logic       led_busy,      // High while core is processing
    output logic       led_done,      // High when classification result is ready
    output logic [1:0] led_class,     // Binary class indicator (0, 1, or 2)
    output logic       led_pll_lock,  // Clock/PLL locked indicator
    output logic [6:0] seg_n,         // 7-segment cathodes {g,f,e,d,c,b,a}, active-low
    output logic [3:0] an_n           // 7-segment digit enable, active-low (digit 0 active)
);

    // -------------------------------------------------------------------------
    // 1. Clock & PLL Placeholder
    // -------------------------------------------------------------------------
    // PLACEHOLDER: Instantiate vendor PLL / MMCM here if board_clk differs from
    // desired core operating frequency (e.g., 100 MHz -> 50 MHz).
    //
    // Example (Xilinx Vivado Clocking Wizard):
    //   clk_wiz_0 u_pll (
    //       .clk_in1  (board_clk),
    //       .resetn   (btn_rst_n),
    //       .clk_out1 (sys_clk),
    //       .locked   (pll_locked)
    //   );
    logic sys_clk;
    logic pll_locked;

    assign sys_clk      = board_clk;
    assign pll_locked   = 1'b1;
    assign led_pll_lock = pll_locked;

    // -------------------------------------------------------------------------
    // 2. Active-Low Reset Synchronizer (Async Assert, Sync Release)
    // -------------------------------------------------------------------------
    logic rst_sync_ff1, rst_sync_ff2;
    logic sys_rst_n;
    logic raw_rst_n;

    assign raw_rst_n = btn_rst_n & pll_locked;

    always_ff @(posedge sys_clk or negedge raw_rst_n) begin
        if (!raw_rst_n) begin
            rst_sync_ff1 <= 1'b0;
            rst_sync_ff2 <= 1'b0;
        end else begin
            rst_sync_ff1 <= 1'b1;
            rst_sync_ff2 <= rst_sync_ff1;
        end
    end

    assign sys_rst_n = rst_sync_ff2;

    // -------------------------------------------------------------------------
    // 3. Input Synchronizers & Single-Cycle Pulse Generation for Pushbuttons
    // -------------------------------------------------------------------------
    logic [1:0] start_sync, valid_sync;
    logic [7:0] sw_sync1, sw_sync2;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            start_sync <= 2'b00;
            valid_sync <= 2'b00;
            sw_sync1   <= 8'h00;
            sw_sync2   <= 8'h00;
        end else begin
            start_sync <= {start_sync[0], btn_start};
            valid_sync <= {valid_sync[0], btn_valid};
            sw_sync1   <= sw_data;
            sw_sync2   <= sw_sync1;
        end
    end

    // Simple debounced level + rising-edge detector for btn_start and btn_valid
    localparam int DEB_W       = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES + 1) : 1;
    localparam int DEB_MAX_INT = (DEBOUNCE_CYCLES > 1) ? (DEBOUNCE_CYCLES - 1) : 0;
    localparam int DEB_ONE_INT = 1;
    localparam logic [DEB_W-1:0] DEB_MAX = DEB_MAX_INT[DEB_W-1:0];
    localparam logic [DEB_W-1:0] DEB_ONE = DEB_ONE_INT[DEB_W-1:0];

    logic [DEB_W-1:0] start_deb_cnt, valid_deb_cnt;
    logic             start_deb_state, valid_deb_state;
    logic             start_deb_prev, valid_deb_prev;
    logic             core_start_pulse;
    logic             core_valid_pulse;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            start_deb_cnt   <= '0;
            start_deb_state <= 1'b0;
            start_deb_prev  <= 1'b0;
            valid_deb_cnt   <= '0;
            valid_deb_state <= 1'b0;
            valid_deb_prev  <= 1'b0;
        end else begin
            // Debounce btn_start
            start_deb_prev <= start_deb_state;
            if (start_sync[1] == start_deb_state) begin
                start_deb_cnt <= '0;
            end else if (start_deb_cnt == DEB_MAX) begin
                start_deb_state <= start_sync[1];
                start_deb_cnt   <= '0;
            end else begin
                start_deb_cnt <= start_deb_cnt + DEB_ONE;
            end

            // Debounce btn_valid
            valid_deb_prev <= valid_deb_state;
            if (valid_sync[1] == valid_deb_state) begin
                valid_deb_cnt <= '0;
            end else if (valid_deb_cnt == DEB_MAX) begin
                valid_deb_state <= valid_sync[1];
                valid_deb_cnt   <= '0;
            end else begin
                valid_deb_cnt <= valid_deb_cnt + DEB_ONE;
            end
        end
    end

    assign core_start_pulse = start_deb_state & ~start_deb_prev;
    assign core_valid_pulse = valid_deb_state & ~valid_deb_prev;

    // -------------------------------------------------------------------------
    // 4. Portable Core Instantiation (Unmodified `int8_classifier_core`)
    // -------------------------------------------------------------------------
    logic              core_ready_in;
    logic              core_busy;
    logic              core_done;
    logic [1:0]        core_class_out;
    logic signed [7:0] core_data_in;

    assign core_data_in = $signed(sw_sync2);

    int8_classifier_core #(
        .DATA_WIDTH   (8),
        .ACC_WIDTH    (16),
        .NUM_ELEMENTS (9),
        .CLASS_WIDTH  (2),
        .THRESH_1     (100),
        .THRESH_2     (500)
    ) u_core (
        .clk       (sys_clk),
        .rst_n     (sys_rst_n),
        .start     (core_start_pulse),
        .valid_in  (core_valid_pulse),
        .data_in   (core_data_in),
        .ready_in  (core_ready_in),
        .busy      (core_busy),
        .done      (core_done),
        .class_out (core_class_out)
    );

    // -------------------------------------------------------------------------
    // 5. Board Output Mapping (LEDs + 7-Segment Display)
    // -------------------------------------------------------------------------
    assign led_ready_in = core_ready_in;
    assign led_busy     = core_busy;
    assign led_done     = core_done;
    assign led_class    = core_class_out;

    // Enable only rightmost 7-segment digit (active-low common anode)
    assign an_n = 4'b1110;

    // 7-segment decoder: {g, f, e, d, c, b, a}, active-low
    // Displays '0', '1', or '2' when core_done == 1; displays '-' while idle/busy.
    always_comb begin
        if (!core_done) begin
            seg_n = 7'b011_1111; // '-' (only segment g lit)
        end else begin
            case (core_class_out)
                2'd0:    seg_n = 7'b100_0000; // '0'
                2'd1:    seg_n = 7'b111_1001; // '1'
                2'd2:    seg_n = 7'b010_0100; // '2'
                default: seg_n = 7'b000_0110; // 'E' (error / reserved)
            endcase
        end
    end

endmodule
