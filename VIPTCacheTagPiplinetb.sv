`timescale 1ns/1ps

// one fetch takes 3 cycles:
//  T0: tag_ram_rd_i = 1 with the VA
//  T1: the PA is given (fetch_pa_i)
//  T2: hit / miss outputs are valid for ONE cycle
module vipt_cache_tag_tb;

  logic        clk = 0;
  logic        reset_n;

  logic        tag_ram_rd_i;
  logic [31:2] fetch_va_i;
  logic [43:12] fetch_pa_i;
  logic        tag_ram_wr_i;

  logic        tag_ram_hit_o;
  logic [3:0]  tag_ram_hit_way_o;
  logic        cache_miss_req_o;
  logic [43:2] cache_miss_pa_o;
  logic [7:0]  tag_ram_wr_index_o;
  logic [1:0]  tag_ram_wr_way_o;
  logic        cache_miss_stall_o;

  vipt_cache_tag dut (
    .clk                (clk),
    .reset_n            (reset_n),
    .tag_ram_rd_i       (tag_ram_rd_i),
    .fetch_va_i         (fetch_va_i),
    .fetch_pa_i         (fetch_pa_i),
    .tag_ram_hit_o      (tag_ram_hit_o),
    .tag_ram_hit_way_o  (tag_ram_hit_way_o),
    .cache_miss_req_o   (cache_miss_req_o),
    .cache_miss_pa_o    (cache_miss_pa_o),
    .tag_ram_wr_i       (tag_ram_wr_i),
    .tag_ram_wr_index_o (tag_ram_wr_index_o),
    .tag_ram_wr_way_o   (tag_ram_wr_way_o),
    .cache_miss_stall_o (cache_miss_stall_o)
  );

  always #5 clk = ~clk;

  // one fetch: T0 (VA), T1 (PA), then wait for the T2 result
  task fetch(input [31:2] va, input [43:12] pa);
    begin
      tag_ram_rd_i = 1;  fetch_va_i = va;
      @(posedge clk); #1;                 // end of T0
      tag_ram_rd_i = 0;  fetch_pa_i = pa;
      @(posedge clk); #1;                 // end of T1, now in T2
      repeat (3) @(posedge clk); #1;      // spare cycles to read the outputs
    end
  endtask

  // refill: the miss response writes the tag RAM (one cycle)
  task refill;
    begin
      tag_ram_wr_i = 1;
      @(posedge clk); #1;
      tag_ram_wr_i = 0;
      repeat (2) @(posedge clk); #1;
    end
  endtask

  initial begin
    reset_n = 0;  tag_ram_rd_i = 0;  fetch_va_i = 0;  fetch_pa_i = 0;  tag_ram_wr_i = 0;
    repeat (3) @(posedge clk);
    #1 reset_n = 1;
    repeat (2) @(posedge clk); #1;

    // 1) empty cache -> miss
    //    cache_miss_req_o = 1 for one cycle, cache_miss_pa_o = {ABCDE, 105}, cache_miss_stall_o = 1
    fetch(30'h105, 32'hABCDE);

    // 2) miss response -> tag write
    //    tag_ram_wr_index_o = 05, tag_ram_wr_way_o = 0, cache_miss_stall_o goes back to 0
    refill();

    // 3) same address again -> hit
    //    tag_ram_hit_o = 1, tag_ram_hit_way_o = 0001
    fetch(30'h105, 32'hABCDE);

    // 4) same index, different PA -> miss
    //    cache_miss_req_o = 1, cache_miss_stall_o = 1
    fetch(30'h105, 32'h11111);

    // 5) refill goes to the next way
    //    tag_ram_wr_index_o = 05, tag_ram_wr_way_o = 1
    refill();

    // 6) the new tag hits in way 1
    //    tag_ram_hit_o = 1, tag_ram_hit_way_o = 0010
    fetch(30'h105, 32'h11111);

    // 7) the first tag is still in way 0
    //    tag_ram_hit_o = 1, tag_ram_hit_way_o = 0001
    fetch(30'h105, 32'hABCDE);

    $stop;
  end

endmodule