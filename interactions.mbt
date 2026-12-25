///|
/// Pure interactions indexed by coalition. Invert the subset-sum transform
/// in place, subtracting one dimension at a time.
pub fn Game::dividends(self : Game) -> Array[Double] {
  let delta = self.values.copy()
  for i in 0..<self.size {
    let bit = 1 << i
    for mask in 1..<=self.grand {
      if (mask & bit) != 0 {
        delta[mask] -= delta[mask ^ bit]
      }
    }
  }
  delta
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
  let values = delta.copy()
  for i in 0..<size {
    let bit = 1 << i
    for mask in 1..<width {
      if (mask & bit) != 0 {
        values[mask] += values[mask ^ bit]
      }
    }
  }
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
