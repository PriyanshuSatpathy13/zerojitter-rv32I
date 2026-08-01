`timescale 1ns / 1ps

package alu_pkg;
    typedef enum logic [3:0]{
    ALU_ADD,
    ALU_SUB,
    ALU_SLL,
    ALU_SLT,
    ALU_SLTU,
    ALU_XOR,
    ALU_SRL,
    ALU_SRA,
    ALU_OR,
    ALU_AND
    } alu_op_e;
endpackage
    
    
module Alu
import alu_pkg::*;
(
    input logic [31:0] a,
    input logic [31:0]b,
    input alu_op_e op,
    output logic [31:0] result
    

    );
    always_comb begin
        unique case(op) 
        ALU_ADD:  result = a + b;
        ALU_SUB:  result = a - b;
        ALU_SLL:  result = a << b[4:0];
        ALU_SLT:  result = {31'b0, ($signed(a) < $signed(b))};
        ALU_SLTU: result = {31'b0, (a < b)};
        ALU_XOR:  result = a ^ b;
        ALU_SRL:  result = a >> b[4:0];
        ALU_SRA:  result = $signed(a) >>> b[4:0];
        ALU_OR:   result = a | b;
        ALU_AND:  result = a & b;
        default:  result = 32'b0;
        
        
        endcase
        end
endmodule
