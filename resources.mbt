///|
/// A resource incurs its fixed charge once when at least one user joins.
pub(all) struct Resource {
  users : Int32
  fee : Double
}

///|
/// Process one membership bit at a time. Each pair shares the same total
/// fees. Without the bit, keep only prior hits from both halves. With it,
/// every resource in the upper half is hit, including previous matches.
/// No subtraction of a potentially huge unrelated fee is needed.
pub fn shared_cost(
  size : Int32,
  resources : Array[Resource],
) -> Game raise Problem {
  let count = capacity(size)
  let fees = Array::make(count, Sum::zero())
  let mut total = Sum::zero()
  for i, r in resources {
    if r.users <= 0 || r.users >= count {
      raise InvalidMask(r.users)
    }
    if !(r.fee >= 0.0) {
      raise InvalidAmount(i)
    }
    check_amount(r.fee, i)
    total = total.credit(r.fee)
    check_amount(total.value(), i)
    fees[r.users] = fees[r.users].credit(r.fee)
  }
  let values = Array::make(count, Sum::zero())
  for i in 0..<size {
    let bit = 1 << i
    for low in 0..<count {
      if (low & bit) != 0 {
        continue
      }
      let high = low | bit
      let matched = values[low]
      values[low] = matched.merge(values[high])
      values[high] = matched.merge(fees[high])
      fees[low] = fees[low].merge(fees[high])
      fees[high] = fees[low]
    }
  }
  game(Cost, size, values.map(x => x.value()))
}

///|
/// Each user requires a level. The coalition buys the largest level once.
pub fn peak_cost(levels : Array[Double]) -> Game raise Problem {
  ignore(capacity(levels.length()))
  let costs = [0.0]
  for i, level in levels {
    check_amount(level, i)
    if level < 0.0 {
      raise InvalidAmount(i)
    }
    let n = costs.length()
    for mask in 0..<n {
      costs.push(costs[mask].max(level))
    }
  }
  game(Cost, levels.length(), costs)
}
