`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////


module hazard_unit (
    input  logic [4:0] id_rs1_addr,
    input  logic [4:0] id_rs2_addr,
    input  logic         id_is_control_flow,

    input  logic [4:0] id_ex_rd_addr,
    input  logic         id_ex_reg_write,
    input  logic         id_ex_mem_read,

    input  logic [4:0] ex_mem_rd_addr,
    input  logic         ex_mem_reg_write,
    input  logic         ex_mem_mem_read,

    output logic stall_pc,     // freeze PC
    output logic stall_if_id,  // freeze IF/ID register
    output logic bubble_id_ex  // insert NOP into ID/EX
);

    logic producer_ex_matches, producer_exmem_matches;

    assign producer_ex_matches =
        id_ex_reg_write && (id_ex_rd_addr != 5'd0) &&
        ((id_ex_rd_addr == id_rs1_addr) || (id_ex_rd_addr == id_rs2_addr));

    assign producer_exmem_matches =
        ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) &&
        ((ex_mem_rd_addr == id_rs1_addr) || (ex_mem_rd_addr == id_rs2_addr));

    logic hazard_a_or_b, hazard_c;

    // (a) classic load-use (mem_read) merged with (b) branch-vs-EX-producer
    assign hazard_a_or_b = producer_ex_matches && (id_ex_mem_read || id_is_control_flow);

    // (c) branch-vs-load-two-back
    assign hazard_c = id_is_control_flow && ex_mem_mem_read && producer_exmem_matches;

    logic stall;
    assign stall = hazard_a_or_b || hazard_c;

    assign stall_pc    = stall;
    assign stall_if_id = stall;
    assign bubble_id_ex = stall;

endmodule
