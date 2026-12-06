// =============================================================================
// Testbench   : tb_fpga_wrapper
// DUT         : int8_classifier_fpga_wrapper (wrapping int8_classifier_core)
// Course      : Aplikasi Sistem Digital (ACK3DAB3)
// Description :
//   Self-checking non-board testbench for `int8_classifier_fpga_wrapper` with
//   `DEBOUNCE_CYCLES = 4` for fast RTL simulation.
//   Verifies:
//     1. Active-low reset synchronization (`btn_rst_n` -> `sys_rst_n`) and
//        default 7-segment display (`'-'`).
//     2. Contact bounce rejection on `btn_start` and `btn_valid` (< 4 cycles).
//     3. Serial entry of 9 signed INT8 elements via `sw_data` + `btn_valid`.
//     4. `led_ready_in`, `led_busy`, `led_done`, `led_class`, and 7-segment
//        cathode (`seg_n`) / anode (`an_n`) decoding across Class 1, Class 0
//        (negative sum -> ReLU clamp), and Class 2.
// =============================================================================

`timescale 1ns/1ps

module tb_fpga_wrapper;

    localparam int CLK_PERIOD      = 20; // 50 MHz board_clk
    localparam int DEBOUNCE_CYCLES = 4;

    // 7-segment active-low patterns {g,f,e,d,c,b,a} matching wrapper
    localparam logic [6:0] SEG_DASH = 7'b011_1111;
    localparam logic [6:0] SEG_0    = 7'b100_0000;
    localparam logic [6:0] SEG_1    = 7'b111_1001;
    localparam logic [6:0] SEG_2    = 7'b010_0100;

    // DUT Ports
    logic       board_clk;
    logic       btn_rst_n;
    logic       btn_start;
    logic       btn_valid;
    logic [7:0] sw_data;

    logic       led_ready_in;
    logic       led_busy;
    logic       led_done;
    logic [1:0] led_class;
    logic       led_pll_lock;
    logic [6:0] seg_n;
    logic [3:0] an_n;

    int pass_count = 0;
    int fail_count = 0;

    int8_classifier_fpga_wrapper #(
        .CLK_FREQ_HZ     (50_000_000),
        .DEBOUNCE_CYCLES (DEBOUNCE_CYCLES)
    ) dut (
        .board_clk    (board_clk),
        .btn_rst_n    (btn_rst_n),
        .btn_start    (btn_start),
        .btn_valid    (btn_valid),
        .sw_data      (sw_data),
        .led_ready_in (led_ready_in),
        .led_busy     (led_busy),
        .led_done     (led_done),
        .led_class    (led_class),
        .led_pll_lock (led_pll_lock),
        .seg_n        (seg_n),
        .an_n         (an_n)
    );

    initial begin
        board_clk = 1'b0;
        forever #(CLK_PERIOD / 2) board_clk = ~board_clk;
    end

    task automatic check_cond(input bit cond, input string msg);
        begin
            if (cond) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] @ %0t ns: %s", $time, msg);
            end
        end
    endtask

    // Simulate a short mechanical bounce glitch (< DEBOUNCE_CYCLES) on btn_start
    task automatic glitch_start_button();
        begin
            @(negedge board_clk);
            btn_start = 1'b1;
            repeat (2) @(posedge board_clk);
            @(negedge board_clk);
            btn_start = 1'b0;
            repeat (6) @(posedge board_clk);
            #1;
        end
    endtask

    // Simulate a short mechanical bounce glitch (< DEBOUNCE_CYCLES) on btn_valid
    task automatic glitch_valid_button(input logic signed [7:0] dummy_val);
        begin
            @(negedge board_clk);
            sw_data   = dummy_val;
            btn_valid = 1'b1;
            repeat (2) @(posedge board_clk);
            @(negedge board_clk);
            btn_valid = 1'b0;
            repeat (6) @(posedge board_clk);
            #1;
        end
    endtask

    // Clean debounced press + release of btn_start
    task automatic press_start_button();
        begin
            @(negedge board_clk);
            btn_start = 1'b1;
            repeat (DEBOUNCE_CYCLES + 4) @(posedge board_clk);
            @(negedge board_clk);
            btn_start = 1'b0;
            repeat (DEBOUNCE_CYCLES + 4) @(posedge board_clk);
            #1;
        end
    endtask

    // Clean debounced press + release of btn_valid with DIP switch value
    task automatic press_valid_button(input logic signed [7:0] val);
        begin
            @(negedge board_clk);
            sw_data   = val;
            btn_valid = 1'b1;
            repeat (DEBOUNCE_CYCLES + 4) @(posedge board_clk);
            @(negedge board_clk);
            btn_valid = 1'b0;
            repeat (DEBOUNCE_CYCLES + 4) @(posedge board_clk);
            #1;
        end
    endtask

    task automatic run_wrapper_tx(
        input string            tx_name,
        input logic signed [7:0] elem_val,
        input logic [1:0]       exp_class,
        input logic [6:0]       exp_seg
    );
        int i;
        begin
            press_start_button();
            check_cond(
                led_ready_in && led_busy && !led_done && (seg_n == SEG_DASH),
                $sformatf("%s -> Core ready & busy after debounced btn_start, 7-seg='-'", tx_name)
            );

            // Inject a short bounce glitch on btn_valid before sending real elements
            glitch_valid_button(8'sd127);
            check_cond(
                led_ready_in && led_busy && !led_done,
                $sformatf("%s -> Short btn_valid bounce ignored by debouncer", tx_name)
            );

            // Feed 9 identical signed INT8 elements via sw_data + btn_valid
            for (i = 0; i < 9; i++) begin
                press_valid_button(elem_val);
            end

            // Wait a few cycles for RELU -> CLASSIFY -> DONE
            repeat (4) @(posedge board_clk);
            #1;

            check_cond(
                led_done && !led_busy && !led_ready_in &&
                (led_class == exp_class) && (seg_n == exp_seg) && (an_n == 4'b1110),
                $sformatf("%s -> led_done=1, led_class=%0d (exp=%0d), seg_n=%b",
                          tx_name, led_class, exp_class, seg_n)
            );

            if ((led_class == exp_class) && (seg_n == exp_seg) && led_done) begin
                $display("[PASS] %-26s | class=%0d seg_n=%b", tx_name, led_class, seg_n);
            end
        end
    endtask

    initial begin
        btn_rst_n = 1'b0;
        btn_start = 1'b0;
        btn_valid = 1'b0;
        sw_data   = 8'h00;

        $display("=====================================================================");
        $display(" Starting FPGA Wrapper Testbench: tb_fpga_wrapper (DEBOUNCE=%0d)", DEBOUNCE_CYCLES);
        $display("=====================================================================");

        repeat (4) @(posedge board_clk);
        @(negedge board_clk);
        btn_rst_n = 1'b1;
        repeat (4) @(posedge board_clk);
        #1;

        check_cond(
            led_pll_lock && !led_busy && !led_done && !led_ready_in &&
            (seg_n == SEG_DASH) && (an_n == 4'b1110),
            "Post-reset idle state: led_pll_lock=1, 7-seg='-', digit 0 enabled"
        );

        // 1. Test contact bounce rejection on btn_start
        glitch_start_button();
        check_cond(
            !led_busy && !led_ready_in && !led_done,
            "Short btn_start bounce (< DEBOUNCE_CYCLES) must be rejected"
        );

        // 2. Class 1 transaction: 9 * 17 = 153 (100 <= 153 < 500 -> Class 1, 7-seg '1')
        run_wrapper_tx("wrapper_class1_sum153", 8'sd17, 2'd1, SEG_1);

        // 3. Class 0 transaction via negative sum (ReLU clamp): 9 * (-10) = -90 -> 0 -> Class 0
        run_wrapper_tx("wrapper_class0_relu_neg90", -8'sd10, 2'd0, SEG_0);

        // 4. Class 2 transaction: 9 * 80 = 720 (>= 500 -> Class 2, 7-seg '2')
        run_wrapper_tx("wrapper_class2_sum720", 8'sd80, 2'd2, SEG_2);

        $display("=====================================================================");
        $display(" Wrapper Summary: Checks Passed=%0d | Failed=%0d", pass_count, fail_count);
        if (fail_count == 0) begin
            $display(" OVERALL RESULT: PASS");
        end else begin
            $display(" OVERALL RESULT: FAIL");
        end
        $display("=====================================================================");

        if (fail_count != 0) begin
            $fatal(1, "Wrapper testbench failed with %0d error(s).", fail_count);
        end
        $finish;
    end

endmodule
