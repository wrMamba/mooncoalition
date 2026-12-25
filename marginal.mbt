///|
/// How adding one player affects a group, in native units.
#derive(Debug)
pub struct Marginal {
  minimum : Double
  maximum : Double
  smallest_at : Int32
  largest_at : Int32
}

///|
pub fn Game::marginal_range(
  self : Game,
  player : Int32,
) -> Marginal raise Problem {
  if player < 0 || player >= self.size {
    raise InvalidMember(player)
  }
  let bit = 1 << player
  let mut smallest_at = 0
  let mut largest_at = 0
  let mut minimum = self.values[bit]
  let mut maximum = minimum
  for mask in 1..<self.grand {
    if (mask & bit) != 0 {
      continue
    }
    let delta = amount_add(self.values[mask | bit], -self.values[mask])
    if delta < minimum {
      minimum = delta
      smallest_at = mask
    }
    if delta > maximum {
      maximum = delta
      largest_at = mask
    }
  }
  { minimum, maximum, smallest_at, largest_at, }
}

///|
/// A violating increasing-returns square in benefit coordinates.
#derive(Debug)
pub struct Square {
  base : Int32
  first : Int32
  second : Int32
  gap : Double
}

///|
/// Returns None for supermodular benefits or submodular costs within tolerance.
pub fn Game::convexity_witness(self : Game) -> Square? {
  let sign = self.direction()
  let grid = decimal_grid(self.values, limit=TICK_LIMIT / 4.0)
  for i in 0..<self.size {
    let a = 1 << i
    for j in (i + 1)..<self.size {
      let b = 1 << j
      let remaining = self.grand ^ (a | b)
      let mut base = remaining
      while true {
        let x = self.values[base | a]
        let y = self.values[base | b]
        let z = self.values[base]
        let w = self.values[base | a | b]
        // Other coalitions may have been computed at a different precision.
        let scale = if grid == 0.0 {
          decimal_grid([x, y, z, w], limit=TICK_LIMIT / 4.0)
        } else {
          grid
        }
        let difference = if scale == 0.0 {
          Sum::zero().add(x).add(y).add(-z).add(-w).value()
        } else {
          (
            ticks(x, scale) +
            ticks(y, scale) -
            ticks(z, scale) -
            ticks(w, scale)
          ) /
          scale
        }
        let gap = sign * difference
        if gap > 0.0000001 {
          return Some({ base, first: i, second: j, gap, })
        }
        if base == 0 {
          break
        }
        base = (base - 1) & remaining
      }
    }
  }
  None
}

///|
/// Allocate incremental amounts along one entry order, indexed by player id.
pub fn Game::serial(
  self : Game,
  order : Array[Int32],
) -> Array[Double] raise Problem {
  check_length(order.length(), self.size)
  ignore(self.mask(order))
  let result = Array::make(self.size, 0.0)
  let mut current = 0
  for player in order {
    let next = current | (1 << player)
    result[player] = amount_add(self.values[next], -self.values[current])
    current = next
  }
  result
}
