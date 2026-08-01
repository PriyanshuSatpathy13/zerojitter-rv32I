`timescale 1ns / 1ps



module tb_imm_gen;
    logic [31:0] instr;
    logic [31:0] imm_out;
    logic signed [31:0] expected;
    int errors=0;
    
    
    imm_gen dut(
        .instr(instr),
        .imm_out(imm_out)
    );
    
    task automatic check(string name);
        
        #1;
        if(imm_out!==expected) begin
            $display("FAIL: %-24s instr=%h got=%h expected=%h", name, instr, imm_out,expected);
            errors++;
           end else begin
            $display("PASS:%-24s instr=%h imm=%h", name, instr, imm_out); 
            end
    endtask
    
    initial begin
        // ---- I-type: ADDI (opcode 0010011) ----
        expected = -32'sd1;
        instr = {expected[11:0], 5'd3, 3'b000, 5'd1, 7'b0010011};
        check("I-type imm=-1");
 
        expected = 32'sd100;
        instr = {expected[11:0], 5'd3, 3'b000, 5'd1, 7'b0010011};
        check("I-type imm=100");
 
        expected = -32'sd2048; // most negative 12-bit value
        instr = {expected[11:0], 5'd3, 3'b000, 5'd1, 7'b0010011};
        check("I-type imm=-2048 (min)");
 
        // ---- S-type: SW (opcode 0100011, funct3=010) ----
        expected = -32'sd4;
        instr = {expected[11:5], 5'd2, 5'd1, 3'b010, expected[4:0], 7'b0100011};
        check("S-type imm=-4");
 
        expected = 32'sd2047; // max 12-bit value
        instr = {expected[11:5], 5'd2, 5'd1, 3'b010, expected[4:0], 7'b0100011};
        check("S-type imm=2047 (max)");
 
        // ---- B-type: BEQ (opcode 1100011, funct3=000) ----
        // imm must be even (bit0 hard-wired to 0), 13-bit signed range
        expected = 32'sd16;
        instr = {expected[12], expected[10:5], 5'd2, 5'd1, 3'b000,
                 expected[4:1], expected[11], 7'b1100011};
        check("B-type imm=16");
 
        expected = -32'sd16;
        instr = {expected[12], expected[10:5], 5'd2, 5'd1, 3'b000,
                 expected[4:1], expected[11], 7'b1100011};
        check("B-type imm=-16");
 
        expected = -32'sd4096; // min 13-bit value
        instr = {expected[12], expected[10:5], 5'd2, 5'd1, 3'b000,
                 expected[4:1], expected[11], 7'b1100011};
        check("B-type imm=-4096 (min)");
 
        // ---- U-type: LUI (opcode 0110111) ----
        expected = 32'h12345000; // lower 12 bits must be 0
        instr = {expected[31:12], 5'd1, 7'b0110111};
        check("U-type imm=0x12345000");
 
        // ---- J-type: JAL (opcode 1101111) ----
        // imm must be even, 21-bit signed range
        expected = 32'sd2048;
        instr = {expected[20], expected[10:1], expected[11], expected[19:12],
                 5'd1, 7'b1101111};
        check("J-type imm=2048");
 
        expected = -32'sd2048;
        instr = {expected[20], expected[10:1], expected[11], expected[19:12],
                 5'd1, 7'b1101111};
        check("J-type imm=-2048");
 
        expected = -32'sd1048576; // min 21-bit value
        instr = {expected[20], expected[10:1], expected[11], expected[19:12],
                 5'd1, 7'b1101111};
        check("J-type imm=-1048576 (min)");
 
        // ---- R-type / custom-0: no immediate ----
        expected = 32'b0;
        instr = {7'b0, 5'd2, 5'd1, 3'b000, 5'd3, 7'b0110011}; // ADD
        check("R-type imm=0 (ADD)");
 
        instr = {7'b0, 5'd2, 5'd1, 3'b000, 5'd3, 7'b0001011}; // custom-0 MACC
        check("custom-0 imm=0 (MACC)");
 
        if (errors == 0)
            $display("ALL IMM_GEN TESTS PASSED");
        else
            $display("%0d TEST(S) FAILED", errors);
 
        $finish;
    end
       
        

endmodule
