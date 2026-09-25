## Target: XC7A35T-1FGG484C (Vivado: xc7a35tfgg484-1)
## Board example: ALINX/黑金 AX7035
## Core ldpc_fpga_top is NOT pin-mapped here: 608-bit LLR stays on-chip.
## Map only the board clock; UART/BRAM wrapper comes next.

## AX7035 often uses 50 MHz on W19. Confirm silk/schematic before tape-out.
set_property PACKAGE_PIN W19 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 20.000 -name sys_clk [get_ports clk]
