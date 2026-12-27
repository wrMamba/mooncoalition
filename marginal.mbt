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
  let grid = posted_grid(self.values, [])
  let shared = self.shared_with(bit)
  let mut smallest_at = 0
  let mut largest_at = 0
  let mut minimum = self.values[bit]
  let mut maximum = minimum
  for mask in 1..<self.grand {
    if (mask & bit) != 0 {
      continue
    }
    let delta = self.increment(mask, bit, shared & mask, grid)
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
  let grid = decimal_grid(self.values)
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
        // Each tick count can use the full grid: carry the low bits if
        // the four-term intermediate sum needs more than 53 bits.
        let difference = if grid > 0.0 {
          Sum::zero()
          .add(ticks(x, grid))
          .add(ticks(y, grid))
          .add(-ticks(z, grid))
          .add(-ticks(w, grid))
          .quotient(grid)
        } else {
          // Irrelevant prices must not change the grid of a square.
          let (scale, complete) = amount_scale([x, y, z, w], [])
          if !complete && [x, y, z, w].all(separate_grid) {
            contract_term(x, scale)
            .add_multiple(contract_term(y, scale), 1.0)
            .add_multiple(contract_term(z, scale), -1.0)
            .add_multiple(contract_term(w, scale), -1.0)
            .quotient(scale)
          } else if complete {
            Sum::zero()
            .add(ticks(x, scale))
            .add(ticks(y, scale))
            .add(-ticks(z, scale))
            .add(-ticks(w, scale))
            .quotient(scale)
          } else {
            let raw = Sum::zero().add(x).add(y).add(-z).add(-w).value()
            OffsetSum::zero()
            .charge(x, scale)
            .charge(y, scale)
            .charge(-z, scale)
            .charge(-w, scale)
            .resolve(scale, raw)
          }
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
  let mut mask = 0
  let path = order.map(player => {
    mask = mask | (1 << player)
    self.values[mask]
  })
  let grid = posted_grid(path, [])
  mask = 0
  for player in order {
    let bit = 1 << player
    result[player] = self.increment(
      mask,
      bit,
      self.shared_with(bit) & mask,
      grid,
    )
    mask = mask | bit
  }
  result
}
