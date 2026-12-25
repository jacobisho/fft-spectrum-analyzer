-- Runs the whole board design with a model of the ADC, then saves one VGA frame as a picture.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use std.textio.all;
use std.env.all;

entity tb_top is
  generic (
    SWITCHES : natural := 453;           -- value of SW
    ADC_BIN  : natural := 40;            -- bin of the tone fed to the ADC
    PICTURE  : string  := "screen.ppm";
    READOUT  : string  := "readout.txt"
  );
end entity;

architecture sim of tb_top is
  constant CLOCKS_PER_SAMPLE : positive := 160;
  signal clk        : std_logic := '0';
  signal key        : std_logic_vector(3 downto 0) := "1110";
  signal ledr       : std_logic_vector(9 downto 0);
  type hex_t is array (0 to 5) of std_logic_vector(6 downto 0);
  signal hex        : hex_t;
  signal convst, sclk, din, dout : std_logic := '0';
  signal vclk, hs, vs, blank_n, sync_n : std_logic;
  signal r, g, b    : std_logic_vector(7 downto 0);
  signal done       : boolean := false;
  signal conversions : natural := 0;
begin
  clk <= not clk after 10 ns when not done else '0';

  dut : entity work.de10_top
    generic map (CLOCKS_PER_SAMPLE => CLOCKS_PER_SAMPLE)
    port map (CLOCK_50 => clk, KEY => key, SW => std_logic_vector(to_unsigned(SWITCHES, 10)), LEDR => ledr,
              HEX0 => hex(0), HEX1 => hex(1), HEX2 => hex(2), HEX3 => hex(3), HEX4 => hex(4), HEX5 => hex(5),
              ADC_CONVST => convst, ADC_SCLK => sclk, ADC_DIN => din, ADC_DOUT => dout,
              VGA_CLK => vclk, VGA_HS => hs, VGA_VS => vs, VGA_BLANK_N => blank_n, VGA_SYNC_N => sync_n,
              VGA_R => r, VGA_G => g, VGA_B => b);

  -- LTC2308: starts converting on CONVST, then shifts out 12 bits, changing on falling SCK, while reading its setup.
  adc : process
    variable word    : std_logic_vector(11 downto 0);
    variable setup   : std_logic_vector(5 downto 0);
    variable began   : time;
    variable volts   : real;
  begin
    wait until rising_edge(convst);
    began := now;
    volts := 2.048 + 1.0 * sin(MATH_2_PI * real(ADC_BIN) * real(conversions mod 256) / 256.0);
    word  := std_logic_vector(to_unsigned(integer(floor(volts / 4.096 * 4096.0)), 12));
    dout  <= 'X';
    wait until falling_edge(convst);
    assert now - began >= 20 ns and now - began < 1300 ns report "CONVST pulse length" severity failure;
    wait for 1600 ns - (now - began);
    assert sclk = '0' report "SCK must be low while converting" severity failure;
    dout <= word(11);
    for i in 11 downto 0 loop
      wait until rising_edge(sclk);
      assert now - began >= 1600 ns report "read before the conversion ended" severity failure;
      if i >= 6 then
        assert din'stable(5 ns) report "DIN changed too close to SCK" severity failure;
        setup := setup(4 downto 0) & din;
      end if;
      wait until falling_edge(sclk);
      if i > 0 then
        dout <= 'X', word(i - 1) after 12 ns;
      end if;
    end loop;
    dout <= 'Z';
    assert setup = "100010" report "wrong ADC setup word" severity failure;
    conversions <= conversions + 1;
  end process;

  main : process
    file f       : text;
    variable l   : line;
    variable x, y : natural := 0;
    variable t   : time;
  begin
    wait for 500 ns;
    key(0) <= '1';
    wait for 256 * 5 * CLOCKS_PER_SAMPLE * 20 ns;
    wait until falling_edge(vs);  -- the buffers swap between pictures
    -- Wait for the end of a vertical sync, then check line timing and record a frame.
    wait until rising_edge(vs);
    wait until falling_edge(hs);
    t := now;
    wait until falling_edge(hs);
    assert now - t = 32 us report "line length" severity failure;
    file_open(f, PICTURE, write_mode);
    write(l, string'("P3 640 480 255"));
    writeline(f, l);
    while y < 480 loop
      wait until rising_edge(vclk);
      if blank_n = '1' then
        write(l, to_integer(unsigned(r)));
        write(l, ' ');
        write(l, to_integer(unsigned(g)));
        write(l, ' ');
        write(l, to_integer(unsigned(b)));
        writeline(f, l);
        x := x + 1;
        if x = 640 then
          x := 0;
          y := y + 1;
        end if;
      else
        assert x = 0 report "line is not 640 pixels" severity failure;
        assert unsigned(r) = 0 and unsigned(g) = 0 and unsigned(b) = 0 report "colour outside the picture" severity failure;
      end if;
    end loop;
    file_close(f);
    file_open(f, READOUT, write_mode);
    for i in 5 downto 0 loop
      write(l, hex(i));
      write(l, ' ');
    end loop;
    write(l, ledr);
    writeline(f, l);
    file_close(f);
    done <= true;
    stop(0);
    wait;
  end process;
end architecture;
