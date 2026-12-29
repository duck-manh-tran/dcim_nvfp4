`timescale 1ns/1ps

module tb_dcim_pe;

  //--------------------------------------------------------------------------
  // Parameters
  //--------------------------------------------------------------------------
  parameter NUM_ROW    = 256;       // power of 2 (>= 2; >= 8 for all patterns)
  parameter PSUM_W     = 12;
  parameter ACC_W      = 20;
  parameter NUM_CYCLES = 4;         // MSB-first cycles per activation
  parameter NUM_RAND   = 200;       // uniform random multi-cycle vectors
  parameter NUM_CRAND  = 100;       // constrained random multi-cycle vectors
  parameter CLK_HALF   = 5;         // 10ns period
  parameter SEED0      = 20261211;

  //--------------------------------------------------------------------------
  // DUT connection
  //--------------------------------------------------------------------------
  reg                        clk;
  reg                        rst_n;
  reg                        clear;
  reg                        acc_en;
  reg                        out_en;
  reg                        signed_en;
  reg                        is_msb;
  reg  signed [NUM_ROW*4-1:0] p_flat;
  wire signed [ACC_W-1:0]     q_out;

  dcim_pe #(
    .NUM_ROW (NUM_ROW),
    .PSUM_W  (PSUM_W),
    .ACC_W   (ACC_W)
  ) dut (
    .clk       (clk),
    .rst_n     (rst_n),
    .clear     (clear),
    .acc_en    (acc_en),
    .out_en    (out_en),
    .signed_en (signed_en),
    .is_msb    (is_msb),
    .p_flat    (p_flat),
    .q_out     (q_out)
  );

  //--------------------------------------------------------------------------
  // Clock generator
  //--------------------------------------------------------------------------
  initial begin
    clk = 1'b0;
    forever #CLK_HALF clk = ~clk;
  end

  //--------------------------------------------------------------------------
  // Testbench state
  //--------------------------------------------------------------------------
  integer err_cnt;
  integer tb_err_cnt;
  integer test_cnt;
  integer phase_tests, phase_errs;
  integer seed;
  integer golden_acc;
  integer cov_hit;
  integer i, k, t, v, p, c;
  integer pos_list [0:5];
  reg [NUM_ROW*16-1:0] cov_bins;
  reg [8*24-1:0]       phase_name;

  reg signed [NUM_ROW*4-1:0] seq_p_flat [0:NUM_CYCLES-1];
  integer                    seq_exp_ps [0:NUM_CYCLES-1];

  //--------------------------------------------------------------------------
  // Reference sum, computed directly from stimulus vector
  //--------------------------------------------------------------------------
  function integer ref_sum;
    input [NUM_ROW*4-1:0] vec;
    integer j;
    reg signed [3:0] e;
    begin
      ref_sum = 0;
      for (j = 0; j < NUM_ROW; j = j + 1) begin
        e       = vec[j*4 +: 4];
        ref_sum = ref_sum + e;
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
      p_flat[idx*4 +: 4] = val;
    end
  endtask

  task fill_all;
    input integer val;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1) set_elem(j, val);
    end
  endtask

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

  task fill_halves;
    input integer lo, hi;
    integer j;
    begin
      for (j = 0; j < NUM_ROW; j = j + 1)
        set_elem(j, (j < NUM_ROW/2) ? lo : hi);
    end
  endtask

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

  task gen_rand_vec;
    input integer mode;
    output integer out_sum;
    integer j, r;
    reg signed [3:0] e;
    begin
      out_sum = 0;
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
        out_sum          = out_sum + e;
        if (mode == 0) cov_bins[j*16 + r[3:0]] = 1'b1;
      end
    end
  endtask

  //--------------------------------------------------------------------------
  // Golden model matching dcim_mac pipeline (psum_reg -> sum_comb -> q_out)
  //--------------------------------------------------------------------------
  function signed [ACC_W-1:0] step_mac_golden;
    input signed [ACC_W-1:0]    b_prev;
    input signed [PSUM_W-1:0]   psum_prev;
    input                       clr;
    input                       sgn_en;
    input                       msb_flag;
    reg                         inv;
    reg signed [PSUM_W-1:0]     p_mux;
    reg signed [ACC_W-1:0]      a_ext;
    reg signed [ACC_W-1:0]      b_sh;
    begin
      inv   = sgn_en & msb_flag;
      p_mux = inv ? ~psum_prev : psum_prev;
      a_ext = {{(ACC_W - PSUM_W){p_mux[PSUM_W-1]}}, p_mux};
      b_sh  = clr ? {ACC_W{1'b0}} : {b_prev[ACC_W-2:0], 1'b0};
      step_mac_golden = a_ext + b_sh + {{(ACC_W-1){1'b0}}, inv};
    end
  endfunction

  //--------------------------------------------------------------------------
  // Run one multi-cycle MSB-first sequence and check q_out on final cycle
  //--------------------------------------------------------------------------
  task run_seq_and_check;
    input integer idx;
    input integer sgn_en;
    integer cyc;
    reg signed [ACC_W-1:0]    b_gold;
    reg signed [PSUM_W-1:0]   psum_gold_reg;
    reg                       clr_d, sgn_d, msb_d;
    reg signed [ACC_W-1:0]    exp_q;
    integer                   rsum;
    begin
      b_gold        = {ACC_W{1'b0}};
      psum_gold_reg = {PSUM_W{1'b0}};
      clr_d         = 1'b0;
      sgn_d         = 1'b0;
      msb_d         = 1'b0;

      // Extra +1 flush cycle so the last psum_in is clocked into psum_reg & summed
      for (cyc = 0; cyc <= NUM_CYCLES; cyc = cyc + 1) begin
        @(negedge clk);
        if (cyc < NUM_CYCLES) begin
          p_flat    = seq_p_flat[cyc];
          clear     = (cyc == 0) ? 1'b1 : 1'b0;
          acc_en    = 1'b1;
          out_en    = 1'b0;
          signed_en = sgn_en ? 1'b1 : 1'b0;
          is_msb    = (cyc == 0) ? 1'b1 : 1'b0;

          rsum = ref_sum(p_flat);
          if (rsum !== seq_exp_ps[cyc]) begin
            tb_err_cnt = tb_err_cnt + 1;
            $display("[TB-ERR] %0s idx=%0d cyc=%0d : sums to %0d, expected %0d",
                     phase_name, idx, cyc, rsum, seq_exp_ps[cyc]);
          end
        end else begin
          p_flat    = {NUM_ROW*4{1'b0}};
          clear     = 1'b0;
          acc_en    = 1'b1;
          out_en    = 1'b1;
          signed_en = 1'b0;
          is_msb    = 1'b0;
        end

        @(posedge clk);
        if (cyc > 0) begin
          b_gold = step_mac_golden(b_gold, psum_gold_reg, clr_d, sgn_d, msb_d);
        end
        if (cyc < NUM_CYCLES) begin
          psum_gold_reg = seq_exp_ps[cyc][PSUM_W-1:0];
        end else begin
          psum_gold_reg = {PSUM_W{1'b0}};
        end
        clr_d = clear;
        sgn_d = signed_en;
        msb_d = is_msb;

        #1;
        if (cyc == NUM_CYCLES) begin
          exp_q = b_gold;
          test_cnt    = test_cnt + 1;
          phase_tests = phase_tests + 1;
          if (q_out !== exp_q) begin
            err_cnt    = err_cnt + 1;
            phase_errs = phase_errs + 1;
            $display("[ERR] t=%0t test#%0d %0s idx=%0d sgn=%0d : got=%0d (20'h%h) exp=%0d (20'h%h)",
                     $time, test_cnt, phase_name, idx, sgn_en, q_out, q_out, exp_q, exp_q);
          end
        end
      end

      @(negedge clk);
      acc_en = 1'b0;
      out_en = 1'b0;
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
  // Optional waveform
  //--------------------------------------------------------------------------
  initial begin
    if ($test$plusargs("VCD")) begin
      $dumpfile("tb_dcim_pe.vcd");
      $dumpvars(1, tb_dcim_pe);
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
    clear      = 1'b0;
    acc_en     = 1'b0;
    out_en     = 1'b0;
    signed_en  = 1'b0;
    is_msb     = 1'b0;
    rst_n      = 1'b0;
    seed       = SEED0;
    if ($value$plusargs("SEED=%d", seed)) ;

    repeat (2) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;

    // 1. ALL_ZERO (signed & unsigned)
    phase_begin("ALL_ZERO");
    for (c = 0; c < NUM_CYCLES; c = c + 1) begin
      fill_all(0);
      seq_p_flat[c] = p_flat;
      seq_exp_ps[c] = 0;
    end
    run_seq_and_check(0, 1);
    run_seq_and_check(1, 0);
    phase_end;

    // 2. MAX_POSITIVE / MAX_NEGATIVE
    phase_begin("EXTREMES");
    for (c = 0; c < NUM_CYCLES; c = c + 1) begin
      fill_all(7);
      seq_p_flat[c] = p_flat;
      seq_exp_ps[c] = 7 * NUM_ROW;
    end
    run_seq_and_check(0, 1);
    for (c = 0; c < NUM_CYCLES; c = c + 1) begin
      fill_all(-8);
      seq_p_flat[c] = p_flat;
      seq_exp_ps[c] = -8 * NUM_ROW;
    end
    run_seq_and_check(1, 1);
    phase_end;

    // 3. CANCELLATION & SIGN_EXT_MIX
    phase_begin("CANCELLATION");
    for (i = 0; i < NUM_ROW/2; i = i + 1) begin
      k = (i % 7) + 1;
      set_elem(2*i, k);
      set_elem(2*i+1, -k);
    end
    for (c = 0; c < NUM_CYCLES; c = c + 1) begin
      seq_p_flat[c] = p_flat;
      seq_exp_ps[c] = 0;
    end
    run_seq_and_check(0, 1);

    fill_halves(7, -7);
    seq_p_flat[0] = p_flat; seq_exp_ps[0] = 0;
    fill_halves(-8, 7);
    seq_p_flat[1] = p_flat; seq_exp_ps[1] = -NUM_ROW/2;
    fill_pattern(2, -1, 0, 0,0,0,0,0,0);
    seq_p_flat[2] = p_flat; seq_exp_ps[2] = -NUM_ROW/2;
    fill_all(1);
    seq_p_flat[3] = p_flat; seq_exp_ps[3] = NUM_ROW;
    run_seq_and_check(1, 1);
    phase_end;

    // 4. SINGLE_ACTIVE
    phase_begin("SINGLE_ACTIVE");
    pos_list[0] = 0;
    pos_list[1] = 1;
    pos_list[2] = NUM_ROW/2 - 1;
    pos_list[3] = NUM_ROW/2;
    pos_list[4] = NUM_ROW - 2;
    pos_list[5] = NUM_ROW - 1;
    for (p = 0; p < 6; p = p + 1) begin
      for (v = -8; v <= 7; v = v + 1) begin
        if (v != 0) begin
          for (c = 0; c < NUM_CYCLES; c = c + 1) begin
            fill_all(0);
            set_elem(pos_list[p], (c == 0) ? v : 0);
            seq_p_flat[c] = p_flat;
            seq_exp_ps[c] = (c == 0) ? v : 0;
          end
          run_seq_and_check(pos_list[p], 1);
        end
      end
    end
    phase_end;

    // 5. RANDOM_UNIFORM
    phase_begin("RANDOM_UNIFORM");
    for (t = 0; t < NUM_RAND; t = t + 1) begin
      for (c = 0; c < NUM_CYCLES; c = c + 1) begin
        gen_rand_vec(0, golden_acc);
        seq_p_flat[c] = p_flat;
        seq_exp_ps[c] = golden_acc;
      end
      run_seq_and_check(t, t % 2);
    end
    phase_end;
    cov_hit = 0;
    for (i = 0; i < NUM_ROW*16; i = i + 1)
      if (cov_bins[i]) cov_hit = cov_hit + 1;
    $display("         coverage: %0d/%0d (element,value) bins hit", cov_hit, NUM_ROW*16);

    // 6. RANDOM_CONSTRAINED
    phase_begin("RANDOM_CONSTRAINED");
    for (t = 0; t < NUM_CRAND; t = t + 1) begin
      for (c = 0; c < NUM_CYCLES; c = c + 1) begin
        gen_rand_vec(1 + (t % 6), golden_acc);
        seq_p_flat[c] = p_flat;
        seq_exp_ps[c] = golden_acc;
      end
      run_seq_and_check(t, 1);
    end
    phase_end;

    $display("--------------------------------------------------------------");
    $display(" Total sequences: %0d   err_cnt: %0d   tb_err_cnt: %0d",
             test_cnt, err_cnt, tb_err_cnt);
    if (err_cnt == 0 && tb_err_cnt == 0)
      $display(" PASS");
    else
      $display(" FAIL  err_cnt=%0d  tb_err_cnt=%0d", err_cnt, tb_err_cnt);
    $display("==============================================================");
    $finish;
  end

endmodule