// Testbench : tb_int8_classifier_core
// Desc      : Self-checking TB using tb/test_vectors.hex, FSM coverage, and waves.vcd.

`timescale 1ns/1ps

module tb_int8_classifier_core;

    // -------------------------------------------------------------------------
    // Parameters matching DUT defaults
    // -------------------------------------------------------------------------
    localparam int DATA_WIDTH   = 8;
    localparam int ACC_WIDTH    = 16;
    localparam int NUM_ELEMENTS = 9;
    localparam int CLASS_WIDTH  = 2;
    localparam int THRESH_1     = 100;
    localparam int THRESH_2     = 500;
    localparam int CLK_PERIOD   = 10; // 100 MHz simulation clock

    // State encoding mirror for observability / coverage checks
    localparam logic [2:0] ST_IDLE     = 3'd0;
    localparam logic [2:0] ST_LOAD_ACC = 3'd1;
    localparam logic [2:0] ST_RELU     = 3'd2;
    localparam logic [2:0] ST_CLASSIFY = 3'd3;
    localparam logic [2:0] ST_DONE     = 3'd4;

    // -------------------------------------------------------------------------
    // DUT Interface Signals
    // -------------------------------------------------------------------------
    logic                         clk;
    logic                         rst_n;
    logic                         start;
    logic                         valid_in;
    logic signed [DATA_WIDTH-1:0] data_in;

    logic                         ready_in;
    logic                         busy;
    logic                         done;
    logic [CLASS_WIDTH-1:0]       class_out;

    // -------------------------------------------------------------------------
    // Testbench Bookkeeping & Coverage Counters
    // -------------------------------------------------------------------------
    int pass_count;
    int fail_count;
    int vec_count;

    // Shared 3x3 matrix input buffer used by tasks
    logic signed [DATA_WIDTH-1:0] tx_vec [0:NUM_ELEMENTS-1];

    // FSM state & transition coverage flags (`bit` defaults to 0 at time 0)
    bit cov_state_idle;
    bit cov_state_load_acc;
    bit cov_state_relu;
    bit cov_state_classify;
    bit cov_state_done;

    bit cov_tr_idle_to_load;
    bit cov_tr_load_to_relu;
    bit cov_tr_relu_to_classify;
    bit cov_tr_classify_to_done;
    bit cov_tr_done_to_load;
    bit cov_tr_load_to_idle_rst;

    logic [2:0] prev_state;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    int8_classifier_core #(
        .DATA_WIDTH   (DATA_WIDTH),
        .ACC_WIDTH    (ACC_WIDTH),
        .NUM_ELEMENTS (NUM_ELEMENTS),
        .CLASS_WIDTH  (CLASS_WIDTH),
        .THRESH_1     (THRESH_1),
        .THRESH_2     (THRESH_2)
    ) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),
        .valid_in  (valid_in),
        .data_in   (data_in),
        .ready_in  (ready_in),
        .busy      (busy),
        .done      (done),
        .class_out (class_out)
    );

    // -------------------------------------------------------------------------
    // Clock Generation
    // -------------------------------------------------------------------------
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    // -------------------------------------------------------------------------
    // Waveform Dump (waves.vcd)
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waves.vcd");
        $dumpvars(0, tb_int8_classifier_core);
    end

    // -------------------------------------------------------------------------
    // FSM State & Transition Coverage Monitor
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            if (prev_state == ST_LOAD_ACC) begin
                cov_tr_load_to_idle_rst <= 1'b1;
            end
            cov_state_idle <= 1'b1;
            prev_state     <= ST_IDLE;
        end else begin
            case (dut.state_reg)
                ST_IDLE:     cov_state_idle     <= 1'b1;
                ST_LOAD_ACC: cov_state_load_acc <= 1'b1;
                ST_RELU:     cov_state_relu     <= 1'b1;
                ST_CLASSIFY: cov_state_classify <= 1'b1;
                ST_DONE:     cov_state_done     <= 1'b1;
                default: ;
            endcase

            if (prev_state == ST_IDLE     && dut.state_reg == ST_LOAD_ACC) cov_tr_idle_to_load     <= 1'b1;
            if (prev_state == ST_LOAD_ACC && dut.state_reg == ST_RELU)     cov_tr_load_to_relu     <= 1'b1;
            if (prev_state == ST_RELU     && dut.state_reg == ST_CLASSIFY) cov_tr_relu_to_classify <= 1'b1;
            if (prev_state == ST_CLASSIFY && dut.state_reg == ST_DONE)     cov_tr_classify_to_done <= 1'b1;
            if (prev_state == ST_DONE     && dut.state_reg == ST_LOAD_ACC) cov_tr_done_to_load     <= 1'b1;

            prev_state <= dut.state_reg;
        end
    end

    // -------------------------------------------------------------------------
    // Helper Tasks
    // -------------------------------------------------------------------------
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

    task automatic apply_reset();
        begin
            rst_n    = 1'b0;
            start    = 1'b0;
            valid_in = 1'b0;
            data_in  = '0;
            repeat (3) @(posedge clk);
            @(negedge clk);
            rst_n = 1'b1;
            @(posedge clk);
            #1;
            check_cond(
                (dut.state_reg == ST_IDLE) && !busy && !done && !ready_in && (class_out == 2'd0),
                "Reset recovery to IDLE with all outputs cleared"
            );
        end
    endtask

    // Runs one complete 9-element transaction from tx_vec[0..8]
    task automatic run_transaction(
        input string            test_name,
        input logic [1:0]       expected_class,
        input bit               with_valid_gaps,
        input bit               expect_from_done
    );
        int i;
        int timeout;
        begin
            if (expect_from_done) begin
                check_cond(
                    (dut.state_reg == ST_DONE) && done && !busy,
                    $sformatf("%s -> Precondition: starting directly from DONE", test_name)
                );
            end else begin
                check_cond(
                    (dut.state_reg == ST_IDLE) && !done && !busy,
                    $sformatf("%s -> Precondition: starting from IDLE", test_name)
                );
            end

            // Drive 1-cycle start pulse on negedge for clean setup before posedge
            @(negedge clk);
            start = 1'b1;
            @(posedge clk);
            #1;
            check_cond(
                (dut.state_reg == ST_LOAD_ACC) && ready_in && busy && !done,
                $sformatf("%s -> Entered LOAD_ACC after start", test_name)
            );

            @(negedge clk);
            start = 1'b0;

            // Feed 9 INT8 elements
            for (i = 0; i < NUM_ELEMENTS; i++) begin
                if (with_valid_gaps && (i % 2 == 1)) begin
                    // Insert idle bubble cycle where valid_in = 0
                    valid_in = 1'b0;
                    data_in  = 8'sd99; // Dummy value that must be ignored
                    @(posedge clk);
                    #1;
                    check_cond(
                        (dut.state_reg == ST_LOAD_ACC) && ready_in && busy,
                        $sformatf("%s -> Stays in LOAD_ACC during valid_in=0 bubble", test_name)
                    );
                    @(negedge clk);
                end

                valid_in = 1'b1;
                data_in  = tx_vec[i];
                @(posedge clk);
                #1;
            end

            @(negedge clk);
            valid_in = 1'b0;
            data_in  = '0;

            // Wait for DONE with bounded timeout
            timeout = 0;
            while (!done && timeout < 10) begin
                @(posedge clk);
                #1;
                timeout++;
            end

            if (!done) begin
                fail_count++;
                $display("[FAIL] @ %0t ns: %s -> Timeout waiting for DONE", $time, test_name);
            end else begin
                check_cond(
                    (dut.state_reg == ST_DONE) && !busy && !ready_in,
                    $sformatf("%s -> Output flags valid in DONE state", test_name)
                );
                if (class_out === expected_class) begin
                    pass_count++;
                    $display("[PASS] %-28s | class_out=%0d (expected=%0d)",
                             test_name, class_out, expected_class);
                end else begin
                    fail_count++;
                    $display("[FAIL] %-28s | class_out=%0d (expected=%0d)",
                             test_name, class_out, expected_class);
                end
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Main Test Sequence
    // -------------------------------------------------------------------------
    initial begin
        int fd;
        int scan_rc;
        int idx;
        logic [7:0] raw_b [0:NUM_ELEMENTS-1];
        logic [7:0] raw_exp;
        string vec_path;

        pass_count = 0;
        fail_count = 0;
        vec_count  = 0;

        $display("=====================================================================");
        $display(" Starting Self-Checking Testbench: tb_int8_classifier_core");
        $display("=====================================================================");

        // ---------------------------------------------------------------------
        // 1. Initial Reset (with active start/valid_in) & Spurious valid_in in IDLE
        // ---------------------------------------------------------------------
        rst_n    = 1'b0;
        start    = 1'b1;
        valid_in = 1'b1;
        data_in  = 8'sd127;
        repeat (2) @(posedge clk);
        #1;
        check_cond(
            (dut.state_reg == ST_IDLE) && !busy && !done && !ready_in,
            "Reset overrides active start and valid_in"
        );
        apply_reset();

        @(negedge clk);
        valid_in = 1'b1;
        data_in  = 8'sd127;
        repeat (3) @(posedge clk);
        #1;
        check_cond(
            (dut.state_reg == ST_IDLE) && (dut.acc_reg == 16'sd0),
            "Spurious valid_in in IDLE must be ignored"
        );
        @(negedge clk);
        valid_in = 1'b0;
        data_in  = '0;

        // ---------------------------------------------------------------------
        // 2. Run Golden Model Test Vectors from `tb/test_vectors.hex`
        // ---------------------------------------------------------------------
        vec_path = "tb/test_vectors.hex";
        fd = $fopen(vec_path, "r");
        if (fd == 0) begin
            vec_path = "test_vectors.hex";
            fd = $fopen(vec_path, "r");
        end

        if (fd == 0) begin
            fail_count++;
            $display("[FAIL] Could not open tb/test_vectors.hex or test_vectors.hex.");
            $display("       Run `python tb/golden_model.py` before simulation.");
        end else begin
            $display("[INFO] Loaded golden vectors from: %s", vec_path);
            while (!$feof(fd)) begin
                scan_rc = $fscanf(
                    fd,
                    "%h %h %h %h %h %h %h %h %h %h",
                    raw_b[0], raw_b[1], raw_b[2],
                    raw_b[3], raw_b[4], raw_b[5],
                    raw_b[6], raw_b[7], raw_b[8],
                    raw_exp
                );
                if (scan_rc == 10) begin
                    check_cond(
                        raw_exp <= 8'd2,
                        $sformatf("golden_vec_%02d -> Expected class %0d within valid range [0..2]", vec_count, raw_exp)
                    );
                    for (idx = 0; idx < NUM_ELEMENTS; idx++) begin
                        tx_vec[idx] = $signed(raw_b[idx]);
                    end
                    // Alternate between continuous valid_in, gapped valid_in, and
                    // direct DONE->LOAD_ACC restart across vectors.
                    run_transaction(
                        $sformatf("golden_vec_%02d", vec_count),
                        raw_exp[1:0],
                        (vec_count % 5 == 1),
                        (vec_count % 10 != 0)
                    );
                    vec_count++;

                    // Every 10th vector, perform a clean reset to also exercise
                    // IDLE -> LOAD_ACC multiple times.
                    if (vec_count % 10 == 0) begin
                        apply_reset();
                    end
                end
            end
            $fclose(fd);
        end

        // ---------------------------------------------------------------------
        // 3. Directed Test: Spurious valid_in in DONE & Direct Restart from DONE
        // ---------------------------------------------------------------------
        // Ensure we are in DONE first with a quick Class 0 vector
        apply_reset();
        for (idx = 0; idx < NUM_ELEMENTS; idx++) tx_vec[idx] = 8'sd5; // sum=45 -> Class 0
        run_transaction("pre_restart_done_c0", 2'd0, 1'b0, 1'b0);

        // Drive valid_in = 1 while in DONE (start = 0); result must stay stable
        @(negedge clk);
        valid_in = 1'b1;
        data_in  = 8'sd127;
        repeat (2) @(posedge clk);
        #1;
        check_cond(
            (dut.state_reg == ST_DONE) && done && (class_out == 2'd0),
            "Spurious valid_in in DONE must not alter state or class_out"
        );
        @(negedge clk);
        valid_in = 1'b0;
        data_in  = '0;

        // Immediately restart from DONE without resetting to IDLE
        for (idx = 0; idx < NUM_ELEMENTS; idx++) tx_vec[idx] = 8'sd70; // sum=630 -> Class 2
        run_transaction("direct_restart_from_done_c2", 2'd2, 1'b0, 1'b1);

        // ---------------------------------------------------------------------
        // 4. Directed Test: Spurious start in LOAD_ACC & Mid-Transaction Reset
        // ---------------------------------------------------------------------
        apply_reset();
        @(negedge clk);
        start = 1'b1;
        @(posedge clk);
        @(negedge clk);
        start = 1'b0;

        // Send 2 elements (sum = 200), then assert spurious start=1 on 3rd element;
        // core must ignore start inside LOAD_ACC and keep accumulating.
        for (idx = 0; idx < 4; idx++) begin
            start    = (idx == 2) ? 1'b1 : 1'b0;
            valid_in = 1'b1;
            data_in  = 8'sd100;
            @(posedge clk);
            #1;
            if (idx == 2) begin
                check_cond(
                    (dut.state_reg == ST_LOAD_ACC) && (dut.elem_cnt_reg == 4'd3) && (dut.acc_reg == 16'sd300),
                    "Spurious start during LOAD_ACC does not clear accumulator"
                );
            end
            @(negedge clk);
        end
        start    = 1'b0;
        valid_in = 1'b0;

        // Assert reset mid-flight
        rst_n = 1'b0;
        #2; // Async reset check before next clock edge
        check_cond(
            (dut.state_reg == ST_IDLE) && !busy && !done && !ready_in,
            "Mid-flight async reset forces immediate IDLE"
        );
        @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        // Confirm no stale accumulator leaks into the next transaction (sum=0 -> Class 0)
        for (idx = 0; idx < NUM_ELEMENTS; idx++) tx_vec[idx] = 8'sd0;
        run_transaction("post_midflight_reset_clean", 2'd0, 1'b1, 1'b0);

        // ---------------------------------------------------------------------
        // 5. FSM State & Transition Coverage Verification
        // ---------------------------------------------------------------------
        check_cond(cov_state_idle,          "FSM coverage: IDLE visited");
        check_cond(cov_state_load_acc,      "FSM coverage: LOAD_ACC visited");
        check_cond(cov_state_relu,          "FSM coverage: RELU visited");
        check_cond(cov_state_classify,      "FSM coverage: CLASSIFY visited");
        check_cond(cov_state_done,          "FSM coverage: DONE visited");
        check_cond(cov_tr_idle_to_load,     "FSM transition: IDLE -> LOAD_ACC");
        check_cond(cov_tr_load_to_relu,     "FSM transition: LOAD_ACC -> RELU");
        check_cond(cov_tr_relu_to_classify, "FSM transition: RELU -> CLASSIFY");
        check_cond(cov_tr_classify_to_done, "FSM transition: CLASSIFY -> DONE");
        check_cond(cov_tr_done_to_load,     "FSM transition: DONE -> LOAD_ACC");
        check_cond(cov_tr_load_to_idle_rst, "FSM transition: LOAD_ACC -> IDLE (reset)");

        $display("[COV] States : IDLE=%0b LOAD_ACC=%0b RELU=%0b CLASSIFY=%0b DONE=%0b",
                 cov_state_idle, cov_state_load_acc, cov_state_relu,
                 cov_state_classify, cov_state_done);
        $display("[COV] Trans  : IDLE->LOAD=%0b LOAD->RELU=%0b RELU->CLS=%0b CLS->DONE=%0b DONE->LOAD=%0b LOAD->IDLE(rst)=%0b",
                 cov_tr_idle_to_load, cov_tr_load_to_relu, cov_tr_relu_to_classify,
                 cov_tr_classify_to_done, cov_tr_done_to_load, cov_tr_load_to_idle_rst);

        // ---------------------------------------------------------------------
        // Final Report
        // ---------------------------------------------------------------------
        $display("=====================================================================");
        $display(" Simulation Summary: Vectors=%0d | Checks Passed=%0d | Failed=%0d",
                 vec_count, pass_count, fail_count);
        if (fail_count == 0) begin
            $display(" OVERALL RESULT: PASS");
        end else begin
            $display(" OVERALL RESULT: FAIL");
        end
        $display(" Waveform saved to: waves.vcd");
        $display("=====================================================================");

        if (fail_count != 0) begin
            $fatal(1, "Testbench failed with %0d error(s).", fail_count);
        end
        $finish;
    end

endmodule
