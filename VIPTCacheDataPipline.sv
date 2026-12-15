// --------------------------------------------------------
// VIPT Cache Data Pipline - RTL
// --------------------------------------------------------

module vipt_cache_data (
  input    logic          clk,
  input    logic          reset_n,

  // Input read valid with VA
  input    logic          data_ram_rd_i,	//signal to enable read
  input    logic [9:2]    fetch_index_i,	//address for both TagRAMS and DataRAMS
  // Input write valid
  input    logic          data_ram_wr_i,	//signal to enable write
  input    logic [31:0]   data_ram_wr_data_i, //data to be written in DataRAMS
  input    logic [7:0]    data_ram_wr_index_i,//address where to write the data in DataRAMS
  input    logic [1:0]    data_ram_wr_way_i,	//way 0-1-2-3

  // Input tag hit way
  input    logic [3:0]    tag_hit_way_i,	//taghit 0-1-2-3

  // Output cache data
  output   logic [31:0]   cache_data_o 

);
  
  logic [3:0] data_ram_cs_en_n;
  logic [3:0] data_ram_wr_en_n;
  logic [7:0] data_ram_addr;
  logic [3:0] [31:0] data_ram_rd_data_q;
  logic [3:0] [31:0] data_ram_rd_data_t2_q;
  logic [3:0] [31:0] data_ram_rd_data_mux;
  
  for (genvar i=0; i<4; i++) begin : g_data_ram_wr_en
    assign data_ram_cs_en_n[i] = ~data_ram_rd_i & data_ram_wr_en_n[i];
    assign data_ram_wr_en_n[i] = ~(data_ram_wr_i & (data_ram_wr_way_i[1:0] == i[1:0]));
  end
  assign data_ram_addr = data_ram_wr_i ? data_ram_wr_index_i : fetch_index_i;
  // --------------------------------------------------------
  // Data RAMs
  // --------------------------------------------------------
  for (genvar i=0; i<4; i++) begin : g_data_ram
    sky130_sram_1kbyte_1rw1r_32x256_8 data_ram (
      .clk0           (clk),
      .csb0           (data_ram_cs_en_n[i]),
      .web0           (data_ram_wr_en_n[i]),
      .wmask0         (4'hF),
      .addr0          (data_ram_addr),
      .din0           (data_ram_wr_data_i),
      .dout0          (data_ram_rd_data_q[i]),

      .clk1           ('0),
      .csb1           ('0),
      .addr1          (8'h0),
      .dout1          (/*not needed*/)
    );
  end
	
  //Staging Flops to T2 Stage
  for (genvar i=0; i<4; i++) begin : g_data_flops
    always_ff @(posedge clk)
      data_ram_rd_data_t2_q[i] <= data_ram_rd_data_q[i]; //take the data to T2 stage
  end	
  
  //Staging Flops to T2 Stage
  for (genvar i=0; i<4; i++) begin : g_data_mux
    assign data_ram_rd_data_mux[i] = data_ram_rd_data_t2_q[i] & {32{tag_hit_way_i[i]}};
  end
  
  assign cache_data_o = data_ram_rd_data_mux[0] | data_ram_rd_data_mux[1] |	
    									  data_ram_rd_data_mux[2] | data_ram_rd_data_mux[3];
  
  
  
endmodule

