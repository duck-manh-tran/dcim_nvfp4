`timescale 1ns/1ps

module dcim_macro #(
    parameter integer NUM_ROW   = 256,
    parameter integer DATA_W    = 4,
    parameter integer ACC_WIDTH = 20
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 clear,

    // Handshake & 4-bit weight/activation load interface
    output wire                 in_ready,
    input  wire                 w_valid,
    input  wire [DATA_W-1:0]    weight,
    input  wire                 in_valid,
    input  wire [DATA_W-1:0]    in,

    // MAC output interface
    output reg                  out_valid,
    output wire [ACC_WIDTH-1:0] dcim_out
);

    // -------------------------------------------------------------------------
    // 1. Parameters & Signal Declarations
    // -------------------------------------------------------------------------
    localparam [1:0] IDLE = 2'd0,
                     LOAD = 2'd1,
                     COMP = 2'd2;

    reg  [1:0]         state;
    reg  [1:0]         next_state;
    reg  [7:0]         load_cnt;
    reg  [1:0]         bit_cnt;
    reg                done_comp;

    reg  [DATA_W-1:0]  w_mem  [0:NUM_ROW-1];
    reg  [DATA_W-1:0]  in_buf [0:NUM_ROW-1];

    wire               load_fire;
    wire [7:0]         wr_addr;
    wire [NUM_ROW-1:0] in_slice;
    wire               acc_en;
    wire               acc_clear;
    wire               is_msb;

    integer            r;
    genvar             i;

    // -------------------------------------------------------------------------
    // 2. Handshake & Control Assignments
    // -------------------------------------------------------------------------
    assign in_ready  = (state == IDLE) || (state == LOAD);
    assign load_fire = in_ready && (w_valid || in_valid);
    assign wr_addr   = (state == IDLE) ? 8'd0 : load_cnt;

    assign acc_en    = (state == COMP);
    assign acc_clear = clear || (state == LOAD);
    assign is_msb    = (state == COMP) && (bit_cnt == 2'd0);

    generate
        for (i = 0; i < NUM_ROW; i = i + 1) begin : gen_slice
            assign in_slice[i] = (state == COMP) ? in_buf[i][DATA_W-1] : 1'b0;
        end
    endgenerate

    // -------------------------------------------------------------------------
    // 3. FSM: State Register & Next-State Logic
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else if (clear) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = state;
        case (state)
            IDLE: begin
                if (load_fire) begin
                    next_state = LOAD;
                end
            end

            LOAD: begin
                if (load_fire && (load_cnt == (NUM_ROW - 1))) begin
                    next_state = (done_comp || in_valid) ? COMP : IDLE;
                end
            end

            COMP: begin
                if (bit_cnt == (DATA_W - 1)) begin
                    next_state = IDLE;
                end
            end

            default: begin
                next_state = IDLE;
            end
        endcase
    end

    // -------------------------------------------------------------------------
    // 4. Control Counters & Flags
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            load_cnt  <= 8'd0;
            bit_cnt   <= 2'd0;
            done_comp <= 1'b0;
            out_valid <= 1'b0;
        end else if (clear) begin
            load_cnt  <= 8'd0;
            bit_cnt   <= 2'd0;
            done_comp <= 1'b0;
            out_valid <= 1'b0;
        end else begin
            // Pulse out_valid on the exact cycle COMP finishes and returns to IDLE
            out_valid <= (state == COMP) && (bit_cnt == (DATA_W - 1));

            case (state)
                IDLE: begin
                    load_cnt  <= 8'd0;
                    bit_cnt   <= 2'd0;
                    done_comp <= 1'b0;
                    if (load_fire) begin
                        done_comp <= in_valid;
                        load_cnt  <= 8'd1;
                    end
                end

                LOAD: begin
                    if (load_fire) begin
                        if (in_valid) begin
                            done_comp <= 1'b1;
                        end
                        if (load_cnt == (NUM_ROW - 1)) begin
                            load_cnt <= 8'd0;
                        end else begin
                            load_cnt <= load_cnt + 8'd1;
                        end
                    end
                end

                COMP: begin
                    if (bit_cnt == (DATA_W - 1)) begin
                        bit_cnt <= 2'd0;
                    end else begin
                        bit_cnt <= bit_cnt + 2'd1;
                    end
                end

                default: begin
                    load_cnt <= 8'd0;
                    bit_cnt  <= 2'd0;
                end
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // 5. Data Buffers (No Reset; Shift-Out in COMP)
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (load_fire && w_valid) begin
            w_mem[wr_addr] <= weight;
        end

        if (load_fire && in_valid) begin
            in_buf[wr_addr] <= in;
        end else if (state == COMP) begin
            for (r = 0; r < NUM_ROW; r = r + 1) begin
                in_buf[r] <= {in_buf[r][DATA_W-2:0], 1'b0};
            end
        end
    end

    // -------------------------------------------------------------------------
    // 6. Datapath Submodule Instantiations
    // -------------------------------------------------------------------------
    // Instantiate CIM array, adder tree, and accumulation here

endmodule
