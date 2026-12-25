-- Complex multiply by a coefficient, rounded to nearest. Three clocks. Uses two Cyclone V DSP blocks.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity complex_mult is
  generic (DATA_W : positive);
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    ce       : in  std_logic;
    sync_in  : in  std_logic;
    a_re     : in  signed(DATA_W - 1 downto 0);
    a_im     : in  signed(DATA_W - 1 downto 0);
    w_re     : in  coef_t;
    w_im     : in  coef_t;
    sync_out : out std_logic;
    p_re     : out signed(DATA_W - 1 downto 0);
    p_im     : out signed(DATA_W - 1 downto 0)
  );
end entity;

architecture rtl of complex_mult is
  constant PW : positive := DATA_W + COEF_W;
  constant ROUND_HALF : signed(PW downto 0) := to_signed(2 ** (COEF_F - 1), PW + 1);
  signal ar, ai         : signed(DATA_W - 1 downto 0) := (others => '0');
  signal br, bi         : coef_t := (others => '0');
  signal rr, ii, ri, ir : signed(PW - 1 downto 0) := (others => '0');
  signal s1, s2, s3     : std_logic := '0';
begin
  process (clk)
    variable re, im : signed(PW downto 0);
  begin
    if rising_edge(clk) then
      if ce = '1' then
        ar <= a_re;
        ai <= a_im;
        br <= w_re;
        bi <= w_im;
        rr <= ar * br;
        ii <= ai * bi;
        ri <= ar * bi;
        ir <= ai * br;
        re := resize(rr, PW + 1) - ii + ROUND_HALF;
        im := resize(ri, PW + 1) + ir + ROUND_HALF;
        p_re <= re(COEF_F + DATA_W - 1 downto COEF_F);
        p_im <= im(COEF_F + DATA_W - 1 downto COEF_F);
      end if;
      if rst = '1' then
        s1 <= '0';
        s2 <= '0';
        s3 <= '0';
      elsif ce = '1' then
        s1 <= sync_in;
        s2 <= s1;
        s3 <= s2;
      end if;
    end if;
  end process;
  sync_out <= s3;
end architecture;
