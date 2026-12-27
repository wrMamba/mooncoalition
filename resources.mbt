///|
/// A resource incurs its fixed charge once when at least one user joins.
pub(all) struct Resource {
  users : Int32
  fee : Double
}

///|
/// Process one membership bit at a time. Each pair shares the same total
/// fees. Without the bit, keep only prior hits from both halves. With it,
/// every resource in the upper half is hit, including previous matches.
/// No subtraction of a potentially huge unrelated fee is needed.
pub fn shared_cost(
  size : Int32,
  resources : Array[Resource],
) -> Game raise Problem {
  let count = capacity(size)
  let fees = Array::make(count, Fees::zero())
  let mut total = Fees::zero()
  for i, r in resources {
    if r.users <= 0 || r.users >= count {
      raise InvalidMask(r.users)
    }
    if !(r.fee >= 0.0) {
      raise InvalidAmount(i)
    }
    check_amount(r.fee, i)
    let line = Fees::line(r.fee)
    total = total.merge(line)
    check_amount(total.amount(), i)
    fees[r.users] = fees[r.users].merge(line)
  }
  let lines = shared_lines(fees)
  let invoice = resource_totals(size, fees)
  let result = game(Cost, size, invoice.map(x => x.amount()))
  result.with_pool(
    Some({ base: Array::make(count, Fees::zero()), lines, invoice, origin: [], }),
  )
}

///|
/// A resource with a single user is paid once under every partition.
/// Retain just the shared lines (at most one per mask), independently
/// of other quotes and rebates, until membership changes are finished.
priv struct Pool {
  // Net of standalone purchases. Keep individual edge changes unrounded.
  base : Array[Fees]
  lines : Array[(Int32, Fees)]
  // Absolute invoice before rounding, unless only its partition adjustments
  // are known (e.g. savings or a guarantee inferred from posted quotes).
  invoice : Array[Fees]
  // When a posted credit was added, keep the original model prices for
  // exact matching. This is not a chain of prior games.
  origin : Array[Fees]
}

///|
fn shared_lines(fees : Array[Fees]) -> Array[(Int32, Fees)] {
  let lines = []
  for users, fee in fees {
    if (users & (users - 1)) != 0 && fee.binary.hi != 0.0 {
      lines.push((users, fee))
    }
  }
  lines
}

///|
fn remap_net(
  prices : Array[Fees],
  size : Int32,
  expand : Array[Int32],
) -> Array[Fees] {
  if prices.is_empty() {
    return []
  }
  let fixed = expand[0]
  // A fixed relay or an indivisible team may turn a group discount
  // into a private one. Subtract its constituent edges, not the rounded
  // discount: a true, even sub-ulp, saving on another edge must remain.
  let offset = prices[fixed].negate()
  let base = expand.map(m => prices[m].merge(offset))
  let private_cost = [Fees::zero()]
  for i in 0..<size {
    let bit = 1 << i
    let refund = base[bit].negate()
    for m in 0..<bit {
      let removed = private_cost[m].merge(refund)
      private_cost.push(removed)
      base[m | bit] = base[m | bit].merge(removed)
    }
  }
  base
}

///|
fn Pool::remap(self : Pool, size : Int32, expand : Array[Int32]) -> Pool {
  let fixed = expand[0]
  let base = remap_net(self.base, size, expand)
  let fees = Array::make(expand.length(), Fees::zero())
  for pair in self.lines {
    let (users, line) = pair
    if (users & fixed) != 0 {
      continue
    }
    let mut mask = 0
    for i in 0..<size {
      if (expand[1 << i] & users) != 0 {
        mask = mask | (1 << i)
      }
    }
    fees[mask] = fees[mask].merge(line)
  }
  fn map_prices(prices : Array[Fees]) -> Array[Fees] {
    if prices.is_empty() {
      []
    } else if fixed == 0 {
      expand.map(m => prices[m])
    } else {
      let already_paid = prices[fixed]
      expand.map(m => prices[m].difference(already_paid))
    }
  }
  let invoice = map_prices(self.invoice)
  let origin = map_prices(self.origin)
  let lines = shared_lines(fees)
  // Rebase the original net prices once. Testing the new invoice for
  // additivity again would depend on which team was fixed first.
  { base, lines, invoice, origin, }
}

