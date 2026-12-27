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
  // The optimizer and the region at its returned epsilon must use the
  // very same price equations, even for a basis with a different grid.
  let scale = solver_scale(self.values, [])
  let prices = self.bounds(0.0, scale)
  let mut best = 1.0e30
  let mut answer = []
  let mut lower_bound = -1.0e30
  combinations(self.grand - 1, self.size, fn(active) {
    let budget = self.normal(self.grand)
    budget.push(0.0)
    let rhs = [prices[self.grand]]
    let rows = [budget]
    for mask in active {
      let row = self.normal(mask)
      row.push(self.direction())
      rhs.push(prices[mask])
      rows.push(row)
    }
    guard solve(rows, rhs~, scale~, dual_sign=self.direction()) is Some(point) else {
      return
    }
    guard point.pop() is Some(objective) else { return }
    // Every dual-feasible basis bounds the minimum, even if its own
    // allocation is infeasible or a rounded tie with an earlier basis.
    lower_bound = lower_bound.max(objective)
    if objective >= best {
      return
    }
    // Score the allocation itself. The audit tolerance must not lower
    // the objective of a basis that violates a different constraint.
    let (scale, complete) = amount_scale(point, self.values)
    let sums = subset_totals(point, scale, complete~)
    if sums[self.grand].less_quote(self.total(), scale, complete~).abs() >
      0.0000001 {
      return
    }
    let mut worst = -1.0e30
    for mask in 1..<self.grand {
      let excess = -self.direction() *
        sums[mask].less_quote(self.values[mask], scale, complete~)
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
  // The maximum dual objective is the optimum. The rounded allocation
  // may have a larger reported excess by an ulp of a *coordinate*;
  // feeding it back as slack creates spurious faces of the least core.
  best = lower_bound
  let gaps = self.relaxed_gaps(answer, best)
  let binding = []
  for mask in 1..<self.grand {
    if gaps[mask].abs() <= 0.0000001 {
      binding.push(mask)
    }
  }
  { epsilon: best, allocation: answer, binding, }
}
