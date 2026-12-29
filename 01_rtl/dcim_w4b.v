`timescale 1ns/1ps

module dcim_w4b #(
    parameter T_NOR_R = 0.030,
    parameter T_NOR_F = 0.020,
    parameter T_INV_R = 0.015,
    parameter T_INV_F = 0.012
) (
    input  wire       wl,
    input  wire       in,
    input  wire [3:0] weight,
    output wire [3:0] w_mem_val,
    output wire [3:0] prod
);

    reg  [3:0] w_mem;
    wire [3:0] w_b;
    wire       in_b;

    always @(wl or weight) begin
        if (wl == 1'b1) begin
            w_mem <= weight;
        end
    end

    assign w_mem_val = w_mem;

    assign #(T_INV_R, T_INV_F) w_b  = ~w_mem;
    assign #(T_INV_R, T_INV_F) in_b = ~in;

    nor #(T_NOR_R, T_NOR_F) u_nor0 (prod[0], w_b[0], in_b);
    nor #(T_NOR_R, T_NOR_F) u_nor1 (prod[1], w_b[1], in_b);
    nor #(T_NOR_R, T_NOR_F) u_nor2 (prod[2], w_b[2], in_b);
    nor #(T_NOR_R, T_NOR_F) u_nor3 (prod[3], w_b[3], in_b);

endmodule