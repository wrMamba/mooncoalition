///|
/// Intersection of stable regions for alternative quote sheets. A common
/// budget is necessary because efficiency is an equality in every scenario.
pub fn Game::robust(self : Game, scenarios : Array[Game]) -> Game raise Problem {
  if scenarios.is_empty() {
    return self
  }
  let values = self.values.copy()
  for scenario in scenarios {
    check_length(scenario.size, self.size)
    if scenario.kind != self.kind {
      raise MixedKinds
    }
    if !roundoff_equal(scenario.total(), self.total()) {
      raise Unbalanced
    }
    for mask in 1..<self.grand {
      let alternative = scenario.values[mask]
      if self.direction() * (alternative - values[mask]) > 0.0 {
        values[mask] = alternative
      }
    }
  }
  let offers = [self] + scenarios
  // A flat cap can match a proper coalition simply because that group
  // already buys the entire order. If the other offers already enforce
  // the cap, its rounded budget is not a second, more precise invoice.
  fn flat_cap(g : Game) -> Bool {
    guard g.pooled is Some(p) &&
      !p.invoice.is_empty() &&
      g.total() == self.total() else {
      return false
    }
    let budget = Fees::line(g.total())
    for m in 1..<=g.grand {
      if g.values[m] != g.total() || !p.invoice[m].difference(budget).is_zero() {
        return false
      }
    }
    true
  }
  let noncaps = offers.filter(g => !flat_cap(g))
  fn redundant() -> Bool {
    if noncaps.length() == offers.length() {
      return false
    }
    let mut stricter = false
    for m in 1..<self.grand {
      if values[m] != self.total() {
        stricter = true
      } else if !noncaps.any(g => g.values[m] == values[m]) {
        return false
      }
    }
    stricter
  }
  // The grand total is a common budget, not a competing quote. A model
  // that loses every proper coalition cannot supply its bill or its lines.
  let candidates = if redundant() { noncaps } else { offers }
  let active = candidates.filter(g => {
    for m in 1..<self.grand {
      if g.values[m] == values[m] {
        return true
      }
    }
    false
  })
  let models = active.filter(g => g.pooled is Some(_) || !g.credits.is_empty())
  let result = game(self.kind, self.size, values)
  if models.is_empty() {
    return result
  }
  // Credits carry the same evidence as resource invoices. If there are
  // only literal batches, compare them against the other posted offers
  // without turning the winning credit into a purchase.
  if models.all(g => g.pooled is None) {
    return result.intersect_models(active)
  }
  // A literal table with the very same (unrounded) budget can impose a
  // tighter cap or floor inside a posted tie. A budget that merely rounds to the
  // same total gives no such evidence about hidden private charges.
  let budget = Fees::line(self.total())
  if models.all(g => {
      g.price(self.grand).difference(budget).amount() == 0.0 &&
      !(g.pooled is Some(p) && p.invoice.is_empty())
    }) {
    for g in active {
      if g.pooled is None && g.credits.is_empty() && g.total() == self.total() {
        let model = g.quoted_model()
        if model.pooled is Some(_) {
          models.push(model)
        }
      }
    }
  }
  if models.length() == 1 && models[0].values == values {
    return models[0]
  }
  result.intersect_models(models)
}

///|
/// Shared fees can stay separate only on a common resource basis.
fn Pool::same_lines(self : Pool, other : Pool) -> Bool {
  if self.lines.length() != other.lines.length() {
    return false
  }
  for i, pair in self.lines {
    let (a, x) = pair
    let (b, y) = other.lines[i]
    if a != b || !x.difference(y).is_zero() {
      return false
    }
  }
  true
}

