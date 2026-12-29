@echo off
iverilog -g2005 -Wall -o sim_w4b.vvp ../01_rtl/dcim_w4b.v ../00_tb/tb_dcim_w4b.v || exit /b 1
vvp sim_w4b.vvp