///|
/// Users connected to this group by at least one shared fee.
fn Game::shared_with(self : Game, group : Int32) -> Int32 {
  guard self.pooled is Some(pool) else { return 0 }
  let mut users = 0
  for pair in pool.lines {
    let (mask, _) = pair
    if (mask & group) != 0 {
      users = users | mask
    }
  }
  users
}

///|
/// For disjoint, independent groups the joining price is already on
/// the original invoice. Do not recover it by subtracting two rounded
/// bills. A shared resource or a real change in connection costs must
/// still be priced relative to the participants who are already in.
fn Game::increment(
  self : Game,
  fixed : Int32,
  group : Int32,
  overlap : Int32,
  grid : PriceGrid,
) -> Double {
  if fixed == 0 || group == 0 {
    return self.values[group]
  }
  let both = fixed | group
  if self.pooled is Some(pool) {
    if overlap == 0 {
      let change = pool.base[both]
        .difference(pool.base[fixed])
        .difference(pool.base[group])
      if change.is_zero() {
        return self.values[group]
      }
    }
    if !pool.invoice.is_empty() {
      let delta = pool.invoice[both].difference(pool.invoice[fixed])
      if !pool.origin.is_empty() {
        // A sponsor can reverse a recurring invoice in full. Match the
        // incremental credit to the posted price of just the new group,
        // not to the rounded bill of every customer including the sponsor.
        let due = pool.origin[both].difference(pool.origin[fixed])
        if due.posted_refund(delta) {
          return 0.0
        }
      }
      return delta.incremental_amount()
    }
  }
  // Combined literal quotes also retain their invoices. Deduct the fixed
  // receipt before rounding, just as for a resource or network bill.
  if !self.credits.is_empty() {
    return self.credits[both]
      .difference(self.credits[fixed])
      .incremental_amount()
  }
  amount_add(self.values[both], -self.values[fixed], grid~)
}

///|
/// The credit must be the exact opposite of a posted price. Comparing
/// the rounded net alone could discard a separate, sub-ulp surcharge.
fn Fees::posted_refund(self : Fees, invoice : Fees) -> Bool {
  if !self.mixed {
    return false
  }
  let posted = self.incremental_amount()
  if posted == 0.0 {
    return false
  }
  let residual = invoice.difference(self).merge(Fees::line(posted))
  residual.is_zero()
}

///|
/// Two decimal line items and one posted credit can agree in ticks
/// without agreeing in binary (0.10 + 0.20 versus 0.30).
fn Fees::exact_credit(self : Fees, amount : Double) -> Bool {
  let gap = self.difference(Fees::line(amount))
  gap.is_zero() || (gap.irregular.value() == 0.0 && gap.decimal.value() == 0.0)
}

///|
/// Recover the private part of a posted reversal. Subtracting a rounded
/// shared subtotal from a rounded joint price can lose part of a private
/// item. In that case reconstruct the returned order from the original
/// invoice and require its posted price to match the credit exactly.
fn Fees::private_refund(self : Fees, shared : Fees, credit : Fees) -> Fees? {
  let private_order = self.difference(shared)
  let refund = credit.merge(Fees::line(shared.amount()))
  let amount = refund.amount()
  let line = Fees::line(amount)
  // Keep the components of the returned private subtotal. Replacing
  // several decimal lines by a fresh Double can change a mixed bill.
  if private_order.decimal.value() > 0.0 && amount < 0.0 {
    let kept = if credit.exact_credit(-self.amount()) {
      0.0
    } else {
      self.merge(credit).amount()
    }
    if kept >= 0.0 && on_amount_grid(kept) {
      let rest = Fees::line(kept)
      let adjustment = rest.difference(private_order)
      if adjustment.decimal.value() < 0.0 &&
        credit.exact_credit(-self.difference(rest).amount()) {
        return Some(adjustment)
      }
    }
  }
  if amount <= 0.0 &&
    (
      on_amount_grid(amount) ||
      (shared.is_zero() && refund.difference(line).is_zero())
    ) &&
    refund.exact_credit(amount) &&
    private_order.merge(refund).decimal.value() >= 0.0 {
    // A combined credit may contain several independent private lines.
    // Its displayed price is evidence for the match, not a replacement
    // for those lines when the sponsor or the shared fee is deducted.
    return Some(refund)
  }
  None
}

