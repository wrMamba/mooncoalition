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
  let mut weighted = 0.0
  for k, group in proof.groups {
    let w = proof.weights[k]
    if group <= 0 || group >= self.grand || !(w >= 0.0 && w <= 1.0) {
      return false
    }
    sum += w
    weighted += w * self.values[group]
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
  let bound = self.direction() * (weighted - exposure[0] * self.total())
  (bound - epsilon).abs() <= 0.0000001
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
    if (gaps[mask] - result.epsilon).abs() <= 0.0000001 {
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
      row.push(0.0)
      rows.push(row)
    }
    rows.push(Array::make(self.size + 1, 1.0))
    guard solve(rows) is Some(weights) else { return }
    for j, w in weights {
      if w.abs() < 1.0e-14 {
        weights[j] = 0.0
      }
    }
    let proof = { groups, weights, }
    if self.verify(result.allocation, result.epsilon, proof) {
      found = Some(proof)
    }
  })
  guard found is Some(proof) else { raise NumericalFailure }
  proof
}
