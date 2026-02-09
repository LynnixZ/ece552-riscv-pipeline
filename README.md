# 5-Stage Pipelined RISC-V Processor

A fully functional 5-stage pipelined RISC-V (RV32I) processor with instruction and data caches, implemented in Verilog.

**Course**: ECE 552 - Introduction to Computer Architecture, University of Wisconsin-Madison

**Team**: Arihan, Jake, Hunter, Lynnix

## Architecture Overview

```
┌────────┐   ┌────────┐   ┌─────────┐   ┌────────┐   ┌───────────┐
│ Fetch  │──>│ Decode │──>│ Execute │──>│ Memory │──>│ Writeback │
│  (IF)  │   │  (ID)  │   │  (EX)   │   │ (MEM)  │   │   (WB)    │
└────────┘   └────────┘   └─────────┘   └────────┘   └───────────┘
     │                         │              │              │
     │            ┌────────────┴──────────────┘              │
     │            │       Forwarding Unit                    │
     │            └──────────────────────────────────────────┘
     │
┌─────────┐                              ┌─────────┐
│ I-Cache │                              │ D-Cache │
└─────────┘                              └─────────┘
```

### Key Features

- **5-stage pipeline**: IF, ID, EX, MEM, WB
- **Data forwarding**: from EX/MEM and MEM/WB stages to resolve data hazards
- **Hazard detection**: load-use hazard stalling
- **Branch/jump handling**: with pipeline flushing
- **2-way set-associative cache**: 32 sets, 16-byte cache lines, LRU replacement, write-allocate & write-through policy
- **Full RV32I support**: arithmetic, logic, shifts, loads, stores, branches, jumps, and more

## Project Structure

```
├── rtl/                      # RTL design files (Verilog)
│   ├── hart.v               # Top-level processor core
│   ├── fetch.v              # Instruction fetch stage
│   ├── decode.v             # Instruction decode stage
│   ├── execute.v            # Execute stage
│   ├── memory.v             # Memory access stage
│   ├── writeback.v          # Writeback stage
│   ├── cache.v              # 2-way set-associative cache
│   ├── alu.v                # Arithmetic Logic Unit
│   ├── regfile.v            # Register file
│   ├── control.v            # Control unit
│   ├── imm_gen.v            # Immediate generator
│   ├── forward_unit.v       # Data forwarding unit
│   ├── hazard_unit.v        # Hazard detection unit
│   └── pipe_reg.v           # Pipeline register module
│
├── tb/                       # Testbenches
│   ├── tb.v                 # Main testbench (models memory with latency)
│   └── cache_tb.sv          # Cache-specific testbench
│
├── tests/asm/               # RISC-V assembly test programs
│   ├── 01add.asm ~ 25sort.asm   # Functional tests
│   ├── bubblesort_large.asm      # Benchmark
│   ├── hash_lookup.asm           # Benchmark
│   ├── image_filter.asm          # Benchmark
│   ├── matmul_4x4.asm           # Benchmark
│   └── Makefile                  # Assembles .asm -> .hex
│
├── bench.sh                 # Benchmark runner script
└── test.sh                  # Quick test runner
```

## Getting Started

### Prerequisites

- [Icarus Verilog](http://iverilog.icarus.com/) (`iverilog`, `vvp`)
- RISC-V toolchain (or use the provided Docker image: `coderkalyan/ece552-tools:latest`)

### Run a Quick Simulation

```bash
./test.sh
```

### Run Benchmarks

```bash
./bench.sh
```

This runs the full benchmark suite (bubblesort, hash lookup, image filter, matrix multiply) and saves logs to `logs_asm/`.

### Run a Specific Test

```bash
# 1. Assemble the test program
cd tests/asm
make PROGRAM=01add

# 2. Copy the hex file to the testbench directory
cp 01add.hex ../../tb/program.mem

# 3. Compile and simulate
cd ../..
iverilog -g2012 -o sim.out rtl/*.v tb/tb.v
vvp sim.out
```

## Supported Instructions

| Type | Instructions |
|------|-------------|
| R-type | `ADD`, `SUB`, `AND`, `OR`, `XOR`, `SLT`, `SLTU`, `SLL`, `SRL`, `SRA` |
| I-type | `ADDI`, `ANDI`, `ORI`, `XORI`, `SLTI`, `SLTIU`, `SLLI`, `SRLI`, `SRAI` |
| Load | `LB`, `LH`, `LW`, `LBU`, `LHU` |
| Store | `SB`, `SH`, `SW` |
| Branch | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` |
| Jump | `JAL`, `JALR` |
| Upper | `LUI`, `AUIPC` |

## License

This project was developed as coursework for ECE 552 at UW-Madison.
