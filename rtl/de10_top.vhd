-- Spectrum analyzer for the Terasic DE10-Standard.
--
-- SW[3:0]  strong tone, bin 4a + 4       KEY[0]  reset
-- SW[7:4]  weak tone, bin 8b + 2.5       KEY[1]  hold the picture
-- SW[8]    add noise                     HEX2-0  bin of the strongest tone
-- SW[9]    use the ADC (channel 0)       HEX5-3  its frequency in steps of 0.1 kHz
-- LEDR     level of the strongest tone, 5 dB per LED
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.dsp_pkg.all;

entity de10_top is
  generic (CLOCKS_PER_SAMPLE : positive := 512);  -- 97.656 kHz sample rate
  port (
    CLOCK_50    : in  std_logic;
    KEY         : in  std_logic_vector(3 downto 0);
    SW          : in  std_logic_vector(9 downto 0);
    LEDR        : out std_logic_vector(9 downto 0);
    HEX0        : out std_logic_vector(6 downto 0);
    HEX1        : out std_logic_vector(6 downto 0);
    HEX2        : out std_logic_vector(6 downto 0);
    HEX3        : out std_logic_vector(6 downto 0);
    HEX4        : out std_logic_vector(6 downto 0);
    HEX5        : out std_logic_vector(6 downto 0);
    ADC_CONVST  : out std_logic;
    ADC_SCLK    : out std_logic;
    ADC_DIN     : out std_logic;
    ADC_DOUT    : in  std_logic;
    VGA_CLK     : out std_logic;
    VGA_HS      : out std_logic;
    VGA_VS      : out std_logic;
    VGA_BLANK_N : out std_logic;
    VGA_SYNC_N  : out std_logic;
    VGA_R       : out std_logic_vector(7 downto 0);
    VGA_G       : out std_logic_vector(7 downto 0);
    VGA_B       : out std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of de10_top is
  constant N : positive := 256;
  signal sw1, sw2       : std_logic_vector(9 downto 0) := (others => '0');
  signal key1, key2     : std_logic_vector(1 downto 0) := (others => '0');
  signal rst, hold      : std_logic;
  signal count          : natural range 0 to CLOCKS_PER_SAMPLE - 1 := 0;
  signal start          : std_logic := '0';
  signal adc_ready      : std_logic;
  signal adc, tones     : signed(15 downto 0);
  signal sample         : signed(15 downto 0) := (others => '0');
  signal sample_valid   : std_logic := '0';
  signal mag_valid      : std_logic;
  signal mag_index      : unsigned(7 downto 0);
  signal power          : unsigned(35 downto 0);
  signal peak_bin       : unsigned(6 downto 0);
  signal peak_size      : unsigned(8 downto 0);
  signal tenth_khz      : natural range 0 to 999 := 0;
  signal bin_digits, khz_digits : unsigned(11 downto 0) := (others => '0');

  function to_digits(x : natural range 0 to 999) return unsigned is
  begin
    return to_unsigned(x / 100, 4) & to_unsigned((x / 10) mod 10, 4) & to_unsigned(x mod 10, 4);
  end function;
begin
  process (CLOCK_50)
  begin
    if rising_edge(CLOCK_50) then
      sw1  <= SW;
      sw2  <= sw1;
      key1 <= KEY(1 downto 0);
      key2 <= key1;
      start <= '0';
      if count = CLOCKS_PER_SAMPLE - 1 then
        count <= 0;
        start <= '1';
      else
        count <= count + 1;
      end if;
      -- The ADC result arrives part way through each sample period. The test tones use the same moment.
      sample_valid <= adc_ready;
      if sw2(9) = '1' then
        sample <= adc;
      else
        sample <= tones;
      end if;
    end if;
  end process;
  rst  <= not key2(0);
  hold <= not key2(1);

  converter : entity work.ltc2308
    port map (clk => CLOCK_50, rst => rst, start => start, sample => adc, ready => adc_ready,
              convst => ADC_CONVST, sclk => ADC_SCLK, din => ADC_DIN, dout => ADC_DOUT);

  generator : entity work.test_tones
    port map (clk => CLOCK_50, rst => rst, next_en => start, tone_a => unsigned(sw2(3 downto 0)),
              tone_b => unsigned(sw2(7 downto 4)), noise_on => sw2(8), sample => tones);

  core : entity work.spectrum_core
    generic map (N => N, IN_W => 16, KIND => HANN)
    port map (clk => CLOCK_50, rst => rst, in_valid => sample_valid, in_re => sample, in_im => (others => '0'),
              fft_valid => open, fft_index => open, fft_re => open, fft_im => open,
              mag_valid => mag_valid, mag_index => mag_index, mag => open, power => power);

  screen : entity work.display
    generic map (INDEX_W => 8, POWER_W => 36)
    port map (clk => CLOCK_50, rst => rst, hold => hold, valid => mag_valid, index => mag_index, power => power,
              peak_bin => peak_bin, peak_size => peak_size, vga_clk => VGA_CLK, vga_hs => VGA_HS, vga_vs => VGA_VS,
              vga_blank_n => VGA_BLANK_N, vga_r => VGA_R, vga_g => VGA_G, vga_b => VGA_B);
  VGA_SYNC_N <= '0';

  process (CLOCK_50)
  begin
    if rising_edge(CLOCK_50) then
      bin_digits <= to_digits(to_integer(peak_bin));
      -- One bin is 50 MHz / 512 / 256 = 381.47 Hz, or 15625 / 4096 steps of 0.1 kHz.
      tenth_khz  <= to_integer(shift_right(peak_bin * to_unsigned(15625, 14) + 2048, 12));
      khz_digits <= to_digits(tenth_khz);
      for i in 0 to 9 loop
        LEDR(i) <= '0';
        if to_integer(peak_size) > 448 - 27 * (10 - i) + 13 then
          LEDR(i) <= '1';
        end if;
      end loop;
    end if;
  end process;

  h0 : entity work.hex7seg port map (bin_digits(3 downto 0), HEX0);
  h1 : entity work.hex7seg port map (bin_digits(7 downto 4), HEX1);
  h2 : entity work.hex7seg port map (bin_digits(11 downto 8), HEX2);
  h3 : entity work.hex7seg port map (khz_digits(3 downto 0), HEX3);
  h4 : entity work.hex7seg port map (khz_digits(7 downto 4), HEX4);
  h5 : entity work.hex7seg port map (khz_digits(11 downto 8), HEX5);
end architecture;
