`timescale 1ns / 1ps
// tb_hazard_unit.sv
`define CHECK(actual, expected, name) \
    if ((actual) !== (expected)) begin \
        $display("FAIL: %s", name); errors++; \
    end else begin \
        $display("PASS: %s", name); \
    end

module tb_hazard_unit;
    logic [4:0] id_rs1_addr, id_rs2_addr;
    logic id_is_control_flow;
    logic [4:0] id_ex_rd_addr; logic id_ex_reg_write; logic id_ex_mem_read;
    logic [4:0] ex_mem_rd_addr; logic ex_mem_reg_write; logic ex_mem_mem_read;
    logic stall_pc, stall_if_id, bubble_id_ex;
    int errors = 0;

    hazard_unit dut (.*);

    task automatic clear_all();
        id_rs1_addr = 0; id_rs2_addr = 0; id_is_control_flow = 0;
        id_ex_rd_addr = 0; id_ex_reg_write = 0; id_ex_mem_read = 0;
        ex_mem_rd_addr = 0; ex_mem_reg_write = 0; ex_mem_mem_read = 0;
    endtask

    initial begin
        // ---- no hazard ----
        clear_all(); id_rs1_addr = 1; id_rs2_addr = 2;
        #1;
        `CHECK(stall_pc, 1'b0, "no hazard: no stall")

        // ---- (a) classic load-use, non-branch consumer ----
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 0;
        id_ex_rd_addr = 1; id_ex_reg_write = 1; id_ex_mem_read = 1; // load in EX, rd=1
        #1;
        `CHECK(stall_pc, 1'b1, "(a) load-use non-branch: stall")

        // ---- (a) negative: ALU producer in EX, non-branch consumer -> NO stall ----
        // (normal EX-stage forwarding will handle this one cycle later)
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 0;
        id_ex_rd_addr = 1; id_ex_reg_write = 1; id_ex_mem_read = 0; // ALU op in EX, rd=1
        #1;
        `CHECK(stall_pc, 1'b0, "(a-neg) ALU producer, non-branch consumer: no stall")

        // ---- (b) branch depends on ALU producer still in EX ----
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 1; // branch in ID
        id_ex_rd_addr = 1; id_ex_reg_write = 1; id_ex_mem_read = 0; // ALU op in EX, rd=1
        #1;
        `CHECK(stall_pc, 1'b1, "(b) branch vs ALU-producer-in-EX: stall")

        // ---- (b) negative: branch, but no address match ----
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 1;
        id_ex_rd_addr = 5; id_ex_reg_write = 1; id_ex_mem_read = 0; // rd=5, no match
        #1;
        `CHECK(stall_pc, 1'b0, "(b-neg) branch, no address match: no stall")

        // ---- (c) branch depends on load two stages back (EX/MEM) ----
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 1; // branch still stalled, retrying
        id_ex_rd_addr = 0; id_ex_reg_write = 0; id_ex_mem_read = 0; // EX now holds a bubble
        ex_mem_rd_addr = 1; ex_mem_reg_write = 1; ex_mem_mem_read = 1; // load now in EX/MEM, rd=1
        #1;
        `CHECK(stall_pc, 1'b1, "(c) branch vs load-two-back: stall")

        // ---- (c) negative: non-branch consumer, load in EX/MEM -> no stall ----
        // (MEM/WB forwarding via forwarding_unit will pick this up normally when
        //  the consumer itself reaches EX -- no ID-stage stall needed)
        clear_all();
        id_rs1_addr = 1; id_rs2_addr = 2; id_is_control_flow = 0;
        ex_mem_rd_addr = 1; ex_mem_reg_write = 1; ex_mem_mem_read = 1;
        #1;
        `CHECK(stall_pc, 1'b0, "(c-neg) non-branch consumer, load in EX/MEM: no stall")

        // ---- x0 never triggers a hazard ----
        clear_all();
        id_rs1_addr = 0; id_rs2_addr = 0; id_is_control_flow = 1;
        id_ex_rd_addr = 0; id_ex_reg_write = 1; id_ex_mem_read = 1;
        #1;
        `CHECK(stall_pc, 1'b0, "x0 never hazards")

        if (errors == 0) $display("ALL HAZARD_UNIT TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule
