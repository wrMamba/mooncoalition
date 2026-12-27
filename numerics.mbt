///|
/// 2^52 - 1 leaves room for the half-unit in nearest-integer rounding.
const TICK_LIMIT : Double = 4503599627370495.0

///|
/// Compensated linear forms can use every exactly representable integer.
/// Transform butterflies and unguarded additions retain TICK_LIMIT.
const LINEAR_LIMIT : Double = 9007199254740991.0

///|
/// A 16-digit decimal can coincide with a distinct binary offset. Use
/// one precision policy for audit, geometry, proofs and billing.
const DECIMAL_LIMIT : Double = 1.0e13

///|
/// Adjacent representable value for a finite, bounded amount.
fn next_above(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  if x == 0.0 {
    1UL.reinterpret_as_double()
  } else if x < 0.0 {
    (bits - 1UL).reinterpret_as_double()
  } else {
    (bits + 1UL).reinterpret_as_double()
  }
}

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
priv enum PriceGrid {
  Local
  Binary
  Decimal(Double)
}

///|
/// Use all consecutive integer ticks when subtracting or combining two
/// prices. A fixed charge may exceed 2^52 ticks even when the change is
/// an exact cent. Carry any overflow of the sum in the low component.
fn amount_add(a : Double, b : Double, grid~ : PriceGrid = Local) -> Double {
  if a == 0.0 || b == 0.0 || a == -b {
    return a + b
  }
  let scale = match grid {
    Decimal(d) => d
    Binary | Local => decimal_grid([a, b])
  }
  if scale > 0.0 {
    let total = Sum::zero().add(ticks(a, scale)).add(ticks(b, scale))
    let price = if total.lo == 0.0 {
      total.hi / scale
    } else {
      total.quotient(scale)
    }
    // Even on a binary schedule a pair of posted prices can identify
    // an ordinary decimal change. Require spare digits at the scale
    // of the original prices, not just the smaller net amount.
    if grid is Binary &&
      money_grid(price, reference=a.abs().max(b.abs())) == 0.0 {
      return a + b
    }
    return price
  }
  a + b
}

///|
fn Sum::merge(self : Sum, other : Sum) -> Sum {
  self.add(other.hi).add(other.lo)
}

///|
fn Sum::value(self : Sum) -> Double {
  self.hi + self.lo
}

///|
/// A short dyadic price has its own exact lattice. In the high end
/// of the price range a different, shorter decimal can round to the
/// same Double. Do not introduce a fractional charge by adopting it.
fn exact_dyadic(x : Double) -> Bool {
  let scaled = x * 1048576.0
  scaled == scaled.floor()
}

///|
/// Add or deduct a price schedule on one lattice. A short binary price
/// can also denote a decimal tick. Keep a wholly dyadic table binary;
/// otherwise use the complete decimal schedule if each tick is unique.
/// Without a complete decimal grid, keep a common binary lattice if
/// available. Only mixed schedules require individual row decisions.
fn posted_grid(xs : Array[Double], extra : Array[Double]) -> PriceGrid {
  if xs.all(exact_dyadic) && extra.all(exact_dyadic) {
    return Binary
  }
  let scale = decimal_grid(xs, extra~, posted=true)
  fn unique(x : Double) -> Bool {
    (next_above(x.abs()) - x.abs()) * scale < 1.0
  }
  if scale > 0.0 && xs.all(unique) && extra.all(unique) {
    Decimal(scale)
  } else if xs.all(binary_grid) && extra.all(binary_grid) {
    Binary
  } else {
    Local
  }
}

