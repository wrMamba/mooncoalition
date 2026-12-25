///|
/// The least possible maximum proper-coalition excess over all budget splits.
/// A negative optimum measures strict stability margin.
#derive(Debug)
pub struct LeastCore {
  epsilon : Double
  allocation : Array[Double]
  binding : Array[Int32]
}

///|
/// Use a free epsilon coordinate and one budget equation. Individual
/// rationality is relaxed along with all other proper-coalition constraints.
pub fn Game::least_core(self : Game) -> LeastCore raise Problem {
  if self.size > 5 {
    raise InvalidSize(self.size)
  }
  // An inactive repeating quote must not perturb elimination of a
  // decimal basis. Normalize each solution before comparing objectives.
  let common = decimal_grid(self.values, limit=1.0e13)
  let mut best = 1.0e30
  let mut answer = []
  combinations(self.grand - 1, self.size, fn(active) {
    let scale = if common > 0.0 {
      common
    } else {
      decimal_grid(
        active.map(m => self.values[m]),
        extra=[self.total()],
        limit=1.0e13,
      )
    }
    let budget = self.equation(self.grand, None, scale~)
    budget.insert(self.size, 0.0)
    let rows = [budget]
    for mask in active {
      let row = self.equation(mask, None, scale~)
      row.insert(self.size, self.direction())
      rows.push(row)
    }
    guard solve(rows) is Some(point) else { return }
    guard point.pop() is Some(e) else { return }
    let objective = e / scale.max(1.0)
    if objective >= best {
      return
    }
    if scale > 1.0 {
      for i in 0..<self.size {
        point[i] /= scale
      }
    }
    // Score the allocation itself. The audit tolerance must not lower
    // the objective of a basis that violates a different constraint.
    let sums = subset_totals(point)
    if sums[self.grand].credit(-self.total()).value().abs() > 0.0000001 {
      return
    }
    let mut worst = -1.0e30
    for mask in 1..<self.grand {
      let excess = -self.direction() *
        sums[mask].credit(-self.values[mask]).value()
      worst = worst.max(excess)
      if worst >= best {
        return
      }
    }
    // A basis on slack constraints can accidentally reproduce the same
    // allocation a few ulps below budget. It is not a feasible LP vertex
    // if its own epsilon is below the maximum excess at that point.
    if worst - objective > geometry_tolerance(point, objective) {
      return
    }
    best = worst
    answer = point
  })
  if answer.is_empty() {
    raise NumericalFailure
  }
  let gaps = self.excesses(answer)
  let binding = []
  for mask in 1..<self.grand {
    if amount_add(gaps[mask], -best).abs() <= 0.0000001 {
      binding.push(mask)
    }
  }
  { epsilon: best, allocation: answer, binding, }
}
