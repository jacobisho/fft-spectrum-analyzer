create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
derive_clock_uncertainty

# Buttons and switches are asynchronous. LEDs and digits have no timing need.
set_false_path -from [get_ports {KEY[*] SW[*]}]
set_false_path -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*]}]

# VGA pixels last 40 ns and the clock edge is in the middle of them. The ADC clock runs at 12.5 MHz.
set_false_path -to [get_ports {VGA_* ADC_CONVST ADC_SCLK ADC_DIN}]
set_false_path -from [get_ports {ADC_DOUT}]
