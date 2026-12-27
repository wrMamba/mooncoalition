///|
/// Billing units and the stability of the resulting allocation. This search
/// only considers floor/ceiling choices around the proposed shares.
#derive(Debug)
pub struct Settlement {
  units : Array[Int32]
  paid : Array[Double]
  status : Audit
  squared_distance : Double
}

///|
fn population(mask : Int32) -> Int32 {
  let mut rest = mask
  let mut count = 0
  while rest != 0 {
    rest = rest & (rest - 1)
    count += 1
  }
  count
}

///|
fn payment(n : Double, quantum : Double, scale : Double) -> Double {
  if scale == 0.0 {
    n * quantum
  } else {
    wide_product(n, ticks(quantum, scale)).quotient(scale)
  }
}

///|
/// Prices and the rate share the same positive multiplier. Subtract
/// integer unit counts before forming a product; never round the two
/// coalition payments separately to decide which bill wins.
priv struct BillGap {
  units : Double
  quote : Sum
  raw : Double
  binary : Bool
  group : Int32
}

///|
/// Find the first decimal precision that reproduces an original price.
/// Above the consecutive integer range keep the missing ticks in the
/// low part. Powers through 10^22 are exact and even a million times
/// that unit fits in a compensated pair.
fn billing_ticks(
  x : Double,
  start~ : Double = 1.0,
  scale~ : Double = 1.0e22,
) -> Sum? {
  let mut unit = start
  while unit <= scale {
    let product = wide_product(x, unit)
    let n = if product.hi.abs() <= LINEAR_LIMIT {
      Sum::zero().add(ticks(x, unit))
    } else {
      Sum::zero().add(product.hi).add((product.lo + 0.5).floor())
    }
    if n.quotient(unit) == x {
      return Some(Sum::zero().add_multiple(n, scale / unit))
    }
    unit *= 10.0
  }
  None
}

///|
/// The smallest supported price tick must distinguish adjacent values.
/// Only then can a common binary offset be removed without choosing
/// between several decimal prices that round to the same Double.
fn resolved_offset(x : Double) -> Bool {
  (next_above(x.abs()) - x.abs()) * 1.0e12 <= 1.0
}

///|
/// A power-of-two price can need many decimal digits even with a
/// short exact tick count. Reserve four bits for half-step rounding and
/// comparison of the two signed differences, not just one conversion.
fn short_binary_price(x : Double) -> Bool {
  if !binary_grid(x) {
    return false
  }
  let mut v = x.abs()
  while v <= LINEAR_LIMIT / 16.0 {
    if v == v.floor() {
      return true
    }
    v *= 2.0
  }
  false
}

///|
/// Compare on a single fixed grid. For a recurring rate p/d use p as
/// the unit price and multiply both quotes by d, without dividing.
fn BillGap::fixed_order(
  self : BillGap,
  other : BillGap,
  rate : Sum,
  factor : Double,
) -> Double {
  Sum::zero()
  .add_multiple(rate, self.units - other.units)
  .add_multiple(other.quote, factor)
  .add_multiple(self.quote, -factor)
  .value()
}

