`timescale 1ns/1ps

module tb_dcim_w4b;

    reg        wl;
    reg        in;
    reg  [3:0] weight;
    wire [3:0] w_mem_val;
    wire [3:0] prod;

    integer    err_cnt;
    integer    i;
    reg  [3:0] exp_w;
    reg  [3:0] exp_prod;

    // Instantiate DUT
    dcim_w4b dut (
        .wl        (wl),
        .in        (in),
        .weight    (weight),
        .w_mem_val (w_mem_val),
        .prod      (prod)
    );

    // Write weight into w_mem via WL pulse and verify readback on w_mem_val
    task write_and_verify_mem;
        input [3:0] w_val;
        begin
            wl     = 1'b0;
            in     = 1'b0;
            weight = w_val;
            #1;

            wl     = 1'b1; // Open WL to write weight
            #1;
            wl     = 1'b0; // Close WL to hold stored value
            #1;

            exp_w = w_val;
            if (w_mem_val !== exp_w) begin
                $display("[FAIL][%0t ns] Write weight=%b: expected w_mem_val=%b, got=%b",
                         $time, w_val, exp_w, w_mem_val);
                err_cnt = err_cnt + 1;
            end else begin
                $display("[PASS][%0t ns] Read w_mem_val=%b (matches weight=%b)",
                         $time, w_mem_val, w_val);
            end
        end
    endtask

    // Apply input and verify prod against NOR(~w_mem, ~in) == (w_mem & in)
    task apply_in_and_check_prod;
        input in_val;
        begin
            in = in_val;
            #1;
            exp_prod = ~((~w_mem_val) | {4{~in_val}}); // Equivalent to w_mem_val & {4{in_val}}

            if (prod !== exp_prod) begin
                $display("[FAIL][%0t ns] w_mem=%b, in=%b: expected prod=%b, got=%b",
                         $time, w_mem_val, in_val, exp_prod, prod);
                err_cnt = err_cnt + 1;
            end else begin
                $display("[PASS][%0t ns] w_mem=%b, in=%b -> w_mem_val=%b, prod=%b",
                         $time, w_mem_val, in_val, w_mem_val, prod);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_dcim_w4b.vcd");
        $dumpvars(0, tb_dcim_w4b);

        err_cnt = 0;
        wl      = 1'b0;
        in      = 1'b0;
        weight  = 4'b0000;
        #10;

        // 1. Sample write, readback check, and input sweep (in = 0, 1)
        write_and_verify_mem(4'b1010);
        apply_in_and_check_prod(1'b0);
        apply_in_and_check_prod(1'b1);

        // 2. Verify w_mem_val holds when weight changes while wl == 0
        weight = 4'b0101;
        #5;
        if (w_mem_val !== 4'b1010) begin
            $display("[FAIL][%0t ns] w_mem_val changed while wl=0: %b", $time, w_mem_val);
            err_cnt = err_cnt + 1;
        end else begin
            $display("[PASS][%0t ns] Changing weight while wl=0 keeps w_mem_val=%b", $time, w_mem_val);
        end

        // 3. Exhaustive sweep of all 16 weights (4'b0000 to 4'b1111) with in = 0 and in = 1
        for (i = 0; i < 16; i = i + 1) begin
            write_and_verify_mem(i[3:0]);
            apply_in_and_check_prod(1'b0);
            apply_in_and_check_prod(1'b1);
        end

        #10;
        if (err_cnt == 0) begin
            $display("=== ALL TESTS PASSED (0 errors) ===");
        end else begin
            $display("=== %0d ERROR(S) DETECTED ===", err_cnt);
            $fatal(1, "Simulation failed with %0d error(s)", err_cnt);
        end

        $finish;
    end

endmodule
