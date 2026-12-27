///|
/// Positive excess is an incentive to leave. Report the first maximum in mask order.
#derive(Debug)
pub struct Audit {
  residual : Double
  worst : Int32
  maximum : Double
  blockers : Array[Int32]
  tight : Array[Int32]
  stable : Bool
}

///|
fn Game::direction(self : Game) -> Double {
  match self.kind {
    Cost => -1.0
    Benefit => 1.0
  }
}

///|
/// Lift each share independently before forming a subset. Keep its common
/// unit until AFTER subtracting the quote, including when only the final
/// difference fits the decimal grid. Scale zero requests plain binary sums.
fn subset_totals(
  xs : Array[Double],
  scale : Double,
  complete~ : Bool = false,
  money~ : Bool = false,
) -> Array[Sum] {
  sum_subsets(
    xs.map(x => {
      if scale == 0.0 {
        Sum::zero().add(x)
      } else {
        lifted(x, scale, complete~, money~)
      }
    }),
  )
}

///|
fn sum_subsets(terms : Array[Sum]) -> Array[Sum] {
  let out = [Sum::zero()]
  for term in terms {
    let width = out.length()
    for k in 0..<width {
      out.push(out[k].add(term.hi).add(term.lo))
    }
  }
  out
}

///|
fn Sum::less_quote(
  self : Sum,
  quote : Double,
  scale : Double,
  complete~ : Bool = false,
  money~ : Bool = false,
) -> Double {
  self
  .add_multiple(lifted(quote, scale, complete~, money~), -1.0)
  .quotient(scale)
}

///|
fn subset_sums(xs : Array[Double]) -> Array[Double] {
  subset_totals(xs, 0.0).map(x => x.value())
}

///|
fn Game::check_allocation(
  self : Game,
  allocation : Array[Double],
) -> Unit raise Problem {
  check_length(allocation.length(), self.size)
  for i, x in allocation {
    if !(x >= -100000000.0 && x <= 100000000.0) {
      raise InvalidAmount(i)
    }
  }
}

///|
/// Includes the empty and grand coalitions for convenient table indexing.
pub fn Game::excesses(
  self : Game,
  allocation : Array[Double],
) -> Array[Double] raise Problem {
  self.relaxed_gaps(allocation, 0.0)
}

///|
fn Game::relaxed_gaps(
  self : Game,
  allocation : Array[Double],
  epsilon : Double,
) -> Array[Double] raise Problem {
  self.check_allocation(allocation)
  self.measured_gaps(allocation, epsilon)
}

///|
/// Cancellation can make a nonzero low part exactly representable in
/// the final subtotal. Test the remainder, not the low part alone.
fn Sum::fits_double(self : Sum) -> Bool {
  self.lo == 0.0 || self.add(-self.value()).value() == 0.0
}

///|
/// Two shares can have a fine opposite offset but an exactly payable
/// subtotal. Recover that amount only when no binary residue is lost.
fn Sum::exact_charge(self : Sum) -> Bool {
  exact_dyadic(self.value()) && self.fits_double()
}

///|
/// With an independently resolvable cap, a share needs one distinct
/// representation per tick, not an extra half-tick for rounding the
/// difference. The difference is formed in compensated ticks below.
fn share_grid(x : Double) -> Bool {
  let d = decimal_grid([x])
  return d > 0.0 && (next_above(x.abs()) - x.abs()) * d < 1.0
}

