`timescale 1ns/1ps

module dcim_pe #(
    parameter integer NUM_ROW = 256,
    parameter integer PSUM_W  = 12,
    parameter integer ACC_W   = 20
) (
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        clear,
    input  wire                        acc_en,
    input  wire                        out_en,
    input  wire                        signed_en,
    input  wire                        is_msb,
    input  wire signed [NUM_ROW*4-1:0] p_flat,
    output wire signed [ACC_W-1:0]     q_out
);

    wire signed [PSUM_W-1:0] part_sum;

    adder_tree #(
        .NUM_ROW(NUM_ROW)
    ) u_adder_tree (
        .p_flat(p_flat),
        .part_out(part_sum)
    );

    dcim_acc #(
        .PSUM_W(PSUM_W),
        .ACC_W(ACC_W)
    ) u_dcim_acc (
        .clk(clk),
        .rst_n(rst_n),
        .clear(clear),
        .acc_en(acc_en),
        .out_en(out_en),
        .signed_en(signed_en),
        .is_msb(is_msb),
        .psum_in(part_sum),
        .q_out(q_out)
    );

endmodule