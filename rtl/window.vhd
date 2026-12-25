-- Multiplies each frame by a window and marks where frames start. Three clocks.
-- The input is widened by two bits: one of headroom, so a full-scale complex input cannot overflow when it is
-- rotated, and one extra fraction bit, so rounding costs less.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity window is
  generic (
    N    : positive;
    IN_W : positive;
    KIND : window_t
  );
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    ce       : in  std_logic;
    x_re     : in  signed(IN_W - 1 downto 0);
    x_im     : in  signed(IN_W - 1 downto 0);
    sync_out : out std_logic;
    y_re     : out signed(IN_W + 1 downto 0);
    y_im     : out signed(IN_W + 1 downto 0)
  );
end entity;

architecture rtl of window is
  constant TABLE : coef_array(0 to N - 1) := window_table(KIND, N);
  constant DROP  : positive := COEF_F - 1;  -- keeps one extra fraction bit
  constant PW    : positive := IN_W + COEF_W;
  constant ROUND_HALF : signed(PW - 1 downto 0) := to_signed(2 ** (DROP - 1), PW);
  signal index        : unsigned(clog2(N) - 1 downto 0) := (others => '0');
  signal w            : coef_t := (others => '0');
  signal r1, i1       : signed(IN_W - 1 downto 0) := (others => '0');
  signal pr, pi       : signed(PW - 1 downto 0) := (others => '0');
  signal s1, s2, s3   : std_logic := '0';
begin
  process (clk)
    variable re, im : signed(PW - 1 downto 0);
  begin
    if rising_edge(clk) then
      if ce = '1' then
        w  <= TABLE(to_integer(index));
        r1 <= x_re;
        i1 <= x_im;
        pr <= r1 * w;
        pi <= i1 * w;
        re := pr + ROUND_HALF;
        im := pi + ROUND_HALF;
        y_re <= re(DROP + IN_W + 1 downto DROP);
        y_im <= im(DROP + IN_W + 1 downto DROP);
      end if;
      if rst = '1' then
        index <= (others => '0');
        s1    <= '0';
        s2    <= '0';
        s3    <= '0';
      elsif ce = '1' then
        index <= index + 1;
        s1    <= '0';
        if index = 0 then
          s1 <= '1';
        end if;
        s2 <= s1;
        s3 <= s2;
      end if;
    end if;
  end process;
  sync_out <= s3;
end architecture;
