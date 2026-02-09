read_file -format verilog {../rtl/alu.v ../rtl/decode.v ../rtl/fetch.v ../rtl/memory.v ../rtl/regfile.v ../rtl/writeback.v ../rtl/execute.v ../rtl/imm_gen.v ../rtl/control.v ../rtl/hart.v }
set current_design hart

create_clock -name "clk" -period 7 -waveform {0 1.25} [get_ports i_clk]
set_dont_touch_network [find port i_clk]

set prim_inputs [remove_from_collection [all_inputs] [find port i_clk]]

set_driving_cell -lib_cell NAND2X2_LVT -library saed32lvt_tt0p85v25c $prim_inputs
set_wire_load_model -name 16000 -library saed32lvt_tt0p85v25c

# first pass compile 
compile -map_effort medium
check_design

# flatten and recompile design
ungroup -all -flatten

# fix any hold time violations
set_fix_hold clk
compile -map_effort medium

check_design

# area and timing reports
report_timing -delay max -nworst 5 > dut_max_delay_syn.txt
report_timing -delay min -nworst 5 > dut_min_delay_syn.txt
report_area > dut_area_syn.txt

write -format verilog -output dut.vg
