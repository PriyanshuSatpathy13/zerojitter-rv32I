`timescale 1ns / 1ps


module forwarding_unit (
    input  logic [4:0] id_ex_rs1_addr,
    input  logic [4:0] id_ex_rs2_addr,

    input  logic [4:0] ex_mem_rd_addr,
    input  logic         ex_mem_reg_write,

    input  logic [4:0] mem_wb_rd_addr,
    input  logic         mem_wb_reg_write,

    output logic [1:0] forward_a, // 00 = no forward (use ID/EX.rs1_data), 01 = EX/MEM, 10 = MEM/WB
    output logic [1:0] forward_b
);

    always_comb begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == id_ex_rs1_addr))
            forward_a = 2'b01;
        else if (mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == id_ex_rs1_addr))
            forward_a = 2'b10;
        else
            forward_a = 2'b00;
    end

    always_comb begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == id_ex_rs2_addr))
            forward_b = 2'b01;
        else if (mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == id_ex_rs2_addr))
            forward_b = 2'b10;
        else
            forward_b = 2'b00;
    end

endmodule