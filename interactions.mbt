///|
/// Most non-grid prices are a few ulps from a *different* short fraction
/// p/q. If the whole rounding interval is closer to p/q than 1/(q*limit),
/// it cannot contain any other fraction with an allowed denominator.
/// This avoids a million trial divisions for each noisy small table.
fn excludes_grid(value : Double, limit : Double) -> Bool {
  if !(value <= TICK_LIMIT) {
    return true
  }
  let mut x = value
  let mut previous = 0.0
  let mut q = 1.0
  while q <= limit {
    let p = ticks(value, q)
    if p / q == value {
      return false
    }
    let product = value * q
    if ((product - p).abs() + 2.0 * product / TICK_LIMIT) * limit < 1.0 {
      return true
    }
    if x == x.floor() {
      break
    }
    x = 1.0 / (x - x.floor())
    let next = x.floor() * q + previous
    previous = q
    q = next
  }
  false
}

///|
/// A decimal power is not always the coarsest exact grid. For example,
/// millionths divisible by 64 fit in 1/15625 units even if the full
/// transform would overflow its exact integer budget in millionths.
/// Try divisors of 10^12 first and require exact round trips throughout.
fn interaction_grid(input : Array[Double]) -> Double {
  let natural = decimal_grid(input, limit=TICK_LIMIT)
  let mut peak = 0.0
  for x in input {
    peak = peak.max(x.abs())
  }
  if natural > 0.0 && peak * natural * input.length().to_double() <= TICK_LIMIT {
    return natural
  }
  let mut best = natural
  let mut witness = 0
  let mut power = 1.0
  for _ in 0..<=12 {
    let mut d = power
    for _ in 0..<=12 {
      if (best > 0.0 && d >= best) || peak * d > TICK_LIMIT {
        break
      }
      let x = input[witness]
      if ticks(x, d) / d == x {
        let mut ok = true
        for i, y in input {
          if ticks(y, d) / d != y {
            witness = i
            ok = false
            break
          }
        }
        if ok {
          best = d
          break
        }
      }
      d *= 5.0
    }
    power *= 2.0
  }
  // A repeated quote and whole-unit adjustments may share a much
  // smaller rational denominator. Never infer it from magnitude alone:
  // all prices (or all dividends on the inverse path) must round-trip.
  if best == 0.0 || peak * best * input.length().to_double() > TICK_LIMIT {
    let d = rational_grid(input)
    if d > 1.0 && (best == 0.0 || d < best) && peak * d <= TICK_LIMIT {
      best = d
    }
    if best == 0.0 || peak * best * input.length().to_double() > TICK_LIMIT {
      // The first fraction recovered for each quote need not give
      // the smallest simultaneous denominator. Two nearby candidates
      // can round to the same large price. Search only the remaining
      // bounded interval and reject it as soon as one quote rules it out.
      let limit = (TICK_LIMIT / peak).min(1000000.0).floor()
      let mut trial = 1.0
      while trial <= limit && (best == 0.0 || trial < best) {
        let mut failed = false
        for x in input {
          if ticks(x, trial) / trial == x {
            continue
          }
          failed = true
          let fraction = fraction_denominator(x.abs())
          // Fractions p/q and r/s are at least 1/(q*s) apart.
          // If that exceeds one ulp, all solutions are multiples of q.
          if fraction > 1.0 && fraction * limit * x.abs() < TICK_LIMIT {
            trial = ((trial / fraction).floor() + 1.0) * fraction
          } else if fraction == 1.0 && excludes_grid(x.abs(), limit) {
            return best
          } else {
            trial += 1.0
            while trial <= limit &&
                  (best == 0.0 || trial < best) &&
                  ticks(x, trial) / trial != x {
              trial += 1.0
            }
          }
          break
        }
        if !failed {
          return trial
        }
      }
    }
  }
  best
}

