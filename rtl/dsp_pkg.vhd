-- Shared constants, rounding and table functions.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

package dsp_pkg is
  constant COEF_W : positive := 18;             -- twiddle and window width, fits a Cyclone V 18x18 multiplier
  constant COEF_F : positive := 16;             -- fraction bits, so 65536 is exactly 1.0

  subtype coef_t is signed(COEF_W - 1 downto 0);
  type coef_array is array (natural range <>) of coef_t;

  constant COEF_ONE : coef_t := to_signed(2 ** COEF_F, COEF_W);

  type window_t is (RECTANGULAR, HANN, BLACKMAN);

  function clog2(n : positive) return natural;
  function halve(x : signed) return signed;                          -- x / 2, ties to even, one bit shorter
  function bit_reverse(x : unsigned) return unsigned;
  function cos_table(n, depth, step : positive) return coef_array;   -- real part of exp(-j 2 pi k step / n)
  function sin_table(n, depth, step : positive) return coef_array;   -- imaginary part
  function window_table(kind : window_t; n : positive) return coef_array;
end package;

package body dsp_pkg is
  function clog2(n : positive) return natural is
    variable r : natural := 0;
  begin
    while 2 ** r < n loop
      r := r + 1;
    end loop;
    return r;
  end function;

  function halve(x : signed) return signed is
    alias a : signed(x'length - 1 downto 0) is x;
    variable r : signed(x'length - 1 downto 0);
  begin
    -- Always rounding halves up would add a small DC offset at every stage.
    r := shift_right(a, 1);
    if a(0) = '1' and a(1) = '1' then
      r := r + 1;
    end if;
    return r(x'length - 2 downto 0);
  end function;

  function bit_reverse(x : unsigned) return unsigned is
    alias a : unsigned(x'length - 1 downto 0) is x;
    variable r : unsigned(x'length - 1 downto 0);
  begin
    for i in r'range loop
      r(i) := a(x'length - 1 - i);
    end loop;
    return r;
  end function;

  function to_coef(x : real) return coef_t is
  begin
    return to_signed(integer(round(x * real(2 ** COEF_F))), COEF_W);
  end function;

  function cos_table(n, depth, step : positive) return coef_array is
    variable t : coef_array(0 to depth - 1);
  begin
    for k in t'range loop
      t(k) := to_coef(cos(MATH_2_PI * real(k * step) / real(n)));
    end loop;
    return t;
  end function;

  function sin_table(n, depth, step : positive) return coef_array is
    variable t : coef_array(0 to depth - 1);
  begin
    for k in t'range loop
      t(k) := to_coef(-sin(MATH_2_PI * real(k * step) / real(n)));
    end loop;
    return t;
  end function;

  function window_table(kind : window_t; n : positive) return coef_array is
    variable t : coef_array(0 to n - 1);
    variable a : real;
  begin
    for k in t'range loop
      a := MATH_2_PI * real(k) / real(n);
      case kind is
        when RECTANGULAR => t(k) := COEF_ONE;
        when HANN        => t(k) := to_coef(0.5 - 0.5 * cos(a));
        when BLACKMAN    => t(k) := to_coef(0.42 - 0.5 * cos(a) + 0.08 * cos(2.0 * a));
      end case;
    end loop;
    return t;
  end function;
end package body;
