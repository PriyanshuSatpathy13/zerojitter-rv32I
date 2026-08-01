`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////

module tb_alu;
    import alu_pkg::*;
    
    logic[31:0] a,b,result,expected;
    alu_op_e op;
    
    int errors=0;
    
    Alu dut(.a(a),.b(b),.op(op),.result(result));
    
    task automatic check(string name);
        #1;
        if(result!==expected)begin
            $display("FAIL: %-20s a=%h b=%h got=%h expected=%h", name,a,b,result,expected);
            errors++;
        end else begin
            $display("PASS: %20s a=%h b=%h result=%h", name,a,b,result);
            end
            endtask
     initial begin
        a = 32'd10;        b = 32'd5;         op = ALU_ADD;  expected = 32'd15;        check("ADD 10+5");
        a = 32'd5;         b = 32'd10;        op = ALU_SUB;  expected = -32'sd5;       check("SUB 5-10 (neg)");
        a = 32'd1;         b = 32'd4;         op = ALU_SLL;  expected = 32'd16;        check("SLL 1<<4");
        a = -32'sd1;       b = 32'd1;         op = ALU_SLT;  expected = 32'd1;         check("SLT -1<1 signed");
        a = -32'sd1;       b = 32'd1;         op = ALU_SLTU; expected = 32'd0;         check("SLTU 0xFFFFFFFF<1 unsigned");
        a = 32'hF0F0F0F0;  b = 32'hFFFFFFFF;  op = ALU_XOR;  expected = 32'h0F0F0F0F;  check("XOR");
        a = 32'hFFFFFFFF;  b = 32'd4;         op = ALU_SRL;  expected = 32'h0FFFFFFF;  check("SRL logical");
        a = -32'sd16;      b = 32'd2;         op = ALU_SRA;  expected = -32'sd4;       check("SRA arithmetic (neg)");
        a = 32'hF0F0F0F0;  b = 32'h0F0F0F0F;  op = ALU_OR;   expected = 32'hFFFFFFFF;  check("OR");
        a = 32'hFF00FF00;  b = 32'h0F0F0F0F;  op = ALU_AND;  expected = 32'h0F000F00;  check("AND");
 
        if (errors == 0) $display("ALL ALU TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
 
     $finish;
     end         
        
endmodule