///|
/// Transform exact ticks when all stages are representable. A
/// high-order dividend can be much larger than any of the input prices.
fn transform(
  input : Array[Double],
  size : Int32,
  sign : Double,
  scale : Double,
) -> Array[Double] {
  if scale == 0.0 {
    // A repeated charge can be a much coarser exact unit than its last
    // decimal place. Use it only if every input round-trips and even
    // the largest possible intermediate count is exactly representable.
    let mut unit = 1.0e30
    for x in input {
      if x != 0.0 {
        unit = unit.min(x.abs())
      }
    }
    let limit = TICK_LIMIT / input.length().to_double()
    let counts = input.map(x => (x / unit + 0.5).floor())
    let mut common = true
    for i, count in counts {
      if !(count.abs() <= limit && count * unit == input[i]) {
        common = false
        break
      }
    }
    if common {
      return transform(counts, size, sign, 1.0).map(x => x * unit)
    }
    if sign < 0.0 {
      return residual_dividends(input)
    }
    // Keep cancellation terms through every butterfly, including the
    // inverse. Rounding intermediate subtotals can push a cap out of range.
    let sums = input.map(x => Sum::zero().add(x))
    for i in 0..<size {
      let bit = 1 << i
      for mask in 1..<sums.length() {
        if (mask & bit) != 0 {
          let other = sums[mask ^ bit]
          sums[mask] = sums[mask].add(sign * other.hi).add(sign * other.lo)
        }
      }
    }
    return sums.map(x => x.value())
  }
  let data = input.map(x => ticks(x, scale))
  for i in 0..<size {
    let bit = 1 << i
    for mask in 1..<data.length() {
      if (mask & bit) != 0 {
        data[mask] += sign * data[mask ^ bit]
        if data[mask].abs() > TICK_LIMIT {
          return transform(input, size, sign, 0.0)
        }
      }
    }
  }
  if scale > 1.0 {
    for i in 0..<data.length() {
      data[i] /= scale
    }
  }
  data
}

///|
/// Split on the highest remaining bit. The lower half is reconstructed
/// from the dividends actually emitted, not their ideal unrounded values.
/// Subtract this reconstruction before encoding the upper half; otherwise
/// each lost bit accumulates in every superset. Depth <= 16, O(n 2^n).
fn residual_dividends(input : Array[Double]) -> Array[Double] {
  let sums = input.map(x => Sum::zero().add(x))
  let delta = Array::make(input.length(), 0.0)
  fn encode(start : Int32, width : Int32) -> Unit {
    if width == 1 {
      let x = sums[start].value()
      delta[start] = x
      sums[start] = Sum::zero().add(x)
      return
    }
    let half = width / 2
    encode(start, half)
    for i in start..<(start + half) {
      let low = sums[i]
      sums[i + half] = sums[i + half].add(-low.hi).add(-low.lo)
    }
    encode(start + half, half)
    for i in start..<(start + half) {
      let low = sums[i]
      sums[i + half] = sums[i + half].add(low.hi).add(low.lo)
    }
  }
  encode(0, input.length())
  delta
}

///|
/// Apply the subset transform to original line items before rounding
/// any subtotal. Never mutate the game's stored invoice.
fn transform_fees(data : Array[Fees], size : Int32, inverse : Bool) -> Unit {
  for i in 0..<size {
    let bit = 1 << i
    for m in 1..<data.length() {
      if (m & bit) != 0 {
        let other = data[m ^ bit]
        data[m] = if inverse {
          data[m].difference(other)
        } else {
          data[m].merge(other)
        }
      }
    }
  }
}

///|
fn Game::invoices(self : Game) -> Array[Fees] {
  match self.pooled {
    Some(p) => p.invoice
    None => self.credits
  }
}

///|
/// A remap can retain a separate net basis for subsequent purchases
/// without changing any absolute price. If each invoice is still just
/// the posted line in both representations, keep the common grid for
/// comparisons and interactions. Never discard an actual low part.
fn Game::unrounded_invoices(self : Game) -> Array[Fees] {
  if self.component_grid > 0.0 {
    return []
  }
  let invoices = self.invoices()
  for i, line in invoices {
    if !line.difference(Fees::line(self.values[i])).is_zero() {
      return invoices
    }
  }
  []
}

