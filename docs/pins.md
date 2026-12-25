# Pins on the DE10-Standard

Taken from the Terasic DE10-Standard user manual. All are 3.3-V LVTTL. The device is 5CSXFC6D6F31C6. They are already set in `quartus/spectrum.qsf`.

**Other DE10 boards:** the DE10-Lite has a different chip (MAX 10). The DE10-Nano has different pins and no VGA port or 7-segment displays. `rtl/spectrum_core.vhd` is not tied to a board, but `de10_top.vhd` and these pins are for the DE10-Standard only.

| Signal | Pins, bit 0 first |
|---|---|
| CLOCK_50 | AF14 |
| KEY | AJ4 AK4 AA14 AA15 |
| SW | AB30 Y27 AB28 AC30 W25 V25 AC28 AD30 AC29 AA30 |
| LEDR | AA24 AB23 AC23 AD24 AG25 AF25 AE24 AF24 AB22 AC22 |
| HEX0 | W17 V18 AG17 AG16 AH17 AG18 AH18 |
| HEX1 | AF16 V16 AE16 AD17 AE18 AE17 V17 |
| HEX2 | AA21 AB17 AA18 Y17 Y18 AF18 W16 |
| HEX3 | Y19 W19 AD19 AA20 AC20 AA19 AD20 |
| HEX4 | AD21 AG22 AE22 AE23 AG23 AF23 AH22 |
| HEX5 | AF21 AG21 AF20 AG20 AE19 AF19 AB21 |
| VGA_R | AK29 AK28 AK27 AJ27 AH27 AF26 AG26 AJ26 |
| VGA_G | AK26 AJ25 AH25 AK24 AJ24 AH24 AK23 AH23 |
| VGA_B | AJ21 AJ20 AH20 AJ19 AH19 AJ17 AJ16 AK16 |
| VGA_CLK | AK21 |
| VGA_HS | AK19 |
| VGA_VS | AK18 |
| VGA_BLANK_N | AK22 |
| VGA_SYNC_N | AJ22 |
| ADC_CONVST | Y21 |
| ADC_SCLK | W24 |
| ADC_DIN | W22 |
| ADC_DOUT | V23 |

## Notes

- **KEY** reads 0 when pressed. **HEX** segments light on 0. **LEDR** lights on 1.
- **VGA** goes through an ADV7123 converter on the board. `VGA_SYNC_N` is held low because sync on green is not used.
- **ADC** is an LTC2308 with 12 bits and eight inputs. Channel 0 is used. The input range is 0 to 4.096 V and the design centres on 2.048 V, so an AC signal needs a DC offset of about 2 V. Do not connect negative voltages.
- There is no filter in front of the ADC. Anything above 48.8 kHz shows up at the wrong frequency, so filter the signal first.
