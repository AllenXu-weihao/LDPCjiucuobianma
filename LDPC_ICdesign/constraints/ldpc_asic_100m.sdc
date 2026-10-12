# Exploratory core constraint, not a foundry signoff SDC.
# Default point: 100 MHz. Sweep 50/100/150/200 MHz in synthesis.

set CLK_PERIOD_NS 10.000
create_clock -name core_clk -period $CLK_PERIOD_NS [get_ports clk]

# Placeholder budgeting: 10% uncertainty and 20% external delay.
# Replace with SoC/pad timing budgets before signoff.
set_clock_uncertainty [expr {$CLK_PERIOD_NS * 0.10}] [get_clocks core_clk]
set_input_delay  [expr {$CLK_PERIOD_NS * 0.20}] -clock core_clk \
    [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay [expr {$CLK_PERIOD_NS * 0.20}] -clock core_clk [all_outputs]

# Only the asynchronous reset assertion path is excluded from functional STA.
set_false_path -from [get_ports rst_n]

# A0 has no functional multicycle paths.  Do not copy FPGA CE multicycle XDC.

