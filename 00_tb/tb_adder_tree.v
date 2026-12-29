`timescale 1ns/1ps

module tb_adder_tree;

  //--------------------------------------------------------------------------
  // Parameters
  //--------------------------------------------------------------------------
  parameter NUM_ROW   = 256;       // power of 2 (>= 2; >= 8 for all patterns)
  parameter NUM_RAND  = 1000;      // uniform random vectors
  parameter NUM_CRAND = 300;       // constrained random vectors
  parameter SETTLE    = 1;         // delay between stimulus and check
  parameter SEED0     = 20261211;  // default random seed

  //--------------------------------------------------------------------------
  // DUT connection (ports only)
  //--------------------------------------------------------------------------
  reg  signed [NUM_ROW*4-1:0] p_flat;
  wire signed [11:0]          part_out;

  adder_tree #(.NUM_ROW(NUM_ROW)) dut (
    .p_flat   (p_flat),
    .part_out (part_out)
  );

  //--------------------------------------------------------------------------
  // Testbench state
  //--------------------------------------------------------------------------
  integer err_cnt;                 // DUT mismatches
  integer tb_err_cnt;              // internal testbench consistency errors
  integer test_cnt;                // total vectors checked
  integer phase_tests, phase_errs;
  integer seed;
  integer golden;                  // golden accumulator (random tests)
  integer rnd_min, rnd_max;
  integer cov_hit;
  integer i, k, t, v, p;
  integer pos_list [0:5];
  reg [NUM_ROW*16-1:0] cov_bins;   // (element, value) coverage, uniform random
  reg [8*24-1:0]       phase_name;

  //--------------------------------------------------------------------------
  // Reference sum, computed directly from the stimulus vector
  //--------------------------------------------------------------------------
  function integer ref_sum;
    input [NUM_ROW*4-1:0] vec;
    integer j;
    reg signed [3:0] e;
    begin
      ref_sum = 0;
      for (j = 0; j < NUM_ROW; j = j + 1) begin
        e       = vec[j*4 +: 4];
        ref_sum = ref_sum + e;     // e is sign-extended (signed context)
      end
    end
  endfunction

  //--------------------------------------------------------------------------
  // Stimulus helpers
  //--------------------------------------------------------------------------
  task set_elem;
    input integer idx;
    input integer val;
    begin
      p_flat[idx*4 +: 4] = val;    // keeps the low 4 bits (2's complement)
    end
  endtask

  task fill_all;
    input integer val;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1) set_elem(j, val);
    end
  endtask

  // Repeating pattern with period len (1..8): element j gets v[j % len]
  task fill_pattern;
    input integer len;
    input integer v0, v1, v2, v3, v4, v5, v6, v7;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1)
        case (j % len)
          0: set_elem(j, v0);
          1: set_elem(j, v1);
          2: set_elem(j, v2);
          3: set_elem(j, v3);
          4: set_elem(j, v4);
          5: set_elem(j, v5);
          6: set_elem(j, v6);
          default: set_elem(j, v7);
        endcase
    end
  endtask

  // Lower half = lo, upper half = hi
  task fill_halves;
    input integer lo, hi;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1)
        set_elem(j, (j < NUM_ROW/2) ? lo : hi);
    end
  endtask

  // Four contiguous quarters q0..q3 (q0 = lowest indices)
  task fill_quarters;
    input integer q0, q1, q2, q3;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1)
        case (j / (NUM_ROW/4))
          0: set_elem(j, q0);
          1: set_elem(j, q1);
          2: set_elem(j, q2);
          default: set_elem(j, q3);
        endcase
    end
  endtask

  // Random vector generator; also builds the golden accumulator.
  //   mode 0: uniform [-8,+7]          mode 1: extremes only {-8,+7}
  //   mode 2: sparse (~1/8 non-zero)   mode 3: negative only [-8,-1]
  //   mode 4: non-negative [0,+7]      mode 5: mostly +7
  //   mode 6: mostly -8
  task gen_rand;
    input integer mode;
    integer j, r;
    reg signed [3:0] e;
    begin
      golden = 0;
      for (j = 0; j < NUM_ROW; j = j + 1) begin
        r = $random(seed);
        case (mode)
          1:       e = r[0] ? 4'sb0111 : 4'sb1000;
          2:       e = (r[6:4] == 3'd0) ? r[3:0] : 4'd0;
          3:       e = {1'b1, r[2:0]};
          4:       e = {1'b0, r[2:0]};
          5:       e = (r[7:4] == 4'd0) ? r[3:0] : 4'b0111;
          6:       e = (r[7:4] == 4'd0) ? r[3:0] : 4'b1000;
          default: e = r[3:0];
        endcase
        p_flat[j*4 +: 4] = e;
        golden           = golden + e;
        if (mode == 0) cov_bins[j*16 + r[3:0]] = 1'b1;
      end
    end
  endtask

  //--------------------------------------------------------------------------
  // Checker: strict !== on part_out against expected truncated to [11:0]
  //--------------------------------------------------------------------------
  task check;
    input integer idx;       // element position / vector number (report only)
    input integer exp_int;   // expected sum (analytic or golden accumulator)
    reg signed [11:0] exp12;
    integer rsum;
    begin
      #SETTLE;
      test_cnt    = test_cnt + 1;
      phase_tests = phase_tests + 1;

      // Testbench self-consistency: stimulus must really sum to exp_int
      rsum = ref_sum(p_flat);
      if (rsum !== exp_int) begin
        tb_err_cnt = tb_err_cnt + 1;
        $display("[TB-ERR] %0s idx=%0d : stimulus sums to %0d, expected %0d",
                 phase_name, idx, rsum, exp_int);
      end

      exp12 = exp_int;                       // truncate to [11:0]
      if (part_out !== exp12) begin
        err_cnt    = err_cnt + 1;
        phase_errs = phase_errs + 1;
        $display("[ERR] t=%0t test#%0d %0s idx=%0d : got=%0d (12'h%h)  exp=%0d (12'h%h)",
                 $time, test_cnt, phase_name, idx,
                 part_out, part_out, exp12, exp12);
      end
    end
  endtask

  task phase_begin;
    input [8*24-1:0] name;
    begin
      phase_name  = name;
      phase_tests = 0;
      phase_errs  = 0;
    end
  endtask

  task phase_end;
    begin
      $display("  %0s %0s : %0d vectors, %0d errors",
               (phase_errs == 0) ? "[ OK ]" : "[FAIL]",
               phase_name, phase_tests, phase_errs);
    end
  endtask

  //--------------------------------------------------------------------------
  // Optional waveform: TB scope only (level 1 -> no DUT internals)
  //--------------------------------------------------------------------------
  initial begin
    if ($test$plusargs("VCD")) begin
      $dumpfile("tb_adder_tree.vcd");
      $dumpvars(1, tb_adder_tree);
    end
  end

  //--------------------------------------------------------------------------
  // Main test sequence
  //--------------------------------------------------------------------------
  initial begin
    err_cnt    = 0;
    tb_err_cnt = 0;
    test_cnt   = 0;
    cov_bins   = {(NUM_ROW*16){1'b0}};
    p_flat     = {(NUM_ROW*4){1'b0}};
    seed       = SEED0;
    if ($value$plusargs("SEED=%d", seed)) ;

    $display("==============================================================");
    $display(" tb_adder_tree : NUM_ROW=%0d  NUM_RAND=%0d  NUM_CRAND=%0d  SEED=%0d",
             NUM_ROW, NUM_RAND, NUM_CRAND, seed);
    $display("==============================================================");
    if (NUM_ROW < 2 || (NUM_ROW & (NUM_ROW - 1)) != 0)
      $display("WARNING: NUM_ROW=%0d is not a power of 2 (>= 2)", NUM_ROW);
    if (NUM_ROW < 8)
      $display("NOTE: NUM_ROW < 8, period-4/8 and quarter patterns are skipped");
    if (NUM_ROW > 256)
      $display("NOTE: NUM_ROW > 256, sums may exceed 12 bits; compared modulo 2^12");

    //------------------------------------------------------------------ 1
    phase_begin("ALL_ZERO");
    fill_all(0);                                   check(0, 0);
    phase_end;

    //------------------------------------------------------------------ 2
    phase_begin("MAX_POSITIVE");                   // N=256 -> +1792
    fill_all(7);                                   check(0, 7*NUM_ROW);
    phase_end;

    //------------------------------------------------------------------ 3
    phase_begin("MAX_NEGATIVE");                   // N=256 -> -2048
    fill_all(-8);                                  check(0, -8*NUM_ROW);
    phase_end;

    //------------------------------------------------------------------ 4
    // Zero-sum vectors whose partial sums are non-zero
    phase_begin("CANCELLATION");
    for (i = 0; i < NUM_ROW/2; i = i + 1) begin    // +k,-k pairs, k = 1..7
      k = (i % 7) + 1;
      set_elem(2*i, k);  set_elem(2*i+1, -k);
    end
    check(0, 0);
    for (i = 0; i < NUM_ROW/2; i = i + 1) begin    // -k,+k pairs
      k = (i % 7) + 1;
      set_elem(2*i, -k); set_elem(2*i+1, k);
    end
    check(1, 0);
    fill_halves( 7, -7);                           check(2, 0);
    fill_halves(-7,  7);                           check(3, 0);
    for (i = 0; i < NUM_ROW/2; i = i + 1) begin    // mirrored v / -v, v in [-7,7]
      v = (i % 15) - 7;
      set_elem(i, v);  set_elem(NUM_ROW-1-i, -v);
    end
    check(4, 0);
    if (NUM_ROW >= 8) begin
      fill_pattern(4, -8, 7, 1, 0, 0, 0, 0, 0);    check(5, 0);
      fill_pattern(4, -8, 4, 3, 1, 0, 0, 0, 0);    check(6, 0);
      fill_quarters(7, -7, -7, 7);                 check(7, 0);
      fill_quarters(-8, 7, 1, 0);                  check(8, 0);
    end
    phase_end;

    //------------------------------------------------------------------ 5
    // One non-zero element at first / middle / last positions, all values
    phase_begin("SINGLE_ACTIVE");
    pos_list[0] = 0;
    pos_list[1] = 1;
    pos_list[2] = NUM_ROW/2 - 1;
    pos_list[3] = NUM_ROW/2;
    pos_list[4] = NUM_ROW - 2;
    pos_list[5] = NUM_ROW - 1;
    for (p = 0; p < 6; p = p + 1)
      for (v = -8; v <= 7; v = v + 1)
        if (v != 0) begin
          fill_all(0);
          set_elem(pos_list[p], v);
          check(pos_list[p], v);
        end
    phase_end;

    //------------------------------------------------------------------ 6
    // Walk a single element over every position (catches dropped/swapped
    // inputs), on a zero background and on saturated backgrounds
    phase_begin("WALKING");
    for (p = 0; p < NUM_ROW; p = p + 1) begin
      fill_all(0);  set_elem(p, -8);  check(p, -8);
      fill_all(0);  set_elem(p,  7);  check(p,  7);
      fill_all(0);  set_elem(p, -1);  check(p, -1);
      fill_all(7);  set_elem(p, -8);  check(p, 7*(NUM_ROW-1) - 8);
      fill_all(-8); set_elem(p,  7);  check(p, -8*(NUM_ROW-1) + 7);
    end
    phase_end;

    //------------------------------------------------------------------ 7
    // Mixed signs to expose lost sign bits / wrong sign extension
    phase_begin("SIGN_EXT_MIX");
    fill_all(-1);                                  check(0, -NUM_ROW);
    fill_all(1);                                   check(1,  NUM_ROW);
    fill_pattern(2, -8,  7, 0,0,0,0,0,0);          check(2, -NUM_ROW/2);
    fill_pattern(2,  7, -8, 0,0,0,0,0,0);          check(3, -NUM_ROW/2);
    fill_pattern(2, -1,  0, 0,0,0,0,0,0);          check(4, -NUM_ROW/2);
    fill_pattern(2,  7, -1, 0,0,0,0,0,0);          check(5,  3*NUM_ROW);
    fill_pattern(2, -8,  0, 0,0,0,0,0,0);          check(6, -4*NUM_ROW);
    fill_halves(-8, 7);                            check(7, -NUM_ROW/2);
    fill_halves( 7,-8);                            check(8, -NUM_ROW/2);
    fill_all(7);  set_elem(NUM_ROW-1, -8);         check(9,  7*(NUM_ROW-1) - 8);
    fill_all(-8); set_elem(0, 7);                  check(10, -8*(NUM_ROW-1) + 7);
    fill_all(-8); set_elem(NUM_ROW/2, -7);         check(11, -8*NUM_ROW + 1);
    fill_all(-1); set_elem(NUM_ROW/2, 7);          check(12, -(NUM_ROW-1) + 7);
    fill_all(7);  set_elem(NUM_ROW/2, 0);          check(13,  7*(NUM_ROW-1));
    fill_all(0);                                   // sparse -8 every 16th
    for (i = 0; i < NUM_ROW; i = i + 16) set_elem(i, -8);
    check(14, -8*((NUM_ROW + 15)/16));
    if (NUM_ROW >= 8) begin
      fill_pattern(4, -8, -1, 1, 7, 0,0,0,0);      check(15, -NUM_ROW/4);
      fill_pattern(8, -8, -1, 0, 1, 7, -1, -8, 7); check(16, -3*(NUM_ROW/8));
      fill_quarters(-8, 7, 7, -8);                 check(17, -NUM_ROW/2);
      fill_quarters(-1, -1, 1, -8);                check(18, -9*(NUM_ROW/4));
    end
    phase_end;

    //------------------------------------------------------------------ 8
    // Uniform random, every element in [-8,+7], vs golden accumulator
    phase_begin("RANDOM_UNIFORM");
    rnd_min =  1 << 30;
    rnd_max = -(1 << 30);
    for (t = 0; t < NUM_RAND; t = t + 1) begin
      gen_rand(0);
      if (golden < rnd_min) rnd_min = golden;
      if (golden > rnd_max) rnd_max = golden;
      check(t, golden);
    end
    phase_end;
    cov_hit = 0;
    for (i = 0; i < NUM_ROW*16; i = i + 1)
      if (cov_bins[i]) cov_hit = cov_hit + 1;
    $display("         coverage: %0d/%0d (element,value) bins hit; sums seen in [%0d, %0d]",
             cov_hit, NUM_ROW*16, rnd_min, rnd_max);
    if (cov_hit != NUM_ROW*16)
      $display("WARNING: uniform random did not hit every (element,value) bin; raise NUM_RAND");

    //------------------------------------------------------------------ 9
    // Constrained random: extremes, sparse, one-signed, near-saturation
    phase_begin("RANDOM_CONSTRAINED");
    for (t = 0; t < NUM_CRAND; t = t + 1) begin
      gen_rand(1 + (t % 6));
      check(t, golden);
    end
    phase_end;

    //------------------------------------------------------------------ done
    $display("--------------------------------------------------------------");
    $display(" Total vectors: %0d   err_cnt: %0d   tb_err_cnt: %0d",
             test_cnt, err_cnt, tb_err_cnt);
    if (err_cnt == 0 && tb_err_cnt == 0)
      $display(" PASS");
    else
      $display(" FAIL  err_cnt=%0d  tb_err_cnt=%0d", err_cnt, tb_err_cnt);
    $display("==============================================================");
    $finish;
  end

endmodule