///|
/// A credit may reverse the posted shared bill while each customer keeps
/// a private order. Match that bill itself, not its total with those
/// orders or the sum of its individually rounded lines. Return any
/// repeated charges already computed for the remaining adjustments.
fn Game::reverse_shared(
  self : Game,
  pool : Pool,
  credits : Array[Fees],
  posted : (Pool, Game)?,
) -> Array[Fees] {
  if pool.lines.is_empty() || !credits.any(f => f.binary.value() < 0.0) {
    return []
  }
  let prices = pool.origin
  let mut repeated = []
  let shared = pool.line_totals(self.size, savings=false)
  // Do not turn a private credit into a shared reversal just because
  // their displayed prices match. All users of a refunded line must
  // have the credit, and their joint credit must not be additive.
  let mut eligible = self.grand
  let refunds = [Fees::zero()]
  for i in 0..<self.size {
    let bit = 1 << i
    let line = match prices[bit].private_refund(shared[bit], credits[bit]) {
      Some(refund) => refund
      None => {
        eligible = eligible ^ bit
        Fees::zero()
      }
    }
    for j in 0..<bit {
      refunds.push(refunds[j].merge(line))
    }
  }
  for i in 0..<self.size {
    let a = 1 << i
    for j in 0..<i {
      let b = 1 << j
      if (eligible & (a | b)) == (a | b) &&
        shared[a].merge(shared[b]).difference(shared[a | b]).decimal.value() >
        0.0 &&
        credits[a | b].difference(credits[a]).difference(credits[b]).is_zero() {
        eligible = eligible ^ (a | b)
      }
    }
  }
  // A missing credit disqualifies the connected order, not other
  // customers who bought and returned an independent set of resources.
  while true {
    let previous = eligible
    for pair in pool.lines {
      let (users, _) = pair
      if (users & eligible) != users {
        eligible = eligible & (self.grand ^ users)
      }
    }
    if previous == eligible {
      break
    }
  }
  if !pool.lines.any(pair => (pair.0 & eligible) != 0) {
    return []
  }
  let private_orders = [Fees::zero()]
  let mut complete = true
  let adjusted = pool.base.copy()
  for i in 0..<self.size {
    let bit = 1 << i
    let order = prices[bit].difference(shared[bit])
    for j in 0..<bit {
      let m = bit | j
      let orders = private_orders[j].merge(order)
      private_orders.push(orders)
      let group = m & eligible
      let rest = m ^ group
      // A private subtotal on the same credit must also be reversed
      // when none of the shared customers is present.
      if shared[group].is_zero() && refunds[group].is_zero() {
        continue
      }
      if !prices[group]
        .difference(shared[group])
        .difference(private_orders[group])
        .is_zero() ||
        (
          rest != 0 &&
          !prices[m].difference(prices[group].merge(prices[rest])).is_zero()
        ) {
        complete = false
        continue
      }
      // A separately stated group coupon can accompany the reversal.
      // A partial refund or a nonzero fractional tick cannot qualify.
      let credit = credits[m].difference(credits[rest])
      let full = Fees::line(shared[group].difference(refunds[group]).amount())
      let extra = if credit.merge(full).is_zero() {
        Fees::zero()
      } else {
        credit
        .merge(Fees::line(shared[group].amount()))
        .difference(refunds[group])
      }
      // If a separate quote reverses the whole order, retain any
      // independently stated group charge. A mere partial refund cannot
      // establish this: require the original invoice plus that exact charge.
      let addition = if posted is Some((prior, quote)) &&
        !prior.origin.is_empty() &&
        Fees::line(quote.values[m])
        .difference(Fees::line(quote.values[rest]))
        .merge(full)
        .is_zero() &&
        prior.invoice[m]
        .difference(prior.origin[m].merge(prior.base[m]))
        .is_zero() &&
        prior.invoice[rest]
        .difference(prior.origin[rest].merge(prior.base[rest]))
        .is_zero() {
        prior.base[m].difference(prior.base[rest])
      } else {
        // A recurring subtotal can round-trip as a different decimal
        // at invoice scale. Never promote its residue to a coupon.
        let amount = if extra.mixed {
          extra.binary.value()
        } else {
          extra.incremental_amount()
        }
        if amount > 0.0 ||
          !on_amount_grid(amount) ||
          !extra.exact_credit(amount) {
          complete = false
          continue
        }
        Fees::line(amount)
      }
      let bill = pool.invoice[rest]
        .merge(private_orders[group])
        .merge(refunds[group])
        .merge(addition)
      let value = bill.incremental_amount()
      if value.abs() <= 1000000.0 {
        if repeated.is_empty() {
          repeated = pool.repeated(self.size)
        }
        adjusted[m] = pool.base[rest].merge(addition)
        pool.base[m] = adjusted[m].merge(repeated[group])
        pool.invoice[m] = bill
        self.values[m] = value
        credits[m] = bill.difference(prices[m])
      } else {
        complete = false
      }
    }
  }
  // Once every affected row agrees, drop the reversed lines instead of
  // adding and subtracting them around a much smaller independent fee.
  if complete {
    let kept = pool.lines.filter(pair => (pair.0 & eligible) == 0)
    pool.lines.clear()
    for pair in kept {
      pool.lines.push(pair)
    }
    for m, row in adjusted {
      pool.base[m] = row
    }
    return []
  }
  repeated
}

