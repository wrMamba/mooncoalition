///|
/// Weights sum to one. Each player appears with the same total weight.
/// Hence the weighted excess is independent of the efficient allocation.
#derive(Debug)
pub(all) struct Certificate {
  groups : Array[Int32]
  weights : Array[Double]
}

///|
/// Verify an alleged optimizer and a matching lower bound without enumerating
/// bases. Check positivity, normalization, incidence and primal feasibility.
pub fn Game::verify(
  self : Game,
  candidate : Array[Double],
  epsilon : Double,
  proof : Certificate,
) -> Bool {
  if candidate.length() != self.size ||
    proof.groups.length() != proof.weights.length() ||
    proof.groups.is_empty() ||
    proof.groups.length() > self.size {
    return false
  }
  if !(epsilon >= -100000000.0 && epsilon <= 100000000.0) {
    return false
  }
  for x in candidate {
    if !(x >= -100000000.0 && x <= 100000000.0) {
      return false
    }
  }
  if !self.feasible(candidate, epsilon) {
    return false
  }
  let exposure = Array::make(self.size, 0.0)
  let mut sum = 0.0
  let quotes = []
  for k, group in proof.groups {
    let w = proof.weights[k]
    if group <= 0 || group >= self.grand || !(w >= 0.0 && w <= 1.0) {
      return false
    }
    sum += w
    quotes.push(self.values[group])
    for i in 0..<self.size {
      if (group & (1 << i)) != 0 {
        exposure[i] += w
      }
    }
  }
  if (sum - 1.0).abs() > 1.0e-14 {
    return false
  }
  for x in exposure {
    if (x - exposure[0]).abs() > 1.0e-14 {
      return false
    }
  }
  // Use common integer masses for exactly round-tripping fractions. In
  // particular, do not round each third before subtracting the budget.
  let den = mass_scale(proof.weights)
  let scale = decimal_grid(quotes, extra=[self.total()])
  let total = ticks(self.total(), scale)
  let mut net = Sum::zero()
  for k, quote in quotes {
    let mut gap = Sum::zero().add(ticks(quote, scale))
    if (proof.groups[k] & 1) != 0 {
      gap = gap.add(-total)
    }
    net = net.add_multiple(gap, ticks(proof.weights[k], den))
  }
  let bound = self.direction() * net.value() / (scale.max(1.0) * den.max(1.0))
  amount_add(bound, -epsilon).abs() <= 0.0000001
}

///|
/// A basic balance matrix of size <= 5 has |det| <= 5^(5/2) < 56.
/// Never snap a caller's nearby but different weight onto a fraction.
fn mass_scale(weights : Array[Double]) -> Double {
  for d in 1..<=56 {
    let den = d.to_double()
    if weights.all(w => ticks(w, den) / den == w) {
      return den
    }
  }
  decimal_grid(weights)
}

///|
/// Find a balancing distribution supported on the active coalitions. Solve
/// differences versus player zero plus a final probability normalization row.
pub fn Game::certificate(
  self : Game,
  result : LeastCore,
) -> Certificate raise Problem {
  if self.size > 5 {
    raise InvalidSize(self.size)
  }
  let gaps = self.excesses(result.allocation)
  let active = []
  for mask in 1..<self.grand {
    if amount_add(gaps[mask], -result.epsilon).abs() <= 0.0000001 {
      active.push(mask)
    }
  }
  let mut found = None
  combinations(active.length(), self.size, fn(choice) {
    if found is Some(_) {
      return
    }
    let groups = choice.map(k => active[k - 1])
    let rows = []
    for i in 1..<self.size {
      let row = []
      for mask in groups {
        let diff = ((mask >> i) & 1) - (mask & 1)
        row.push(diff.to_double())
      }
      rows.push(row)
    }
    rows.push(Array::make(self.size, 1.0))
    // The RHS is the last unit vector. Read the last inverse column,
    // dividing once per weight rather than at each elimination step.
    guard invert_scaled(rows) is Some(den) else { return }
    let weights = rows.map(row => row[2 * self.size - 1] / den)
    let proof = { groups, weights, }
    if self.verify(result.allocation, result.epsilon, proof) {
      found = Some(proof)
    }
  })
  guard found is Some(proof) else { raise NumericalFailure }
  proof
}
