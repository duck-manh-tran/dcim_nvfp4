`timescale 1ns/1ps

module dcim_w4b_col #(
    parameter integer NUM_ROW = 256,
    parameter         T_NOR_R = 0.030,
    parameter         T_NOR_F = 0.020,
    parameter         T_INV_R = 0.015,
    parameter         T_INV_F = 0.012
) (
    input  wire [NUM_ROW-1:0]          wl,
    input  wire [NUM_ROW-1:0]          in,
    input  wire [3:0]                  weight,
    output wire [NUM_ROW*4-1:0]        w_mem_val_flat,
    output wire signed [NUM_ROW*4-1:0] p_flat
);

    genvar row_idx;
    generate
        for (row_idx = 0; row_idx < NUM_ROW; row_idx = row_idx + 1) begin : gen_row
            dcim_w4b #(
                .T_NOR_R(T_NOR_R),
                .T_NOR_F(T_NOR_F),
                .T_INV_R(T_INV_R),
                .T_INV_F(T_INV_F)
            ) u_dcim_w4b (
                .wl(wl[row_idx]),
                .in(in[row_idx]),
                .weight(weight),
                .w_mem_val(w_mem_val_flat[row_idx*4 +: 4]),
                .prod(p_flat[row_idx*4 +: 4])
            );
        end
    endgenerate

endmodule