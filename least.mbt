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
  let mut best = 1.0e30
  let mut answer = []
  combinations(self.grand - 1, self.size, fn(active) {
    let budget = self.normal(self.grand)
    budget.push(0.0)
    budget.push(self.total())
    let rows = [budget]
    for mask in active {
      let row = self.normal(mask)
      row.push(self.direction())
      row.push(self.values[mask])
      rows.push(row)
    }
    guard solve(rows, dual_sign=self.direction()) is Some(point) else { return }
    guard point.pop() is Some(objective) else { return }
    if objective >= best {
      return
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
