-- Window, FFT, reorder and magnitude in one block.
--
-- Takes one complex sample on every clock where in_valid is high. Gaps are fine. Results come out in bin order.
-- fft_re and fft_im are X[k] * 2 / N. Samples only move while in_valid is high, so the last frame stays inside
-- until more samples arrive.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity spectrum_core is
  generic (
    N    : positive := 256;  -- power of two, 8 or more
    IN_W : positive := 16;
    KIND : window_t := HANN
  );
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    in_valid  : in  std_logic;
    in_re     : in  signed(IN_W - 1 downto 0);
    in_im     : in  signed(IN_W - 1 downto 0);
    fft_valid : out std_logic;
    fft_index : out unsigned(clog2(N) - 1 downto 0);
    fft_re    : out signed(IN_W + 1 downto 0);
    fft_im    : out signed(IN_W + 1 downto 0);
    mag_valid : out std_logic;
    mag_index : out unsigned(clog2(N) - 1 downto 0);
    mag       : out unsigned(IN_W + 1 downto 0);
    power     : out unsigned(2 * IN_W + 3 downto 0)
  );
end entity;

architecture rtl of spectrum_core is
  constant STAGES : positive := clog2(N);
  constant DW     : positive := IN_W + 2;
  type data_pipe is array (0 to STAGES) of signed(DW - 1 downto 0);
  signal re, im   : data_pipe;
  signal sync     : std_logic_vector(0 to STAGES);
  signal bin_active, mag_active, moved : std_logic := '0';
  signal bin_index      : unsigned(STAGES - 1 downto 0);
  signal bin_re, bin_im : signed(DW - 1 downto 0);
begin
  assert 2 ** STAGES = N and N >= 8 report "N must be a power of two, 8 or more" severity failure;

  win : entity work.window
    generic map (N => N, IN_W => IN_W, KIND => KIND)
    port map (clk => clk, rst => rst, ce => in_valid, x_re => in_re, x_im => in_im,
              sync_out => sync(0), y_re => re(0), y_im => im(0));

  fft : for s in 0 to STAGES - 1 generate
    stage : entity work.fft_stage
      generic map (N => N, STAGE => s, DATA_W => DW)
      port map (clk => clk, rst => rst, ce => in_valid, sync_in => sync(s), x_re => re(s), x_im => im(s),
                sync_out => sync(s + 1), y_re => re(s + 1), y_im => im(s + 1));
  end generate;

  order : entity work.reorder
    generic map (N => N, DATA_W => DW)
    port map (clk => clk, rst => rst, ce => in_valid, sync_in => sync(STAGES), x_re => re(STAGES), x_im => im(STAGES),
              active => bin_active, index => bin_index, y_re => bin_re, y_im => bin_im);

  size : entity work.magnitude
    generic map (DATA_W => DW, INDEX_W => STAGES)
    port map (clk => clk, rst => rst, ce => in_valid, active_in => bin_active, index_in => bin_index,
              x_re => bin_re, x_im => bin_im, active_out => mag_active, index_out => mag_index, power => power, mag => mag);

  process (clk)
  begin
    if rising_edge(clk) then
      moved <= in_valid and not rst;
    end if;
  end process;

  fft_valid <= moved and bin_active;
  fft_index <= bin_index;
  fft_re    <= bin_re;
  fft_im    <= bin_im;
  mag_valid <= moved and mag_active;
end architecture;