///|
/// Pure interactions indexed by coalition. Invert the subset-sum transform
/// by subtracting one dimension at a time.
pub fn Game::dividends(self : Game) -> Array[Double] {
  let unrounded = self.unrounded_invoices()
  let grid = if self.component_grid > 0.0 || !unrounded.is_empty() {
    self.component_grid
  } else {
    interaction_grid(self.values)
  }
  // Even if every invoice equals its posted price, a single interaction
  // may not fit in a Double. With no common grid, use the original lines
  // so a rounded pair discount cannot leak into an unrelated triple.
  let invoices = if grid == 0.0 { self.invoices() } else { [] }
  let delta = if invoices.is_empty() {
    transform(self.values, self.size, -1.0, grid)
  } else {
    let lines = invoices.copy()
    transform_fees(lines, self.size, true)
    lines.map(x => x.amount())
  }
  // A component can be larger than the corresponding quote. Rounding it
  // to Double may put the inverse just outside the legal range. Correct
  // only generated components, not caller input. Start at the smallest
  // affected cardinality: a change can only propagate to strict supersets.
  for _ in 1..<self.size {
    let rebuilt = transform(delta, self.size, 1.0, interaction_grid(delta))
    let mut width = self.size + 1
    for mask, value in rebuilt {
      if value.abs() > 1000000.0 {
        width = width.min(population(mask))
      }
    }
    if width > self.size {
      break
    }
    for mask, value in rebuilt {
      if value.abs() > 1000000.0 && population(mask) == width {
        let sign = if value > 0.0 { 1.0 } else { -1.0 }
        let inward = Sum::zero()
          .add(-sign * delta[mask])
          .add(sign * (value - self.values[mask]))
        delta[mask] = -sign *
          (if inward.lo > 0.0 { next_above(inward.hi) } else { inward.hi })
      }
    }
  }
  delta
}

///|
/// Retain a common recoverable lattice when accumulating contributions
/// from a table. In particular, a pair p, 2p must not be split between
/// binary and decimal prices when only 2p fits in twelve decimal places.
fn Fees::priced_for_split(self : Fees, x : Double, grid : Double?) -> Fees {
  guard grid is Some(d) else { return self }
  // A price on a separate table can use tenths or fifths of the
  // shortest invoice tick. The exact count can exceed the consecutive
  // integer range even at a moderate price. Retain both parts and
  // require the count to decode to the supplied amount.
  if d == 0.0 {
    if !self.decimal.integral_ticks() &&
      billing_ticks(x, start=1.0e13, scale=1.0e18) is Some(allocation) {
      return { ..self, allocation, }
    }
    return self
  }
  let allocation = {
    let rate = 1.0e12 / d
    // A repeating grid conversion would introduce an extra rounding
    // before two equal rows cancel. Keep the existing invoice basis
    // unless the scale factor is exact in the accumulation units.
    if wide_product(-rate, d).add(1.0e12).value() != 0.0 {
      return self
    }
    wide_product(ticks(x, d), rate * 1000000.0)
  }
  { ..self, allocation, }
}

///|
/// Rebuild values from component amounts, including negative synergies.
pub fn from_dividends(
  kind : Kind,
  size : Int32,
  delta : Array[Double],
) -> Game raise Problem {
  let width = capacity(size)
  check_length(delta.length(), width)
  let grid = interaction_grid(delta)
  let values = transform(delta, size, 1.0, grid)
  // A posted subtotal of independent components is not itself a new
  // interaction. Carry the original components through later offsets.
  let basis = if decimal_grid(delta) > 0.0 { None } else { Some(grid) }
  let credits = delta.map(x => Fees::line(x).priced_for_split(x, basis))
  transform_fees(credits, size, false)
  // If all proper groups simply pool private orders, post those orders
  // exactly as a resource invoice. A rational fit to the individual
  // lines need not reproduce the posted subtotal.
  let mut private_orders = true
  for m in 1..<(width - 1) {
    if (m & (m - 1)) != 0 && delta[m] != 0.0 {
      private_orders = false
      break
    }
  }
  if private_orders {
    for m in 1..<(width - 1) {
      if (m & (m - 1)) != 0 {
        values[m] = credits[m].amount()
      }
    }
  }
  let result = game(kind, size, values)
  // On a common lossless lattice the subset sums are already exact.
  // Reinterpreting the individual components as unrelated decimals
  // would break the very cancellations that produced these prices.
  let component_grid = if grid > 0.0 &&
    delta.all(x => x.abs() * grid * width.to_double() <= TICK_LIMIT) &&
    result.share_grid() == grid {
    grid
  } else {
    0.0
  }
  { ..result, credits, component_grid, }
}

