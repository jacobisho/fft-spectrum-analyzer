-- Checks the display on its own. Sends known powers, then a different frame part way down the picture, and saves
-- what is on screen. Python checks the height and colour of every bar.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use std.env.all;

entity tb_display is
  generic (
    IN_FILE : string := "power.txt";  -- two frames of 256 hex values
    PICTURE : string := "screen.ppm"
  );
end entity;

architecture sim of tb_display is
  signal clk, rst, valid : std_logic := '0';
  signal hold     : std_logic := '0';
  signal index    : unsigned(7 downto 0) := (others => '0');
  signal power    : unsigned(35 downto 0) := (others => '0');
  signal peak_bin : unsigned(6 downto 0);
  signal peak_size : unsigned(8 downto 0);
  signal vclk, hs, vs, blank_n : std_logic;
  signal r, g, b  : std_logic_vector(7 downto 0);
  signal done, second_sent : boolean := false;
begin
  clk <= not clk after 10 ns when not done else '0';

  dut : entity work.display
    generic map (INDEX_W => 8, POWER_W => 36)
    port map (clk, rst, hold, valid, index, power, peak_bin, peak_size, vclk, hs, vs, blank_n, r, g, b);

  feed : process
    file f     : text open read_mode is IN_FILE;
    variable l : line;
    variable v : std_logic_vector(35 downto 0);
    procedure send is
    begin
      for i in 0 to 255 loop
        readline(f, l);
        hread(l, v);
        power <= unsigned(v);
        index <= to_unsigned(i, 8);
        valid <= '1';
        wait until rising_edge(clk);
        valid <= '0';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
      end loop;
    end procedure;
  begin
    rst <= '1';
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    rst <= '0';
    send;
    wait until falling_edge(vs);  -- first frame is now on screen
    wait until rising_edge(blank_n);
    wait for 5 ms;                -- in the middle of the picture
    send;
    second_sent <= true;
    wait;
  end process;

  save : process
    file f       : text;
    variable l   : line;
    variable n   : natural := 0;
  begin
    wait until falling_edge(vs);
    file_open(f, PICTURE, write_mode);
    write(l, string'("P3 640 480 255"));
    writeline(f, l);
    while n < 640 * 480 loop
      wait until rising_edge(vclk);
      if blank_n = '1' then
        write(l, to_integer(unsigned(r)));
        write(l, ' ');
        write(l, to_integer(unsigned(g)));
        write(l, ' ');
        write(l, to_integer(unsigned(b)));
        writeline(f, l);
        n := n + 1;
      end if;
    end loop;
    file_close(f);
    assert second_sent report "the second frame should have arrived during the picture" severity failure;
    wait until falling_edge(vs);
    wait for 1 ms;
    report "peak after swap: " & integer'image(to_integer(peak_bin));
    done <= true;
    stop(0);
    wait;
  end process;
end architecture;
