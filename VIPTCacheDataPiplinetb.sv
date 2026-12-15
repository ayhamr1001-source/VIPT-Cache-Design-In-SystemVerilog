`timescale 1ns/1ps

module vipt_cache_data_tb;

  logic        clk = 0;
  logic        reset_n;

  logic        data_ram_rd_i;
  logic [9:2]  fetch_index_i;
  logic        data_ram_wr_i;
  logic [31:0] data_ram_wr_data_i;
  logic [7:0]  data_ram_wr_index_i;
  logic [1:0]  data_ram_wr_way_i;
  logic [3:0]  tag_hit_way_i;
  logic [31:0] cache_data_o;

  vipt_cache_data dut (
    .clk                (clk),
    .reset_n            (reset_n),
    .data_ram_rd_i      (data_ram_rd_i),
    .fetch_index_i      (fetch_index_i),
    .data_ram_wr_i      (data_ram_wr_i),
    .data_ram_wr_data_i (data_ram_wr_data_i),
    .data_ram_wr_index_i(data_ram_wr_index_i),
    .data_ram_wr_way_i  (data_ram_wr_way_i),
    .tag_hit_way_i      (tag_hit_way_i),
    .cache_data_o       (cache_data_o)
  );

  always #5 clk = ~clk;

  // refill: write one word into one way
  task write_way(input [7:0] idx, input [1:0] way, input [31:0] data);
    begin
      data_ram_wr_i       = 1;
      data_ram_wr_index_i = idx;
      data_ram_wr_way_i   = way;
      data_ram_wr_data_i  = data;
      @(posedge clk); #1;
      data_ram_wr_i       = 0;
    end
  endtask

  // fetch: read all 4 ways at idx, then select the hit way in the T2 cycle
  task fetch(input [7:0] idx, input [3:0] hit_way);
    begin
      data_ram_rd_i = 1;
      fetch_index_i = idx;
      @(posedge clk); #1;           // P1: RAMs sample the index
      data_ram_rd_i = 0;
      @(posedge clk); #1;           // P2: staging flops now hold the 4 ways data
      tag_hit_way_i = hit_way;      // T2: select the hit way
      @(posedge clk); #1;           // P3: end of the valid window
      tag_hit_way_i = 4'b0000;
      repeat (2) @(posedge clk);
    end
  endtask

  initial begin
    reset_n = 0;
    data_ram_rd_i = 0;  fetch_index_i = 0;
    data_ram_wr_i = 0;  data_ram_wr_data_i = 0;
    data_ram_wr_index_i = 0;  data_ram_wr_way_i = 0;
    tag_hit_way_i = 0;
    repeat (3) @(posedge clk);
    #1 reset_n = 1;

    // fill index 5 in all four ways and index 6 in way 0
    write_way(8'd5, 2'd0, 32'hAAAA0000);
    write_way(8'd5, 2'd1, 32'hBBBB1111);
    write_way(8'd5, 2'd2, 32'hCCCC2222);
    write_way(8'd5, 2'd3, 32'hDDDD3333);
    write_way(8'd6, 2'd0, 32'h11112222);
    repeat (2) @(posedge clk);

    // same index different hit way
    fetch(8'd5, 4'b0001);   // cache_data_o = AAAA0000
    fetch(8'd5, 4'b0010);   // cache_data_o = BBBB1111
    fetch(8'd5, 4'b0100);   // cache_data_o = CCCC2222
    fetch(8'd5, 4'b1000);   // cache_data_o = DDDD3333

    // different index
    fetch(8'd6, 4'b0001);   // cache_data_o = 11112222

    // miss: no way selected
    fetch(8'd5, 4'b0000);   // cache_data_o = 00000000

    $stop;
  end

endmodule