///|
fn BillGap::difference(
  self : BillGap,
  other : BillGap,
  rate : Sum,
  quantum : Double,
  den : Double,
  cycle : Double,
) -> Double {
  // Compare recoverable prices in their common payment units first.
  // A binary rate product can equal a neighboring price exactly, while
  // the actual decimal payment is a full tick greater.
  // When both tariffs are possible, rank *all* gaps on the posted
  // grid. Switching to a recurring rate just for a pair that ties can
  // give A = B, B = C and A < C. Check the alternate schedule separately.
  if cycle > 1.0 {
    return self.fixed_order(other, rate, 1.0)
  }
  let count = self.units - other.units
  let original = wide_product(count, quantum)
    .add(other.raw)
    .add(-self.raw)
    .value()
  // A difference of long prices can be an exact number of recurring
  // units even if the rate itself is not representable. Cross-multiply
  // before deciding whether a strict price difference outranks distance.
  if den > 1.0 &&
    (self.binary || other.binary) &&
    wide_product(count, ticks(quantum, den))
    .merge(wide_product(other.raw, den))
    .merge(wide_product(-self.raw, den))
    .value() ==
    0.0 {
    return 0.0
  }
  // Preserve exact translations when the rate itself is exactly
  // representable on a short binary grid, not a rounded tariff.
  if original == 0.0 && exact_dyadic(quantum) {
    return 0.0
  }
  if self.binary || other.binary {
    // An unrelated cap can exceed the common tick range. Try just the
    // prices in this comparison before falling back to binary values.
    if den == 1.0 {
      let common = decimal_grid([self.raw, other.raw, quantum])
      if common > 0.0 {
        return wide_product(count, ticks(quantum, common))
          .add(ticks(other.raw, common))
          .add(-ticks(self.raw, common))
          .value()
      }
    }
    if original == 0.0 {
      return 0.0
    }
    // A true dyadic offset can cancel exactly even when its full decimal
    // expansion needs more than 53 bits. Do not infer a tie merely from
    // two separately plausible fractions: a large price admits many.
    if den == 1.0 && on_amount_grid(quantum) {
      let d = decimal_grid([quantum])
      let net = wide_product(other.raw, d)
        .merge(wide_product(-self.raw, d))
        .merge(wide_product(count, ticks(quantum, d)))
      if net.value() == 0.0 {
        // The rate difference already cancels before rounding. If
        // both whole coalition payments carry exactly the same offset
        // too, their gap is tied in either representation.
        let paid = Sum::zero()
          .add(payment(self.units, quantum, d))
          .add(-payment(other.units, quantum, d))
          .add(other.raw)
          .add(-self.raw)
        if paid.value() == 0.0 ||
          (short_binary_price(self.raw) && short_binary_price(other.raw)) ||
          (
            resolved_offset(self.raw) &&
            resolved_offset(other.raw) &&
            (
            // Subtraction between like-signed prices within a factor
            // of two is exact, even across an exponent change.
              (
                self.raw * other.raw > 0.0 &&
                self.raw.abs().max(other.raw.abs()) <=
                2.0 * self.raw.abs().min(other.raw.abs())
              ) ||
              self.raw - self.raw.floor() == other.raw - other.raw.floor() ||
              (binary_grid(self.raw) && binary_grid(other.raw))
            )
          ) {
          return 0.0
        }
        // A shared offset may have more than twelve decimal places.
        // Confirm the same tie with the two round-tripping decimals.
        if billing_ticks(other.raw) is Some(a) &&
          billing_ticks(self.raw) is Some(b) &&
          a
          .add_multiple(b, -1.0)
          .add_multiple(wide_product(ticks(quantum, d), 1.0e22 / d), count)
          .value() ==
          0.0 {
          return 0.0
        }
      }
    }
    return original
  }
  other.quote.add_multiple(self.quote, -1.0).add_multiple(rate, count).value()
}

///|
/// A recurring tie may only join the leading bills, never skip over or
/// split another posted excess. All tied bills must attain their maxima
/// at the same whole-cycle translation of short, nonzero posted prices.
/// Long prices can resolve the difference between the two rates; their
/// accidental translation is not independent evidence for changing it.
fn recurring_bill(
  bills : Array[(Int32, BillGap, BillGap, Bool)],
  lowest : BillGap,
  numerator : Sum,
  cycle : Double,
  rate : Sum,
  costs : Array[Array[Sum]],
  cutoff : Double,
  basis : Double,
) -> Int32? {
  // A common tail must actually recur. With p/d in lowest terms,
  // units*p/d terminates exactly if units cancels every factor of d
  // other than 2 and 5. This includes zero and every whole period.
  let mut divisor = cycle.to_int()
  for factor in [2, 5] {
    while divisor % factor == 0 {
      divisor /= factor
    }
  }
  let whole = lowest.units / divisor.to_double()
  if whole == whole.floor() {
    return None
  }
  // A possible recurring interpretation cannot erase an observable
  // distinction between a blocking excess and a nonblocking one.
  // Test the posted grid, without rounding either payment to Double.
  fn blocks(gap : BillGap) -> Bool {
    gap.quote.add_multiple(rate, -gap.units).add(cutoff).value() < 0.0
  }
  let blocking = blocks(lowest)
  let mut selected = -1
  let mut highest = lowest
  let mut next : BillGap? = None
  for (mask, peak, recurring, unique) in bills {
    if recurring.fixed_order(lowest, numerator, cycle) != 0.0 {
      if next is None ||
        (next is Some(other) && peak.fixed_order(other, rate, 1.0) < 0.0) {
        next = Some(peak)
      }
      continue
    }
    let periods = (recurring.units - lowest.units) / cycle
    if !unique ||
      blocks(peak) != blocking ||
      peak.fixed_order(recurring, rate, 1.0) != 0.0 ||
      recurring.raw == 0.0 ||
      !on_amount_grid(recurring.raw) ||
      recurring.quote
      .add_multiple(contract_term(recurring.raw, 1.0e12), -basis)
      .value() !=
      0.0 ||
      periods != periods.floor() {
      return None
    }
    if selected < 0 || peak.fixed_order(highest, rate, 1.0) > 0.0 {
      highest = peak
    }
    if selected < 0 || closer_bill(mask, selected, costs) {
      selected = mask
    }
  }
  if next is Some(other) && highest.fixed_order(other, rate, 1.0) >= 0.0 {
    return None
  }
  Some(selected)
}

