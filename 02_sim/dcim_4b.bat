@echo off
iverilog -g2005 -Wall -o sim.vvp ../01_rtl/cim_4b.v ../00_tb/tb_cim_4b.v || exit /b 1
vvp sim.vvp