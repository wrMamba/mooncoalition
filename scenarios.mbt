///|
/// Restrict a game to a list of players. List order defines new bit positions.
pub fn Game::restrict(self : Game, order : Array[Int32]) -> Game raise Problem {
  ignore(capacity(order.length()))
  ignore(self.mask(order))
  let expand = [0]
  for i in order {
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | (1 << i))
    }
  }
  self.remap_orders(order.length(), expand)
}

///|
/// Fix the participation of a group and price the incremental game for the rest.
/// Original ids of the remaining players are returned in the new order.
pub fn Game::conditional(
  self : Game,
  fixed : Int32,
) -> (Array[Int32], Game) raise Problem {
  ignore(self.amount(fixed))
  let order = self.members(self.grand ^ fixed)
  ignore(capacity(order.length()))
  let expand = [fixed]
  for i in order {
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | (1 << i))
    }
  }
  (order, self.remap_orders(order.length(), expand))
}

///|
/// Treat disjoint teams as indivisible players. Every original member must appear.
pub fn Game::quotient(self : Game, teams : Array[Int32]) -> Game raise Problem {
  ignore(capacity(teams.length()))
  let expand = [0]
  let mut covered = 0
  for team in teams {
    if team <= 0 || team > self.grand || (covered & team) != 0 {
      raise InvalidMask(team)
    }
    covered = covered | team
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | team)
    }
  }
  if covered != self.grand {
    raise InvalidMask(covered)
  }
  self.remap_orders(teams.length(), expand)
}

///|
/// Apply the same membership change to each outstanding invoice. Otherwise
/// even a permutation could lose the match between a bill and its credit.
fn Game::remap_orders(
  self : Game,
  size : Int32,
  expand : Array[Int32],
) -> Game raise Problem {
  let result = self.remap_prices(size, expand)
  if self.bills.is_empty() {
    return result
  }
  let bills = []
  for (line, n) in self.bills {
    let bill = line.remap_prices(size, expand) catch {
      // The incremental quote for an individual line can exceed the
      // public limit while the total is still in range.
      InvalidAmount(_) => return result
      e => raise e
    }
    if bill.values.any(x => x != 0.0) {
      bills.push((bill, n))
    }
  }
  { ..result, bills, }
}

///|
fn Game::remap_prices(
  self : Game,
  size : Int32,
  expand : Array[Int32],
) -> Game raise Problem {
  let fixed = expand[0]
  let values = expand.map(m => self.values[m])
  if fixed != 0 {
    let grid = posted_grid(values, [])
    let shared = self.shared_with(fixed)
    for i, mask in expand {
      let group = mask ^ fixed
      values[i] = self.increment(fixed, group, shared & group, grid)
    }
  }
  let g = game(self.kind, size, values)
  // A prepaid tier is a difference of original quotes, not a new price.
  // Keep both terms for later combinations, even on a literal schedule.
  let pool = if fixed != 0 &&
    self.kind == Cost &&
    self.pooled is None &&
    self.values.all(x => x >= 0.0) {
    self.quoted_model().pooled
  } else {
    self.pooled
  }
  let result = g.with_pool(pool.map(p => p.remap(size, expand)))
  // A prepaid component also cancels on the original price grid. Carry
  // it only if every quoted increment is exactly the translated tick
  // difference, including after any earlier changes of membership.
  let mut component_grid = self.component_grid
  if fixed != 0 && component_grid > 0.0 {
    let paid = ticks(self.values[fixed], component_grid)
    for i, mask in expand {
      let net = ticks(self.values[mask], component_grid) - paid
      if net.abs() > TICK_LIMIT || net / component_grid != values[i] {
        component_grid = 0.0
        break
      }
    }
  }
  // Rebase a signed adjustment on the same original singletons as the
  // invoice it offsets. A joint buyer may take over a former group row;
  // treating it as a freshly quoted single can invent a shared discount.
  // A permutation of a literal quote is still the same literal quote.
  // Do not convert its common price grid into independently lifted lines.
  if pool is Some(_) ||
    (fixed == 0 && size == self.size && self.credits.is_empty()) {
    return { ..result, component_grid, }
  }
  let batch = self.invoice_pool().remap(size, expand)
  { ..result, credits: batch.invoice, credit_net: batch.base, component_grid, }
}
