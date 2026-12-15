`timescale 1ns/1ps


module sky130_sram_tb;

  logic        clk = 0;

  // port 0 (read/write)
  logic        csb0;     // active low
  logic        web0;     // active low (0 = write, 1 = read)
  logic [3:0]  wmask0;
  logic [7:0]  addr0;
  logic [31:0] din0;
  wire  [31:0] dout0;

  // port 1 (read only)
  logic        csb1;     // active low
  logic [7:0]  addr1;
  wire  [31:0] dout1;

  sky130_sram_1kbyte_1rw1r_32x256_8 #(.VERBOSE(0)) dut (
    .clk0   (clk),
    .csb0   (csb0),
    .web0   (web0),
    .wmask0 (wmask0),
    .addr0  (addr0),
    .din0   (din0),
    .dout0  (dout0),
    .clk1   (clk),
    .csb1   (csb1),
    .addr1  (addr1),
    .dout1  (dout1)
  );

  always #5 clk = ~clk;

  // write through port 0
  task write0(input [7:0] a, input [31:0] d, input [3:0] m);
    begin
      csb0 = 0; web0 = 0; addr0 = a; din0 = d; wmask0 = m;
      @(posedge clk); #1;
      csb0 = 1; web0 = 1;
    end
  endtask

  // read through port 0
  task read0(input [7:0] a);
    begin
      csb0 = 0; web0 = 1; addr0 = a;
      @(posedge clk); #1;
      csb0 = 1;
    end
  endtask

  // read through port 1
  task read1(input [7:0] a);
    begin
      csb1 = 0; addr1 = a;
      @(posedge clk); #1;
      csb1 = 1;
    end
  endtask

  initial begin
    csb0 = 1; web0 = 1; wmask0 = 4'h0; addr0 = 0; din0 = 0;
    csb1 = 1; addr1 = 0;
    repeat (3) @(posedge clk);
    #1;

    // full-word writes
    write0(8'h00, 32'hDEADBEEF, 4'hF);
    write0(8'h01, 32'h12345678, 4'hF);
    repeat (2) @(posedge clk);

    // port 0 reads
    read0(8'h00);                 // dout0 = DEADBEEF
    repeat (2) @(posedge clk);
    read0(8'h01);                 // dout0 = 12345678
    repeat (2) @(posedge clk);

    // port 1 read
    read1(8'h00);                 // dout1 = DEADBEEF
    repeat (2) @(posedge clk);

    // partial write: only the lowest byte (wmask = 0001)
    write0(8'h00, 32'h000000AA, 4'b0001);
    repeat (2) @(posedge clk);
    read0(8'h00);                 // dout0 = DEADBEAA
    repeat (2) @(posedge clk);

    // never-written address
    read0(8'hFF);                 // dout0 = XXXXXXXX
    repeat (3) @(posedge clk);

    $stop;
  end

endmodule