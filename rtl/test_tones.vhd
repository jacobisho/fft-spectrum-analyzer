-- Makes a test signal: a strong tone, a second tone 36 dB weaker, and noise.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity test_tones is
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;
    next_en  : in  std_logic;             -- step to the next sample
    tone_a   : in  unsigned(3 downto 0);  -- bin 4a + 4 of a 256 point FFT
    tone_b   : in  unsigned(3 downto 0);  -- bin 8b + 2.5, or off when 0
    noise_on : in  std_logic;
    sample   : out signed(15 downto 0)
  );
end entity;

architecture rtl of test_tones is
  type sine_t is array (0 to 1023) of signed(15 downto 0);
  function make_sine return sine_t is
    variable t : sine_t;
  begin
    for i in t'range loop
      t(i) := to_signed(integer(round(32767.0 * sin(MATH_2_PI * real(i) / 1024.0))), 16);
    end loop;
    return t;
  end function;
  constant SINE : sine_t := make_sine;

  signal phase_a, phase_b : unsigned(23 downto 0) := (others => '0');
  signal step_a, step_b   : unsigned(23 downto 0);
  signal a, b             : signed(15 downto 0) := (others => '0');
  signal lfsr             : std_logic_vector(31 downto 0) := x"1BADF00D";
begin
  -- A phase step of 2**24 / 256 is one bin of a 256 point FFT.
  step_a <= resize(tone_a, 6) & "00" & x"0000" + to_unsigned(4 * 65536, 24);
  step_b <= (others => '0') when tone_b = 0 else resize(tone_b, 5) & "000" & x"0000" + to_unsigned(163840, 24);

  process (clk)
    variable mix : signed(15 downto 0);
  begin
    if rising_edge(clk) then
      lfsr <= lfsr(30 downto 0) & (lfsr(31) xor lfsr(21) xor lfsr(1) xor lfsr(0));
      a    <= SINE(to_integer(phase_a(23 downto 14)));
      b    <= SINE(to_integer(phase_b(23 downto 14)));
      if next_en = '1' then
        phase_a <= phase_a + step_a;
        phase_b <= phase_b + step_b;
        mix := shift_right(a, 1) + shift_right(b, 7);
        if noise_on = '1' then
          mix := mix + resize(signed(lfsr(9 downto 0)), 16);
        end if;
        sample <= mix;
      end if;
      if rst = '1' then
        phase_a <= (others => '0');
        phase_b <= (others => '0');
      end if;
    end if;
  end process;
end architecture;
