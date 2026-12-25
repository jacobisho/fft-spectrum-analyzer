-- One digit for the board's active-low 7-segment displays. Digits above 9 are blank.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity hex7seg is
  port (
    digit : in  unsigned(3 downto 0);
    seg   : out std_logic_vector(6 downto 0)
  );
end entity;

architecture rtl of hex7seg is
begin
  with to_integer(digit) select seg <=
    "1000000" when 0,
    "1111001" when 1,
    "0100100" when 2,
    "0110000" when 3,
    "0011001" when 4,
    "0010010" when 5,
    "0000010" when 6,
    "1111000" when 7,
    "0000000" when 8,
    "0010000" when 9,
    "1111111" when others;
end architecture;
