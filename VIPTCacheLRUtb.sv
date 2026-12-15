`timescale 1ns/1ps

module lru_tb;

  localparam [1:0] LOAD  = 2'b01;
  localparam [1:0] STORE = 2'b10;
  localparam [1:0] INV   = 2'b11;

  logic       clk = 0;
  logic       reset;
  logic       ls_valid_i;
  logic [1:0] ls_op_i;
  logic [1:0] ls_way_i;
  logic       lru_valid_o;
  logic [3:0] lru_way_o;

  lru #(.NUM_WAYS(4)) dut (
    .clk        (clk),
    .reset      (reset),
    .ls_valid_i (ls_valid_i),
    .ls_op_i    (ls_op_i),
    .ls_way_i   (ls_way_i),
    .lru_valid_o(lru_valid_o),
    .lru_way_o  (lru_way_o)
  );

  always #5 clk = ~clk;

  // one operation for one clock cycle
  task op(input [1:0] o, input [1:0] w);
    begin
      ls_valid_i = 1;
      ls_op_i    = o;
      ls_way_i   = w;
      @(posedge clk); #1;
      ls_valid_i = 0;
    end
  endtask

  initial begin
    reset = 1; ls_valid_i = 0; ls_op_i = 0; ls_way_i = 0;
    repeat (2) @(posedge clk);
    #1 reset = 0;

    // fill the empty ways after reset
    op(STORE, 0);   // lru_way_o = 0001
    op(STORE, 0);   // lru_way_o = 0010
    op(STORE, 0);   // lru_way_o = 0100
    op(STORE, 0);   // lru_way_o = 1000   (order: 3 -> 2 -> 1 -> 0)

    // all ways valid: evict the oldest
    op(STORE, 0);   // lru_way_o = 0001   (order: 0 -> 3 -> 2 -> 1)
    op(STORE, 0);   // lru_way_o = 0010   (order: 1 -> 0 -> 3 -> 2)

    // LOAD refreshes way 2
    op(LOAD,  2);   // no output           (order: 2 -> 1 -> 0 -> 3)
    op(STORE, 0);   // lru_way_o = 1000   (order: 3 -> 2 -> 1 -> 0)

    // invalid way is used before the oldest way
    op(INV,   3);   // no output           (way 3 becomes available)
    op(STORE, 0);   // lru_way_o = 1000   (way 3 again, not the oldest way 0)

    // two invalid ways: lowest number first
    op(INV,   1);
    op(INV,   2);
    op(STORE, 0);   // lru_way_o = 0010
    op(STORE, 0);   // lru_way_o = 0100

    // idle cycles
    repeat (3) @(posedge clk);
    $stop;
  end

endmodule