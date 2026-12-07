module Forwarding_Unit (
    input [3:0] src1,
    input [3:0] src2,
    input [3:0] WB_Dest,
    input       WB_WB_EN,
    input [3:0] MEM_Dest,
    input       MEM_WB_EN,
    input       forward_en,
    output logic [1:0] sel_src1,
    output logic [1:0] sel_src2
);

    always_comb begin
        
        if (forward_en) begin

            sel_src1 = 2'd0;
            sel_src2 = 2'd0;

            if (MEM_WB_EN && (MEM_Dest == src1))
                sel_src1 = 2'd1;
            else if (WB_WB_EN && (WB_Dest == src1))
                sel_src1 = 2'd2;

            if (MEM_WB_EN && (MEM_Dest == src2))
                sel_src2 = 2'd1;
            else if (WB_WB_EN && (WB_Dest == src2))
                sel_src2 = 2'd2;    

        end
        else begin
            sel_src1 = 2'd0;
            sel_src2 = 2'd0; 
        end
    end    

endmodule       