///|
/// The budget is an equality involving only the total and the supplied
/// allocation. A loose quote or a change of relaxation cannot affect it.
fn budget_gap(allocation : Array[Double], budget : Double) -> Double {
  let grid = decimal_grid(allocation, extra=[budget])
  let complete = grid > 0.0
  if !complete && separate_grid(budget) {
    let mut unscaled = Sum::zero()
    let prices = []
    for x in allocation {
      if (separate_grid(x) || (on_amount_grid(budget) && share_grid(x))) &&
        !exact_dyadic(x) {
        prices.push(x)
      } else {
        unscaled = unscaled.add(x)
      }
    }
    // Keep an exact binary subtotal separate from the individually
    // payable amounts. Including the budget in a single tick count
    // could overflow the exact integer range even for a whole budget.
    if unscaled.exact_charge() {
      let scale = solver_scale(prices, [budget])
      let sum = prices.fold(init=wide_product(unscaled.value(), scale), (s, x) => {
        s.merge(contract_term(x, scale))
      })
      if sum.quotient(scale) == budget &&
        !allocation.any(x => x != 0.0 && budget + x == budget) {
        return 0.0
      }
      return sum
        .add_multiple(contract_term(budget, scale), -1.0)
        .quotient(scale)
    }
  }
  let binary = !complete && binary_allocation(allocation)
  let scale = if complete {
    grid
  } else if binary {
    1.0
  } else {
    solver_scale(allocation, [budget])
  }
  let separate = !complete &&
    !binary &&
    allocation.all(separate_grid) &&
    separate_grid(budget)
  fn term(x : Double) -> Sum {
    if separate || complete {
      contract_term(x, scale)
    } else {
      wide_product(x, scale)
    }
  }
  let sum = allocation.fold(init=Sum::zero(), (s, x) => {
    s.add_multiple(term(x), 1.0)
  })
  if sum.quotient(scale) == budget &&
    !allocation.any(x => x != 0.0 && budget + x == budget) {
    return 0.0
  }
  let gap = sum.add_multiple(term(budget), -1.0).quotient(scale)
  if complete || binary || separate {
    gap
  } else {
    allocation
    .fold(init=OffsetSum::zero().charge(-budget, scale), (s, x) => {
      s.charge(x, scale)
    })
    .resolve(scale, gap)
  }
}

///|
/// Common decimal ticks for one subset. A missing grid stays missing;
/// the largest amount and finest unit can come from different members.
priv struct ShareGrid {
  unit : Double
  peak : Double
}

///|
fn ShareGrid::of(x : Double) -> ShareGrid {
  { unit: decimal_grid([x]), peak: x.abs(), }
}

///|
fn ShareGrid::merge(self : ShareGrid, other : ShareGrid) -> ShareGrid {
  let unit = self.unit.max(other.unit)
  let peak = self.peak.max(other.peak)
  if self.unit == 0.0 || other.unit == 0.0 || unit * peak > LINEAR_LIMIT {
    { unit: 0.0, peak, }
  } else {
    { unit, peak, }
  }
}

