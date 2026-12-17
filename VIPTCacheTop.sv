module vipt_cache_top (
  input    logic          clk,
  input    logic          reset_n,

  // Cache read valid
  input    logic          fetch_valid_i,
  input    logic [31:2]   fetch_va_i,
  input    logic [43:12]  fetch_pa_i,

  // Cache miss request interface
  output   logic          cache_miss_req_o,
  output   logic [43:2]   cache_miss_pa_o,

  // Cache miss response interface
  input    logic          cache_miss_resp_i,
  input    logic [31:0]   cache_miss_resp_data_i,

  // Cache hit data interface
  output   logic          cache_data_valid_o,
  output   logic [31:0]   cache_data_o,

  // Output tag miss stall
  output   logic          cache_miss_stall_o

);

  logic [3:0] cache_hit_way;
  logic [9:2] cache_wr_index;
  logic [1:0] cache_wr_way;
  // --------------------------------------------------------
  // Tag Pipeline
  // --------------------------------------------------------
  vipt_cache_tag u_vipt_tag (
    .clk                    (clk),
    .reset_n                (reset_n),

    .tag_ram_rd_i           (fetch_valid_i),
    .fetch_va_i             (fetch_va_i),
    .fetch_pa_i             (fetch_pa_i),

    .tag_ram_hit_o          (cache_data_valid_o),
    .tag_ram_hit_way_o      (cache_hit_way),

    .cache_miss_req_o       (cache_miss_req_o),
    .cache_miss_pa_o        (cache_miss_pa_o),

    .tag_ram_wr_i           (cache_miss_resp_i),
    .tag_ram_wr_index_o     (cache_wr_index),
    .tag_ram_wr_way_o       (cache_wr_way),

    .cache_miss_stall_o     (cache_miss_stall_o)
  );

  // --------------------------------------------------------
  // Data Pipeline
  // --------------------------------------------------------
  vipt_cache_data u_vipt_data (
    .clk                    (clk),
    .reset_n                (reset_n),

    .data_ram_rd_i          (fetch_valid_i),
    .fetch_index_i          (fetch_va_i[9:2]),

    .data_ram_wr_i          (cache_miss_resp_i),
    .data_ram_wr_data_i     (cache_miss_resp_data_i),
    .data_ram_wr_index_i    (cache_wr_index),
    .data_ram_wr_way_i      (cache_wr_way),

    .tag_hit_way_i          (cache_hit_way),
    .cache_data_o           (cache_data_o)
  );

endmodule