///|
/// Compare the cost of the changed upward steps only. Every bill uses
/// the same costs, including when some members are off the decimal grid.
fn closer_bill(
  mask : Int32,
  previous : Int32,
  costs : Array[Array[Sum]],
) -> Bool {
  // Grow a nonoverlapping expansion, low to high. TwoSum keeps each
  // residual until larger common charges have cancelled, even for three
  // products (six components) per step.
  let parts = Array::make(6 * costs.length(), 0.0)
  let mut count = 0
  fn add(x : Double) -> Unit {
    let mut carry = x
    let mut used = 0
    for j in 0..<count {
      let pair = Sum::zero().add(carry).add(parts[j])
      if pair.lo != 0.0 {
        parts[used] = pair.lo
        used += 1
      }
      carry = pair.hi
    }
    if carry != 0.0 {
      parts[used] = carry
      used += 1
    }
    count = used
  }
  for i, cost in costs {
    let bit = 1 << i
    if ((mask ^ previous) & bit) != 0 {
      let sign = if (mask & bit) != 0 { 1.0 } else { -1.0 }
      for term in cost {
        add(sign * term.hi)
        add(sign * term.lo)
      }
    }
  }
  count > 0 && parts[count - 1] < 0.0
}

///|
/// A signed count per actual price, so a common charge on both accounts
/// cannot be borrowed as the deposit for an unrelated balance.
fn CashLines::counts(self : CashLines) -> Map[UInt64, Double] {
  let sums : Map[UInt64, Double] = Map([])
  let pending = [(self, 1.0)]
  while pending.length() > 0 {
    let (lines, factor) = pending[pending.length() - 1]
    ignore(pending.pop())
    match lines {
      Empty => ()
      Charge(x, n) => {
        let key = x.reinterpret_as_uint64()
        sums[key] = sums.get(key).unwrap_or(0.0) + n * factor
      }
      Both(a, b) => {
        pending.push((a, factor))
        pending.push((b, factor))
      }
      Batch(part, n) => pending.push((part, n * factor))
    }
  }
  sums
}

