`timescale 1ns / 1ps

// decode.sv
// ID stage: decode + regfile read + immediate gen + control signal generation +
// branch/jump resolution (resolved HERE, not EX, per microarch_spec.md section 5).

package decode_pkg;
    typedef enum logic [2:0] {
        WB_ALU,     // result comes from ALU
        WB_MEM,     // result comes from data memory (LOAD)
        WB_PC4,     // result is PC+4 (JAL/JALR link register)
        WB_IMM_U,   // result is the raw U-type immediate (LUI)
        WB_MAC,     // result comes from MAC accumulator (MACR)
        WB_CSR      // result comes from CSR file (reserved for csr_file.sv)
    } wb_sel_e;

    typedef enum logic [1:0] {
        MAC_NONE,
        MAC_ACC,    // MACC: ACC += rs1*rs2
        MAC_READ,   // MACR: rd = ACC
        MAC_CLR     // MACCLR: ACC = 0
    } mac_op_e;
endpackage

module decode
    import alu_pkg::*;
    import decode_pkg::*;
(
    input  logic        clk,
    input  logic [31:0] instr,
    input  logic [31:0] pc,

    // writeback-stage inputs, feeds the regfile write port
    input  logic         wb_reg_write,
    input  logic [4:0]   wb_rd_addr,
    input  logic [31:0]  wb_rd_data,

    // ID-stage forwarding inputs (needed ONLY for the branch comparator below -
    // rs1_data/rs2_data outputs to EX remain raw regfile reads; EX gets its own
    // separate forwarding via forwarding_unit.sv). See microarch_spec.md section 6
    // for why ID needs its own forwarding network now that branches resolve here.
    input  logic [4:0]   ex_mem_rd_addr,
    input  logic          ex_mem_reg_write,
    input  logic [31:0]  ex_mem_result,
    input  logic [4:0]   mem_wb_rd_addr,
    input  logic          mem_wb_reg_write,
    input  logic [31:0]  mem_wb_result,

    // register values / immediate, for the EX stage
    output logic [31:0]  rs1_data,
    output logic [31:0]  rs2_data,
    output logic [31:0]  imm,
    output logic [4:0]   rs1_addr,
    output logic [4:0]   rs2_addr,
    output logic [4:0]   rd_addr,

    // control signals for EX/MEM/WB
    output alu_op_e       alu_op,
    output logic          alu_src_a_pc,   // 1 = operand A is PC (AUIPC)
    output logic          alu_src_b_imm,  // 1 = operand B is imm, 0 = rs2
    output logic          mem_read,
    output logic          mem_write,
    output logic          reg_write,
    output wb_sel_e        wb_sel,
    output mac_op_e         mac_op,
    output logic          is_csr,
    output logic [11:0]   csr_addr,
    output logic [2:0]    csr_op,

    // control-flow resolution (done here, in ID)
    output logic          is_control_flow, // branch, jal, or jalr
    output logic          resolved_taken,
    output logic [31:0]   resolved_target
);

    // ---- opcode map (microarch_spec.md section 3) ----
    localparam logic [6:0]
        OP_LOAD    = 7'b0000011,
        OP_IMM     = 7'b0010011,
        OP_AUIPC   = 7'b0010111,
        OP_STORE   = 7'b0100011,
        OP_REG     = 7'b0110011,
        OP_LUI     = 7'b0110111,
        OP_BRANCH  = 7'b1100011,
        OP_JALR    = 7'b1100111,
        OP_JAL     = 7'b1101111,
        OP_SYSTEM  = 7'b1110011,
        OP_CUSTOM0 = 7'b0001011;

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic       funct7_alt; // instr[30]: distinguishes SUB/SRA and SRLI/SRAI

    assign opcode     = instr[6:0];
    assign rd_addr     = instr[11:7];
    assign funct3      = instr[14:12];
    assign rs1_addr     = instr[19:15];
    assign rs2_addr     = instr[24:20];
    assign funct7_alt  = instr[30];

    // ---- submodules ----
    imm_gen u_imm_gen (
        .instr   (instr),
        .imm_out (imm)
    );

    reg_file u_regfile (
        .clk      (clk),
        .we       (wb_reg_write),
        .rs1_addr (rs1_addr),
        .rs2_addr (rs2_addr),
        .rd_addr  (wb_rd_addr),
        .rd_data  (wb_rd_data),
        .rs1_data (rs1_data),
        .rs2_data (rs2_data)
    );

    // ---- ID-stage forwarding (for branch comparator only - see spec section 6) ----
    // Priority: EX/MEM (more recent) over MEM/WB. rs1_data/rs2_data (raw regfile
    // reads) are used as the fallback when no producer matches.
    logic [31:0] fwd_rs1, fwd_rs2;
    always_comb begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == rs1_addr))
            fwd_rs1 = ex_mem_result;
        else if (mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == rs1_addr))
            fwd_rs1 = mem_wb_result;
        else
            fwd_rs1 = rs1_data;
    end
    always_comb begin
        if (ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == rs2_addr))
            fwd_rs2 = ex_mem_result;
        else if (mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == rs2_addr))
            fwd_rs2 = mem_wb_result;
        else
            fwd_rs2 = rs2_data;
    end

    // ---- branch comparator (resolved in ID, uses forwarded operands) ----
    logic branch_cond;
    always_comb begin
        unique case (funct3)
            3'b000:  branch_cond = (fwd_rs1 == fwd_rs2);                       // BEQ
            3'b001:  branch_cond = (fwd_rs1 != fwd_rs2);                       // BNE
            3'b100:  branch_cond = ($signed(fwd_rs1) < $signed(fwd_rs2));      // BLT
            3'b101:  branch_cond = ($signed(fwd_rs1) >= $signed(fwd_rs2));     // BGE
            3'b110:  branch_cond = (fwd_rs1 < fwd_rs2);                        // BLTU
            3'b111:  branch_cond = (fwd_rs1 >= fwd_rs2);                       // BGEU
            default: branch_cond = 1'b0;
        endcase
    end

    logic is_branch, is_jal, is_jalr;
    assign is_branch = (opcode == OP_BRANCH);
    assign is_jal     = (opcode == OP_JAL);
    assign is_jalr    = (opcode == OP_JALR);
    assign is_control_flow = is_branch | is_jal | is_jalr;

    always_comb begin
        if (is_jalr)
            resolved_target = (fwd_rs1 + imm) & 32'hFFFF_FFFE; // LSB cleared per spec, uses forwarded rs1
        else
            resolved_target = pc + imm; // BRANCH and JAL both use PC-relative target
    end

    assign resolved_taken = is_jal | is_jalr | (is_branch & branch_cond);

    // ---- MAC decode (custom-0, microarch_spec.md section 4) ----
    logic is_mac;
    assign is_mac = (opcode == OP_CUSTOM0);
    always_comb begin
        if (is_mac) begin
            unique case (funct3)
                3'b000:  mac_op = MAC_ACC;
                3'b001:  mac_op = MAC_READ;
                3'b010:  mac_op = MAC_CLR;
                default: mac_op = MAC_NONE;
            endcase
        end else begin
            mac_op = MAC_NONE;
        end
    end

    // ---- CSR decode (microarch_spec.md section 7) ----
    assign is_csr   = (opcode == OP_SYSTEM) && (funct3 != 3'b000);
    assign csr_addr = instr[31:20];
    assign csr_op   = funct3;

    // ---- ALU op decode ----
    logic is_r_type, is_i_type_alu;
    assign is_r_type      = (opcode == OP_REG);
    assign is_i_type_alu  = (opcode == OP_IMM);

    always_comb begin
        if (is_r_type || is_i_type_alu) begin
            unique case (funct3)
                3'b000: begin
                    if (is_r_type && funct7_alt) alu_op = ALU_SUB; // SUB only valid for R-type
                    else                          alu_op = ALU_ADD;
                end
                3'b001:  alu_op = ALU_SLL;
                3'b010:  alu_op = ALU_SLT;
                3'b011:  alu_op = ALU_SLTU;
                3'b100:  alu_op = ALU_XOR;
                3'b101: begin
                    if (funct7_alt) alu_op = ALU_SRA; // SRLI/SRAI or SRL/SRA
                    else             alu_op = ALU_SRL;
                end
                3'b110:  alu_op = ALU_OR;
                3'b111:  alu_op = ALU_AND;
                default: alu_op = ALU_ADD;
            endcase
        end else begin
            alu_op = ALU_ADD; // address calc (LOAD/STORE), AUIPC (pc+imm)
        end
    end

    // ---- main control ----
    always_comb begin
        // defaults
        alu_src_a_pc  = 1'b0;
        alu_src_b_imm = 1'b0;
        mem_read      = 1'b0;
        mem_write     = 1'b0;
        reg_write     = 1'b0;
        wb_sel        = WB_ALU;

        unique case (opcode)
            OP_REG: begin
                reg_write = 1'b1;
                // alu_src_b_imm = 0 (rs2), alu_src_a_pc = 0 (rs1) -- defaults correct
            end
            OP_IMM: begin
                reg_write     = 1'b1;
                alu_src_b_imm = 1'b1;
            end
            OP_LOAD: begin
                reg_write     = 1'b1;
                alu_src_b_imm = 1'b1;
                mem_read      = 1'b1;
                wb_sel        = WB_MEM;
            end
            OP_STORE: begin
                alu_src_b_imm = 1'b1;
                mem_write     = 1'b1;
            end
            OP_LUI: begin
                reg_write = 1'b1;
                wb_sel    = WB_IMM_U;
            end
            OP_AUIPC: begin
                reg_write     = 1'b1;
                alu_src_a_pc  = 1'b1;
                alu_src_b_imm = 1'b1;
            end
            OP_JAL, OP_JALR: begin
                reg_write = 1'b1;
                wb_sel    = WB_PC4;
            end
            OP_BRANCH: begin
                // no reg_write
            end
            OP_CUSTOM0: begin
                reg_write = (mac_op == MAC_READ); // only MACR writes rd
                wb_sel    = WB_MAC;
            end
            OP_SYSTEM: begin
                reg_write = is_csr; // CSR ops write old value to rd (ECALL/EBREAK: no write)
                wb_sel    = WB_CSR;
            end
            default: begin
                // unrecognized opcode: no side effects
            end
        endcase
    end

endmodule