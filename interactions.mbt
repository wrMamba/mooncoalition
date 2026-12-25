///|
/// Transform exact decimal ticks when all stages are representable. A
/// high-order dividend can be much larger than any of the input prices.
fn transform(
  input : Array[Double],
  size : Int32,
  sign : Double,
  scale : Double,
) -> Array[Double] {
  let data = input.map(x => ticks(x, scale))
  for i in 0..<size {
    let bit = 1 << i
    for mask in 1..<data.length() {
      if (mask & bit) != 0 {
        data[mask] += sign * data[mask ^ bit]
        if scale > 0.0 && data[mask].abs() > TICK_LIMIT {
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
/// Pure interactions indexed by coalition. Invert the subset-sum transform
/// by subtracting one dimension at a time.
pub fn Game::dividends(self : Game) -> Array[Double] {
  transform(self.values, self.size, -1.0, decimal_grid(self.values))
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
  let values = transform(delta, size, 1.0, decimal_grid(delta))
  game(kind, size, values)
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
  let reach = Array::make(self.grand + 1, 0.0)
  reach[self.grand] = 1.0
  let sums = subset_sums(weights)
  let result = Array::make(self.size, 0.0)
  let compensation = Array::make(self.size, 0.0)
  for offset in 0..<self.grand {
    let mask = self.grand - offset
    let rate = reach[mask] / sums[mask]
    for i in 0..<self.size {
      if (mask & (1 << i)) == 0 {
        continue
      }
      let rest = mask ^ (1 << i)
      reach[rest] += rate * weights[i]
      let marginal = self.values[mask] - self.values[rest]
      let contribution = rate * marginal * weights[i]
      let y = contribution - compensation[i]
      let next = result[i] + y
      compensation[i] = next - result[i] - y
      result[i] = next
    }
  }
  result
}
