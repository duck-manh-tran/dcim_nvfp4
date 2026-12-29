iverilog -g2005 -Wall -o sim_pe.vvp ^
    ../01_rtl/adder_tree.v ^
    ../01_rtl/dcim_mac.v ^
    ../01_rtl/dcim_pe.v ^
    ../00_tb/tb_dcim_pe.v
vvp ./sim_pe.vvp