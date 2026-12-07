`timescale 1ns / 1ns

module tb_forwarding ();

    reg clk;
    reg rst;
    reg forward_en;

    integer cycle;
    integer hazard_count;
    integer bubble_count;
    integer fwd_mem_src1_cnt;
    integer fwd_wb_src1_cnt;
    integer fwd_mem_src2_cnt;
    integer fwd_wb_src2_cnt;
    integer pass_count;
    integer fail_count;

    // Comparison Metrics
    integer cycles_no_fwd, hazards_no_fwd, bubbles_no_fwd;
    integer cycles_fwd, hazards_fwd, bubbles_fwd;
    reg [31:0] regs_no_fwd [0:6];
    reg [31:0] regs_fwd    [0:6];

    // ----------------------------------------------------------------
    // ARM Instance with Forwarding & Hazard Control
    // ----------------------------------------------------------------
    ARM uut (
        .clk(clk),
        .rst(rst),
        .forward_en(forward_en)
    );

    // ----------------------------------------------------------------
    // Pipeline Probe Aliases
    // ----------------------------------------------------------------
    wire [31:0] if_pc           = uut.pc_if;
    wire [31:0] id_inst         = uut.inst_id_in;
    wire        hazard_det      = uut.hazard_detected;
    wire        freeze_sig      = uut.freeze;

    wire [3:0]  src1_id         = uut.src1_id;
    wire [3:0]  src2_id         = uut.src2_id;
    wire [3:0]  src1_fw         = uut.src1_fw;
    wire [3:0]  src2_fw         = uut.src2_fw;
    wire [1:0]  sel_src1        = uut.sel_src1;
    wire [1:0]  sel_src2        = uut.sel_src2;

    wire [3:0]  exe_dest        = uut.Dest_exe;
    wire        exe_wb_en       = uut.WB_EN_exe;
    wire        exe_mem_r       = uut.MEM_R_EN_exe;
    wire [31:0] exe_alu_res     = uut.ALU_res_exe;

    wire [3:0]  mem_dest        = uut.Dest_mem;
    wire        mem_wb_en       = uut.WB_EN_mem;
    wire [31:0] mem_alu_res     = uut.ALU_res_mem;

    wire [3:0]  wb_dest         = uut.Dest_wb;
    wire        wb_en           = uut.WB_EN_wb;
    wire [31:0] wb_val          = uut.WB_Value;

    // ----------------------------------------------------------------
    // Clock Generator (10ns Period -> 100MHz)
    // ----------------------------------------------------------------
    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (!rst)
            cycle = cycle + 1;
    end

    // ----------------------------------------------------------------
    // Verification Helper Task
    // ----------------------------------------------------------------
    task check_condition(input string test_name, input bit cond, input string details);
        begin
            if (cond) begin
                $display("  [PASS] %-44s | %s", test_name, details);
                pass_count = pass_count + 1;
            end else begin
                $display("  [FAIL] %-44s | %s", test_name, details);
                fail_count = fail_count + 1;
            end
        end
    endtask

    // ----------------------------------------------------------------
    // Run Benchmark Task for a Given forward_en Mode
    // ----------------------------------------------------------------
    task run_benchmark(input bit fwd_mode);
        begin
            forward_en       = fwd_mode;
            rst              = 1;
            cycle            = 0;
            hazard_count     = 0;
            bubble_count     = 0;
            fwd_mem_src1_cnt = 0;
            fwd_wb_src1_cnt  = 0;
            fwd_mem_src2_cnt = 0;
            fwd_wb_src2_cnt  = 0;

            $display("\n===================================================================================================================");
            $display("  STARTING RUN: forward_en = %b (%s)", fwd_mode, fwd_mode ? "FORWARDING ENABLED" : "FORWARDING DISABLED");
            $display("===================================================================================================================");

            #30;
            @(negedge clk);
            rst = 0;

            fork : sim_run
                begin
                    wait (cycle > 40 && if_pc == 32'h0000002e);
                    #200; // Allow tail instructions to complete WB
                    disable sim_run;
                end
                begin
                    #50000;
                    $display("  [TIMEOUT] Reached max simulation time limit in forward_en=%b!", fwd_mode);
                    fail_count = fail_count + 1;
                    disable sim_run;
                end
            join

            $display("-------------------------------------------------------------------------------------------------------------------");
            $display("  END OF RUN (forward_en = %b): Cycles=%0d | Hazards=%0d | Bubbles=%0d", fwd_mode, cycle, hazard_count, bubble_count);
            $display("  Forwarding Events: MEM->src1=%0d, WB->src1=%0d | MEM->src2=%0d, WB->src2=%0d",
                     fwd_mem_src1_cnt, fwd_wb_src1_cnt, fwd_mem_src2_cnt, fwd_wb_src2_cnt);
            $display("  Registers R0-R6:");
            for (int r = 0; r <= 6; r = r + 1) begin
                $display("    R%0d = 0x%08h (%0d)", r, uut.instruction_decode.reg_file.regs[r], $signed(uut.instruction_decode.reg_file.regs[r]));
            end
        end
    endtask

    // ----------------------------------------------------------------
    // Main Test Sequence
    // ----------------------------------------------------------------
    initial begin
        clk = 0;
        rst = 1;
        forward_en = 0;
        pass_count = 0;
        fail_count = 0;

        // Phase 1: Forwarding Disabled (forward_en = 0)
        run_benchmark(1'b0);
        cycles_no_fwd  = cycle;
        hazards_no_fwd = hazard_count;
        bubbles_no_fwd = bubble_count;
        for (int r = 0; r <= 6; r = r + 1) begin
            regs_no_fwd[r] = uut.instruction_decode.reg_file.regs[r];
        end

        check_condition(
            "Mode 0: No forwarding selects asserted",
            (fwd_mem_src1_cnt == 0 && fwd_wb_src1_cnt == 0 && fwd_mem_src2_cnt == 0 && fwd_wb_src2_cnt == 0),
            "All sel_src1/sel_src2 stayed 00"
        );

        // Phase 2: Forwarding Enabled (forward_en = 1)
        run_benchmark(1'b1);
        cycles_fwd  = cycle;
        hazards_fwd = hazard_count;
        bubbles_fwd = bubble_count;
        for (int r = 0; r <= 6; r = r + 1) begin
            regs_fwd[r] = uut.instruction_decode.reg_file.regs[r];
        end

        // ----------------------------------------------------------------
        // Side-by-Side Comparison & Verification Checks
        // ----------------------------------------------------------------
        $display("\n===================================================================================================================");
        $display("                                  FORWARDING ENABLED vs DISABLED COMPARISON                                        ");
        $display("===================================================================================================================");
        $display("  Metric                         | forward_en = 0 (Hazard Stall) | forward_en = 1 (Forwarding) | Improvement");
        $display("  -------------------------------+-------------------------------+-----------------------------+-------------------");
        $display("  Total Execution Cycles         | %29d | %27d | -%0d cycles (%.1f%%)",
                 cycles_no_fwd, cycles_fwd, (cycles_no_fwd - cycles_fwd),
                 100.0 * (cycles_no_fwd - cycles_fwd) / cycles_no_fwd);
        $display("  Hazard Stalls Detected         | %29d | %27d | -%0d stalls",
                 hazards_no_fwd, hazards_fwd, (hazards_no_fwd - hazards_fwd));
        $display("  Bubbles (NOPs) in EXE          | %29d | %27d | -%0d bubbles",
                 bubbles_no_fwd, bubbles_fwd, (bubbles_no_fwd - bubbles_fwd));
        $display("===================================================================================================================");

        check_condition(
            "Forwarding active events occurred",
            ((fwd_mem_src1_cnt + fwd_wb_src1_cnt + fwd_mem_src2_cnt + fwd_wb_src2_cnt) > 0),
            $sformatf("Total forwards = %0d", fwd_mem_src1_cnt + fwd_wb_src1_cnt + fwd_mem_src2_cnt + fwd_wb_src2_cnt)
        );

        check_condition(
            "Cycle count reduced with forwarding",
            (cycles_fwd < cycles_no_fwd),
            $sformatf("%0d < %0d", cycles_fwd, cycles_no_fwd)
        );

        check_condition(
            "Hazard stalls reduced with forwarding",
            (hazards_fwd < hazards_no_fwd),
            $sformatf("%0d < %0d", hazards_fwd, hazards_no_fwd)
        );

        for (int r = 0; r <= 6; r = r + 1) begin
            check_condition(
                $sformatf("Register R%0d matches across both modes", r),
                (regs_fwd[r] === regs_no_fwd[r]),
                $sformatf("no_fwd=0x%08h, fwd=0x%08h", regs_no_fwd[r], regs_fwd[r])
            );
        end

        $display("\n===================================================================================================================");
        $display("  Passed Checks: %0d  |  Failed Checks: %0d", pass_count, fail_count);
        if (fail_count == 0)
            $display("  >>> SUCCESS: FORWARDING UNIT & HAZARD UNIT WORK CORRECTLY IN BOTH MODES! <<<");
        else
            $display("  >>> FAILURE: SOME CHECKS FAILED! <<<");
        $display("===================================================================================================================\n");

        $finish;
    end

    // ----------------------------------------------------------------
    // Cycle-by-Cycle Monitor
    // ----------------------------------------------------------------
    always @(posedge clk) begin
        #1;
        if (!rst) begin
            if (hazard_det) begin
                hazard_count = hazard_count + 1;
                if (forward_en) begin
                    // In forward_en=1, hazard must ONLY trigger when EXE has MEM_R_EN=1 (Load-Use)
                    if (!exe_mem_r) begin
                        $display("  [FAIL] Cycle %0d: Non-Load hazard stall occurred while forward_en=1!", cycle);
                        fail_count = fail_count + 1;
                    end
                end
            end

            if (uut.decode_reg.WB_EN === 1'b0 && uut.decode_reg.MEM_R_EN === 1'b0 &&
                uut.decode_reg.MEM_W_EN === 1'b0 && uut.decode_reg.B === 1'b0) begin
                bubble_count = bubble_count + 1;
            end

            // Track Forwarding MUX selections
            if (sel_src1 === 2'b01) fwd_mem_src1_cnt = fwd_mem_src1_cnt + 1;
            if (sel_src1 === 2'b10) fwd_wb_src1_cnt  = fwd_wb_src1_cnt  + 1;
            if (sel_src2 === 2'b01) fwd_mem_src2_cnt = fwd_mem_src2_cnt + 1;
            if (sel_src2 === 2'b10) fwd_wb_src2_cnt  = fwd_wb_src2_cnt  + 1;

            if (!forward_en && (sel_src1 !== 2'b00 || sel_src2 !== 2'b00)) begin
                $display("  [FAIL] Cycle %0d: Forwarding selector non-zero while forward_en=0! sel1=%b sel2=%b",
                         cycle, sel_src1, sel_src2);
                fail_count = fail_count + 1;
            end
        end
    end

endmodule
