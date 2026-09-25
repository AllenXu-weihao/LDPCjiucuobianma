## AX7035 / XC7A35T FGG484  (Vivado 2018.3)
## Version 3: MMCM inside ldpc_board_top derives the 12.5 MHz core clock
## from the 50 MHz pin; sys_clk constraint is on the 50 MHz input only.
## Part: xc7a35tfgg484-1  (AX7035B silicon is often -2; same pins)
## Clock 50 MHz Y18. UART CP2102: RX G15, TX G16.
## Keys active-low. User LEDs active-low.

set_property PACKAGE_PIN Y18 [get_ports clk_50m]
set_property IOSTANDARD LVCMOS33 [get_ports clk_50m]
create_clock -period 20.000 -name sys_clk [get_ports clk_50m]

set_property PACKAGE_PIN F20 [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

set_property PACKAGE_PIN M13 [get_ports key1_n]
set_property IOSTANDARD LVCMOS33 [get_ports key1_n]

set_property PACKAGE_PIN G15 [get_ports uart_rxd]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rxd]
set_property PACKAGE_PIN G16 [get_ports uart_txd]
set_property IOSTANDARD LVCMOS33 [get_ports uart_txd]

set_property PACKAGE_PIN F19 [get_ports {led_n[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_n[0]}]
set_property PACKAGE_PIN E21 [get_ports {led_n[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_n[1]}]
set_property PACKAGE_PIN D20 [get_ports {led_n[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_n[2]}]
set_property PACKAGE_PIN C20 [get_ports {led_n[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_n[3]}]

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
