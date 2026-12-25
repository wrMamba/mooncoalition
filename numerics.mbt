///|
/// 2^52 - 1 leaves room for the half-unit in nearest-integer rounding.
const TICK_LIMIT : Double = 4503599627370495.0

///|
/// The running high part and its lost low bits (Neumaier summation).
priv struct Sum {
  hi : Double
  lo : Double
}

///|
fn Sum::zero() -> Sum {
  { hi: 0.0, lo: 0.0, }
}

///|
fn Sum::add(self : Sum, x : Double) -> Sum {
  let hi = self.hi + x
  let error = if self.hi.abs() >= x.abs() {
    self.hi - hi + x
  } else {
    x - hi + self.hi
  }
  { hi, lo: self.lo + error, }
}

///|
/// Align the two operands locally. A non-decimal quote elsewhere in the
/// game must not change a cent-valued difference or break a contract tie.
fn Sum::credit(self : Sum, x : Double) -> Sum {
  if self.lo == 0.0 {
    let mut scale = 1.0
    let largest = self.hi.abs().max(x.abs())
    while scale <= 1.0e12 && largest * scale <= TICK_LIMIT / 2.0 {
      let a = ticks(self.hi, scale)
      let b = ticks(x, scale)
      if a / scale == self.hi && b / scale == x {
        return { hi: (a + b) / scale, lo: 0.0, }
      }
      scale *= 10.0
    }
  }
  self.add(x)
}

///|
fn amount_add(a : Double, b : Double) -> Double {
  let left : Sum = { hi: a, lo: 0.0, }
  left.credit(b).value()
}

///|
fn Sum::merge(self : Sum, other : Sum) -> Sum {
  if other.lo == 0.0 {
    self.credit(other.hi)
  } else {
    self.add(other.hi).add(other.lo)
  }
}

///|
fn Sum::value(self : Sum) -> Double {
  self.hi + self.lo
}

///|
/// Zero denotes the unscaled fallback. Only lift a complete input if all
/// values round-trip exactly, and reserve headroom for intermediate sums.
fn decimal_grid(
  xs : Array[Double],
  extra~ : Array[Double] = [],
  limit~ : Double = TICK_LIMIT,
) -> Double {
  let mut scale = 1.0
  while scale <= 1.0e12 {
    let mut exact = true
    for amounts in [xs, extra] {
      for x in amounts {
        if !(x.abs() * scale <= limit) {
          return 0.0
        }
        if ticks(x, scale) / scale != x {
          exact = false
          break
        }
      }
      if !exact {
        break
      }
    }
    if exact {
      return scale
    }
    scale *= 10.0
  }
  0.0
}

///|
fn ticks(x : Double, scale : Double) -> Double {
  if scale == 0.0 {
    x
  } else {
    (x * scale + 0.5).floor()
  }
}

///|
/// A small difference can lose digits of its larger operands. Bound this
/// locally, never by an absolute floor or the full audit allowance.
fn endpoint_error(scale : Double) -> Double {
  (8.0e-16 * scale).min(1.0e-7)
}

///|
/// Split bounded factors before multiplying. Keep the low part when
/// subtracting nearly equal products (billing, projections, dual bounds).
fn wide_product(n : Double, rate : Double) -> Sum {
  let a = n * 134217729.0
  let b = rate * 134217729.0
  let nh = a - (a - n)
  let rh = b - (b - rate)
  let nl = n - nh
  let rl = rate - rh
  let hi = n * rate
  let lo = nh * rh - hi + nh * rl + nl * rh + nl * rl
  { hi, lo, }
}

///|
fn Sum::add_multiple(self : Sum, x : Sum, factor : Double) -> Sum {
  let product = wide_product(x.hi, factor)
  self.add(product.hi).add(product.lo).add(x.lo * factor)
}
