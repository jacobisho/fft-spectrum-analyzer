-- Delays data by DEPTH enabled clocks. Long delays become block RAM, short ones become registers.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity delay_line is
  generic (
    WIDTH : positive;
    DEPTH : positive
  );
  port (
    clk : in  std_logic;
    ce  : in  std_logic;
    d   : in  std_logic_vector(WIDTH - 1 downto 0);
    q   : out std_logic_vector(WIDTH - 1 downto 0)
  );
end entity;

architecture rtl of delay_line is
  type mem_t is array (0 to DEPTH - 1) of std_logic_vector(WIDTH - 1 downto 0);
  signal mem : mem_t := (others => (others => '0'));
begin
  short : if DEPTH < 4 generate
    process (clk)
    begin
      if rising_edge(clk) then
        if ce = '1' then
          for i in 1 to DEPTH - 1 loop
            mem(i) <= mem(i - 1);
          end loop;
          mem(0) <= d;
        end if;
      end if;
    end process;
    q <= mem(DEPTH - 1);
  end generate;

  long : if DEPTH >= 4 generate
    signal ptr : natural range 0 to DEPTH - 1 := 0;
    signal nxt : natural range 0 to DEPTH - 1;
    signal rd  : std_logic_vector(WIDTH - 1 downto 0) := (others => '0');
  begin
    nxt <= 0 when ptr = DEPTH - 1 else ptr + 1;
    process (clk)
    begin
      if rising_edge(clk) then
        if ce = '1' then
          rd       <= mem(nxt);  -- read one step early, because block RAM has a registered output
          mem(ptr) <= d;
          ptr      <= nxt;
        end if;
      end if;
    end process;
    q <= rd;
  end generate;
end architecture;
