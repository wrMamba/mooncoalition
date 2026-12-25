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
/// Compare positive excesses before rounding any individual payment. Each
/// score represents (units * quantum - quote), with the sign folded in.
priv struct BillGap {
  units : Double
  quote : Double
}

///|
/// Split the two factors so cancellation against a quote does not discard
/// the low bits of the product. All inputs here are bounded, finite and
/// either whole counts or a rate >= 0.001 (possibly in decimal ticks).
fn bill_product(n : Double, rate : Double) -> Sum {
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
fn BillGap::difference(
  self : BillGap,
  other : BillGap,
  quantum : Double,
  grid : Double,
  decimal : Bool,
) -> Double {
  // An unrelated non-decimal coalition must not break a decimal tie.
  let scale = if grid == 0.0 && decimal {
    decimal_grid([quantum, self.quote, other.quote])
  } else {
    grid
  }
  bill_product(self.units - other.units, ticks(quantum, scale))
  .add(-ticks(self.quote, scale))
  .add(ticks(other.quote, scale))
  .value()
}

///|
/// The masks have the same number of upward steps. Cancel common terms
/// from the squared distances and divide by the positive factor 2*quantum.
fn closer_bill(
  mask : Int32,
  previous : Int32,
  base : Array[Int32],
  target : Array[Double],
  quantum : Double,
) -> Bool {
  let mut units = 0.0
  let amounts = []
  for i, x in target {
    let bit = 1 << i
    if ((mask ^ previous) & bit) != 0 {
      let sign = if (mask & bit) != 0 { 1.0 } else { -1.0 }
      units += sign * base[i].to_double()
      amounts.push(-sign * x)
    }
  }
  let scale = decimal_grid(amounts, extra=[quantum])
  let mut diff = bill_product(units, ticks(quantum, scale))
  for x in amounts {
    diff = diff.add(ticks(x, scale))
  }
  diff.value() < 0.0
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
  let mut sum = Sum::zero()
  let mut floors = 0.0
  let mut open = 0
  let base = []
  for i, x in target {
    check_amount(x, i)
    sum = sum.credit(x)
    let ratio = x / quantum
    let nearest = (ratio + 0.5).floor()
    let exact = if roundoff_equal(ratio, nearest) { nearest } else { ratio }
    let lower = exact.floor()
    base.push(lower.to_int())
    floors += lower
    if exact > lower {
      open = open | (1 << i)
    }
  }
  if amount_add(sum.value(), -self.total()).abs() > 0.0000001 {
    raise Unbalanced
  }
  let units = (self.total() / quantum + 0.5).floor()
  let scale = decimal_grid([quantum])
  let step = ticks(quantum, scale)
  fn payment(n : Double) -> Double {
    let value = n * step
    if scale != 0.0 && value.abs() <= TICK_LIMIT {
      value / scale
    } else {
      n * quantum
    }
  }
  if amount_add(payment(units), -self.total()).abs() > 0.0000001 {
    raise InvalidQuantum
  }
  let required = (units - floors).to_int()
  if required < 0 || required > population(open) {
    raise NumericalFailure
  }
  let grid = decimal_grid(self.values, extra=[quantum])
  let sign = -self.direction()
  let zero : BillGap = { units: 0.0, quote: 0.0, }
  let mut best = -1
  let mut minimum = zero
  // Coalition counts can exceed Int32, but are exact integers in Double.
  let totals = subset_sums(base.map(x => x.to_double()))
  for mask in 0..<=self.grand {
    if (mask & open) != mask || population(mask) != required {
      continue
    }
    let mut worst = zero
    for group in 1..<self.grand {
      let gap : BillGap = {
        units: sign * (totals[group] + population(group & mask).to_double()),
        quote: sign * self.values[group],
      }
      if gap.difference(worst, quantum, grid, scale != 0.0) > 0.0 {
        worst = gap
      }
    }
    let order = worst.difference(minimum, quantum, grid, scale != 0.0)
    if best < 0 ||
      order < 0.0 ||
      (order == 0.0 && closer_bill(mask, best, base, target, quantum)) {
      best = mask
      minimum = worst
    }
  }
  guard best >= 0 else { raise NumericalFailure }
  let paid = []
  let mut distance = Sum::zero()
  for i, x in target {
    if (best & (1 << i)) != 0 {
      base[i] += 1
    }
    let amount = payment(base[i].to_double())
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