///|
/// Remove renewals at the posted tariff, keeping the original binary
/// deposit with its balance. Require both the remaining integer price and
/// the original sum to reproduce the same payment, with no slack.
fn split_term(
  lines : CashLines,
  principal : Sum,
  count : Double,
  quantum : Double,
  unit : Double,
) -> Bool {
  // The nominal unit count is only a filter. A matching count never
  // by itself certifies a payment or discards an off-grid charge.
  if lines is Empty || (principal.value() / quantum + 0.5).floor() != count {
    return false
  }
  let prices = lines.counts()
  let rate = contract_term(quantum, 1.0e12)
  let mut base = principal
  let mut units = count
  let renewals = []
  for bits, n in prices {
    if n == 0.0 {
      continue
    }
    let x = bits.reinterpret_as_double()
    let k = (x / quantum + 0.5).floor()
    let price = contract_term(x, 1.0e12)
    if k > 0.0 && price.add_multiple(rate, -k).value() == 0.0 {
      base = base.merge(wide_product(-n, x))
      units -= n * k
      renewals.push((x, k, n))
    }
  }
  fn matches(sum : Sum, k : Double) -> Bool {
    let due = payment(k, quantum, unit)
    sum.add(-due).value() == 0.0 &&
    contract_term(due, 1.0e12).add_multiple(rate, -k).value() == 0.0
  }
  if matches(base, units) {
    return true
  }
  // A price can occur both as an advance and as a renewal. Suppose m
  // copies at price x are still part of the advance. For a binary-exact
  // term its signed pricing remainder must cancel m times the remainder
  // of x. Use this only to locate a candidate within the actual count;
  // always verify the original amounts and the tariff independently.
  fn restored(
    sum : Sum,
    u : Double,
    x : Double,
    k : Double,
    n : Double,
  ) -> Bool {
    fn check(m : Double) -> Bool {
      matches(sum.merge(wide_product(m, x)), u + m * k)
    }
    let one = if n < 0.0 { -1.0 } else { 1.0 }
    if check(one) || (n != one && check(n)) {
      return true
    }
    if n.abs() <= 2.0 {
      return false
    }
    let delta = wide_product(x, unit).merge(
      wide_product(-k, ticks(quantum, unit)),
    )
    if delta.value() == 0.0 {
      return false
    }
    let needed = wide_product(u, ticks(quantum, unit)).add_multiple(sum, -unit)
    let m = (needed.value() / delta.value() + 0.5).floor()
    one * m > 1.0 && one * m < n.abs() && check(m)
  }
  for item in renewals {
    let (x, k, n) = item
    // Either the deposits or the renewals may have been batched while
    // the other side was posted at several different prices.
    if restored(base, units, x, k, n) || restored(principal, count, x, k, -n) {
      return true
    }
  }
  // Both sides may have paid an advance at a tariff price, with
  // several different renewals left over. For a term exact in both
  // bases the two signed rounding remainders must balance the net.
  // Look up the complement in linear time; a hit is only a candidate.
  // Check the actual prices and unit count before accepting it.
  if renewals.length() > 1 {
    let tick = ticks(quantum, unit)
    let needed = wide_product(units, tick).add_multiple(base, -unit)
    let seen : Map[UInt64, (Double, Double)] = Map([])
    for item in renewals {
      let (price, k, n) = item
      let x = if n < 0.0 { -price } else { price }
      let u = if n < 0.0 { -k } else { k }
      let delta = wide_product(x, unit).merge(wide_product(-u, tick))
      let key = needed.add_multiple(delta, -1.0).value().reinterpret_as_uint64()
      if seen.get(key) is Some((y, v)) &&
        matches(base.add(x).add(y), units + u + v) {
        return true
      }
      seen[delta.value().reinterpret_as_uint64()] = (x, u)
    }
  }
  false
}

