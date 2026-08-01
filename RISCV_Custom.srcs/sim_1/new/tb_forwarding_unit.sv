`timescale 1ns / 1ps
// tb_forwarding_unit.sv
`define CHECK(actual, expected, name) \
    if ((actual) !== (expected)) begin \
        $display("FAIL: %s", name); errors++; \
    end else begin \
        $display("PASS: %s", name); \
    end

module tb_forwarding_unit;
    logic [4:0] id_ex_rs1_addr, id_ex_rs2_addr;
    logic [4:0] ex_mem_rd_addr; logic ex_mem_reg_write;
    logic [4:0] mem_wb_rd_addr; logic mem_wb_reg_write;
    logic [1:0] forward_a, forward_b;
    int errors = 0;

    forwarding_unit dut (.*);

    initial begin
        // no hazard
        id_ex_rs1_addr=1; id_ex_rs2_addr=2;
        ex_mem_rd_addr=0; ex_mem_reg_write=0;
        mem_wb_rd_addr=0; mem_wb_reg_write=0;
        #1;
        `CHECK(forward_a, 2'b00, "no hazard: forward_a=00")
        `CHECK(forward_b, 2'b00, "no hazard: forward_b=00")

        // EX/MEM forwards to rs1
        ex_mem_rd_addr=1; ex_mem_reg_write=1;
        #1;
        `CHECK(forward_a, 2'b01, "EX/MEM forwards rs1")
        `CHECK(forward_b, 2'b00, "EX/MEM no match rs2")

        // MEM/WB forwards to rs2 (EX/MEM inactive)
        ex_mem_reg_write=0;
        mem_wb_rd_addr=2; mem_wb_reg_write=1;
        #1;
        `CHECK(forward_a, 2'b00, "MEM/WB no match rs1")
        `CHECK(forward_b, 2'b10, "MEM/WB forwards rs2")

        // EX/MEM priority over MEM/WB when both match rs1
        ex_mem_rd_addr=1; ex_mem_reg_write=1;
        mem_wb_rd_addr=1; mem_wb_reg_write=1;
        #1;
        `CHECK(forward_a, 2'b01, "EX/MEM priority over MEM/WB")

        // x0 never forwarded
        ex_mem_rd_addr=0; ex_mem_reg_write=1;
        mem_wb_rd_addr=0; mem_wb_reg_write=1;
        id_ex_rs1_addr=0; id_ex_rs2_addr=0;
        #1;
        `CHECK(forward_a, 2'b00, "x0 never forwarded (rs1)")
        `CHECK(forward_b, 2'b00, "x0 never forwarded (rs2)")

        if (errors == 0) $display("ALL FORWARDING_UNIT TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule