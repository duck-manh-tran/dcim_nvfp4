@echo off
iverilog -g2005 -Wall -o sim.vvp ../01_rtl/adder_tree.v ../00_tb/tb_adder_tree.v || exit /b 1
vvp sim.vvp