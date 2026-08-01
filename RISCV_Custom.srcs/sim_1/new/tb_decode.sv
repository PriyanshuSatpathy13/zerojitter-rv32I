// tb_decode.sv
`define CHECK(actual, expected, name) \
    if ((actual) !== (expected)) begin \
        $display("FAIL: %s", name); errors++; \
    end else begin \
        $display("PASS: %s", name); \
    end

module tb_decode;
    import alu_pkg::*;
    import decode_pkg::*;

    logic        clk = 0;
    logic [31:0] instr;
    logic [31:0] pc;
    logic         wb_reg_write;
    logic [4:0]   wb_rd_addr;
    logic [31:0]  wb_rd_data;
    logic [4:0]   ex_mem_rd_addr;
    logic          ex_mem_reg_write;
    logic [31:0]  ex_mem_result;
    logic [4:0]   mem_wb_rd_addr;
    logic          mem_wb_reg_write;
    logic [31:0]  mem_wb_result;

    logic [31:0]  rs1_data, rs2_data, imm;
    logic [4:0]   rs1_addr, rs2_addr, rd_addr;
    alu_op_e       alu_op;
    logic          alu_src_a_pc, alu_src_b_imm, mem_read, mem_write, reg_write;
    wb_sel_e        wb_sel;
    mac_op_e        mac_op;
    logic          is_csr;
    logic [11:0]   csr_addr;
    logic [2:0]    csr_op;
    logic          is_control_flow, resolved_taken;
    logic [31:0]   resolved_target;

    int errors = 0;

    always #5 clk = ~clk;

    decode dut (.*);

    task automatic wb_write(input [4:0] addr, input [31:0] data);
        @(negedge clk);
        wb_reg_write = 1'b1;
        wb_rd_addr   = addr;
        wb_rd_data   = data;
    endtask

    initial begin
        wb_reg_write = 0; wb_rd_addr = 0; wb_rd_data = 0; pc = 32'd100;
        ex_mem_rd_addr = 0; ex_mem_reg_write = 0; ex_mem_result = 0;
        mem_wb_rd_addr = 0; mem_wb_reg_write = 0; mem_wb_result = 0;

        // preload x1=5, x2=5, x3=10 for branch tests
        wb_write(5'd1, 32'd5);
        wb_write(5'd2, 32'd5);
        wb_write(5'd3, 32'd10);
        @(negedge clk); wb_reg_write = 0;

        // ---- ADDI x1, x0, 5 ----
        instr = {12'd5, 5'd0, 3'b000, 5'd1, 7'b0010011};
        #1;
        `CHECK(reg_write, 1'b1, "ADDI reg_write")
        `CHECK(alu_src_b_imm, 1'b1, "ADDI alu_src_b_imm")
        `CHECK(alu_op, ALU_ADD, "ADDI alu_op=ADD")
        `CHECK(wb_sel, WB_ALU, "ADDI wb_sel=ALU")
        `CHECK(is_control_flow, 1'b0, "ADDI not control flow")

        // ---- ADD x4, x1, x2 (funct7=0) ----
        instr = {7'b0000000, 5'd2, 5'd1, 3'b000, 5'd4, 7'b0110011};
        #1;
        `CHECK(alu_op, ALU_ADD, "ADD alu_op=ADD")
        `CHECK(reg_write, 1'b1, "ADD reg_write")

        // ---- SUB x4, x1, x2 (funct7=0100000) ----
        instr = {7'b0100000, 5'd2, 5'd1, 3'b000, 5'd4, 7'b0110011};
        #1;
        `CHECK(alu_op, ALU_SUB, "SUB alu_op=SUB")

        // ---- SRLI x1, x1, 4 (funct7=0000000) ----
        instr = {7'b0000000, 5'd4, 5'd1, 3'b101, 5'd1, 7'b0010011};
        #1;
        `CHECK(alu_op, ALU_SRL, "SRLI alu_op=SRL")

        // ---- SRAI x1, x1, 4 (funct7=0100000) ----
        instr = {7'b0100000, 5'd4, 5'd1, 3'b101, 5'd1, 7'b0010011};
        #1;
        `CHECK(alu_op, ALU_SRA, "SRAI alu_op=SRA")

        // ---- BEQ x1, x2, +8 (taken: x1==x2==5) ----
        instr = {1'b0, 6'b000000, 5'd2, 5'd1, 3'b000, 4'b0100, 1'b0, 7'b1100011};
        #1;
        `CHECK(is_control_flow, 1'b1, "BEQ is_control_flow")
        `CHECK(resolved_taken, 1'b1, "BEQ taken (equal)")
        `CHECK(resolved_target, pc + 32'd8, "BEQ target = pc+8")

        // ---- BNE x1, x3, +8 (taken: 5 != 10) ----
        instr = {1'b0, 6'b000000, 5'd3, 5'd1, 3'b001, 4'b0100, 1'b0, 7'b1100011};
        #1;
        `CHECK(resolved_taken, 1'b1, "BNE taken (not equal)")

        // ---- BNE x1, x2, +8 (not taken: 5 == 5) ----
        instr = {1'b0, 6'b000000, 5'd2, 5'd1, 3'b001, 4'b0100, 1'b0, 7'b1100011};
        #1;
        `CHECK(resolved_taken, 1'b0, "BNE not taken (equal)")

        // ---- JAL x5, +100 ----
        instr = {1'b0, 10'd50, 1'b0, 8'd0, 5'd5, 7'b1101111}; // imm = 100 (encoded per J-type)
        #1;
        `CHECK(is_control_flow, 1'b1, "JAL is_control_flow")
        `CHECK(resolved_taken, 1'b1, "JAL always taken")
        `CHECK(wb_sel, WB_PC4, "JAL wb_sel=PC4")
        `CHECK(reg_write, 1'b1, "JAL reg_write")

        // ---- JALR x5, x1, 4  (target = (5+4) & ~1 = 8) ----
        instr = {12'd4, 5'd1, 3'b000, 5'd5, 7'b1100111};
        #1;
        `CHECK(resolved_target, 32'd8, "JALR target=(rs1+imm)&~1")

        // ---- LUI x2, 0x12345 ----
        instr = {20'h12345, 5'd2, 7'b0110111};
        #1;
        `CHECK(wb_sel, WB_IMM_U, "LUI wb_sel=IMM_U")
        `CHECK(reg_write, 1'b1, "LUI reg_write")
        `CHECK(is_control_flow, 1'b0, "LUI not control flow")

        // ---- LW x2, 4(x1) ----
        instr = {12'd4, 5'd1, 3'b010, 5'd2, 7'b0000011};
        #1;
        `CHECK(mem_read, 1'b1, "LW mem_read")
        `CHECK(alu_src_b_imm, 1'b1, "LW alu_src_b_imm")
        `CHECK(wb_sel, WB_MEM, "LW wb_sel=MEM")

        // ---- SW x2, 4(x1) ----
        instr = {7'd0, 5'd2, 5'd1, 3'b010, 5'd4, 7'b0100011};
        #1;
        `CHECK(mem_write, 1'b1, "SW mem_write")
        `CHECK(reg_write, 1'b0, "SW no reg_write")

        // ---- MACC x0, x1, x2 (funct3=000) ----
        instr = {7'd0, 5'd2, 5'd1, 3'b000, 5'd0, 7'b0001011};
        #1;
        `CHECK(mac_op, MAC_ACC, "MACC mac_op=ACC")
        `CHECK(reg_write, 1'b0, "MACC no reg_write")

        // ---- MACR x6 (funct3=001) ----
        instr = {7'd0, 5'd0, 5'd0, 3'b001, 5'd6, 7'b0001011};
        #1;
        `CHECK(mac_op, MAC_READ, "MACR mac_op=READ")
        `CHECK(reg_write, 1'b1, "MACR reg_write")
        `CHECK(wb_sel, WB_MAC, "MACR wb_sel=MAC")

        // ---- CSRRW x7, 0x800, x1 ----
        instr = {12'h800, 5'd1, 3'b001, 5'd7, 7'b1110011};
        #1;
        `CHECK(is_csr, 1'b1, "CSRRW is_csr")
        `CHECK(csr_addr, 12'h800, "CSRRW csr_addr")
        `CHECK(reg_write, 1'b1, "CSRRW reg_write")
        `CHECK(wb_sel, WB_CSR, "CSRRW wb_sel=CSR")

        // ---- ID-forwarding: EX/MEM forwards into a branch comparator ----
        // x1's regfile value is stale (5); EX/MEM says x1 is actually about to become 10.
        // BEQ x1, x3, +8 : with forwarding, x1(fwd)=10 == x3(regfile)=10 -> taken.
        ex_mem_reg_write = 1'b1; ex_mem_rd_addr = 5'd1; ex_mem_result = 32'd10;
        instr = {1'b0, 6'b000000, 5'd3, 5'd1, 3'b000, 4'b0100, 1'b0, 7'b1100011}; // BEQ x1,x3,+8
        #1;
        `CHECK(resolved_taken, 1'b1, "ID-fwd EX/MEM: BEQ taken using forwarded x1=10")
        ex_mem_reg_write = 1'b0; ex_mem_rd_addr = 5'd0; ex_mem_result = 32'd0;

        // ---- ID-forwarding: MEM/WB forwards into a branch comparator ----
        // x1's regfile value is stale (5); MEM/WB says x1 is actually 10.
        mem_wb_reg_write = 1'b1; mem_wb_rd_addr = 5'd1; mem_wb_result = 32'd10;
        instr = {1'b0, 6'b000000, 5'd3, 5'd1, 3'b000, 4'b0100, 1'b0, 7'b1100011}; // BEQ x1,x3,+8
        #1;
        `CHECK(resolved_taken, 1'b1, "ID-fwd MEM/WB: BEQ taken using forwarded x1=10")
        mem_wb_reg_write = 1'b0; mem_wb_rd_addr = 5'd0; mem_wb_result = 32'd0;

        // ---- ID-forwarding priority: EX/MEM wins over MEM/WB when both match ----
        ex_mem_reg_write = 1'b1;  ex_mem_rd_addr  = 5'd1; ex_mem_result  = 32'd10; // newer, correct value
        mem_wb_reg_write = 1'b1;  mem_wb_rd_addr  = 5'd1; mem_wb_result  = 32'd999; // stale, should be ignored
        instr = {1'b0, 6'b000000, 5'd3, 5'd1, 3'b000, 4'b0100, 1'b0, 7'b1100011}; // BEQ x1,x3,+8
        #1;
        `CHECK(resolved_taken, 1'b1, "ID-fwd priority: EX/MEM overrides stale MEM/WB")
        ex_mem_reg_write = 1'b0; ex_mem_rd_addr = 5'd0; ex_mem_result = 32'd0;
        mem_wb_reg_write = 1'b0; mem_wb_rd_addr = 5'd0; mem_wb_result = 32'd0;

        if (errors == 0) $display("ALL DECODE TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);

        $finish;
    end
endmodule