///|
fn Game::measured_gaps(
  self : Game,
  allocation : Array[Double],
  epsilon : Double,
) -> Array[Double] {
  let sign = -self.direction()
  // Use a fixed unit for storage, not for rounding. Each subset chooses
  // its grid from its members, the relaxation and the posted contract.
  let scale = 1.0e12
  let sums = subset_totals(allocation, 0.0)
  let precise = sum_subsets(allocation.map(x => contract_term(x, scale)))
  let slack = contract_term(sign * epsilon, scale)
  let grids = [ShareGrid::of(epsilon)]
  let separate_slack = separate_grid(epsilon)
  let mut off_grid = if separate_slack { 0 } else { self.grand }
  let mut fine = 0
  let mut binary_shares = 0
  let mut dyadic_shares = 0
  let mut long = 0
  for j, x in allocation {
    let term = ShareGrid::of(x)
    let width = grids.length()
    for k in 0..<width {
      grids.push(grids[k].merge(term))
    }
    if !separate_grid(x) {
      fine = fine | (1 << j)
    }
    if binary_grid(x) {
      binary_shares = binary_shares | (1 << j)
      if exact_dyadic(x) {
        dyadic_shares = dyadic_shares | (1 << j)
      }
    }
    if !share_grid(x) {
      off_grid = off_grid | (1 << j)
    }
    if !on_amount_grid(x) {
      long = long | (1 << j)
    }
  }
  let gaps = Array::makei(sums.length(), i => {
    if i == self.grand {
      return sign * budget_gap(allocation, self.total())
    }
    let cap = self.values[i]
    if i == 0 {
      return sign * (sums[i].value() - cap)
    }
    let binary = (i & binary_shares) == i
    let mut unpriced = i & off_grid
    if (i & fine) != 0 && !on_amount_grid(cap) {
      unpriced = unpriced | (i & fine)
    }
    // Preserve exact binary offsets even when the other players switch
    // between binary and decimal payments.
    let dyadic = (i & dyadic_shares) == i && (i & long) != 0
    if dyadic {
      unpriced = unpriced | (i & long)
    }
    // Complementary quotes that exactly exhaust the budget pin one
    // binary price if only one side round-trips. Never inspect the
    // complement's allocation to decide this.
    let other = self.values[self.grand ^ i]
    let pinned = binary &&
      (i & fine) != 0 &&
      !separate_grid(cap) &&
      Sum::zero().add(cap).add(other).add(-self.total()).value() == 0.0 &&
      decimal_grid([other]) == 0.0
    let common = !dyadic &&
      !pinned &&
      grids[i].merge(ShareGrid::of(cap)).unit > 0.0
    if common || (unpriced == 0 && separate_grid(cap)) {
      return sign *
        precise[i]
        .add_multiple(slack, -1.0)
        .add_multiple(contract_term(cap, scale), -1.0)
        .quotient(scale)
    }
    // A single dyadic payment and a split of it (including a zero share)
    // must give the same difference against an independently payable cap.
    let missing = unpriced | (i & dyadic_shares)
    if unpriced != 0 &&
      separate_slack &&
      sums[missing].exact_charge() &&
      (missing != i || on_amount_grid(sums[missing].value())) &&
      separate_grid(cap) {
      return sign *
        precise[i ^ missing]
        .merge(wide_product(sums[missing].value(), scale))
        .add_multiple(slack, -1.0)
        .add_multiple(contract_term(cap, scale), -1.0)
        .quotient(scale)
    }
    // A coalition can have an exact binary subtotal even if its members
    // do not individually lie on a decimal grid.
    if binary && sums[i].fits_double() {
      let total = sums[i].value()
      let d = decimal_grid([total, cap, epsilon])
      if d > 0.0 &&
        (
          on_amount_grid(total) ||
          (exact_dyadic(total) && decimal_grid([cap]) >= decimal_grid([total]))
        ) {
        return sign *
          Sum::zero()
          .add(ticks(total, d))
          .add(-ticks(cap, d))
          .add(-ticks(sign * epsilon, d))
          .quotient(d)
      }
    }
    let gap = sums[i].add(-sign * epsilon).add(-cap).value()
    if (i & long) != 0 && !dyadic && (!binary || grids[i].unit > 0.0) {
      // Both partial sums are already in the subset tables. Only
      // combine them after cancelling any matching long quote.
      let offset : OffsetSum = {
        long: sums[i & long],
        short: precise[i & (self.grand ^ long)],
        raw_short: sums[i & (self.grand ^ long)],
      }
      sign *
      offset
      .charge(-sign * epsilon, scale)
      .charge(-cap, scale)
      .resolve(scale, gap)
    } else {
      sign * gap
    }
  })
  gaps
}

///|
/// Budget residual is allocated minus target, regardless of preference direction.
pub fn Game::audit(
  self : Game,
  allocation : Array[Double],
) -> Audit raise Problem {
  let gaps = self.excesses(allocation)
  let blockers = []
  let tight = []
  let mut worst = 1
  for i in 1..<self.grand {
    if gaps[i] > gaps[worst] {
      worst = i
    }
    if gaps[i] > 0.0000001 {
      blockers.push(i)
    }
    if gaps[i].abs() <= 0.0000001 {
      tight.push(i)
    }
  }
  let residual = -self.direction() * gaps[self.grand]
  {
    residual,
    worst,
    maximum: gaps[worst],
    blockers,
    tight,
    stable: residual.abs() <= 0.0000001 && blockers.is_empty(),
  }
}