///|
/// A single posted reimbursement can cover several independent orders.
/// Replace its rounded price by the covered lines *before* a team is
/// formed. Otherwise which rounding remainder is left behind depends on
/// whether a sponsor and a customer were grouped or fixed first.
fn Game::apply_reimbursements(
  self : Game,
  pool : Pool,
  posted : (Pool, Game)?,
) -> Unit {
  let prices = pool.origin
  if prices.is_empty() {
    return
  }
  let credits = Array::makei(prices.length(), i => {
    pool.invoice[i].difference(prices[i])
  })
  let mut repeated = self.reverse_shared(pool, credits, posted)
  if !credits.any(f => f.binary.value() < 0.0) {
    return
  }
  let covered = [0]
  let standalone = [Fees::zero()]
  for m in 1..<=self.grand {
    let first = m & -m
    standalone.push(standalone[m ^ first].merge(pool.invoice[first]))
    // Start with minimal witnesses. A group credit triggered by a sponsor
    // also disappears on removing the sponsor. Do not treat this aggregate
    // amount as evidence that the sponsor was a refunded customer too.
    let mut k = 0
    let mut pending = m
    while pending != 0 {
      let bit = pending & -pending
      pending = pending ^ bit
      k = k | covered[m ^ bit]
    }
    if k == 0 {
      pending = m
    }
    while pending != 0 {
      let bit = pending & -pending
      pending = pending ^ bit
      let prev = m ^ bit
      let due = prices[m].difference(prices[prev])
      if due.binary.value() > 0.0 {
        let credit = credits[m].difference(credits[prev])
        if credit.binary.value() >= 0.0 {
          continue
        }
        let residual = due.merge(credit)
        let fee = residual.binary.value()
        if fee >= 0.0 &&
          on_amount_grid(fee) &&
          residual.difference(Fees::line(fee)).is_zero() {
          k = k | bit
        }
      }
    }
    covered.push(k)
    // If removing a candidate also disables another order, but not
    // vice versa, that candidate is a prerequisite, not a recipient.
    // Interchangeable sponsors do not change the credit at all.
    pending = k
    while pending != 0 {
      let bit = pending & -pending
      pending = pending ^ bit
      let prev = m ^ bit
      if credits[m].difference(credits[prev]).is_zero() {
        k = k ^ bit
      }
    }
    let active = k
    pending = active
    while pending != 0 {
      let bit = pending & -pending
      pending = pending ^ bit
      let mut lost = (active & (covered[m] ^ covered[m ^ bit])) ^ bit
      while lost != 0 {
        let other = lost & -lost
        lost = lost ^ other
        if (covered[m ^ other] & bit) != 0 {
          k = k ^ bit
          break
        }
      }
    }
    if k == 0 {
      continue
    }
    let rest = m ^ k
    let due = prices[m].difference(prices[rest])
    // An independent decimal order must not inherit the precision of
    // other customers just because their invoices contain recurring fees.
    if !prices[k].mixed &&
      !credits[k].mixed &&
      !credits[k].is_zero() &&
      credits[m].difference(credits[rest]).difference(credits[k]).is_zero() &&
      prices[m].difference(prices[rest].merge(prices[k])).is_zero() {
      continue
    }
    // Check the actual refund schedule with the same remaining buyers.
    // The member can keep an independent private charge; only the
    // reimbursed part is repriced at the joint invoice precision.
    let mut rebate = Fees::zero()
    let mut orders = Fees::zero()
    pending = k
    while pending != 0 {
      let bit = pending & -pending
      // Members that always activate one another's credit make a
      // single order. Count it once, without choosing a payer by index.
      let order = k & (covered[m] ^ covered[m ^ bit])
      pending = pending & (k ^ order)
      orders = orders.merge(prices[rest | order].difference(prices[rest]))
      rebate = rebate.merge(credits[rest | order].difference(credits[rest]))
    }
    if rebate.binary.value() >= 0.0 || !due.difference(orders).is_zero() {
      continue
    }
    // Even if each individual price and the posted subtotal are on
    // decimal grids, the subtotal may no longer resolve the finest
    // tick. Match both the component refunds and the actual receipt.
    let credited = credits[m].difference(credits[rest])
    let full = due.merge(rebate).is_zero() &&
      credited.merge(Fees::line(due.amount())).is_zero()
    if !full && (!due.mixed || !rebate.mixed) {
      continue
    }
    let extra = if full {
      Fees::zero()
    } else {
      credited.merge(Fees::line(-rebate.incremental_amount()))
    }
    let amount = extra.binary.value()
    if amount > 0.0 ||
      !on_amount_grid(amount) ||
      !extra.difference(Fees::line(amount)).is_zero() {
      continue
    }
    let net = due.merge(rebate).merge(Fees::line(amount))
    let bill = pool.invoice[rest].merge(net)
    let value = bill.incremental_amount()
    if value.abs() <= 1000000.0 {
      self.values[m] = value
      pool.invoice[m] = bill
      // The sponsor may already have paid a shared resource. Its saving
      // is kept separately in lines and must not be deducted a second time.
      let change = pool.base[rest].difference(standalone[k]).merge(net)
      let revised = if pool.lines.is_empty() {
        change
      } else {
        if repeated.is_empty() {
          repeated = pool.repeated(self.size)
        }
        change.merge(repeated[m].difference(repeated[rest]))
      }
      // An unchanged group discount must not inherit the precision of
      // an unrelated recurring purchase present on both invoices.
      if !revised.difference(pool.base[m]).is_zero() {
        pool.base[m] = revised
      }
    }
  }
}