///|
/// Some sets of decimal and binary prices have exact integer ticks
/// on a smaller, non-power-of-ten grid. Require all quotes to round-trip.
fn Game::share_grid(self : Game) -> Double {
  if self.component_grid > 0.0 {
    return self.component_grid
  }
  let d = decimal_grid(self.values)
  if d == 0.0 {
    return rational_grid(self.values)
  }
  // At the upper end of the integer range two consecutive ticks can
  // encode the same price. Unless a shorter decimal disambiguates it,
  // preserve the exact binary marginals instead of inventing a tick.
  for x in self.values {
    if x.abs() * d > TICK_LIMIT {
      let n = ticks(x, d)
      if (n - 1.0) / d == x || (n + 1.0) / d == x {
        let coarse = d / 10.0
        if ticks(x, coarse) / coarse != x {
          return 0.0
        }
      }
    }
  }
  d
}

///|
/// A weight is a ratio input, not a price after a large offset. Use
/// every uniquely recoverable decimal tick, even when one weight also
/// happens to lie on a binary grid. The fast and exact paths must agree.
fn weight_grid(w : Double) -> Double {
  let d = decimal_grid([w])
  if (next_above(w) - w) * d < 1.0 {
    d
  } else {
    0.0
  }
}

///|
/// Keep the decimal ratio 0.3:0.1 but do not change an exact ratio
/// such as w:2w by lifting just one weight. A candidate short ratio
/// is valid only if the two original products agree in both parts.
fn weight_conflicts(
  weights : Array[Double],
  grids : Array[Double],
  mass : Array[Sum],
) -> Array[Int32] {
  let pairs = []
  let lifted = Array::makei(weights.length(), i => {
    let raw = wide_product(weights[i], 1.0e12)
    mass[i].hi != raw.hi || mass[i].lo != raw.lo
  })
  for i in 0..<weights.length() {
    for j in 0..<i {
      if !lifted[i] && !lifted[j] {
        continue
      }
      // Lifting only part of an interaction can break an exact sum
      // of several weights, even when no pair has a short ratio.
      if grids[i] == 0.0 || grids[j] == 0.0 {
        pairs.push((1 << i) | (1 << j))
        continue
      }
      // Fit the larger over the smaller in either member order.
      let (left, right) = if weights[i] >= weights[j] { (i, j) } else { (j, i) }
      let a = weights[left]
      let b = weights[right]
      let q = fraction_denominator(a / b)
      let p = ticks(a / b, q)
      if p <= 0.0 || p > TICK_LIMIT {
        continue
      }
      let x = wide_product(a, q)
      let y = wide_product(b, p)
      if x.hi == y.hi &&
        x.lo == y.lo &&
        Sum::zero()
        .add_multiple(mass[left], q)
        .add_multiple(mass[right], -p)
        .value() !=
        0.0 {
        pairs.push((1 << i) | (1 << j))
      }
    }
  }
  pairs
}

