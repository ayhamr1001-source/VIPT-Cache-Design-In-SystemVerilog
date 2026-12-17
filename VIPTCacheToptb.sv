`timescale 1ns/1ps

// one fetch takes 3 cycles:
//  T0: fetch_valid_i = 1 with the VA
//  T1: the PA is given (fetch_pa_i)
//  T2: the hit / miss outputs are valid for ONE cycle
module vipt_cache_top_tb;

  logic         clk = 0;
  logic         reset_n;

  logic         fetch_valid_i;
  logic [31:2]  fetch_va_i;
  logic [43:12] fetch_pa_i;

  logic         cache_miss_req_o;
  logic [43:2]  cache_miss_pa_o;

  logic         cache_miss_resp_i;
  logic [31:0]  cache_miss_resp_data_i;

  logic         cache_data_valid_o;
  logic [31:0]  cache_data_o;
  logic         cache_miss_stall_o;

  vipt_cache_top dut (
    .clk                    (clk),
    .reset_n                (reset_n),
    .fetch_valid_i          (fetch_valid_i),
    .fetch_va_i             (fetch_va_i),
    .fetch_pa_i             (fetch_pa_i),
    .cache_miss_req_o       (cache_miss_req_o),
    .cache_miss_pa_o        (cache_miss_pa_o),
    .cache_miss_resp_i      (cache_miss_resp_i),
    .cache_miss_resp_data_i (cache_miss_resp_data_i),
    .cache_data_valid_o     (cache_data_valid_o),
    .cache_data_o           (cache_data_o),
    .cache_miss_stall_o     (cache_miss_stall_o)
  );

  always #5 clk = ~clk;

  // one fetch: T0 (VA), T1 (PA), then wait for the T2 result
  task fetch(input [31:2] va, input [43:12] pa);
    begin
      fetch_valid_i = 1;  fetch_va_i = va;
      @(posedge clk); #1;                 // end of T0
      fetch_valid_i = 0;  fetch_pa_i = pa;
      @(posedge clk); #1;                 // end of T1, now in T2
      repeat (3) @(posedge clk); #1;      // spare cycles to read the outputs
    end
  endtask

  // miss response: memory returns the instruction (one cycle)
  task miss_resp(input [31:0] data);
    begin
      cache_miss_resp_i      = 1;
      cache_miss_resp_data_i = data;
      @(posedge clk); #1;
      cache_miss_resp_i      = 0;
      repeat (2) @(posedge clk); #1;
    end
  endtask

  initial begin
    reset_n = 0;  fetch_valid_i = 0;  fetch_va_i = 0;  fetch_pa_i = 0;
    cache_miss_resp_i = 0;  cache_miss_resp_data_i = 0;
    repeat (3) @(posedge clk);
    #1 reset_n = 1;
    repeat (2) @(posedge clk); #1;

    // 1) empty cache -> miss
    //    cache_miss_req_o = 1 for one cycle, cache_miss_pa_o = {ABCDE, 105}, cache_miss_stall_o = 1
    //    cache_data_valid_o = 0
    fetch(30'h105, 32'hABCDE);

    // 2) memory answers with the instruction, it gets written into way 0 of index 05
    //    cache_miss_stall_o goes back to 0
    miss_resp(32'hDEADBEEF);

    // 3) same address again -> hit
    //    cache_data_valid_o = 1, cache_data_o = DEADBEEF
    fetch(30'h105, 32'hABCDE);

    // 4) same index, different PA -> miss
    //    cache_miss_req_o = 1, cache_miss_pa_o = {11111, 105}, cache_miss_stall_o = 1
    fetch(30'h105, 32'h11111);

    // 5) memory answers, it gets written into way 1 (the LRU picks the next free way)
    miss_resp(32'hCAFEF00D);

    // 6) the new instruction hits in way 1
    //    cache_data_valid_o = 1, cache_data_o = CAFEF00D
    fetch(30'h105, 32'h11111);

    // 7) the first instruction is still in way 0
    //    cache_data_valid_o = 1, cache_data_o = DEADBEEF
    fetch(30'h105, 32'hABCDE);

    $stop;
  end

endmodule