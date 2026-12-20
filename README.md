# VIPT L1 Instruction Cache

A 4KB, 4-way set-associative **Virtually Indexed, Physically Tagged (VIPT)** L1 instruction cache written in SystemVerilog. It is designed for a RISC-V processor with 32-bit instructions and built on Sky130 SRAM macros.

![Pipeline](docs/pipeline.png)

## Table of Contents

- [Overview](#overview)
- [Key Parameters](#key-parameters)
- [Pipeline](#pipeline)
- [Modules](#modules)
  - [Cache Top](#cache-top)
  - [Tag Pipeline](#tag-pipeline)
  - [Data Pipeline](#data-pipeline)
  - [LRU Replacement](#lru-replacement)
- [Miss Handling](#miss-handling)
- [SRAM Macro](#sram-macro)
- [Repository Structure](#repository-structure)
- [Build and Simulate](#build-and-simulate)
- [Verification](#verification)
- [Acknowledgements](#acknowledgements)

## Overview

In a VIPT cache the set index comes from the virtual address, so the tag and data SRAM reads can start in the same cycle that address translation happens. The translated physical address is then compared against the stored tags to find the hit way.

This design relies on the 4KB page size, the smallest page size in the RISC-V specification:

- `VA[11:0] == PA[11:0]`, so the index bits are never changed by translation.
- Only `PA[43:12]` (32 bits) has to be stored as the tag.
- The cacheline size (4B) equals the SRAM word width (32b), so no extra data-alignment logic is needed.

## Key Parameters

| Parameter              | Value                               |
|------------------------|-------------------------------------|
| Cache size             | 4KB                                 |
| Cacheline width        | 4B (32b), one RISC-V instruction    |
| Ways                   | 4                                   |
| Logical sets           | 256                                 |
| Page size              | 4KB                                 |
| Physical address       | 44b (tag stores `PA[43:12]`)        |
| Replacement policy     | True LRU                            |
| SRAM macro             | `sky130_sram_1kbyte_1rw1r_32x256_8` |
| SRAM organisation      | 256 sets x 32b                      |

Logical sets = (4 x 1024 x 8) / (4 x 32) = 256. This matches the SRAM's 256 physical sets, so each SRAM macro holds exactly one way of either the tag or the data array.

## Pipeline

The cache is split into three pipeline stages:

| Stage  | Description |
|--------|-------------|
| **T0** | Fetch valid and VA are presented. Tag and data RAM reads are set up from the index bits of the VA. Miss-response writes are also set up here. |
| **T1** | The translated PA is available. Tags from all ways are compared against it to decide hit or miss. |
| **T2** | The one-hot hit way muxes the data RAM output. On a miss, the miss request is issued and the processor is stalled. |

## Modules

### Cache Top

Instantiates the tag and data pipelines and connects them. It exposes the fetch interface, the miss request/response interface and the stall signal to the processor.

<p align="center">
  <img src="docs/vipt_cache_top.svg" alt="VIPT cache top-level block diagram" width="720">
</p>

| Group         | Signals |
|---------------|---------|
| Fetch         | `fetch_va_i[31:2]`, `fetch_pa_i[43:12]` |
| Miss request  | `cache_miss_req_o`, `cache_miss_pa_o[43:12]`, `cache_miss_stall_o` |
| Miss response | `cache_miss_resp_i`, `cache_miss_resp_data_i[31:0]` |
| Data output   | `cache_hit_o`, `cache_data_o[31:0]` |

### Tag Pipeline

Stores the physical-address tag for every set and way and produces the hit information.

<p align="center">
  <img src="docs/tag_rams.svg" alt="Tag RAMs block diagram" width="720">
</p>

- 4 tag SRAMs, one per way, each storing `PA[43:12]` for 256 sets.
- A flop-based **valid array** of 4 x 256 = 1024 bits, reset to 0. The SRAM only holds the PA, so validity is tracked separately.
- Per-way tag comparison produces a 4-bit one-hot `tag_ram_hit_way_o` and `tag_ram_hit_o`.
- Instantiates the LRU module, and gives invalid ways priority over valid ones when choosing a victim.
- Generates the single-cycle miss request in T2 and holds `cache_miss_stall_o` until the refill arrives.

| Signal                        | Dir | Stage | Description |
|-------------------------------|-----|-------|-------------|
| `tag_ram_rd_i`                | in  | T0    | Tag RAM read enable |
| `fetch_va_i[31:2]`            | in  | T0    | Virtual address being fetched |
| `fetch_pa_i[43:12]`           | in  | T1    | Translated physical address |
| `tag_ram_wr_i`                | in  | write | Tag RAM write enable |
| `tag_ram_hit_o`               | out | T2    | Hit in the cache |
| `tag_ram_hit_way_o[3:0]`      | out | T2    | One-hot hit way |
| `cache_miss_req_o`            | out | T2    | Single-cycle miss request |
| `cache_miss_pa_o`             | out | T2    | Cacheline-aligned PA that missed |
| `cache_miss_stall_o`          | out | T2    | Stalls the processor until the refill arrives |
| `tag_ram_wr_index_o[7:0]`     | out | write | Set index for the refill write |
| `tag_ram_wr_way_o[1:0]`       | out | write | LRU victim way for the refill write |

### Data Pipeline

Stores the 32-bit instruction words and returns the one that belongs to the hit way.

<p align="center">
  <img src="docs/data_rams.svg" alt="Data RAMs block diagram" width="720">
</p>

- 4 data SRAMs, one per way, each 256 x 32b.
- All four ways are read in parallel from the set index. The results are flopped into T2 and muxed with the one-hot `tag_hit_way_i`.
- Refill data is written using the victim way and set index supplied by the tag pipeline.

| Signal                         | Dir | Stage | Description |
|--------------------------------|-----|-------|-------------|
| `data_ram_rd_i`                | in  | T0    | Data RAM read enable |
| `fetch_index_i[9:2]`           | in  | T0    | 8-bit set index |
| `tag_hit_way_i[3:0]`           | in  | T2    | One-hot hit way from the tag pipeline |
| `cache_data_o[31:0]`           | out | T2    | Selected instruction word |
| `data_ram_wr_i`                | in  | write | Data RAM write enable |
| `data_ram_wr_data_i[31:0]`     | in  | write | Refill data |
| `data_ram_wr_index_i[9:2]`     | in  | write | Set index of the refill |
| `data_ram_wr_way_i[1:0]`       | in  | write | Way of the refill |

### LRU Replacement

A generic, parameterised true-LRU tracker for N-way set-associative caches. `NUM_WAYS` is always a power of 2. The tag pipeline uses it to pick a victim way when all four ways of a set are valid.

<p align="center">
  <img src="docs/lru.svg" alt="LRU block diagram" width="720">
</p>

| Signal                | Dir | Description |
|-----------------------|-----|-------------|
| `ls_valid_i`          | in  | The operation on this cycle is valid |
| `ls_op_i[1:0]`        | in  | `2'b01` read, `2'b10` write, `2'b11` invalidate |
| `ls_way_i`            | in  | Encoded way for read and invalidate operations |
| `lru_valid_o`         | out | `lru_way_o` is valid on this cycle |
| `lru_way_o[N-1:0]`    | out | One-hot way for the current operation |

- The output is available in the same cycle as the request.
- Read and invalidate are only issued for ways that were previously written.
- Flops are positive-edge triggered with asynchronous active-high reset.

## Miss Handling

1. In T2, if no valid way matches the PA, `cache_miss_req_o` pulses for one cycle with the cacheline-aligned PA on `cache_miss_pa_o`.
2. `cache_miss_stall_o` is asserted so no new address is fetched until the current one completes.
3. The LRU module selects the victim way, preferring an invalid way over evicting a valid one.
4. When `cache_miss_resp_i` arrives, the data is written to the data RAM and the PA tag to the tag RAM of the victim way.
5. The stall is released and the fetch resumes from the VA that missed.

## SRAM Macro

The tag and data arrays use the Sky130 1KB SRAM macro `sky130_sram_1kbyte_1rw1r_32x256_8`:

| Property        | Value |
|-----------------|-------|
| Capacity        | 1KB (256 words x 32b) |
| Ports           | Port 0: read/write, Port 1: read-only |
| Write mask      | 4 bits (1 per byte) |
| Address width   | 8 bits |
| Type            | Synchronous SRAM |

Only Port 0 is used, through a simplified wrapper module. The cache contains 8 macro instances in total: 4 for the tags and 4 for the data. Reads and writes are scheduled around the macro latency so they line up with the T0/T1/T2 pipeline.

## Repository Structure

```
.
├── rtl/        # SystemVerilog sources (top, tag, data, lru, sram wrapper)
├── tb/         # Testbenches
├── docs/       # Pipeline image and block diagrams
└── README.md
```

> Adjust the layout above to match the actual repository.

## Build and Simulate

```bash
# Replace with the actual flow
make sim
```

## Verification

_TODO: describe the testbench and what it covers, for example hit and miss paths, LRU eviction order, invalid-way preference, back-to-back fetches, stall behaviour and refill timing._

## Acknowledgements

Architecture and specification based on the VIPT Cache course by [QuickSilicon](https://quicksilicon.in).
