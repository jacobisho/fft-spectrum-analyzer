-- Reads channel 0 of the board's LTC2308 ADC (12 bits, 0 to 4.096 V) each time start is pulsed.
-- Needs at least 140 clocks at 50 MHz between starts. The result is centred on 2.048 V and scaled to 16 bits.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ltc2308 is
  port (
    clk    : in  std_logic;
    rst    : in  std_logic;
    start  : in  std_logic;
    sample : out signed(15 downto 0);
    ready  : out std_logic;             -- one clock high when sample changes
    convst : out std_logic;
    sclk   : out std_logic;
    din    : out std_logic;             -- to the ADC
    dout   : in  std_logic              -- from the ADC
  );
end entity;

architecture rtl of ltc2308 is
  -- Single-ended, channel 0, unipolar, stay awake.
  constant CONFIG      : std_logic_vector(5 downto 0) := "100010";
  constant CONVERT_CLK : positive := 85;  -- 1.7 us, the ADC needs up to 1.6 us
  type state_t is (IDLE, CONVERT, SHIFT);
  signal state     : state_t := IDLE;
  signal wait_cnt  : natural range 0 to CONVERT_CLK := 0;
  signal quarter   : unsigned(1 downto 0) := "00";
  signal bit_cnt   : natural range 0 to 11 := 0;
  signal bits_in   : std_logic_vector(11 downto 0) := (others => '0');
  signal bits_out  : std_logic_vector(5 downto 0) := (others => '0');
begin
  process (clk)
    variable word : std_logic_vector(11 downto 0);
  begin
    if rising_edge(clk) then
      ready <= '0';
      if rst = '1' then
        state  <= IDLE;
        convst <= '0';
        sclk   <= '0';
        din    <= '0';
        sample <= (others => '0');
      else
        case state is
          when IDLE =>
            sclk <= '0';
            if start = '1' then
              convst   <= '1';
              wait_cnt <= 0;
              state    <= CONVERT;
            end if;
          when CONVERT =>
            if wait_cnt = 2 then
              convst <= '0';  -- low again well before the conversion ends, or the ADC goes to sleep
            end if;
            if wait_cnt = CONVERT_CLK then
              state    <= SHIFT;
              quarter  <= "00";
              bit_cnt  <= 0;
              bits_out <= CONFIG;
              din      <= CONFIG(5);
            else
              wait_cnt <= wait_cnt + 1;
            end if;
          when SHIFT =>  -- 12.5 MHz clock
            quarter <= quarter + 1;
            case quarter is
              when "01" =>
                sclk    <= '1';
                word    := bits_in(10 downto 0) & dout;
                bits_in <= word;
              when "11" =>
                sclk     <= '0';
                bits_out <= bits_out(4 downto 0) & '0';
                din      <= bits_out(4);
                if bit_cnt = 11 then
                  sample <= signed(not bits_in(11) & bits_in(10 downto 0) & "0000");
                  ready  <= '1';
                  din    <= '0';
                  state  <= IDLE;
                else
                  bit_cnt <= bit_cnt + 1;
                end if;
              when others => null;
            end case;
        end case;
      end if;
    end if;
  end process;
end architecture;
