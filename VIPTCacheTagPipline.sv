module vipt_cache_tag (
  input    logic          clk,
  input    logic          reset_n,

  // Input read valid with VA and PA
  input    logic          tag_ram_rd_i,//tells that the read on the particular cycle is valid
  input    logic [31:2]   fetch_va_i,	//available in T0
  input    logic [43:12]  fetch_pa_i, //available in T1.    [11:0]bits (12 bits, page offset).   [43:12]bits (32 bits, PPN): Identifies which 4 KB physical page in memory you are accessing. This is the part the TLB produces when it translates the virtual page number (VPN).

  // Output tag hit
  output   logic          tag_ram_hit_o,
  output   logic [3:0]    tag_ram_hit_way_o,

  // Output tag miss request
  output   logic          cache_miss_req_o,
  output   logic [43:2]   cache_miss_pa_o,

  // Input tag write on miss response
  input    logic          tag_ram_wr_i,
  // Output write VA index and way to Data RAMs
  output   logic [7:0]    tag_ram_wr_index_o,	//write the tag that we have seen getting a miss(from fetch_va_i)
  output   logic [1:0]    tag_ram_wr_way_o,

  // Output tag miss stall
  output   logic          cache_miss_stall_o //once we have cache_miss_req_o = 1, this signal will stay high(1), once we have tag_ram_wr_i = 1 then it will go down(0)
);

  logic tag_ram_cs_en_n;
  logic[7:0] tag_ram_addr;
  
  logic[3:0][31:0] tag_ram_rd_data_q;
  
  logic [255:0][3:0] tag_valid_array_q;
  logic [255:0][3:0] tag_valid_array_wr_en;
  
  logic [3:0][255:0] tag_valid_array_entry; //mux out an entry from the validarray
  
  logic [3:0] tag_hit_way;
  logic  tag_hit;
  logic [3:0] tag_hit_way_q;
  logic  tag_hit_q;
  
  logic tag_victim_way_q;
  logic tag_victim_way_enc;
  logic tag_victim_way;
  
  logic[7:0] tag_va_q;

  

  //assign tag_ram_cs_en_n = ~(tag_ram_rd_i | tag_ram_wr_i);
  assign tag_ram_addr = tag_ram_wr_i ? tag_va_index_q[9:2] : fetch_va_i[9:2];
  for(genvar i=0;i<4;i++) begin : g_tag_wr_way
	assign tag_ram_cs_en_n[i] = ~tag_ram_rd_i & tag_ram_wr_en_n[i];
	assign tag_ram_wr_en_n[i] = ~(tag_ram_wr_i & (tag_victim_way_q == i[1:0]));
  end
  // Tag RAMs
  for (genvar i=0; i<4; i++) begin : g_tag_ram
    sky130_sram_1kbyte_1rw1r_32x256_8 tag_ram (
      .clk0           (clk),
      .csb0           (tag_ram_cs_en_n),
      .web0           (tag_ram_wr_en_n[i]),
      .wmask0         (4'hF),
      .addr0          (tag_ram_addr),
      .din0           (tag_miss_pa_q[43:12]),
      .dout0          (tag_ram_rd_data_q[i]),

      .clk1           ('0),
      .csb1           ('0),
      .addr1          (8'h0),
      .dout1          ()
	  
    );
  end
  
  
   always_ff @(posedge clk) begin
		if(tag_ram_rd_i) begin
			tag_va_q <= fetch_va_i[9:2];	//index to be availabe in T1 stage, used to index the valid-array
		end
	end
	
	always_ff @(posedge clk or negedge reset_n) begin	//tells whether the T1 stage is valid
		if(reset_n) begin
			tag_ram_rd_valid_q <= 1'b0;
		end
		else
			tag_ram_rd_valid_q <= tag_ram_rd_valid_i;
		end
	end
	
	always_ff @(posedge clk or negedge reset_n) begin
		if(~reset_n) begin
			tag_victim_way_q <= 2'h0;
		end
		else if (tag_miss_q) begin
			tag_victim_way_q <= tag_victim_way_enc;
		end
	end
	
	always_ff @(posedge clk or negedge reset_n)
		if(~reset_n) begin
			tag_va_index_q <= 10'h0;
			tag_miss_pa_q <= 32'h0;
			tag_victim_way_q <= 2'h0;
		end
		else if (tag_miss)
			tag_va_index_q <= tag_va_q[11:2];
			tag_miss_pa_q <= fetch_pa_i;
			tag_victim_way_q <= tag_victim_way_enc;
		end
		
	assign tag_ram_wr_index_o = tag_va_index_q;	
    assign tag_ram_wr_way_o = tag_victim_way_q;
  //tag valid array
  //array associated along side the rams(for each way there is one array like this with 256 lines, each line containts 1 if the data at this address is valid, if not then 0)
  //this array tells us which way and which index contains valid-information
  //why do we have to check if the data in the TagRams is valid?
  //because at the beginning of the flow that is out of reset all the index will be invalid and all the ways will not contain valid data
  //thats why we need to track which of the index and the way has valid data
	for(genvar i=0;i<256;i++) begin : g_tag_valid_array_set
		for(genvar j=0;j<4;j++) begin : g_tag_valid_array_way
			//write enbale
			assign tag_valid_array_wr_en[i][j] = 1'b0;
			//tag valid array
			always_ff @(posedge clk or negedge reset_n) begin
				if(~reset_n) begin
					tag_valid_array_q[i][j] <= 1'b0;
				end
				else if (tag_valid_array_wr_en[i][j]) begin
					tag_valid_array_q[i][j] <= 1'b1;
				
				end
			end
		end
	end
	
	//mux out tag valid array for the set
	for(genvar i=0;i<4;i++) begin : g_tag_valid_array_mux_way
		for(genvar j=0;i<256;j++) begin : g_tag_valid_array_mux_set	
			assign tag_valid_array_entry[i][j] = tag_valid_array_q[j][i] & (tag_va_q[9:2] == j[7:0]);	
			
	
	//comparators, compare the fetch_pa_i with each one of the 4 tag_ram_rd_data_q from each way. that tells which way has the fetch_pa_i
	for(genvar i=0;i<4;i++) begin : g_tag_hit_way
		assign tag_hit_way[i] = |tag_valid_array_entry[i] & (tag_ram_rd_data_q[i] == fetch_pa_i); 		//T1 stage signal.   there is a taghit if: one of the entry's in wayi is 1 & the pa in this entry equals to fetch_pa_i
	end
	
	assign tag_hit = |tag_hit_way & ~tag_miss_stall_q & tag_ram_rd_valid_q; 	//T1 stage
	assign tag_miss = ~|tag_hit_way & ~tag_miss_stall_q & tag_ram_rd_valid_q; 
	
	
	
	
	//flops which will take the signals to T2 stage
	always_ff @(posedge clk or negedge reset_n) begin
	if(~reset_n) begin
		tag_hit_q <= 1'b0;
		tag_hit_way_q <= 4'h0;
		tag_miss_q <= 1'b0;
	else 
		tag_hit_q <= tag_hit;
		tag_hit_way_q <= tag_hit_way;
		tag_miss_q <= tag_miss;
	 end
	end
	
	//instantiate LRU blocks
	for(genvar i=0; i<256;i++) begin : g_lru_per_set
		assign ls_valid[i] (tag_hit_q | tag_miss_q) & (tag_va_index_q[9:2] == i[7:0]);	//tag hit or miss in T2
		lru #(.NUM_WAYS(4)) tag_lru (
			.clk (clk),
			.reset(~reset_n),
			.ls_valid_i(ls_valid[i]),
			.ls_op_i(ls_op[i]),
			.ls_way_i(ls_way),
			.lru_valid_o(),
			.lru_way_o(tag_victim_way[i])
		);
	end
	assign ls_op = tag_miss_q ? 2'b10 : 2'b01;//in case of a miss we want to write into the LRU set, in case of a hit we want to read out so the LRU matrix gets updated
	assign ls_way = tag_hit_way_enc;
	
	qs_1hot_bin #(.ONE_HOT_W(4)) tag_hit_way_bin (
		.clk(clk),
		.reset(~reset_n),
		.oh_vec_i(tag_hit_way_q),
		.bin_vec_o(tag_hit_way_enc)
	);
	qs_1hot_bin #(.ONE_HOT_W(4)) tag_victim_way_bin (
		.clk(clk),
		.reset(~reset_n),
		.oh_vec_i(tag_hit_way),
		.bin_vec_o(tag_hit_way_enc)
	);
	
	assign tag_ram_hit_o = tag_hit_q;	//there is a hit
	assign tag_ram_hit_way_o = tag_hit_way_q;//which way out of the 4 ways did the hit (has the actual desired pa in it)
	
	assign cache_miss_req_o = tag_miss_q;
	assign cache_miss_pa_o = {tag_miss_pa_q,tag_va_index_q};
endmodule
