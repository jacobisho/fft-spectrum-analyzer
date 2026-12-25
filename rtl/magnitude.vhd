-- Power (re^2 + im^2, exact) and magnitude (its square root, rounded down).
-- The root is worked out one bit per clock in a pipeline, so it keeps up with one bin per clock.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity magnitude is
  generic (
    DATA_W  : positive;
    INDEX_W : positive
  );
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;
    ce         : in  std_logic;
    active_in  : in  std_logic;
    index_in   : in  unsigned(INDEX_W - 1 downto 0);
    x_re       : in  signed(DATA_W - 1 downto 0);
    x_im       : in  signed(DATA_W - 1 downto 0);
    active_out : out std_logic;
    index_out  : out unsigned(INDEX_W - 1 downto 0);
    power      : out unsigned(2 * DATA_W - 1 downto 0);
    mag        : out unsigned(DATA_W - 1 downto 0)
  );
end entity;

architecture rtl of magnitude is
  subtype power_t is unsigned(2 * DATA_W - 1 downto 0);
  subtype rem_t is unsigned(DATA_W + 1 downto 0);
  subtype root_t is unsigned(DATA_W - 1 downto 0);
  subtype index_t is unsigned(INDEX_W - 1 downto 0);
  type power_pipe is array (0 to DATA_W) of power_t;
  type rem_pipe is array (0 to DATA_W) of rem_t;
  type root_pipe is array (0 to DATA_W) of root_t;
  type index_pipe is array (0 to DATA_W + 2) of index_t;
  signal ar, ai    : signed(DATA_W - 1 downto 0) := (others => '0');
  signal rr, ii    : signed(2 * DATA_W - 1 downto 0) := (others => '0');
  signal pow       : power_pipe := (others => (others => '0'));
  signal remainder : rem_pipe := (others => (others => '0'));
  signal root      : root_pipe := (others => (others => '0'));
  signal idx       : index_pipe := (others => (others => '0'));
  signal act       : std_logic_vector(0 to DATA_W + 2) := (others => '0');
begin
  process (clk)
    variable r, t : unsigned(DATA_W + 1 downto 0);
  begin
    if rising_edge(clk) then
      if ce = '1' then
        ar <= x_re;
        ai <= x_im;
        rr <= ar * ar;
        ii <= ai * ai;
        pow(0)       <= unsigned(rr) + unsigned(ii);
        remainder(0) <= (others => '0');
        root(0)      <= (others => '0');
        for i in 1 to DATA_W loop
          -- Bring down two bits, then see whether the next bit of the root is 1.
          r := remainder(i - 1)(DATA_W - 1 downto 0)
               & pow(i - 1)(2 * (DATA_W - i) + 1 downto 2 * (DATA_W - i));
          t := root(i - 1) & "01";
          if r >= t then
            remainder(i) <= r - t;
            root(i)      <= root(i - 1)(DATA_W - 2 downto 0) & '1';
          else
            remainder(i) <= r;
            root(i)      <= root(i - 1)(DATA_W - 2 downto 0) & '0';
          end if;
          pow(i) <= pow(i - 1);
        end loop;
        idx <= index_in & idx(0 to DATA_W + 1);
      end if;
      if rst = '1' then
        act <= (others => '0');
      elsif ce = '1' then
        act <= active_in & act(0 to DATA_W + 1);
      end if;
    end if;
  end process;
  active_out <= act(DATA_W + 2);
  index_out  <= idx(DATA_W + 2);
  power      <= pow(DATA_W);
  mag        <= root(DATA_W);
end architecture;