///|
/// Distribute each interaction among its participants in proportion to
/// positive caller-supplied weights. This need not be a stable split.
pub fn Game::weighted_split(
  self : Game,
  weights : Array[Double],
) -> Array[Double] raise Problem {
  check_length(weights.length(), self.size)
  for i, w in weights {
    if !(w >= 0.000001 && w <= 1000000.0) {
      raise InvalidAmount(i)
    }
  }
  // Remove a member in proportion to its weight. An interaction contributes
  // to the first of its participants removed, hence with the same weighted
  // shares as direct dividend splitting. Marginals stay bounded even when
  // the individual dividends are enormous and cancel almost completely.
  // Carry the low part of each transition as well as each marginal. A
  // rounded probability times a large quote can open a spurious adjacent
  // unit in settle, even when the exact share is an integer.
  // Prices and weights are independent grids. Do not mix decimal and
  // binary interpretations of equal increments on a complete grid.
  // A private invoice must cancel from both sides of every other
  // member's marginal. Do not post the two group totals separately.
  let invoice = self.unrounded_invoices()
  let prices_grid = if invoice.is_empty() { self.share_grid() } else { 1.0e18 }
  // A price and a marginal increment must use the same interpretation.
  // If even one term will not fit, keep the entire vector in binary.
  let money = prices_grid.max(1.0)
  let prices = if invoice.is_empty() {
    self.values.map(x => Sum::zero().add(ticks(x, prices_grid)))
  } else {
    invoice.map(x => x.allocation)
  }
  let grids = weights.map(weight_grid)
  let mass = Array::makei(weights.length(), i => {
    let w = weights[i]
    let d = grids[i]
    if d > 0.0 {
      wide_product(ticks(w, d), 1.0e12 / d)
    } else {
      wide_product(w, 1.0e12)
    }
  })
  let conflicts = weight_conflicts(weights, grids, mass)
  let sums = sum_subsets(mass)
  let reach = Array::make(self.grand + 1, Sum::zero())
  reach[self.grand] = Sum::zero().add(1.0)
  let result = Array::make(self.size, Sum::zero())
  let variation = Array::make(self.size, 0.0)
  let mut ambiguous = if conflicts.is_empty() { 0 } else { self.grand }
  for offset in 0..<self.grand {
    let mask = self.grand - offset
    let den = sums[mask]
    let rate = reach[mask].value() / den.value()
    let correction = reach[mask].add_multiple(den, -rate).value() / den.value()
    for i in 0..<self.size {
      if (mask & (1 << i)) == 0 {
        continue
      }
      let rest = mask ^ (1 << i)
      let probability = Sum::zero()
        .add_multiple(mass[i], rate)
        .add_multiple(mass[i], correction)
      reach[rest] = reach[rest].add(probability.hi).add(probability.lo)
      let marginal = prices[mask].add(-prices[rest].hi).add(-prices[rest].lo)
      let charge = (marginal.value() * probability.value()).abs()
      if charge < 2.2250738585072014e-308 && marginal.value() != 0.0 {
        ambiguous = ambiguous | (1 << i)
      }
      variation[i] += charge
      result[i] = result[i]
        .add_multiple(marginal, probability.hi)
        .add_multiple(marginal, probability.lo)
    }
  }
  // A near cancellation needs another computation, not a tolerance
  // that rounds away true small charges and changes floor/ceiling choices.
  let shares = result.map(x => x.quotient(money))
  for i, x in result {
    if variation[i] == 0.0 {
      continue
    }
    let q = shares[i]
    let rem = x.add_multiple(wide_product(q, money), -1.0).value()
    let neighbor = if rem < 0.0 { -next_above(-q) } else { next_above(q) }
    // At a rounding midpoint even the last bit of the path probability
    // can change which billing units are available to the caller.
    let gap = (2.0 * rem - (neighbor - q) * money).abs()
    if x.value().abs() <= variation[i] * 1.0e-15 ||
      gap <= variation[i] * 1.0e-26 {
      ambiguous = ambiguous | (1 << i)
    }
  }
  if ambiguous != 0 {
    self.recover_shares(weights, conflicts, ambiguous, shares, invoice~)
  }
  // Cross-check mixed prices on the other basis. Literal binary prices
  // can hide a decimal cancellation; conversely lifting just a subset
  // of the original invoice lines can break an exact binary proportion.
  // Never replace a share without proving the alternate result exactly.
  // A rational quote grid can lift a supplied weight as a price but
  // not as a weight. Check the unchanged inputs together in this case.
  let original = invoice.is_empty() && prices_grid > 0.0 && grids.contains(0.0)
  let check_prices = if invoice.is_empty() {
    original ||
    (
      prices_grid == 0.0 &&
      self.values.any(v => {
        let d = money_grid(v)
        d > 1.0 && wide_product(v, d).lo != 0.0
      })
    )
  } else {
    invoice.any(line => line.unscaled)
  }
  if check_prices {
    let peak = self.values.fold(init=0.0, (v, x) => v.max(x.abs()))
    let mut candidates = 0
    for i, x in shares {
      if x != 0.0 &&
        (
          !on_amount_grid(x) ||
          (invoice.is_empty() && x.abs() <= peak * 1.0e-15)
        ) {
        candidates = candidates | (1 << i)
      }
    }
    if candidates != 0 {
      self.recover_shares(
        weights,
        conflicts,
        candidates,
        shares,
        verify_only=true,
        invoice~,
      )
      // An exact proportion across separate tables may fit a binary
      // subdivision of the price tick on only one side. Check the
      // original off-grid prices together with the posted cash lines.
      // Only an exact integer identity may restore a payment here.
      if !invoice.is_empty() &&
        invoice.any(x => {
          x.allocation.add_multiple(x.decimal, -1000000.0).value() != 0.0
        }) {
        for i, x in shares {
          if on_amount_grid(x) {
            candidates = candidates & (-1 ^ (1 << i))
          }
        }
        if candidates != 0 {
          self.recover_shares(
            weights,
            conflicts,
            candidates,
            shares,
            verify_only=true,
            posted=true,
            invoice~,
          )
        }
      }
    }
  }
  shares
}