///|
/// Compare net prices on the standalone basis of the final sheet.
/// Distinct offers can round to the same invoice; break such ties on
/// the unrounded net price, not on scenario order.
fn Game::intersect_models(self : Game, models : Array[Game]) -> Game {
  let literal = models.all(g => g.pooled is None)
  let pools = models.map(g => g.invoice_pool())
  let common = !pools[0].lines.is_empty() &&
    pools.all(p => pools[0].same_lines(p))
  let base = self.invoice_changes()
  let source = Array::make(base.length(), -1)
  // Conditional prices need absolute bills, including singletons. Net-only
  // models and literal offers have no more precise bill than the posted row.
  fn bill(m : Int32, i : Int32) -> Fees {
    if i >= 0 && !pools[i].invoice.is_empty() {
      pools[i].invoice[m]
    } else {
      Fees::line(self.values[m])
    }
  }
  // Choose the standalone bills first. Equal posted prices can hide
  // distinct private fees, even when the shared resource lines coincide.
  for i in 0..<self.size {
    let bit = 1 << i
    for index, g in models {
      if self.values[bit] != g.values[bit] {
        continue
      }
      let prior = source[bit]
      if prior < 0 ||
        self.direction() *
        bill(bit, index).difference(bill(bit, prior)).amount() >
        0.0 {
        source[bit] = index
        base[bit] = pools[index].base[bit]
      }
    }
  }
  // N(S) = bill(S) - sum(singletons). Compute the exact change of basis
  // once per model, not by subtracting two rounded coalition subtotals.
  fn offsets(index : Int32) -> Array[(Int32, Fees)] {
    let terms = []
    for i in 0..<self.size {
      let bit = 1 << i
      let gap = bill(bit, index).difference(bill(bit, source[bit]))
      if !gap.is_zero() {
        terms.push((bit, gap))
      }
    }
    terms
  }
  fn rebase(net : Fees, mask : Int32, terms : Array[(Int32, Fees)]) -> Fees {
    let mut price = net
    for pair in terms {
      let (bit, gap) = pair
      if (mask & bit) != 0 {
        price = price.merge(gap)
      }
    }
    price
  }
  let adjustments = Array::makei(pools.length(), offsets)
  let tied_budgets = []
  let mut original : Game? = None
  for index, g in models {
    let pool = pools[index]
    let mut reposted = 0
    for i in 0..<self.size {
      let bit = 1 << i
      if self.values[bit] != g.values[bit] {
        reposted = reposted | bit
      }
    }
    let mut whole = adjustments[index].is_empty() && g.values == self.values
    let net = if common { pool.base } else { pool.net(self.kind, self.size) }
    for m in 1..<=self.grand {
      if (m & (m - 1)) == 0 || g.values[m] != self.values[m] {
        continue
      }
      // A losing standalone offer can still supply the cheapest joint
      // bill. Once the net is rebased, compare all such bills equally.
      // A net-only model cannot reconstruct a changed standalone bill.
      if (m & reposted) != 0 && pool.invoice.is_empty() {
        continue
      }
      let price = rebase(net[m], m, adjustments[index])
      let mut delta = if source[m] >= 0 {
        price.difference(base[m]).amount()
      } else {
        0.0
      }
      if delta == 0.0 && source[m] >= 0 {
        delta = bill(m, index).difference(bill(m, source[m])).amount()
      }
      delta *= self.direction()
      if source[m] < 0 || delta > 0.0 {
        if m == self.grand {
          tied_budgets.clear()
        }
        base[m] = price
        source[m] = index
        original = None
      } else if delta < 0.0 {
        whole = false
      } else if m == self.grand {
        tied_budgets.push((index, price))
      }
    }
    if whole {
      original = Some(g)
    }
  }
  if original is Some(g) {
    return g
  }
  // Singletons own their bills, not any shared discount. On an exact
  // budget tie prefer a source of a winning joint quote. Wait until all
  // proper winners are known: a later offer can displace an earlier one.
  let used = Array::make(pools.length(), false)
  for m in 1..<self.grand {
    if (m & (m - 1)) != 0 && source[m] >= 0 {
      used[source[m]] = true
    }
  }
  let grand = self.grand
  if source[grand] >= 0 {
    if !used[source[grand]] {
      for pair in tied_budgets {
        let (index, price) = pair
        if used[index] {
          source[grand] = index
          base[grand] = price
          break
        }
      }
    }
    used[source[grand]] = true
  }
  let winners = []
  for i, p in pools {
    if used[i] {
      winners.push(p)
    }
  }
  let shared = !winners.is_empty() &&
    (
      common ||
      (
        !winners[0].lines.is_empty() &&
        winners.all(p => winners[0].same_lines(p))
      )
    )
  let invoice = Array::makei(base.length(), m => bill(m, source[m]))
  let mut origin = []
  let lines = if shared { winners[0].lines } else { [] }
  let repeated = if shared { winners[0].repeated(self.size) } else { [] }
  // invoice_changes used the posted singles, not the winning invoices.
  let posted = offsets(-1)
  for m, row in source {
    guard row >= 0 else {
      base[m] = rebase(base[m], m, posted)
      // Literal adjustments already include any shared discount. Offset
      // it so the retained resource lines are counted only once.
      if shared {
        let fee = repeated[m]
        base[m] = base[m].merge(
          if self.kind == Cost {
            fee
          } else {
            fee.negate()
          },
        )
      }
      continue
    }
    let p = pools[row]
    if shared && !common {
      base[m] = rebase(p.base[m], m, adjustments[row])
    }
    if !p.origin.is_empty() {
      if origin.is_empty() {
        origin = invoice.copy()
      }
      origin[m] = p.origin[m]
    }
  }
  if literal {
    { ..self, credits: invoice, credit_net: base, }
  } else {
    self.with_pool(Some({ base, lines, invoice, origin, }))
  }
}

///|
/// A single maximum-excess witness suffices for each distinct coalition.
#derive(Debug)
pub struct Shock {
  group : Int32
  original : Double
  revised : Double
  before : Double
  after : Double
}

///|
/// Identify all newly blocking coalitions if quotes change but the current
/// split stays fixed. Budget changes are returned separately in the new audit.
pub fn Game::shocks(
  self : Game,
  revised : Game,
  allocation : Array[Double],
) -> (Array[Shock], Audit) raise Problem {
  check_length(revised.size, self.size)
  if revised.kind != self.kind {
    raise MixedKinds
  }
  let before = self.excesses(allocation)
  let after = revised.excesses(allocation)
  let changes = []
  for group in 1..<self.grand {
    if before[group] <= 0.0000001 && after[group] > 0.0000001 {
      changes.push({
        group,
        original: self.values[group],
        revised: revised.values[group],
        before: before[group],
        after: after[group],
      })
    }
  }
  (changes, revised.audit(allocation))
}
