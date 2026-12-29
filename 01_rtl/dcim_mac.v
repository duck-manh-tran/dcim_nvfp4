`timescale 1ns/1ps

module dcim_mac #(
    parameter integer PSUM_W = 12,
    parameter integer ACC_W  = 20
) (
    input  wire                       clk,
    input  wire                       rst_n,
    input  wire                       clear,
    input  wire                       acc_en,
    input  wire                       out_en,
    input  wire                       signed_en,
    input  wire                       is_msb,
    input  wire signed [PSUM_W-1:0]   psum_in,
    output reg  signed [ACC_W-1:0]    q_out
);

    reg                       clear_reg;
    reg                       signed_reg;
    reg                       is_msb_reg;
    reg  signed [PSUM_W-1:0]  psum_reg;
    reg  signed [ACC_W-1:0]   b_reg;

    wire                      inv_en;
    wire                      cin_bit;
    wire signed [PSUM_W-1:0]  psum_mux;
    wire signed [ACC_W-1:0]   a_ext;
    wire signed [ACC_W-1:0]   b_shift;
    wire signed [ACC_W-1:0]   sum_comb;

    assign inv_en   = signed_reg & is_msb_reg;
    assign cin_bit  = inv_en;
    assign psum_mux = inv_en ? ~psum_reg : psum_reg;

    assign a_ext    = {{(ACC_W - PSUM_W){psum_mux[PSUM_W-1]}}, psum_mux};
    assign b_shift  = clear_reg ? {ACC_W{1'b0}} : {b_reg[ACC_W-2:0], 1'b0};
    assign sum_comb = a_ext + b_shift + $signed({{(ACC_W-1){1'b0}}, cin_bit});

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            psum_reg   <= {PSUM_W{1'b0}};
            clear_reg  <= 1'b0;
            signed_reg <= 1'b0;
            is_msb_reg <= 1'b0;
            b_reg      <= {ACC_W{1'b0}};
        end else if (acc_en) begin
            psum_reg   <= psum_in;
            clear_reg  <= clear;
            signed_reg <= signed_en;
            is_msb_reg <= is_msb;
            b_reg      <= sum_comb;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            q_out <= {ACC_W{1'b0}};
        end else if (out_en) begin
            q_out <= sum_comb;
        end
    end

endmodule