///|
/// Convert to exact multiples of 1 / (10^12 * 2^shift). 1074 binary
/// places cover every finite quote, 74 cover weights of at least 1e-6.
fn share_ticks(x : Double, shift : Int32, grid : Double) -> BigInt {
  if grid > 0.0 {
    return (
        BigInt::from_int64(ticks(x, grid).to_int64()) *
        BigInt::from_int64((1.0e12 / grid).to_int64())
      ) <<
      shift
  }
  binary_share_ticks(x, shift) * 1000000000000
}

///|
/// Exact multiples of 2^-shift, also for the two parts of an invoice
/// which already carry the decimal scale.
fn binary_share_ticks(x : Double, shift : Int32) -> BigInt {
  let bits = x.abs().reinterpret_as_uint64()
  let exponent = (bits >> 52).to_int()
  let implicit = 1UL << 52
  let mantissa = (bits & (implicit - 1UL)) +
    (if exponent == 0 { 0UL } else { implicit })
  let amount = BigInt::from_uint64(mantissa) << (shift + exponent.max(1) - 1075)
  if x < 0.0 {
    -amount
  } else {
    amount
  }
}

///|
/// Keep extra fractional bits even below the smallest subnormal. After
/// the worst-case accumulation bound this leaves over 350 bits to
/// distinguish a true midpoint from a small change of weight.
const SHARE_BITS : Int32 = 512

///|
/// Round a signed multiple of 2^-(1074 + SHARE_BITS) just once.
fn share_amount(value : BigInt) -> Double {
  let magnitude = value.abs()
  let shift = (magnitude.bit_length() - 53).max(SHARE_BITS)
  let mut top = (magnitude >> shift).to_uint64()
  let tail = magnitude - (BigInt::from_uint64(top) << shift)
  let half : BigInt = (1 : BigInt) << (shift - 1)
  // A true tie may differ by the fixed-point truncation error of
  // recover_shares. Its bound is < 2^149 ticks, even at 16 members.
  let tie = (tail - half).abs() < (1 : BigInt) << 149
  if (if tie { (top & 1UL) != 0UL } else { tail > half }) {
    top += 1UL
  }
  let bits = top + ((shift - SHARE_BITS).to_uint64() << 52)
  let x = bits.reinterpret_as_double()
  if value < 0 {
    -x
  } else {
    x
  }
}

