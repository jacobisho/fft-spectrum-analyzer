-- One radix-2 stage (single-path delay feedback, decimation in frequency).
--
-- The first half of each block waits in the delay line. While the second half arrives the stage outputs
-- (a + b) / 2 and stores (a - b) / 2, which comes out next and is multiplied by a twiddle factor.
-- Dividing by 2 here means the FFT as a whole is divided by N and can never overflow.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity fft_stage is
  generic (
    N      : positive;  -- FFT length
    STAGE  : natural;   -- 0 is the first stage
    DATA_W : positive
  );
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    ce       : in  std_logic;
    sync_in  : in  std_logic;  -- high with the first sample of a frame
    x_re     : in  signed(DATA_W - 1 downto 0);
    x_im     : in  signed(DATA_W - 1 downto 0);
    sync_out : out std_logic;
    y_re     : out signed(DATA_W - 1 downto 0);
    y_im     : out signed(DATA_W - 1 downto 0)
  );
end entity;

architecture rtl of fft_stage is
  constant BITS  : positive := clog2(N);
  constant DEPTH : positive := N / 2 ** (STAGE + 1);
  constant HALF  : natural  := BITS - 1 - STAGE;  -- counter bit that says which half of a block this is

  signal count, index : unsigned(BITS - 1 downto 0) := (others => '0');
  signal running      : std_logic := '0';
  signal fifo_d, fifo_q : std_logic_vector(2 * DATA_W - 1 downto 0);
  signal a_re, a_im     : signed(DATA_W - 1 downto 0);
  signal sum_re, sum_im, dif_re, dif_im : signed(DATA_W - 1 downto 0);
  signal b_re, b_im     : signed(DATA_W - 1 downto 0) := (others => '0');
  signal b_sync, b_dif  : std_logic := '0';
begin
  index <= (others => '0') when sync_in = '1' else count;

  delay : entity work.delay_line
    generic map (WIDTH => 2 * DATA_W, DEPTH => DEPTH)
    port map (clk => clk, ce => ce, d => fifo_d, q => fifo_q);

  a_re   <= signed(fifo_q(2 * DATA_W - 1 downto DATA_W));
  a_im   <= signed(fifo_q(DATA_W - 1 downto 0));
  sum_re <= halve(resize(a_re, DATA_W + 1) + x_re);
  sum_im <= halve(resize(a_im, DATA_W + 1) + x_im);
  dif_re <= halve(resize(a_re, DATA_W + 1) - x_re);
  dif_im <= halve(resize(a_im, DATA_W + 1) - x_im);
  fifo_d <= std_logic_vector(x_re) & std_logic_vector(x_im) when index(HALF) = '0'
            else std_logic_vector(dif_re) & std_logic_vector(dif_im);

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        count   <= (others => '0');
        running <= '0';
        b_sync  <= '0';
        b_dif   <= '0';
      elsif ce = '1' then
        count <= index + 1;
        if sync_in = '1' then
          running <= '1';
        end if;
        b_sync <= '0';
        if index = DEPTH and (running = '1' or sync_in = '1') then
          b_sync <= '1';
        end if;
        b_dif <= not index(HALF);
        if index(HALF) = '1' then
          b_re <= sum_re;
          b_im <= sum_im;
        else
          b_re <= a_re;
          b_im <= a_im;
        end if;
      end if;
    end if;
  end process;

  -- The last stage only ever multiplies by 1.
  plain : if DEPTH = 1 generate
    sync_out <= b_sync;
    y_re     <= b_re;
    y_im     <= b_im;
  end generate;

  rotate : if DEPTH > 1 generate
    constant WR : coef_array(0 to DEPTH - 1) := cos_table(N, DEPTH, 2 ** STAGE);
    constant WI : coef_array(0 to DEPTH - 1) := sin_table(N, DEPTH, 2 ** STAGE);
    signal k                    : unsigned(HALF - 1 downto 0) := (others => '0');
    signal w_re, w_im           : coef_t := (others => '0');
    signal rom_re, rom_im       : coef_t := (others => '0');
    signal use_rom              : std_logic := '0';
    signal c_re, c_im           : signed(DATA_W - 1 downto 0) := (others => '0');
    signal c_sync               : std_logic := '0';
  begin
    process (clk)
    begin
      if rising_edge(clk) then
        if ce = '1' then
          k       <= index(HALF - 1 downto 0);
          rom_re  <= WR(to_integer(k));
          rom_im  <= WI(to_integer(k));
          use_rom <= b_dif;
          c_re    <= b_re;
          c_im    <= b_im;
        end if;
        if rst = '1' then
          c_sync <= '0';
        elsif ce = '1' then
          c_sync <= b_sync;
        end if;
      end if;
    end process;

    w_re <= rom_re when use_rom = '1' else COEF_ONE;
    w_im <= rom_im when use_rom = '1' else (others => '0');

    mult : entity work.complex_mult
      generic map (DATA_W => DATA_W)
      port map (clk => clk, rst => rst, ce => ce, sync_in => c_sync, a_re => c_re, a_im => c_im,
                w_re => w_re, w_im => w_im, sync_out => sync_out, p_re => y_re, p_im => y_im);
  end generate;
end architecture;
