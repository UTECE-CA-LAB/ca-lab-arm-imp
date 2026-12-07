module ARM_WRAP (
    input clk,
    input key1
);

    wire deb_out, rst;

    debouncer deb_inst (
        .SIGNAL_I(key1),
        .CLK_I(clk),
        .SIGNAL_O(deb_out)
    );
    assign rst = ~deb_out;

    ARM ARM_inst (
        .clk(clk),
        .rst(rst),
        .forward_en(forward_en)
    );

    ILA ila_inst (
        .clk(clk),

        .probe0(rst),                    // [0:0]
        .probe1(ARM_inst.instruction_decode.reg_file.regs[0]),         // [31:0]
        .probe2(ARM_inst.instruction_decode.reg_file.regs[1]),         // [31:0]
        .probe3(ARM_inst.instruction_decode.reg_file.regs[2]),        // [31:0]
        .probe4(ARM_inst.instruction_decode.reg_file.regs[3]),        // [31:0]
        .probe5(ARM_inst.instruction_decode.reg_file.regs[4]),         // [31:0]
        .probe6(ARM_inst.instruction_decode.reg_file.regs[5]),     // [31:0] ID instruction (from IF/ID reg)
        .probe7(ARM_inst.instruction_decode.reg_file.regs[6]),
        .probe8(forward_en)
    );

    wire forward_en;
    
    vio_0 vio (
      .clk(clk),                // input wire clk
      .probe_in0(1'b0),    // input wire [0 : 0] probe_in0
      .probe_out0(forward_en)  // output wire [0 : 0] probe_out0
    );

endmodule