///|
/// Independently allocate the exact interaction coefficients. Use a
/// common fixed-point quotient per group, not a product of up to 65535
/// rational denominators. A weight has <134 bits in these units, so even
/// 2^15 truncation errors accumulate to less than 2^-1437 in one share.
fn Game::recover_shares(
  self : Game,
  weights : Array[Double],
  conflicts : Array[Int32],
  members : Int32,
  shares : Array[Double],
  verify_only~ : Bool = false,
  posted~ : Bool = false,
  invoice~ : Array[Fees] = [],
) -> Unit {
  let prices_grid = if invoice.is_empty() {
    self.share_grid()
  } else if posted {
    1.0e12
  } else if verify_only {
    1.0
  } else {
    1.0e18
  }
  // Verifying the original binary invoices also requires the original
  // weights. Lifting only the weights to decimal ticks can turn a pair
  // proportional to them into a real transfer of the opposite sign.
  let unchanged = verify_only && !posted && prices_grid > 0.0
  // A common rational denominator need not divide 10^12. Cancel it
  // during allocation instead of rounding each input independently.
  let unit = if unchanged {
    (1 : BigInt)
  } else if prices_grid > 0.0 {
    BigInt::from_int64(prices_grid.to_int64())
  } else {
    (1000000000000 : BigInt)
  }
  let delta = Array::makei(self.values.length(), m => {
    let x = self.values[m]
    if !invoice.is_empty() {
      let charge = if posted {
        invoice[m].decimal
      } else if verify_only {
        invoice[m].binary
      } else {
        invoice[m].allocation
      }
      binary_share_ticks(charge.hi, 1074) + binary_share_ticks(charge.lo, 1074)
    } else if unchanged {
      binary_share_ticks(x, 1074)
    } else if prices_grid > 0.0 {
      BigInt::from_int64(ticks(x, prices_grid).to_int64()) << 1074
    } else {
      share_ticks(x, 1074, if verify_only { money_grid(x) } else { 0.0 })
    }
  })
  let mass = weights.map(w => {
    share_ticks(w, 74, if unchanged { 0.0 } else { weight_grid(w) })
  })
  let raw = if conflicts.is_empty() {
    []
  } else {
    weights.map(w => share_ticks(w, 74, 0.0))
  }
  let sums : Array[BigInt] = [0]
  for i, w in mass {
    let bit = 1 << i
    for mask in 0..<bit {
      sums.push(sums[mask] + w)
    }
  }
  fn interactions(rows : Array[BigInt]) -> Unit {
    for i in 0..<self.size {
      let bit = 1 << i
      for mask in 1..<=self.grand {
        if (mask & bit) != 0 {
          rows[mask] = rows[mask] - rows[mask ^ bit]
        }
      }
    }
  }
  interactions(delta)
  // A member can have offsetting contributions in several different
  // groups. Use one weight basis for all those contributions. Only
  // nonzero interactions involving this member can influence it.
  let mut original = 0
  if !conflicts.is_empty() {
    for m in 1..<=self.grand {
      if !delta[m].is_zero() && conflicts.any(pair => (m & pair) == pair) {
        original = original | m
      }
    }
  }
  // Members whose weights must stay binary need the same treatment
  // for the original invoice lines. Even a perfectly decimal price can
  // be an exact multiple of an unlifted weight. Preserve each line's
  // low part before taking differences across overlapping groups.
  let raw_delta = if (original & members) != 0 &&
    !verify_only &&
    !invoice.is_empty() {
    let rows = invoice.map(line => {
      binary_share_ticks(line.binary.hi, 1074) +
      binary_share_ticks(line.binary.lo, 1074)
    })
    interactions(rows)
    rows
  } else {
    []
  }
  let totals : Array[BigInt] = Array::make(self.size, 0)
  for m in 1..<=self.grand {
    let active = m & members
    if active == 0 ||
      (delta[m].is_zero() && (raw_delta.is_empty() || raw_delta[m].is_zero())) {
      continue
    }
    let amount = delta[m] << SHARE_BITS
    let lifted = if (active & original) != active {
      amount / (sums[m] * unit)
    } else {
      (0 : BigInt)
    }
    let exact = if (active & original) != 0 {
      let mut den : BigInt = 0
      for i, w in raw {
        if (m & (1 << i)) != 0 {
          den = den + w
        }
      }
      if raw_delta.is_empty() {
        amount / (den * unit)
      } else {
        (raw_delta[m] << SHARE_BITS) / den
      }
    } else {
      (0 : BigInt)
    }
    for i in 0..<self.size {
      let bit = 1 << i
      if (active & bit) != 0 {
        totals[i] = totals[i] +
          (if (original & bit) != 0 { exact } else { lifted })
      }
    }
  }
  for i, w in mass {
    if (members & (1 << i)) != 0 {
      let scaled = totals[i] *
        (if (original & (1 << i)) != 0 { raw[i] } else { w })
      if !verify_only {
        shares[i] = share_amount(scaled)
      } else {
        let q = share_amount(scaled)
        // A separately supplied transfer may itself be off-grid.
        // Accept an exact binary remainder, not a nearby Double.
        if !posted &&
          !invoice.is_empty() &&
          (scaled - binary_share_ticks(q, 1074 + SHARE_BITS)).abs() <
          (1 : BigInt) << 149 {
          shares[i] = q
          continue
        }
        // A weighted invoice can also leave an exact recurring share
        // such as 2/3. The recovered denominator is only a hypothesis:
        // check the full integer remainder before writing the result.
        let grid = decimal_grid([q], limit=DECIMAL_LIMIT)
        let d = if grid == 0.0 && !invoice.is_empty() {
          let fraction = fraction_denominator(q.abs())
          if fraction > 1.0 && q.abs() * fraction <= TICK_LIMIT {
            fraction
          } else {
            0.0
          }
        } else {
          grid
        }
        if d > 0.0 {
          let den = BigInt::from_int64(d.to_int64())
          let num = BigInt::from_int64(ticks(q, d).to_int64())
          let rem = scaled * den - (num << (1074 + SHARE_BITS))
          // This is the fixed-point truncation error, not a payment
          // tolerance. Even the smallest subnormal exceeds it.
          if rem.abs() < den << 149 {
            shares[i] = q
          }
        }
      }
    }
  }
}
