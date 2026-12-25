# How the error limit is worked out

Outputs are in steps of the 18-bit result, where the result is `X[k] * 2 / N`. Let `P` be twice the largest input size, since the window stage keeps one extra bit.

| Source | Most it can add to one output |
|---|---|
| Rounding a complex number to whole steps | `r = 0.707`, half a step in each of the two parts |
| Rounded window coefficient | `P / 2^17` |
| Rounded twiddle factor | `q = 1.414 / 2^17` of the value it multiplies |

**Window:** `e = r + P / 2^17`.

**Each FFT stage:** the add or subtract followed by a divide by 2 cannot make an old error bigger, and its rounding adds `r`. Then every stage but the last multiplies by a twiddle factor. That scales the error by at most `1 + q`, adds `P q` for the rounded factor, and adds `r` for rounding the product.

For 256 points and a full-scale real input this comes to 16.8 steps. The largest possible output is 65,536 steps for a real input, so the limit is 72 dB below full scale. Real errors are much smaller, because the roundings do not all go the same way at once.

**Why it cannot overflow:** no complex value inside is ever larger than the largest input. The window only makes values smaller, and `(a + b) / 2` and `(a - b) / 2` are never larger than the bigger of `a` and `b`. The largest complex input is 32,768 times 1.414, which is 92,682 steps after the extra bit. 18 bits hold up to 131,071.
