module adder_tree #(
    parameter integer NUM_ROW = 256
)(
    input  wire signed [NUM_ROW*4-1:0] p_flat,
    output wire signed [11:0]          part_out
);

    wire signed [3:0]  p     [0:NUM_ROW-1];
    wire signed [4:0]  part1 [0:(NUM_ROW/2)-1];
    wire signed [5:0]  part2 [0:(NUM_ROW/4)-1];
    wire signed [6:0]  part3 [0:(NUM_ROW/8)-1];
    wire signed [7:0]  part4 [0:(NUM_ROW/16)-1];
    wire signed [8:0]  part5 [0:(NUM_ROW/32)-1];
    wire signed [9:0]  part6 [0:(NUM_ROW/64)-1];
    wire signed [10:0] part7 [0:(NUM_ROW/128)-1];

    genvar i;
    generate
        for (i = 0; i < NUM_ROW; i = i + 1) begin : GEN_IN
            assign p[i] = p_flat[4*i +: 4];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/2); i = i + 1) begin : GEN_S1
            assign part1[i] = p[2*i] + p[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/4); i = i + 1) begin : GEN_S2
            assign part2[i] = part1[2*i] + part1[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/8); i = i + 1) begin : GEN_S3
            assign part3[i] = part2[2*i] + part2[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/16); i = i + 1) begin : GEN_S4
            assign part4[i] = part3[2*i] + part3[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/32); i = i + 1) begin : GEN_S5
            assign part5[i] = part4[2*i] + part4[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/64); i = i + 1) begin : GEN_S6
            assign part6[i] = part5[2*i] + part5[2*i+1];
        end
    endgenerate

    generate
        for (i = 0; i < (NUM_ROW/128); i = i + 1) begin : GEN_S7
            assign part7[i] = part6[2*i] + part6[2*i+1];
        end
    endgenerate

    assign part_out = part7[0] + part7[1];

endmodule
