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
      if gaps[group] > 0.0000001 {
        return None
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
  if low > high {
    if !roundoff_equal(low, high) {
      return None
    }
    high = low
  }
  Some({ low, high, lower_group, upper_group, })
}
