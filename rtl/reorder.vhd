-- Puts bins back in order. The FFT gives them in bit-reversed order, so one frame is written to half of a RAM
-- at reversed addresses while the frame before it is read from the other half.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity reorder is
  generic (
    N      : positive;
    DATA_W : positive
  );
  port (
    clk     : in  std_logic;
    rst     : in  std_logic;
    ce      : in  std_logic;
    sync_in : in  std_logic;
    x_re    : in  signed(DATA_W - 1 downto 0);
    x_im    : in  signed(DATA_W - 1 downto 0);
    active  : out std_logic;  -- high once whole frames are coming out
    index   : out unsigned(clog2(N) - 1 downto 0);
    y_re    : out signed(DATA_W - 1 downto 0);
    y_im    : out signed(DATA_W - 1 downto 0)
  );
end entity;

architecture rtl of reorder is
  constant BITS : positive := clog2(N);
  type mem_t is array (0 to 2 * N - 1) of std_logic_vector(2 * DATA_W - 1 downto 0);
  signal mem        : mem_t := (others => (others => '0'));
  signal count, pos : unsigned(BITS - 1 downto 0) := (others => '0');
  signal bank       : std_logic := '0';
  signal started, full : std_logic := '0';
  signal q          : std_logic_vector(2 * DATA_W - 1 downto 0) := (others => '0');
begin
  pos <= (others => '0') when sync_in = '1' and started = '0' else count;

  process (clk)
    variable wa, ra : unsigned(BITS downto 0);
  begin
    if rising_edge(clk) then
      wa := bank & bit_reverse(pos);
      ra := (not bank) & pos;
      if ce = '1' then
        mem(to_integer(wa)) <= std_logic_vector(x_re) & std_logic_vector(x_im);
        q     <= mem(to_integer(ra));
        index <= pos;
      end if;
      if rst = '1' then
        count   <= (others => '0');
        bank    <= '0';
        started <= '0';
        full    <= '0';
        active  <= '0';
      elsif ce = '1' and (started = '1' or sync_in = '1') then
        started <= '1';
        count   <= pos + 1;
        active  <= full;
        if pos = N - 1 then
          bank <= not bank;
          full <= '1';
        end if;
      end if;
    end if;
  end process;
  y_re <= signed(q(2 * DATA_W - 1 downto DATA_W));
  y_im <= signed(q(DATA_W - 1 downto 0));
end architecture;
