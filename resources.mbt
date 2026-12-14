///|
/// A resource incurs its fixed charge once when at least one user joins.
pub(all) struct Resource {
  users : Int32
  fee : Double
}

///|
/// Aggregate by user set before a fast subset transform. A coalition avoids
/// exactly those resources whose users all belong to its complement.
pub fn shared_cost(
  size : Int32,
  resources : Array[Resource],
) -> Game raise Problem {
  let count = capacity(size)
  let fees = Array::make(count, 0.0)
  let mut total = 0.0
  for i, r in resources {
    if r.users <= 0 || r.users >= count {
      raise InvalidMask(r.users)
    }
    if !(r.fee >= 0.0) {
      raise InvalidAmount(i)
    }
    total += r.fee
    check_amount(total, i)
    fees[r.users] += r.fee
  }
  for i in 0..<size {
    let bit = 1 << i
    for mask in 0..<count {
      if (mask & bit) != 0 {
        fees[mask] += fees[mask ^ bit]
      }
    }
  }
  let values = [0.0]
  for mask in 1..<count {
    values.push((total - fees[(count - 1) ^ mask]).max(0.0))
  }
  game(Cost, size, values)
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
