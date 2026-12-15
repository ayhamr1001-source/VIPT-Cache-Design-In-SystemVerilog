module lru #(
  parameter NUM_WAYS = 4
)(
  input   logic                         clk,
  input   logic                         reset,

  input   logic                         ls_valid_i,
  input   logic [1:0]                   ls_op_i,
  input   logic [$clog2(NUM_WAYS)-1:0]  ls_way_i,

  output  logic                         lru_valid_o,
  output  logic [NUM_WAYS-1:0]          lru_way_o
);
  localparam WAYS_LOG2 = $clog2(NUM_WAYS);
  typedef enum logic [1:0]{
    OP_LOAD = 2'b01,
    OP_STORE = 2'b10,
    OP_INVALIDATE = 2'b11
  } ls_op_t;

  logic ls_rd_valid;
  logic [NUM_WAYS-1:0] ls_way_read;
  logic ls_wr_valid;
  logic ls_inv_valid;
  logic [NUM_WAYS-1:0] ls_way_inv;

  logic [NUM_WAYS-1:0] way_avail_q;	//this is a register,      this will tell us that the way is currently available,   1 = available(holds nothing useful)   0 = in use(hoolds valid data)
  logic [NUM_WAYS-1:0] nxt_way_avail;//next way which is available
  logic [NUM_WAYS-1:0] way_valid;//tells whether the particular way is valid or not

  logic [NUM_WAYS-1:0] ls_way_sel; //tells that on this cycle we selected this particular way to be written for the Store Operation(only one bit can be 1 at Store operation, the others 0)
  logic [NUM_WAYS-1:0] ls_way_oldest;//oldest way(lru)
  logic [NUM_WAYS-1:0] ls_way_active;
  logic [NUM_WAYS-1:0][NUM_WAYS-1:0] track_order;	//tracking matrix between the ways, which is younger


  //Read operation
  assign ls_rd_valid = ls_valid_i & (ls_op_i == OP_LOAD);
  for(genvar w=0;w<NUM_WAYS;w=w+1) begin : g_way_read
    assign ls_way_read[w] = ls_rd_valid & (ls_way_i == WAYS_LOG2'(w));
  end
  //Write Operation
  assign ls_wr_valid = ls_valid_i & (ls_op_i == OP_STORE);
  //Invalidate Operation
  assign ls_inv_valid = ls_valid_i & (ls_op_i == OP_INVALIDATE);
  for(genvar w=0; w<NUM_WAYS;w=w+1) begin : g_way_invalid
    assign ls_way_inv[w] = ls_inv_valid & (ls_way_i == WAYS_LOG2'(w));
  end



//way_avail_q block that tells which ways are invalid
  always_ff @(posedge clk or posedge reset)
	if(reset)
		way_avail_q <= {NUM_WAYS{1'b1}};	//on reset all the ways are available
	else
		way_avail_q <= nxt_way_avail;

  assign nxt_way_avail = ls_way_inv | (way_avail_q & ~ls_way_sel);	//nxt way available is either the Invalid way OR the way is available now and it is not being written this cycle
  assign way_valid = ~way_avail_q;	//if the way is AVAILABLE then it means that the particular way is INVALID,if it is NOT available it means the particular way is VALID(has valid information)


 //Victim Selection, which way gets written on a STORE
  assign ls_way_oldest[0] = ~|(track_order[0] & way_valid);
  assign ls_way_sel[0] = ls_wr_valid & (way_avail_q[0] | (~|way_avail_q & ls_way_oldest[0])); //Way 0 is selected when there is a STORE & ( way 0 is available || no way is available and way 0 is the oldest)
  for(genvar w=1; w<NUM_WAYS; w=w+1) begin : g_first_avail_way
    assign ls_way_oldest[w] = ~|(track_order[w] & way_valid);//"way w is not younger than any valid way", which means it is the oldest
	assign ls_way_sel[w] = ls_wr_valid & ~|ls_way_sel[w-1:0] &      //if there is a write operation and we havnt selected a way before      &&
						    (way_avail_q[w]							// <-- invalid way: take it first
							| (~|way_avail_q & ls_way_oldest[w]));  // <-- only if NO way is invalid, use the oldest
							   
  end




  //Order tracking Matrix
  assign ls_way_active = ls_way_sel | ls_way_read;
  //Row is set if the row's way is younger to the column's way
  //Row's all 1 (except for diagonal) then its MRU
  //to make a way MRU - we have to set the row for the way and clear the column for the way
  for(genvar i=0; i<NUM_WAYS; i=i+1) begin : g_per_row
	 for(genvar j=0; j<NUM_WAYS; j=j+1) begin : g_per_col
		if(i==j) begin : g_diag //diagonal
			assign track_order[i][j] = 1'b0;
		end else if (i<j) begin : g_upper
			assign track_order[i][j] = ~track_order[j][i];
		end else begin : g_lower	
			logic old_entry_q;
			logic nxt_old_entry;
			//Set the row if most recent and clear the column
			assign nxt_old_entry = (ls_way_active[i] | track_order[i][j]) &
									~ls_way_active[j];

			always_ff @(posedge clk or posedge reset)
				if(reset)
					old_entry_q <= 1'b0;
				else if(|ls_way_active) //ls_way_active = 1
					old_entry_q <= nxt_old_entry;

			assign track_order[i][j] = old_entry_q;
		 end
	 end
  end

  assign lru_valid_o = ls_wr_valid;	//updated only on write operation
  assign lru_way_o = ls_way_sel;
  
endmodule
