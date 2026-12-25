-- Feeds samples from a file through the core and writes every result to a file for Python to check.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use std.textio.all;
use std.env.all;
use work.dsp_pkg.all;

entity tb_spectrum is
  generic (
    N        : positive := 256;
    KIND     : natural  := 1;    -- 0 rectangular, 1 Hann, 2 Blackman
    GAPS     : boolean  := true; -- pause the input at random
    IN_FILE  : string   := "stimulus.txt";
    FFT_FILE : string   := "fft.txt";
    MAG_FILE : string   := "mag.txt"
  );
end entity;

architecture sim of tb_spectrum is
  constant BITS : positive := clog2(N);
  signal clk, rst, in_valid   : std_logic := '0';
  signal in_re, in_im         : signed(15 downto 0) := (others => '0');
  signal fft_valid, mag_valid : std_logic;
  signal fft_index, mag_index : unsigned(BITS - 1 downto 0);
  signal fft_re, fft_im       : signed(17 downto 0);
  signal mag                  : unsigned(17 downto 0);
  signal power                : unsigned(35 downto 0);
  signal done                 : boolean := false;
begin
  clk <= not clk after 10 ns when not done else '0';

  dut : entity work.spectrum_core
    generic map (N => N, IN_W => 16, KIND => window_t'val(KIND))
    port map (clk, rst, in_valid, in_re, in_im, fft_valid, fft_index, fft_re, fft_im, mag_valid, mag_index, mag, power);

  feed : process
    file f         : text open read_mode is IN_FILE;
    variable l     : line;
    variable a, b  : integer;
    variable s1    : positive := 17;
    variable s2    : positive := 4242;
    variable r     : real;
    procedure send(re, im : integer) is
    begin
      if GAPS then
        uniform(s1, s2, r);
        while r < 0.3 loop
          in_valid <= '0';
          in_re    <= to_signed(-12345, 16);  -- must be ignored
          in_im    <= to_signed(23456, 16);
          wait until rising_edge(clk);
          uniform(s1, s2, r);
        end loop;
      end if;
      in_valid <= '1';
      in_re    <= to_signed(re, 16);
      in_im    <= to_signed(im, 16);
      wait until rising_edge(clk);
    end procedure;
  begin
    -- Samples sent before the reset must leave no trace.
    for i in 0 to N + 5 loop
      send(20000 - 7 * i, -300 * (i mod 50));
    end loop;
    in_valid <= '0';
    rst      <= '1';
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    rst <= '0';
    while not endfile(f) loop
      readline(f, l);
      read(l, a);
      read(l, b);
      send(a, b);
    end loop;
    for i in 1 to 2 * N + 6 * BITS + 40 loop  -- push the last frame out
      send(0, 0);
    end loop;
    in_valid <= '0';
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    done <= true;
    wait;
  end process;

  save : process
    file ff, fm              : text;
    variable l               : line;
    variable next_f, next_m  : natural := 0;
  begin
    file_open(ff, FFT_FILE, write_mode);
    file_open(fm, MAG_FILE, write_mode);
    loop
      wait until rising_edge(clk) or done;
      exit when done;
      if rst = '1' then
        file_close(ff);                      -- throw away anything from before the reset
        file_close(fm);
        file_open(ff, FFT_FILE, write_mode);
        file_open(fm, MAG_FILE, write_mode);
        next_f := 0;
        next_m := 0;
      else
        if fft_valid = '1' then
          assert to_integer(fft_index) = next_f report "FFT bins out of order" severity failure;
          next_f := (next_f + 1) mod N;
          write(l, to_integer(fft_re));
          write(l, ' ');
          write(l, to_integer(fft_im));
          writeline(ff, l);
        end if;
        if mag_valid = '1' then
          assert to_integer(mag_index) = next_m report "magnitude bins out of order" severity failure;
          next_m := (next_m + 1) mod N;
          write(l, to_integer(mag));
          write(l, ' ');
          hwrite(l, std_logic_vector(power));
          writeline(fm, l);
        end if;
      end if;
    end loop;
    file_close(ff);
    file_close(fm);
    stop(0);
    wait;
  end process;
end architecture;
