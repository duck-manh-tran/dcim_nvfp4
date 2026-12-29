`timescale 1ns/1ps

module cim_4b (
    input  wire       wl,
    input  wire       in,
    input  wire [3:0] weight,
    output wire [3:0] w_mem_val,
    output wire [3:0] prod
);

    reg  [3:0] w_mem;
    wire [3:0] w_b;
    wire       in_b;

    // Level-sensitive latch model for WL-controlled weight storage
    always @(wl or weight) begin
        if (wl == 1'b1) begin
            w_mem <= weight;
        end
    end

    assign w_mem_val = w_mem;

    // Inverted weight (W_B) and inverted input (IN_B) feeding the NOR gate
    assign w_b  = ~w_mem;
    assign in_b = ~in;

    // NOR(W_B, IN_B) = ~(~w_mem | ~in) = w_mem & in
    assign prod[0] = ~(w_b[0] | in_b);
    assign prod[1] = ~(w_b[1] | in_b);
    assign prod[2] = ~(w_b[2] | in_b);
    assign prod[3] = ~(w_b[3] | in_b);

endmodule