///|
/// Zero denotes the unscaled fallback. Only lift a complete input if all
/// values round-trip exactly, and reserve headroom for intermediate sums.
fn decimal_grid(
  xs : Array[Double],
  extra~ : Array[Double] = [],
  limit~ : Double = LINEAR_LIMIT,
  posted~ : Bool = false,
) -> Double {
  let mut scale = 1.0
  while scale <= 1.0e12 {
    let mut exact = true
    for amounts in [xs, extra] {
      for x in amounts {
        if !(x.abs() * scale <= limit) {
          return 0.0
        }
        if ticks(x, scale) / scale != x ||
          (!posted && exact_dyadic(x) && wide_product(x, scale).lo != 0.0) {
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
    let product = x * scale
    // Above 2^52 every representable product is already integral. Adding
    // 0.5 there would advance odd ticks to the next even integer. A
    // rounded division followed by multiplication can miss by one tick.
    if product.abs() >= 4503599627370496.0 {
      // Above 2^52 two adjacent ticks may decode to the same Double.
      // A finer common scale must preserve a known coarser tick, even
      // if multiplying the rounded quotient picks its neighbour.
      if product.abs() <= LINEAR_LIMIT && scale >= 10.0 {
        let coarse = scale / 10.0
        let shorter = (x * coarse + 0.5).floor()
        if (shorter * 10.0).abs() <= LINEAR_LIMIT &&
          shorter / coarse == x &&
          shorter * 10.0 / scale == x {
          return shorter * 10.0
        }
      }
      let recovered = product / scale
      if recovered != x && product.abs() <= LINEAR_LIMIT {
        let adjacent = product + (if recovered < x { 1.0 } else { -1.0 })
        if adjacent.abs() <= LINEAR_LIMIT && adjacent / scale == x {
          return adjacent
        }
      }
      return product
    }
    let nearest = (product + 0.5).floor()
    // Near the 52-bit limit a rounded quotient times its denominator
    // can land on the next half tick. Recover the only tick whose
    // quotient actually reproduces x, for either sign.
    if product.abs() >= 2251799813685248.0 &&
      nearest - product == 0.5 &&
      (nearest - 1.0) / scale == x {
      nearest - 1.0
    } else {
      nearest
    }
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

///|
/// Select a common unit for the linear forms, not a common rounding
/// rule. A repeating target or relaxation must not force exact decimal
/// quotes off their grid. Lift non-grid terms with their low parts intact.
fn solver_scale(xs : Array[Double], extra : Array[Double]) -> Double {
  let mut scale = 1.0
  for amounts in [xs, extra] {
    for x in amounts {
      scale = scale.max(decimal_grid([x]))
    }
  }
  scale
}

///|
fn amount_scale(xs : Array[Double], extra : Array[Double]) -> (Double, Bool) {
  let grid = decimal_grid(xs, extra~)
  if grid > 0.0 {
    (grid, true)
  } else {
    (solver_scale(xs, extra), false)
  }
}

///|
/// Preserve the same decimal interpretation across invoice subtraction,
/// savings, guarantees and partition comparisons. A newly posted net
/// price may also happen to lie on a binary lattice.
fn posted_terms(xs : Array[Double]) -> (Array[Sum], Double, Bool) {
  if posted_grid(xs, []) is Decimal(grid) {
    return (xs.map(x => Sum::zero().add(ticks(x, grid))), grid, false)
  }
  let scale = contract_scale(xs, [])
  (xs.map(x => contract_term(x, scale)), scale, mixed_money(xs, []))
}

///|
/// Independent contracts can carry a final tick in the low part when
/// the nearest decimal lies outside the consecutive integers.
/// Reserve the full scale only when a quote actually needs that path.
fn contract_scale(xs : Array[Double], extra : Array[Double]) -> Double {
  let mut scale = 1.0
  for amounts in [xs, extra] {
    for x in amounts {
      let d = decimal_grid([x])
      if d == 0.0 && x.abs() * 1.0e12 > LINEAR_LIMIT {
        return 1.0e12
      }
      scale = scale.max(d)
    }
  }
  scale
}

///|
/// Each independent contract can be aligned on its own grid. An
/// unrelated nondecimal price must not change a subtotal of otherwise
/// exact decimal quotes. The common scale is a multiple of each grid.
fn contract_term(x : Double, scale : Double) -> Sum {
  let d = decimal_grid([x])
  if d > 0.0 {
    return wide_product(ticks(x, d), scale / d)
  }
  if x.abs() * scale > LINEAR_LIMIT && !exact_dyadic(x) {
    let mut unit = scale
    while x.abs() * (unit / 10.0) > LINEAR_LIMIT {
      unit /= 10.0
    }
    while unit <= scale {
      let product = wide_product(x, unit)
      let integer : Sum = { hi: product.hi, lo: (product.lo + 0.5).floor(), }
      if integer.quotient(unit) == x {
        return Sum::zero().add_multiple(integer, scale / unit)
      }
      unit *= 10.0
    }
  }
  wide_product(x, scale)
}

///|
fn Sum::integral_ticks(self : Sum) -> Bool {
  self.hi == self.hi.floor() && self.lo == self.lo.floor()
}

///|
/// In a partially lifted subtotal, a fractional *tick* means that some
/// prices remain binary. Do not let lifting just their counterparts
/// reverse the sign of a net cost. A complete grid has integer ticks.
fn Sum::mixed_difference(self : Sum, raw : Sum) -> Bool {
  let x = self.value()
  let y = raw.value()
  ((x > 0.0 && y < 0.0) || (x < 0.0 && y > 0.0)) && !self.integral_ticks()
}

///|
/// A long contract may need all 17 significant digits while its exact
/// binary subtotal prints in only 16. Converting just the subtotal can
/// turn a zero into a discount. In a mixed calculation retain an exact
/// short net amount from the original operands, never a nearby value.
fn Sum::contract_net(
  self : Sum,
  raw : Sum,
  scale : Double,
  divisor~ : Double = 1.0,
) -> Double {
  let net = raw.value()
  if self.mixed_difference(raw) ||
    (self.value() != 0.0 && raw.add(-net).value() == 0.0 && on_amount_grid(net)) {
    net / divisor
  } else {
    self.quotient(scale * divisor)
  }
}

///|
/// If each amount can already be expressed on a short grid, keep
/// small decimal fees even when the largest amount cannot share it.
fn mixed_money(xs : Array[Double], extra : Array[Double]) -> Bool {
  !xs.all(on_amount_grid) || !extra.all(on_amount_grid)
}

///|
/// Exact multiples of 2^-39 lie on a binary grid coarser than the
/// finest supported decimal (10^-12). Use one interpretation when a
/// whole allocation uses that lattice but has no reliable short grid.
fn binary_grid(x : Double) -> Bool {
  let scaled = x * 549755813888.0
  scaled == scaled.floor()
}

///|
fn binary_allocation(xs : Array[Double]) -> Bool {
  xs.all(binary_grid) && !xs.all(on_amount_grid)
}

///|
/// A shift by whole units preserves the low binary bits. On mixed
/// inputs a fine fractional offset may round-trip on one side but
/// lose a tick on the other. Keep the offset binary if it lies on a
/// binary grid coarser than a trillionth and the decimal conversion
/// lacks eight spare fractional bits. Measure resolution by the ulp,
/// not by the printed digit count (99999.5 and 100000.5 have the same
/// resolution). Otherwise keep the available decimal places.
fn money_grid(x : Double, reference~ : Double = 0.0) -> Double {
  let d = decimal_grid([x])
  let magnitude = x.abs().max(reference)
  let ulp = next_above(magnitude) - magnitude
  if (d <= 1.0e9 && ulp * d <= 1.0 / 256.0) || !binary_grid(magnitude) {
    d
  } else {
    0.0
  }
}

///|
/// Lift a sum of independent decimal amounts without requiring its
/// largest term times its finest scale to fit in a single Double. Use
/// only individually resolvable ticks. Without a shared grid the low
/// bits must distinguish a tick from its half-tick boundary, including
/// where an integer offset changes the binary exponent.
fn separate_grid(x : Double) -> Bool {
  let d = decimal_grid([x])
  return d > 0.0 && (next_above(x.abs()) - x.abs()) * d <= 0.5
}

///|
/// A posted multiple of the tariff can be a deposit or a renewal. Retain
/// their source amounts, not intermediate rounded subtotals. Merges share
/// their inputs and a repeated order needs only its multiplicity.
priv enum CashLines {
  Empty
  Charge(Double, Double)
  Both(CashLines, CashLines)
  Batch(CashLines, Double)
}

///|
fn CashLines::times(self : CashLines, n : Double) -> CashLines {
  match self {
    Empty => Empty
    Charge(x, k) => Charge(x, k * n)
    Batch(lines, k) => Batch(lines, k * n)
    Both(_, _) => Batch(self, n)
  }
}

///|
fn CashLines::merge(self : CashLines, other : CashLines) -> CashLines {
  match (self, other) {
    (Empty, _) => other
    (_, Empty) => self
    (Charge(x, n), Charge(y, m)) if x == y =>
      if n == -m {
        Empty
      } else {
        Charge(x, n + m)
      }
    _ =>
      if physical_equal(self, other) {
        self.times(2.0)
      } else {
        Both(self, other)
      }
  }
}

///|
/// Accumulate invoice lines in one common unit. Re-encoding an already
/// rounded subtotal as a new line can depend on invoice order. Only divide
/// after the last merge, including when prices have different precisions.
priv struct Fees {
  binary : Sum
  decimal : Sum
  mixed : Bool
  unscaled : Bool
  irregular : Sum
  // Independently posted charges smaller than a tick. They participate
  // in every total, but cannot serve as evidence of a tariff translation.
  separated : (Sum, Sum)?
  posted : CashLines
  // Off-grid lines with a recoverable short denominator. Keep their
  // original values, not an approximation to their rational sum.
  recurring : Sum
  // A finer scale for allocation only. It can represent a subdivision
  // of a price tick without rounding before proportional rows cancel.
  allocation : Sum
}

///|
fn Fees::zero() -> Fees {
  {
    binary: Sum::zero(),
    decimal: Sum::zero(),
    mixed: false,
    unscaled: false,
    irregular: Sum::zero(),
    separated: None,
    posted: Empty,
    recurring: Sum::zero(),
    allocation: Sum::zero(),
  }
}

///|
fn line_parts(x : Double) -> (Sum, Sum)? {
  if x != 0.0 && x.abs() < 1.0e-12 {
    Some((Sum::zero(), Sum::zero().add(x)))
  } else {
    None
  }
}

///|
fn Fees::parts(self : Fees) -> (Sum, Sum) {
  match self.separated {
    Some(pair) => pair
    None => (self.binary, Sum::zero())
  }
}

///|
fn Fees::scaled_parts(self : Fees, n : Double) -> (Sum, Sum)? {
  match self.separated {
    Some((base, extra)) =>
      Some(
        (Sum::zero().add_multiple(base, n), Sum::zero().add_multiple(extra, n)),
      )
    None => None
  }
}

///|
fn recurring_fee(x : Double, unscaled : Bool) -> Sum {
  if unscaled && fraction_denominator(x.abs()) > 1.0 {
    Sum::zero().add(x)
  } else {
    Sum::zero()
  }
}

///|
fn Fees::line(x : Double) -> Fees {
  // Keep integer ticks beyond 2^53 in the compensation term. Converting
  // only the shorter lines changes totals and can create partition gains.
  let price = contract_term(x, 1.0e12)
  let grid = decimal_grid([x])
  let recurring = recurring_fee(x, !price.integral_ticks())
  {
    binary: Sum::zero().add(x),
    decimal: price,
    allocation: Sum::zero().add_multiple(price, 1000000.0),
    unscaled: !price.integral_ticks(),
    recurring,
    separated: line_parts(x),
    // A recurring unit can be mixed with unrelated recurring deposits.
    // Retain its actual price just as for a whole cash term.
    posted: if (price.integral_ticks() || recurring.value() != 0.0) && x != 0.0 {
      Charge(x.abs(), if x < 0.0 { -1.0 } else { 1.0 })
    } else {
      Empty
    },
    irregular: if price.integral_ticks() {
      Sum::zero()
    } else {
      Sum::zero().add(x)
    },
    // A line has a unique recoverable tick if it round-trips and its
    // neighbours on the grid are farther away than one binary ulp.
    // A subtotal crossing the short-grid limit is not a binary price.
    mixed: grid == 0.0 || (next_above(x.abs()) - x.abs()) * grid >= 1.0,
  }
}

///|
fn Fees::binary_line(x : Double) -> Fees {
  let raw = Sum::zero().add(x)
  let price = wide_product(x, 1.0e12)
  let unscaled = !price.integral_ticks()
  let recurring = recurring_fee(x, unscaled)
  {
    binary: raw,
    decimal: price,
    allocation: Sum::zero().add_multiple(price, 1000000.0),
    mixed: true,
    unscaled,
    recurring,
    separated: line_parts(x),
    posted: if (!unscaled || recurring.value() != 0.0) && x != 0.0 {
      Charge(x.abs(), if x < 0.0 { -1.0 } else { 1.0 })
    } else {
      Empty
    },
    irregular: if unscaled {
      raw
    } else {
      Sum::zero()
    },
  }
}

///|
fn Fees::merge(self : Fees, other : Fees) -> Fees {
  {
    binary: self.binary.merge(other.binary),
    decimal: self.decimal.merge(other.decimal),
    mixed: self.mixed || other.mixed,
    unscaled: self.unscaled || other.unscaled,
    irregular: self.irregular.merge(other.irregular),
    posted: self.posted.merge(other.posted),
    // Subtracting tiny lines from an already merged pair can lose the
    // low bits of the principal. Keep both sums from the first such line.
    separated: if self.separated is None && other.separated is None {
      None
    } else {
      let (a, x) = self.parts()
      let (b, y) = other.parts()
      Some((a.merge(b), x.merge(y)))
    },
    recurring: self.recurring.merge(other.recurring),
    allocation: self.allocation.merge(other.allocation),
  }
}

///|
fn Fees::negate(self : Fees) -> Fees {
  {
    ..self,
    binary: { hi: -self.binary.hi, lo: -self.binary.lo, },
    decimal: { hi: -self.decimal.hi, lo: -self.decimal.lo, },
    irregular: { hi: -self.irregular.hi, lo: -self.irregular.lo, },
    separated: self.scaled_parts(-1.0),
    posted: self.posted.times(-1.0),
    recurring: { hi: -self.recurring.hi, lo: -self.recurring.lo, },
    allocation: { hi: -self.allocation.hi, lo: -self.allocation.lo, },
  }
}

///|
fn Fees::is_zero(self : Fees) -> Bool {
  self.binary.value() == 0.0 && self.decimal.value() == 0.0
}

///|
fn Fees::amount(self : Fees) -> Double {
  // A long binary offset can round-trip through a different decimal at
  // each magnitude. Preserve an exactly representable original subtotal.
  // When nondecimal lines sum to integral ticks, however, their original
  // split must not change the price of another decimal line.
  let total = self.binary.value()
  if (self.unscaled && !self.decimal.integral_ticks()) ||
    (self.mixed && !self.unscaled && self.binary.add(-total).value() == 0.0) {
    total
  } else {
    self.decimal.quotient(1.0e12)
  }
}

///|
fn Fees::difference(self : Fees, fixed : Fees) -> Fees {
  self.merge(fixed.negate())
}

///|
/// After fixed charges cancel, off-grid lines can sum to whole ticks.
/// Check the net alone, retaining the low bits of both sum and product:
/// rounding either one can hide a real fractional tick.
fn Fees::incremental_amount(self : Fees) -> Double {
  let net = self.irregular.value()
  if net == 0.0 ||
    (self.irregular.fits_double() && wide_product(net, 1.0e12).integral_ticks()) {
    self.decimal.quotient(1.0e12)
  } else {
    self.binary.value()
  }
}

///|
fn lifted(
  x : Double,
  scale : Double,
  complete~ : Bool = false,
  money~ : Bool = false,
) -> Sum {
  // When every value round-trips on one common grid, use it throughout.
  // In a mixed system only promote unambiguous short decimals.
  if complete {
    return Sum::zero().add(ticks(x, scale))
  }
  let d = if money {
    money_grid(x)
  } else {
    decimal_grid([x], limit=DECIMAL_LIMIT)
  }
  if d > 0.0 && d <= scale {
    wide_product(ticks(x, d), scale / d)
  } else {
    wide_product(x, scale)
  }
}

///|
/// Reserve two digits of headroom. A recurring quotient such as 10000/3
/// can round-trip through a 16-digit decimal without being an exact tick.
fn on_amount_grid(x : Double) -> Bool {
  decimal_grid([x], limit=DECIMAL_LIMIT) != 0.0
}

///|
/// Undo the common integer scale without first throwing away low ticks.
/// The same point can be reached through bases with different determinants.
fn Sum::quotient(self : Sum, den : Double) -> Double {
  let q = self.value() / den
  let product = wide_product(q, den)
  let residual = self.add(-product.hi).add(-product.lo)
  q + residual.value() / den
}

///|
/// Recover a short recurring number only when the rational converts back
/// to exactly the supplied Double. Continued-fraction denominators grow
/// strictly after the first step. Larger denominators and computed values
/// without such a representation retain their binary value.
fn fraction_denominator(value : Double) -> Double {
  if !(value.abs() <= TICK_LIMIT) {
    return 1.0
  }
  let mut x = value
  let mut previous = 0.0
  let mut den = 1.0
  while x != x.floor() {
    x = 1.0 / (x - x.floor())
    let next = x.floor() * den + previous
    if next > 1000000.0 {
      break
    }
    if ticks(value, next) / next == value {
      return next
    }
    previous = den
    den = next
  }
  1.0
}

///|
/// Smallest common denominator of round-tripping short fractions. Always
/// choose the smallest uncovered magnitude: the precision of a large
/// subtotal must not determine the unit by its position in the table.
/// Each successful step at least doubles the denominator, up to 10^6.
fn rational_grid(xs : Array[Double]) -> Double {
  let mut common = 1
  while common <= 1000000 {
    let unit = common.to_double()
    let mut witness = 0.0
    for x in xs {
      if !(x.abs() * unit <= TICK_LIMIT) {
        return 0.0
      }
      if ticks(x, unit) / unit != x && (witness == 0.0 || x.abs() < witness) {
        witness = x.abs()
      }
    }
    if witness == 0.0 {
      return unit
    }
    let d = fraction_denominator(witness).to_int()
    let mut a = common
    let mut b = d
    while b != 0 {
      let rest = a % b
      a = b
      b = rest
    }
    if a == d || common / a > 1000000 / d {
      return decimal_grid(xs)
    }
    common = common / a * d
  }
  0.0
}

///|
/// An exact binary cancellation can leave an ordinary decimal charge.
/// Keep the two subtotals separate until the entire long-price side is
/// known. Never round a merely close net, or convert only one long term.
priv struct OffsetSum {
  long : Sum
  short : Sum
  raw_short : Sum
}

///|
fn OffsetSum::zero() -> OffsetSum {
  { long: Sum::zero(), short: Sum::zero(), raw_short: Sum::zero(), }
}

///|
fn OffsetSum::charge(
  self : OffsetSum,
  x : Double,
  scale : Double,
  factor~ : Double = 1.0,
) -> OffsetSum {
  if on_amount_grid(x) {
    {
      ..self,
      short: self.short.add_multiple(contract_term(x, scale), factor),
      raw_short: self.raw_short.merge(wide_product(x, factor)),
    }
  } else {
    { ..self, long: self.long.merge(wide_product(x, factor)), }
  }
}

///|
fn OffsetSum::resolve(
  self : OffsetSum,
  scale : Double,
  fallback : Double,
  divisor~ : Double = 1.0,
) -> Double {
  let net = self.long.value()
  // An exact cancellation of long prices can be compared with a single
  // decimal charge. A subtotal that still has a binary remainder is not
  // such a charge: lifting only that side can erase a strict overrun.
  // A large charge already on the same binary lattice must also stay
  // there. Moving it alone to decimal ticks can change a strict gap.
  let raw = self.raw_short.value()
  // A mixed cancellation relies on the short charge all the way down
  // to the finest contract tick. Require the same spare digits as a
  // short monetary input, without a second rounding to whole ticks.
  let full = raw * 1.0e12
  let single = full.abs() <= DECIMAL_LIMIT &&
    full == full.floor() &&
    self.raw_short.add(-raw).value() == 0.0
  if (net == 0.0 || single) &&
    exact_dyadic(net) &&
    self.long.add(-net).value() == 0.0 {
    self.short.merge(wide_product(net, scale)).quotient(scale * divisor)
  } else {
    fallback
  }
}