///|
fn Game::contract_costs(self : Game) -> Array[Double] {
  guard self.pooled is Some(pool) else { return self.values }
  pool.net(self.kind, self.size).map(x => x.amount())
}

///|
/// Read-only changes from standalone prices, before rounding the invoice.
fn Pool::net(self : Pool, kind : Kind, size : Int32) -> Array[Fees] {
  if self.lines.is_empty() {
    return self.base
  }
  let shared = self.repeated(size)
  for i, line in shared {
    let fee = if kind == Cost { line.negate() } else { line }
    shared[i] = self.base[i].merge(fee)
  }
  shared
}

///|
fn Pool::repeated(self : Pool, size : Int32) -> Array[Fees] {
  self.line_totals(size, savings=true)
}

///|
fn Pool::line_totals(self : Pool, size : Int32, savings~ : Bool) -> Array[Fees] {
  let fees = Array::make(self.base.length(), Fees::zero())
  for pair in self.lines {
    let (users, line) = pair
    fees[users] = line
  }
  resource_totals(size, fees, savings~)
}

///|
fn resource_totals(
  size : Int32,
  fees : Array[Fees],
  savings~ : Bool = false,
) -> Array[Fees] {
  let count = fees.length()
  let values = Array::make(count, Fees::zero())
  let repeat = if savings { Array::make(count, Fees::zero()) } else { [] }
  for i in 0..<size {
    let bit = 1 << i
    for low in 0..<count {
      if (low & bit) != 0 {
        continue
      }
      let high = low | bit
      // Every additional user saves one fee if this resource was
      // already used. Count repeated hits directly; never subtract two
      // rounded invoices to discover a small group discount.
      if savings {
        repeat[low] = repeat[low].merge(repeat[high])
        repeat[high] = repeat[low].merge(values[high])
      }
      let matched = values[low]
      values[low] = matched.merge(values[high])
      values[high] = matched.merge(fees[high])
      fees[low] = fees[low].merge(fees[high])
      fees[high] = fees[low]
    }
  }
  if savings {
    repeat
  } else {
    values
  }
}

///|
/// Each user requires a level. The coalition buys the largest level once.
pub fn peak_cost(levels : Array[Double]) -> Game raise Problem {
  ignore(capacity(levels.length()))
  let costs = [0.0]
  for i, level in levels {
    check_amount(level, i)
    if level < 0.0 {
      raise InvalidAmount(i)
    }
    let n = costs.length()
    for mask in 0..<n {
      costs.push(costs[mask].max(level))
    }
  }
  game(Cost, levels.length(), costs)
}
