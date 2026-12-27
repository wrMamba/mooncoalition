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
    proof.groups.is_empty() {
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
  // Compare incidence in common integer masses whenever possible. A
  // small imbalance in normalized weights can be worth many monetary
  // ulps when the budget is large; it is not a valid dual certificate.
  if !proof.weights.all(w => w >= 0.0 && w <= 1.0) {
    return false
  }
  let den = rational_grid(proof.weights)
  let exposure = Array::make(self.size, Sum::zero())
  let mut sum = Sum::zero()
  let quotes = []
  for k, group in proof.groups {
    let w = ticks(proof.weights[k], den)
    if group <= 0 || group >= self.grand {
      return false
    }
    sum = sum.add(w)
    // A zero-mass row still needs a valid index but contributes no price.
    quotes.push(if w == 0.0 { 0.0 } else { self.values[group] })
    for i in 0..<self.size {
      if (group & (1 << i)) != 0 {
        exposure[i] = exposure[i].add(w)
      }
    }
  }
  if sum.add(-den.max(1.0)).value() != 0.0 {
    return false
  }
  for x in exposure {
    if x.add(-exposure[0].hi).add(-exposure[0].lo).value() != 0.0 {
      return false
    }
  }
  // Use common integer masses for exactly round-tripping fractions. In
  // particular, do not round each third before subtracting the budget.
  let grid = decimal_grid(quotes, extra=[self.total(), epsilon])
  let complete = grid > 0.0
  let scale = if complete {
    grid
  } else {
    solver_scale(quotes, [self.total(), epsilon])
  }
  let decimal = complete ||
    (
      quotes.all(separate_grid) &&
      separate_grid(self.total()) &&
      separate_grid(epsilon)
    )
  fn term(x : Double) -> Sum {
    if decimal {
      contract_term(x, scale)
    } else {
      wide_product(x, scale)
    }
  }
  let total = term(self.total())
  let mut net = Sum::zero()
  for k, quote in quotes {
    let mut gap = term(quote)
    if (proof.groups[k] & 1) != 0 {
      gap = gap.add(-total.hi).add(-total.lo)
    }
    net = net.add_multiple(gap, ticks(proof.weights[k], den))
  }
  // Subtract the claimed optimum before reducing the common unit. Both
  // sides of the tolerance boundary can be lost in a rounded large bound.
  let mass = den.max(1.0)
  let error = net.add_multiple(term(epsilon), -self.direction() * mass)
  let gap = error.quotient(scale * mass)
  if decimal || den == 0.0 {
    return gap.abs() <= 0.0000001
  }
  let mut offset = OffsetSum::zero().charge(
    epsilon,
    scale,
    factor=-self.direction() * mass,
  )
  for k, quote in quotes {
    let w = ticks(proof.weights[k], den)
    offset = offset.charge(quote, scale, factor=w)
    if (proof.groups[k] & 1) != 0 {
      offset = offset.charge(-self.total(), scale, factor=w)
    }
  }
  offset.resolve(scale, gap, divisor=mass).abs() <= 0.0000001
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
  let gaps = self.relaxed_gaps(result.allocation, result.epsilon)
  let active = []
  for mask in 1..<self.grand {
    if gaps[mask].abs() <= 0.0000001 {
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
