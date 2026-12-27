///|
#derive(Debug)
pub struct Interval {
  low : Double
  high : Double
  lower_group : Int32
  upper_group : Int32
}

///|
/// Subtract t from the first share and add t to the second. Negative t is allowed.
pub fn Game::transfer(
  self : Game,
  allocation : Array[Double],
  donor : Int32,
  recipient : Int32,
) -> Interval? raise Problem {
  ignore(self.mask([donor, recipient]))
  let gaps = self.excesses(allocation)
  if gaps[self.grand].abs() > 0.0000001 {
    raise Unbalanced
  }
  let a = 1 << donor
  let b = 1 << recipient
  let mut low = -1.0e20
  let mut high = 1.0e20
  let mut lower_group = 0
  let mut upper_group = 0
  for group in 1..<self.grand {
    let in_a = (group & a) != 0
    let in_b = (group & b) != 0
    if in_a == in_b {
      // A fixed violation cannot be repaired by any transfer. Only
      // tolerate arithmetic noise on the scale of this coalition.
      if gaps[group] > 0.0 {
        let mut magnitude = self.values[group].abs()
        for i, x in allocation {
          if (group & (1 << i)) != 0 {
            magnitude = magnitude.max(x.abs())
          }
        }
        if gaps[group] > endpoint_error(magnitude) ||
          decimal_grid(allocation, extra=[self.values[group]]) > 0.0 {
          return None
        }
      }
      continue
    }
    let slope = if in_a { self.direction() } else { -self.direction() }
    let limit = -gaps[group] / slope
    if slope > 0.0 && limit < high {
      high = limit
      upper_group = group
    }
    if slope < 0.0 && limit > low {
      low = limit
      lower_group = group
    }
  }
  if (self.size > 2 || high - low <= 1.0e-7) &&
    !self.decimal_overlap(allocation, a, b) {
    return None
  }
  if low > high {
    // Estimate cancellation only from the two binding coalitions. Prefer
    // the endpoint computed at smaller scale, then check the actual split.
    let scale = fn(group : Int32, bound : Double) {
      // An unchanged singleton has an exact zero bound, regardless of
      // its balance. It contributes no uncertainty to the opposite bound.
      if bound == 0.0 && (group == a || group == b) {
        return 0.0
      }
      let mut size = self.values[group].abs().max(bound.abs())
      for i, x in allocation {
        if (group & (1 << i)) != 0 {
          size = size.max(x.abs())
        }
      }
      size
    }
    let left = scale(lower_group, low)
    let right = scale(upper_group, high)
    if low - high > endpoint_error(left.max(right)) {
      return None
    }
    let t = if left < right { low } else { high }
    let point = allocation.copy()
    point[donor] -= t
    point[recipient] += t
    if !self.feasible(point, 0.0) {
      return None
    }
    low = t
    high = t
  }
  Some({ low, high, lower_group, upper_group, })
}

///|
/// Two limits can round to the very same transfer even though their
/// decimal constraints do not intersect. Compare those bounds before
/// division, including ties, without applying the audit allowance. Other
/// inputs still use the cancellation check for computed complements.
fn Game::decimal_overlap(
  self : Game,
  allocation : Array[Double],
  a : Int32,
  b : Int32,
) -> Bool {
  let (scale, complete) = amount_scale(allocation, self.values)
  // An unrelated large price may put the common tick count outside
  // the integer range. Lift each independently resolvable constraint
  // instead, keeping its low ticks through the bound comparison.
  fn amount(x : Double) -> Sum? {
    if complete {
      Some(lifted(x, scale, complete=true))
    } else if decimal_grid([x]) > 0.0 {
      Some(contract_term(x, scale))
    } else {
      None
    }
  }
  let sums : Array[Sum?] = [Some(Sum::zero())]
  for x in allocation {
    let width = sums.length()
    let term = amount(x)
    for i in 0..<width {
      sums.push(
        if term is Some(part) {
          sums[i].map(s => s.merge(part))
        } else {
          None
        },
      )
    }
  }
  let mut low : Sum? = None
  let mut high : Sum? = None
  for group in 1..<self.grand {
    let donor = (group & a) != 0
    guard sums[group] is Some(sum) else { continue }
    guard amount(self.values[group]) is Some(quote) else { continue }
    let gap = sum.add_multiple(quote, -1.0)
    if donor == ((group & b) != 0) {
      if -self.direction() * gap.value() > 0.0 {
        return false
      }
      continue
    }
    let limit = if donor { gap } else { Sum::zero().add(-gap.hi).add(-gap.lo) }
    if donor == (self.kind == Cost) {
      if low is Some(prev) && limit.add(-prev.hi).add(-prev.lo).value() <= 0.0 {
        continue
      }
      low = Some(limit)
    } else {
      if high is Some(prev) && limit.add(-prev.hi).add(-prev.lo).value() >= 0.0 {
        continue
      }
      high = Some(limit)
    }
    if low is Some(l) &&
      high is Some(h) &&
      l.add(-h.hi).add(-h.lo).value() > 0.0 {
      return false
    }
  }
  true
}
