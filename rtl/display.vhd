-- Draws the first 128 bins as bars on a 640 x 480 VGA screen and finds the tallest one.
--
-- Each bar is 5 pixels wide with a gap. Height is the power in steps of 0.188 dB (16 steps per doubling), one step
-- per pixel. There are two buffers, swapped between pictures, so a picture never mixes two FFT frames. FFT frames that
-- arrive while a finished one is waiting are skipped. A full-scale tone through a Hann window is 448 pixels tall. Grid lines are 10 dB apart.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity display is
  generic (
    INDEX_W : positive;
    POWER_W : positive
  );
  port (
    clk       : in  std_logic;  -- 50 MHz
    rst       : in  std_logic;
    hold      : in  std_logic;  -- keep the current picture
    valid     : in  std_logic;
    index     : in  unsigned(INDEX_W - 1 downto 0);
    power     : in  unsigned(POWER_W - 1 downto 0);
    peak_bin  : out unsigned(6 downto 0);
    peak_size : out unsigned(8 downto 0);
    vga_clk   : out std_logic;
    vga_hs    : out std_logic;
    vga_vs    : out std_logic;
    vga_blank_n : out std_logic;
    vga_r     : out std_logic_vector(7 downto 0);
    vga_g     : out std_logic_vector(7 downto 0);
    vga_b     : out std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of display is
  constant FULL_SCALE : positive := 448;
  type ram_t is array (0 to 255) of unsigned(8 downto 0);
  signal ram : ram_t := (others => (others => '0'));

  -- 16 log2(x). The top bit gives the whole part and the next four bits give a straight-line fraction,
  -- which is at most 0.26 dB low.
  function log_steps(x : unsigned) return unsigned is
    alias a : unsigned(x'length - 1 downto 0) is x;
    variable padded : unsigned(x'length + 3 downto 0);
    variable r : unsigned(9 downto 0) := (others => '0');
  begin
    padded := a & "0000";
    for i in a'range loop
      if a(i) = '1' then
        r := to_unsigned(i, 6) & padded(i + 3 downto i);
        exit;
      end if;
    end loop;
    return r;
  end function;

  function make_grid return std_logic_vector is
    variable g : std_logic_vector(0 to 479) := (others => '0');
    variable h : integer;
  begin
    for i in 0 to 8 loop
      h := FULL_SCALE - integer(round(real(i) * 160.0 * log2(10.0) / 10.0));
      if h > 0 then
        g(h) := '1';
      end if;
    end loop;
    return g;
  end function;
  constant GRID : std_logic_vector(0 to 479) := make_grid;

  signal steps      : unsigned(9 downto 0) := (others => '0');
  signal size       : unsigned(8 downto 0);
  signal size_index : unsigned(INDEX_W - 1 downto 0) := (others => '0');
  signal size_valid : std_logic := '0';
  signal shown      : std_logic := '0';  -- buffer on the screen
  signal filling    : std_logic := '0';
  signal waiting    : std_logic := '0';  -- a finished frame is in the other buffer
  signal best_size, peak_s : unsigned(8 downto 0) := (others => '0');
  signal best_bin, peak_b  : unsigned(6 downto 0) := (others => '0');

  signal tick         : std_logic := '0';
  signal x            : natural range 0 to 799 := 0;
  signal y            : natural range 0 to 524 := 0;
  signal bin          : unsigned(6 downto 0) := (others => '0');
  signal part         : natural range 0 to 4 := 0;
  signal bar          : unsigned(8 downto 0) := (others => '0');
  signal bin1         : unsigned(6 downto 0) := (others => '0');
  signal part1        : natural range 0 to 4 := 0;
  signal level        : natural range 0 to 479 := 0;
  signal show1, hs1, vs1 : std_logic := '0';
begin
  size <= to_unsigned(479, 9) when steps > 479 else steps(8 downto 0);

  process (clk)
  begin
    if rising_edge(clk) then
      steps      <= log_steps(power);
      size_index <= index;
      size_valid <= valid and not hold;
      if size_valid = '1' then
        if size_index = 0 and waiting = '0' then
          filling   <= '1';
          best_size <= (others => '0');
          best_bin  <= (others => '0');
        end if;
        if size_index < 128 and (filling = '1' or (size_index = 0 and waiting = '0')) then
          ram(to_integer((not shown) & size_index(6 downto 0))) <= size;
        end if;
        -- Bins 0 and 1 hold the DC level, which is not a tone.
        if filling = '1' and size_index > 1 and size_index < 128 and size > best_size then
          best_size <= size;
          best_bin  <= size_index(6 downto 0);
        end if;
        if filling = '1' and size_index = 128 then
          filling <= '0';
          waiting <= '1';
        end if;
      end if;
      if waiting = '1' and y = 500 then
        waiting <= '0';
        shown   <= not shown;
        peak_b  <= best_bin;
        peak_s  <= best_size;
      end if;
      if rst = '1' then
        size_valid <= '0';
        filling    <= '0';
        waiting    <= '0';
        peak_b     <= (others => '0');
        peak_s     <= (others => '0');
      end if;
    end if;
  end process;
  peak_bin  <= peak_b;
  peak_size <= peak_s;

  process (clk)
    variable on_bar : boolean;
  begin
    if rising_edge(clk) then
      tick <= not tick;
      if tick = '1' then
        if x = 799 then
          x    <= 0;
          bin  <= (others => '0');
          part <= 0;
          if y = 524 then
            y <= 0;
          else
            y <= y + 1;
          end if;
        else
          x <= x + 1;
          if part = 4 then
            part <= 0;
            bin  <= bin + 1;
          else
            part <= part + 1;
          end if;
        end if;

        bar   <= ram(to_integer(shown & bin));
        bin1  <= bin;
        part1 <= part;
        show1 <= '0';
        level <= 0;
        if x < 640 and y < 480 then
          show1 <= '1';
          level <= 479 - y;
        end if;
        hs1 <= '1';
        if x >= 656 and x < 752 then
          hs1 <= '0';
        end if;
        vs1 <= '1';
        if y >= 490 and y < 492 then
          vs1 <= '0';
        end if;

        vga_hs      <= hs1;
        vga_vs      <= vs1;
        vga_blank_n <= show1;
        on_bar := part1 /= 4 and level < bar;
        vga_r  <= x"00";
        vga_g  <= x"00";
        vga_b  <= x"00";
        if show1 = '1' then
          if on_bar and bin1 = peak_b then
            vga_r <= x"FF";
            vga_g <= x"A0";
          elsif on_bar then
            vga_r <= x"20";
            vga_g <= x"C0";
            vga_b <= x"90";
          elsif GRID(level) = '1' then
            vga_r <= x"38";
            vga_g <= x"40";
            vga_b <= x"50";
          end if;
        end if;
      end if;
    end if;
  end process;
  vga_clk <= tick;  -- rises half a pixel after the colours change
end architecture;
