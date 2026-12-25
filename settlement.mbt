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
  if (sum.value() - self.total()).abs() > 0.0000001 {
    raise Unbalanced
  }
  let units = (self.total() / quantum + 0.5).floor()
  if (units * quantum - self.total()).abs() > 0.0000001 {
    raise InvalidQuantum
  }
  let required = (units - floors).to_int()
  if required < 0 || required > population(open) {
    raise NumericalFailure
  }
  // Construct whole decimal units without a second rounding at payment.
  let scale = decimal_grid([quantum])
  let step = ticks(quantum, scale)
  let mut minimum = 1.0e30
  let mut change = 1.0e30
  let mut best = None
  for mask in 0..<=self.grand {
    if (mask & open) != mask || population(mask) != required {
      continue
    }
    let counts = base.copy()
    let paid = []
    let mut distance = 0.0
    for i in 0..<self.size {
      if (mask & (1 << i)) != 0 {
        counts[i] += 1
      }
      let paid_ticks = counts[i].to_double() * step
      let amount = if paid_ticks.abs() <= TICK_LIMIT {
        paid_ticks / scale.max(1.0)
      } else {
        counts[i].to_double() * quantum
      }
      paid.push(amount)
      let delta = amount - target[i]
      distance += delta * delta
    }
    let status = self.audit(paid)
    let violation = status.maximum.max(0.0)
    if violation < minimum || (violation == minimum && distance < change) {
      minimum = violation
      change = distance
      best = Some({ units: counts, paid, status, squared_distance: distance, })
    }
  }
  guard best is Some(result) else { raise NumericalFailure }
  result
}