///|
/// Pick the lowest worst positive excess, then the smallest Euclidean change.
/// The budget must be divisible by quantum within the audit tolerance.
pub fn Game::settle(
  self : Game,
  target : Array[Double],
  quantum : Double,
) -> Settlement raise Problem {
  if self.size > 10 {
    raise InvalidSize(self.size)
  }
  if !(quantum >= 0.001 && quantum <= 1000000.0) {
    raise InvalidQuantum
  }
  check_length(target.length(), self.size)
  // A fraction that rounds to this same Double is not evidence that
  // the rate should change. Prefer the supplied decimal for payments,
  // divisibility and alignment; reserve a possible recurring cycle
  // for corroborated ties between two translated price schedules.
  let unit = decimal_grid([quantum])
  let fraction = if on_amount_grid(quantum) {
    1.0
  } else {
    fraction_denominator(quantum)
  }
  let den = if unit > 0.0 { 1.0 } else { fraction }
  let cycle = if unit > 0.0 { fraction } else { 1.0 }
  let scale = if den == 1.0 { unit } else { den }
  // Binary multiplication can land on the adjacent decimal tick.
  // Preserve directly computed multiples of a recurring or unscaled
  // rate, but never replace a distinct, recoverable decimal price.
  fn binary_multiple(x : Double, n : Double) -> Bool {
    x == n * quantum && (unit == 0.0 || decimal_grid([x]) == 0.0)
  }
  let mut floors = 0.0
  let mut open = 0
  let base = []
  let moving = []
  for i, x in target {
    check_amount(x, i)
    let ratio = x / quantum
    let nearest = (ratio + 0.5).floor()
    // Undo division rounding by testing the payment, not a neighborhood
    // of the quotient. A real fraction even one step from an integer can
    // open a different (and uniquely stable) floor/ceiling combination.
    let aligned = payment(nearest, quantum, scale)
    let fixed = x == aligned || binary_multiple(x, nearest)
    let lower = if !fixed && x < aligned { nearest - 1.0 } else { nearest }
    base.push(lower.to_int())
    // Fixed payments cancel from every distance difference. Keep indices,
    // but exclude their magnitudes when choosing the comparison grid.
    moving.push(if fixed { 0.0 } else { x })
    floors += lower
    if !fixed {
      open = open | (1 << i)
    }
  }
  // Use the same budget test as audit and transfer, not a running subtotal.
  if budget_gap(target, self.total()).abs() > 0.0000001 {
    raise Unbalanced
  }
  let units = (self.total() / quantum + 0.5).floor()
  // The rate and every amount use a common decimal unit multiplied by
  // the exact recurring denominator, if any. Lift each amount separately:
  // one large price must not force small decimal charges off their grid.
  let tick_scale = 1.0e12
  let grid = decimal_grid(self.values, extra=target + [quantum])
  let complete = den == 1.0 && grid > 0.0
  let money = if cycle > 1.0 {
    tick_scale
  } else if complete {
    grid
  } else {
    solver_scale(self.values, target).max(decimal_grid([quantum]))
  }
  // Keep the rate and quotes on the same scale for excess comparisons.
  let binary_rate = den == 1.0 && !complete && !separate_grid(quantum)
  fn price(x : Double) -> Sum {
    if cycle > 1.0 {
      return contract_term(x, money)
    }
    if binary_rate {
      return wide_product(x, money)
    }
    // Compensated products need only distinguish consecutive ticks.
    // No half-tick rounding takes place when comparing two prices.
    let quote = if !complete && share_grid(x) {
      contract_term(x, money)
    } else {
      lifted(x, money, complete~)
    }
    Sum::zero().add_multiple(quote, den)
  }
  let rate = if den == 1.0 {
    price(quantum)
  } else {
    wide_product(ticks(quantum, den), money)
  }
  // Compare the exact product with the budget before rounding a payment.
  // The rounded amount alone can lie on the opposite side of the cutoff.
  // Divisibility depends only on the grand contract and the rate. Do
  // not let any unrelated quote force just one onto its binary fallback.
  let contract = contract_term(-self.total(), tick_scale)
  let unit_price = if den == 1.0 {
    contract_term(quantum, tick_scale)
  } else {
    wide_product(ticks(quantum, den), tick_scale)
  }
  let remainder = if contract.integral_ticks() && unit_price.integral_ticks() {
    Sum::zero()
    .add_multiple(contract, den)
    .add_multiple(unit_price, units)
    .quotient(tick_scale * den)
  } else {
    // If either operand has a fractional tick, compare both original
    // inputs. A recovered recurring rate still has an exact numerator.
    let numerator = if den == 1.0 { quantum } else { ticks(quantum, den) }
    wide_product(-self.total(), den)
    .merge(wide_product(units, numerator))
    .quotient(den)
  }
  if remainder.abs() > 0.0000001 {
    raise InvalidQuantum
  }
  let required = (units - floors).to_int()
  if required < 0 || required > population(open) {
    raise NumericalFailure
  }
  // Check both neighbours: even a spacing above one tick need not make
  // a particular round-tripping tick ambiguous.
  fn unique_tick(x : Double) -> Bool {
    let d = decimal_grid([x])
    if d == 0.0 {
      return false
    }
    let n = ticks(x, d)
    (n - 1.0) / d < x && x < (n + 1.0) / d
  }
  // For a common step, drop the constant q^2 and positive factor 2q
  // from each upward cost. Never idealize a recurring rate on its own.
  let use_ticks = if den > 1.0 {
    moving.all(on_amount_grid)
  } else {
    unique_tick(quantum) && moving.all(unique_tick)
  }
  let costs = Array::makei(self.size, i => {
    let n = base[i].to_double()
    let x = moving[i]
    if use_ticks {
      [
        Sum::zero().add_multiple(unit_price, n),
        Sum::zero().add_multiple(contract_term(x, tick_scale), -den),
      ]
    } else if unit == 0.0 || cycle > 1.0 || exact_dyadic(quantum) {
      // Keep the supplied rate and targets together for binary or
      // ambiguous recurring schedules.
      [wide_product(n, quantum), Sum::zero().add(-x)]
    } else {
      // Mixed targets: compare the payments actually returned. Their
      // rounded increments can differ: use (b - a) * (a + b - 2*x).
      let a = payment(n, quantum, scale)
      let b = payment(n + 1.0, quantum, scale)
      // Nonzero payments are at least 0.001, hence multiples of 2^-62.
      // Make the width integral so even a subnormal x survives the product.
      let width = (b - a) * (1UL << 62).to_double()
      [
        wide_product(width, a),
        wide_product(width, b),
        wide_product(width, -2.0 * x),
      ]
    }
  })
  let sign = -self.direction()
  let zero : BillGap = {
    units: 0.0,
    quote: Sum::zero(),
    raw: 0.0,
    binary: false,
    group: 0,
  }
  // An already-paid edge or resource may be present in just one of
  // two competing coalitions. Compare the original subtotals on one
  // common scale, before the shared charge is rounded into each bill.
  let invoices = self.unrounded_invoices()
  // A losslessly reconstructed component schedule has its own exact
  // denominator. Cross-multiply rather than rounding each subtotal to
  // an unrelated price grid. For independent invoice lines, a recurring
  // rate must use the same supplied value as a charge of one unit.
  let components = self.component_grid
  let basis = components.max(1.0)
  let quoted_rate = if invoices.is_empty() {
    Sum::zero().add_multiple(unit_price, basis)
  } else {
    contract_term(quantum, tick_scale)
  }
  let factor = if invoices.is_empty() { den } else { 1.0 }
  let literal = components == 0.0 && invoices.is_empty()
  // Mixed recurring prices require the actual quantity at this tariff,
  // not the sum of every fraction on the invoice. Inspect each affected
  // coalition at most once, only when a translation is possible.
  let quantities : Map[Int32, Double] = Map([])
  fn quantity(group : Int32) -> Double {
    if quantities.get(group) is Some(n) {
      return n
    }
    let n = invoices[group].posted
      .counts()
      .get(quantum.reinterpret_as_uint64())
      .unwrap_or(0.0)
    quantities[group] = n
    n
  }
  fn compare(a : BillGap, b : BillGap) -> Double {
    if literal {
      return a.difference(b, rate, quantum, den, cycle)
    }
    let order = a.fixed_order(b, quoted_rate, factor)
    if invoices.is_empty() || order == 0.0 {
      return order
    }
    let left = invoices[a.group]
    let right = invoices[b.group]
    let x = left.irregular
    let y = right.irregular
    let tail = x.add_multiple(y, -1.0)
    let count = a.units - b.units
    if tail.value() == 0.0 {
      // Only whole ticks remain; a prepaid period is exactly p/d per unit.
      return if den > 1.0 { a.fixed_order(b, unit_price, den) } else { order }
    }
    // Two split invoices can have identical principals (or differ by
    // exactly a whole payment), even when only their deposits lie on
    // the price grid. Test the complete original amounts before treating
    // either balance as a renewal. Separate charges still break the tie.
    let (l, lx) = left.parts()
    let (r, rx) = right.parts()
    let extra = lx.add_multiple(rx, -1.0)
    let principal = l.add_multiple(r, -1.0)
    // A recurring unit may itself be invoiced several times. Compare
    // the entire net at that original rate before replacing any subset
    // of the charges by an equivalent number of nominal periods.
    let original = wide_product(count, quantum)
    if (count == 0.0 || den > 1.0) &&
      original.add_multiple(principal, -sign).value() == 0.0 {
      return -sign * extra.value()
    }
    if count != 0.0 && x.value() != 0.0 && y.value() != 0.0 && scale > 0.0 {
      let amount = payment(count, quantum, scale)
      if principal.add(-sign * amount).value() == 0.0 &&
        Sum::zero()
        .add_multiple(contract_term(amount, tick_scale), den)
        .add_multiple(unit_price, -count)
        .value() ==
        0.0 {
        return -sign * extra.value()
      }
    }
    // Isolate the fixed subtotal. Its lines are integers by construction;
    // no rounding is applied to the actual off-grid fees or their net.
    let subtotal = a.quote
      .add_multiple(b.quote, -1.0)
      .add_multiple(tail, -sign * tick_scale)
    let fixed = if subtotal.hi.abs() <= TICK_LIMIT {
      Sum::zero().add((subtotal.value() + 0.5).floor())
    } else {
      Sum::zero().add(subtotal.hi).add((subtotal.lo + 0.5).floor())
    }
    if den > 1.0 {
      // The period itself may be a deposit plus a binary balance.
      // Remove single-unit renewals only if their original lines prove
      // that multiple exactly. A term need not span a full denominator:
      // three units at 1/24 cost 1/8, and seven at 3/700 cost 3 cents.
      let renewals = left.recurring.add_multiple(right.recurring, -1.0)
      let billed = (sign * renewals.value() / quantum + 0.5).floor()
      let term = count - billed
      if term != 0.0 &&
        renewals.merge(wide_product(-sign * billed, quantum)).value() == 0.0 {
        let due = Sum::zero().add_multiple(unit_price, term)
        if due.add_multiple(fixed, -den).value() == 0.0 {
          return renewals.add_multiple(tail, -1.0).value() * sign
        }
        // Require the recovered cash price to reproduce the contract
        // exactly before comparing the original deposit and balance.
        let amount = payment(term, quantum, den)
        if due.add_multiple(contract_term(amount, tick_scale), -den).value() ==
          0.0 {
          return left.binary
            .add_multiple(right.binary, -1.0)
            .add_multiple(renewals, -1.0)
            .add(-sign * amount)
            .value() *
            -sign
        }
      }
      // A refunded advance or a split period may itself contain other
      // fractions. Remove only actual tariff lines and require both the
      // original balance and the nominal term to agree exactly.
      if (sign * principal.value() / quantum + 0.5).floor() == count {
        fn matches(n : Double) -> Bool {
          let rest = count - sign * n
          let amount = payment(rest, quantum, den)
          principal.merge(wide_product(-n, quantum)).add(-sign * amount).value() ==
          0.0 &&
          Sum::zero()
          .add_multiple(contract_term(amount, tick_scale), den)
          .add_multiple(unit_price, -rest)
          .value() ==
          0.0
        }
        let n = quantity(a.group) - quantity(b.group)
        if n != 0.0 && matches(n) {
          return -sign * extra.value()
        }
        // Some lines at this very price can belong to the refunded
        // deposit. For an exact whole term, each remaining renewal
        // contributes one copy of the same signed pricing residual.
        // Use their ratio only to propose a count, never as a tie test.
        if n.abs() > 1.0 {
          let p = ticks(quantum, den)
          let delta = wide_product(quantum, den).add(-p).value()
          if delta != 0.0 {
            let needed = wide_product(-sign * count, p).add_multiple(
              principal, den,
            )
            let m = (needed.value() / delta + 0.5).floor()
            if m * n > 0.0 && m.abs() < n.abs() && matches(m) {
              return -sign * extra.value()
            }
          }
        }
      }
      // An invoice may contain both full periods and single units.
      // Cancel exactly priced periods before comparing the remaining
      // units to the original recurring lines, including their low bits.
      let n = (fixed.value() / quoted_rate.value() + 0.5).floor()
      if fixed.value() != 0.0 &&
        Sum::zero()
        .add_multiple(fixed, den)
        .add_multiple(unit_price, -n)
        .value() ==
        0.0 {
        return wide_product(count - n, quantum)
          .add_multiple(tail, -sign)
          .value()
      }
    }
    // A deposit plus its balance may be an exact unit translation
    // although just the deposit has decimal ticks. Compare the whole
    // difference in the supplied units, including a separate surcharge.
    // If the regular lines already pay the exact decimal bill, only
    // the off-grid net remains; converting them back can lose a charge.
    let paid = den == 1.0 &&
      fixed.add_multiple(quoted_rate, -count).value() == 0.0
    if paid && unit == 0.0 {
      return -sign * tail.value()
    }
    let cash = left.binary.add_multiple(right.binary, -1.0)
    if den == 1.0 && unit > 0.0 {
      // Test the original bill on a consistent basis. Ten separately
      // invoiced tenths and one invoice for 1.0 have different binary
      // sums. Either can certify a translation, never a nearby price.
      let product = wide_product(count, ticks(quantum, unit))
      let amount = product.quotient(unit)
      if original.add_multiple(principal, -sign).value() == 0.0 ||
        principal.add(-sign * amount).value() == 0.0 {
        return -sign * extra.value()
      }
      // Even on a single invoice a refund and its replacement can
      // cancel exactly across the two price grids. Check the entire
      // principal before interpreting an off-grid balance as a fee.
      if paid &&
        (
          x.add_multiple(lx, -1.0).value() == 0.0 ||
          y.add_multiple(rx, -1.0).value() == 0.0
        ) {
        return -sign * tail.value()
      }
      if split_term(
          left.posted.merge(right.posted.times(-1.0)),
          principal,
          sign * count,
          quantum,
          unit,
        ) {
        return -sign * extra.value()
      }
      if paid {
        return -sign * tail.value()
      }
      if product.merge(wide_product(-amount, unit)).value() == 0.0 {
        return -sign * cash.add(-sign * amount).value()
      }
    }
    return original.add_multiple(cash, -sign).value()
  }
  let mut best = -1
  let mut minimum = zero
  // Coalition counts can exceed Int32, but are exact integers in Double.
  let totals = subset_sums(base.map(x => x.to_double()))
  // A price quoted as n units is already rounded to Double. Cancel those
  // units before comparing products, but never snap a nearby distinct price.
  let offsets : Array[BillGap] = Array::makei(self.grand + 1, group => {
    let quote = self.values[group]
    let count = (quote / quantum + 0.5).floor()
    // Only a literal price certifies an aligned payment. A subtotal
    // may round to a whole unit while its lines fall strictly short.
    if literal &&
      (payment(count, quantum, scale) == quote || binary_multiple(quote, count)) {
      {
        units: sign * (totals[group] - count),
        quote: Sum::zero(),
        raw: 0.0,
        binary: false,
        group,
      }
    } else {
      {
        units: sign * totals[group],
        quote: if components > 0.0 {
          wide_product(sign * ticks(quote, components), tick_scale)
        } else if invoices.is_empty() {
          price(sign * quote)
        } else {
          Sum::zero().add_multiple(invoices[group].decimal, sign)
        },
        raw: sign * quote,
        group,
        binary: binary_rate || (!complete && !share_grid(quote)),
      }
    }
  })
  // If adjacent rate ticks are distinguishable even at a full period,
  // its decimal price is recoverable. A matching fraction must not
  // suppress a tick. Only otherwise check for a common recurring tail.
  let period = ticks(quantum, cycle)
  let ambiguous = cycle > 1.0 && (next_above(period) - period) * unit > 1.0
  let numerator = Sum::zero().add_multiple(wide_product(period, money), basis)
  // Collect at most C(10,5) maxima. A tied maximum at different counts
  // cannot independently confirm a translation of the repeating tariff.
  let bills = []
  let mut lowest = zero
  for mask in 0..<=self.grand {
    if (mask & open) != mask || population(mask) != required {
      continue
    }
    let mut worst = zero
    let mut recurring = zero
    let mut unique = true
    for group in 1..<self.grand {
      let gap : BillGap = {
        ..offsets[group],
        units: offsets[group].units +
        sign * population(group & mask).to_double(),
      }
      if compare(gap, worst) > 0.0 {
        worst = gap
      }
      if ambiguous {
        let cmp = gap.fixed_order(recurring, numerator, cycle)
        if cmp > 0.0 {
          recurring = gap
          unique = true
        } else if cmp == 0.0 && gap.units != recurring.units {
          unique = false
        }
      }
    }
    if ambiguous {
      if best < 0 || recurring.fixed_order(lowest, numerator, cycle) < 0.0 {
        lowest = recurring
      }
      bills.push((mask, worst, recurring, unique))
    }
    let order = compare(worst, minimum)
    if best < 0 ||
      order < 0.0 ||
      (order == 0.0 && closer_bill(mask, best, costs)) {
      best = mask
      minimum = worst
    }
  }
  guard best >= 0 else { raise NumericalFailure }
  if ambiguous &&
    recurring_bill(
      bills,
      lowest,
      numerator,
      cycle,
      quoted_rate,
      costs,
      ticks(0.0000001, money) * basis,
      basis,
    )
    is Some(mask) {
    best = mask
  }
  let paid = []
  let mut distance = Sum::zero()
  for i, x in target {
    if (best & (1 << i)) != 0 {
      base[i] += 1
    }
    let amount = payment(base[i].to_double(), quantum, scale)
    paid.push(amount)
    let delta = amount - x
    distance = distance.add(delta * delta)
  }
  {
    units: base,
    paid,
    status: self.audit(paid),
    squared_distance: distance.value(),
  }
}
