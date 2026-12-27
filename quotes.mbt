///|
/// Quoted prices or promised receipts supplied in arbitrary order.
pub(all) struct Quote {
  group : Array[Int32]
  value : Double
}

///|
pub fn from_quotes(
  kind : Kind,
  size : Int32,
  quotes : Array[Quote],
) -> Game raise Problem {
  let count = capacity(size)
  let empty = game(kind, size, Array::make(count, 0.0))
  let seen = Array::make(count, false)
  seen[0] = true
  for q in quotes {
    let mask = empty.mask(q.group)
    if seen[mask] {
      raise DuplicateQuote(mask)
    }
    check_amount(q.value, mask)
    seen[mask] = true
    empty.values[mask] = q.value
  }
  for mask in 1..<count {
    if !seen[mask] {
      raise MissingQuote(mask)
    }
  }
  empty
}

///|
/// Independent purchases can arrive as a complete quote table. Keep them
/// on the purchase side when a later credit is matched to its invoice.
/// Require exact additivity, including any sub-tick difference.
fn Game::private_orders(self : Game) -> Game {
  if self.kind != Cost ||
    self.pooled is Some(_) ||
    self.values.any(x => x < 0.0) {
    return self
  }
  let invoice = [Fees::zero()]
  for m in 1..<=self.grand {
    let bit = m & -m
    let row = Fees::line(self.values[m])
    if m != bit &&
      !row.difference(invoice[m ^ bit]).difference(invoice[bit]).is_zero() {
      return self
    }
    invoice.push(row)
  }
  self.with_pool(
    Some({
      base: Array::make(invoice.length(), Fees::zero()),
      lines: [],
      invoice,
      origin: [],
    }),
  )
}

///|
/// Treat the listed prices as original invoices. Keep the absolute
/// charges when a fixed group is later subtracted from each row.
fn Game::quoted_model(self : Game) -> Game {
  if self.credits.is_empty() && posted_grid(self.values, []) is Binary {
    let invoice = self.binary_invoice()
    let base = net_prices(invoice, self.size)
    return self.with_pool(Some({ base, lines: [], invoice, origin: [], }))
  }
  self.with_pool(Some(self.invoice_pool()))
}

///|
/// Only a literal, nonpositive table can reverse an original purchase.
/// Require every posted row, not just the grand total, to match.
fn Game::reverses(self : Game, purchase : Game) -> Bool {
  if self.pooled is Some(_) ||
    self.total() >= 0.0 ||
    self.total() != -purchase.total() {
    return false
  }
  for m, x in self.values {
    if x > 0.0 || x != -purchase.values[m] {
      return false
    }
  }
  true
}

///|
fn Game::opposite(self : Game, other : Game) -> Bool {
  self.reverses(other) || other.reverses(self)
}

///|
/// Keep original invoices, not the tree of intermediate combinations.
/// A repeated purchase needs a count, not another copy of a price table.
fn Game::entries(self : Game) -> Array[(Game, Int32)] {
  if self.bills.is_empty() {
    [(self, 1)]
  } else {
    self.bills.copy()
  }
}

///|
fn Game::price(g : Game, m : Int32) -> Fees {
  if g.pooled is Some(pool) && !pool.invoice.is_empty() {
    pool.invoice[m]
  } else if !g.credits.is_empty() {
    g.credits[m]
  } else {
    Fees::line(g.values[m])
  }
}

///|
/// Carry the compensation and decimal/exact-grid information through a
/// repeated invoice. Multiplying its displayed price can round twice.
fn Game::billed(g : Game, m : Int32, count : Int32) -> Fees {
  g.price(m).times(count)
}

///|
fn Fees::times(unit : Fees, count : Int32) -> Fees {
  if count == 1 {
    return unit
  }
  let n = count.to_double()
  {
    ..unit,
    binary: Sum::zero().add_multiple(unit.binary, n),
    decimal: Sum::zero().add_multiple(unit.decimal, n),
    irregular: Sum::zero().add_multiple(unit.irregular, n),
    separated: unit.scaled_parts(n),
    posted: unit.posted.times(n),
    recurring: Sum::zero().add_multiple(unit.recurring, n),
    allocation: Sum::zero().add_multiple(unit.allocation, n),
  }
}

///|
/// Check a batch of same-sign charges against one opposite receipt. A
/// separately stated group surcharge is never part of a standalone refund.
/// Require every row to agree, not just the sum for the grand coalition.
fn Game::covered_by(
  self : Game,
  bills : Array[(Game, Int32)],
) -> Array[(Int32, Int32)] {
  let credit = self.total() < 0.0
  if (credit && self.pooled is Some(_)) || self.total() == 0.0 {
    return []
  }
  let candidates = []
  let mut first = 0
  let mut total = Fees::zero()
  fn subtotal(sum : Fees) -> Double {
    if credit {
      sum.incremental_amount()
    } else {
      sum.amount()
    }
  }
  fn agrees(group : Array[(Int32, Int32)]) -> Bool {
    for m in 1..<=self.grand {
      let mut sum = Fees::zero()
      for (index, n) in group {
        let bill = bills[index].0
        let x = bill.values[m]
        if (credit && x < 0.0) || (!credit && x > 0.0) {
          return false
        }
        sum = sum.merge(bill.billed(m, n))
      }
      if subtotal(sum) != -self.values[m] {
        return false
      }
    }
    true
  }
  fn necessary(
    entries : Array[(Int32, Int32)],
    total : Fees,
  ) -> Array[(Int32, Int32)] {
    // A small, separately billed resource may be invisible in every
    // displayed sum. Only consume entries needed for the reversal.
    let mut group = entries
    let mut required = total
    for (index, n) in group {
      let bill = bills[index].0
      let rest = required.difference(bill.billed(bill.grand, n))
      if subtotal(rest) == -self.total() {
        let shorter = group.filter(k => k.0 != index)
        if agrees(shorter) {
          group = shorter
          required = rest
        }
      }
    }
    group
  }
  fn fitting(bill : Game, rest : Fees, count : Int32) -> Int32 {
    let mut lo = 0
    let mut hi = count
    while lo < hi {
      let mid = hi - (hi - lo) / 2
      let trial = rest.merge(bill.billed(bill.grand, mid))
      if subtotal(trial).abs() <= self.total().abs() {
        lo = mid
      } else {
        hi = mid - 1
      }
    }
    lo
  }
  for i, (g, count) in bills {
    if count == 0 ||
      (g.total() > 0.0) != credit ||
      g.total() == 0.0 ||
      g.total().abs() > self.total().abs() ||
      (!credit && g.pooled is Some(_)) {
      continue
    }
    let mut fits = true
    let mut standalone = false
    for j in 0..<g.size {
      let m = 1 << j
      if g.values[m] != 0.0 {
        standalone = true
      }
      if g.values[m].abs() > self.values[m].abs() {
        fits = false
        break
      }
    }
    if fits && standalone {
      candidates.push((i, count))
      total = total.merge(g.billed(g.grand, count))
      // A receipt may cover only some copies of a repeated order. Find
      // the largest fitting multiplicity without expanding the copies.
      // Displayed totals only locate candidates; still verify every row.
      while first < candidates.length() &&
            subtotal(total).abs() > self.total().abs() {
        let (index, n) = candidates[first]
        let bill = bills[index].0
        let rest = total.difference(bill.billed(bill.grand, n))
        let lo = fitting(bill, rest, n)
        if lo > 0 {
          candidates[first] = (index, lo)
          total = rest.merge(bill.billed(bill.grand, lo))
          break
        }
        total = rest
        first += 1
      }
      if first < candidates.length() &&
        (count > 1 || candidates.length() - first >= 2) &&
        subtotal(total) == -self.total() {
        let group = candidates[first:].to_owned()
        if !agrees(group) {
          continue
        }
        return necessary(group, total)
      }
    }
  }
  // Separate orders may have been interleaved with the lines on the
  // receipt. Check non-contiguous groups too. Bound the extra work per
  // invoice: an unmatched credit must not trigger an exponential scan.
  // Never infer a reversal from just the total or an approximate fit.
  let size = candidates.length()
  if size < 2 {
    return []
  }
  // Try the largest items first so that small intervening purchases
  // cannot exhaust the search before the principal charges are tested.
  // A suffix total rules out branches which cannot cover the receipt.
  let order = candidates.map(pair => pair.0)
  order.sort_by_key(i => -bills[i].0.total().abs())
  let suffix = Array::make(size + 1, Fees::zero())
  for offset in 0..<size {
    let k = size - 1 - offset
    let (bill, count) = bills[order[k]]
    suffix[k] = suffix[k + 1].merge(bill.billed(bill.grand, count))
  }
  // Store a prefix length instead of copying the whole selection. A
  // long batch must not require one call frame per individual receipt.
  let selected = []
  let pending = [(0, Fees::zero(), -1, 0)]
  for _ in 0..<(size * 64) {
    guard pending.pop() is Some((k, sum, limit, used)) else { break }
    if k == size || subtotal(sum.merge(suffix[k])).abs() < self.total().abs() {
      continue
    }
    while selected.length() > used {
      ignore(selected.pop())
    }
    let index = order[k]
    let (bill, count) = bills[index]
    let n = if limit < 0 { fitting(bill, sum, count) } else { limit }
    if n == 0 {
      pending.push((k + 1, sum, -1, used))
      continue
    }
    pending.push((k, sum, n - 1, used))
    selected.push((index, n))
    let next = sum.merge(bill.billed(bill.grand, n))
    if subtotal(next) == -self.total() && agrees(selected) {
      return necessary(selected, next)
    }
    pending.push((k + 1, next, -1, used + 1))
  }
  []
}

///|
fn Game::unmatched(self : Game, other : Game) -> (Array[(Game, Int32)], Bool) {
  let left = self.entries()
  let right = other.entries()
  let mut matched = false
  // Prefer a match between original invoices: an independent surcharge
  // may be smaller than one rounding unit of the joint quote.
  for i, (a, _) in left {
    for j, (b, n) in right {
      let m = left[i].1
      if m == 0 {
        break
      }
      if n != 0 && a.opposite(b) {
        let count = m.min(n)
        left[i] = (a, m - count)
        right[j] = (b, n - count)
        matched = true
      }
    }
  }
  for (b, count) in right {
    if count == 0 {
      continue
    }
    let mut found = false
    for i, (a, n) in left {
      if physical_equal(a.values, b.values) {
        // An enormous multiplicity is already represented by the net
        // schedule. Never let bookkeeping wrap or expand exponentially.
        if n > 2147483647 - count {
          return ([], false)
        }
        left[i] = (a, n + count)
        found = true
        break
      }
    }
    if !found {
      left.push((b, count))
    }
  }
  if (left.length() > 2 || left.any(x => x.1 > 1)) &&
    left.any(x => x.0.total() < 0.0) &&
    left.any(x => x.0.total() > 0.0) {
    for i, (g, n) in left {
      if n == 0 {
        continue
      }
      let covered = g.covered_by(left)
      if !covered.is_empty() {
        let mut copies = n
        for (j, units) in covered {
          copies = copies.min(left[j].1 / units)
        }
        for (j, units) in covered {
          let (item, count) = left[j]
          left[j] = (item, count - copies * units)
        }
        left[i] = (g, n - copies)
        matched = true
      }
    }
  }
  if !matched && self.opposite(other) {
    return ([], true)
  }
  (left.filter(x => x.1 != 0), matched)
}

///|
/// Rebuild from the unmatched lines only on an exact reversal. Do not
/// subtract two separately rounded joint prices or reapply a reimbursement.
fn remaining_prices(
  size : Int32,
  bills : Array[(Game, Int32)],
) -> Game raise Problem {
  let mut result : Game? = None
  for (line, count) in bills {
    let mut item = line
    let mut n = count
    while n > 0 {
      if (n & 1) != 0 {
        result = match result {
          None => Some(item)
          Some(prior) => Some(prior.add_prices(item))
        }
      }
      n = n >> 1
      if n > 0 {
        item = item.add_prices(item)
      }
    }
  }
  match result {
    None => game(Cost, size, Array::make(1 << size, 0.0))
    Some(g) => g
  }
}

///|
/// Combine components in the same units and the same member order.
pub fn Game::combine(self : Game, other : Game) -> Game raise Problem {
  check_length(other.size, self.size)
  if self.kind != other.kind {
    raise MixedKinds
  }
  if self.kind != Cost {
    // Adding an empty reward schedule must not turn a lossless set of
    // components into independently posted prices. A displayed zero
    // with a remaining balance on the original invoice is not empty.
    fn empty(g : Game) -> Bool {
      g.values.all(x => x == 0.0) && g.invoices().all(x => x.is_zero())
    }
    if empty(self) {
      return other
    }
    if empty(other) {
      return self
    }
    return self.add_prices(other)
  }
  if self.values.all(x => x == 0.0) {
    return other
  }
  if other.values.all(x => x == 0.0) {
    return self
  }
  let self = self.private_orders()
  let other = other.private_orders()
  let (bills, matched) = self.unmatched(other)
  let result = if matched {
    remaining_prices(self.size, bills) catch {
      // An intermediate subtotal may be outside the public price range
      // even when the two supplied tables and their sum are valid.
      InvalidAmount(_) => return self.add_prices(other)
      e => raise e
    }
  } else {
    self.add_prices(other)
  }
  if (bills.length() == 1 && bills[0].1 == 1) ||
    result.values.all(x => x == 0.0) {
    result
  } else {
    { ..result, bills, }
  }
}

///|
fn Game::add_prices(self : Game, other : Game) -> Game raise Problem {
  let purchases = self.kind == Cost &&
    self.values.all(x => x >= 0.0) &&
    other.values.all(x => x >= 0.0)
  // Keep the same basis for every row. A credit posted at invoice
  // precision can cancel a displayed bill without cancelling its low
  // bits. Those bits must cancel between rows when the credit is fixed.
  let literal = self.pooled is None && other.pooled is None
  let accumulated = !self.credits.is_empty() || !other.credits.is_empty()
  let invoice = if literal ||
    self.kind == Cost ||
    (self.pooled is Some(p) && !p.invoice.is_empty()) ||
    (other.pooled is Some(p) && !p.invoice.is_empty()) {
    // Price rows on the same basis as the original weighted split.
    // A subtotal already contains the contributions of its own lines.
    fn basis(g : Game) -> Double? {
      if !g.invoices().is_empty() || decimal_grid(g.values) > 0.0 {
        None
      } else {
        Some(g.share_grid())
      }
    }
    let a = basis(self)
    let b = basis(other)
    Array::makei(self.values.length(), i => {
      self
      .price(i)
      .priced_for_split(self.values[i], a)
      .merge(other.price(i).priced_for_split(other.values[i], b))
    })
  } else {
    []
  }
  // Use the common price grid when subtracting two posted schedules.
  // A batch of credits instead accumulates like the original charges.
  let refunds = self.kind == Cost &&
    literal &&
    self.values.all(x => x <= 0.0) &&
    other.values.all(x => x <= 0.0)
  // Apply a group discount to a posted price only when both identify
  // decimal ticks. A binary capacity surcharge and its matching credit
  // must cancel before the decimal network bill is rounded.
  fn coupon(g : Game, m : Int32) -> Bool {
    if g.pooled is Some(_) || !g.credits.is_empty() || g.values[m] >= 0.0 {
      return false
    }
    let mut members = m
    while members != 0 {
      let bit = members & -members
      if g.values[bit] != 0.0 {
        return false
      }
      members = members ^ bit
    }
    true
  }
  // Sum original prices including a negative line, not a credit and
  // the previously rounded sum. Otherwise opposite fees can move a
  // quote by a unit in the last place and reverse a strict comparison.
  let all = if !invoice.is_empty() &&
    (accumulated || refunds || purchases || !literal) {
    Array::makei(invoice.length(), i => {
      if self.values[i] == 0.0 && self.price(i).is_zero() {
        other.values[i]
      } else if other.values[i] == 0.0 && other.price(i).is_zero() {
        self.values[i]
      } else if self.values[i] == -other.values[i] &&
        (self.pooled is None || other.pooled is None) {
        0.0
      } else if !literal &&
        self.kind == Cost &&
        (coupon(self, i) || coupon(other, i)) &&
        decimal_grid([self.values[i], other.values[i]]) > 0.0 {
        amount_add(self.values[i], other.values[i])
      } else if refunds {
        invoice[i].amount()
      } else {
        invoice[i].incremental_amount()
      }
    })
  } else {
    let grid = posted_grid(self.values, other.values)
    Array::makei(self.values.length(), i => {
      amount_add(self.values[i], other.values[i], grid~)
    })
  }
  let combined = game(self.kind, self.size, all)
  if literal && !purchases {
    return { ..combined, credits: invoice, }
  }
  let fees = Array::make(all.length(), Fees::zero())
  fn components(g : Game) -> Array[Fees] {
    guard g.pooled is Some(pool) else { return g.invoice_changes() }
    for pair in pool.lines {
      let (mask, line) = pair
      fees[mask] = fees[mask].merge(line)
    }
    pool.base
  }
  let left = components(self)
  let right = components(other)
  let base = Array::makei(all.length(), i => left[i].merge(right[i]))
  fn source(pool : Pool) -> Array[Fees] {
    if pool.origin.is_empty() {
      pool.invoice
    } else {
      pool.origin
    }
  }
  let origin = if self.kind != Cost {
    []
  } else {
    match (self.pooled, other.pooled) {
      (Some(a), None) | (None, Some(a)) => source(a)
      (Some(a), Some(b)) => {
        let x = source(a)
        let y = source(b)
        if x.is_empty() ||
          y.is_empty() ||
          (a.origin.is_empty() && b.origin.is_empty()) {
          []
        } else {
          Array::makei(all.length(), i => x[i].merge(y[i]))
        }
      }
      (None, None) => []
    }
  }
  let pool : Pool = { base, lines: shared_lines(fees), invoice, origin, }
  let posted = match (self.pooled, other.pooled) {
    (Some(p), None) => Some((p, other))
    (None, Some(p)) => Some((p, self))
    _ => None
  }
  combined.apply_reimbursements(pool, posted)
  // A literal credit reverses the posted invoice, not a separately
  // reconstructed sum of its internal lines. If the refunded customers
  // cost exactly nothing extra, retain just the other customers' net
  // change. No comparison against a tolerance is appropriate here.
  if self.kind == Cost && (self.pooled is None || other.pooled is None) {
    let mut refunded = 0
    for i in 0..<self.size {
      let bit = 1 << i
      if all[bit] == 0.0 && self.values[bit] != 0.0 {
        refunded = refunded | bit
      }
    }
    let adjustment = if self.pooled is None { left } else { right }
    let model = if self.pooled is None { right } else { left }
    if refunded != 0 || adjustment.any(x => x.binary.value() != 0.0) {
      let kept = self.grand ^ refunded
      let repeated = pool.repeated(self.size)
      fn reversed(m : Int32, gap : Fees) -> Bool {
        // Compare the changes in compensated ticks, including fractional
        // ticks. An unrelated buyer can hide a real gap in the rounded bill.
        if gap.decimal.value() == 0.0 {
          return true
        }
        // Reversing a posted invoice in full may leave a rounding remainder.
        // Only that same remainder can follow the refunded buyers into m.
        let paid = m & refunded
        if paid == 0 || all[paid] != 0.0 {
          return false
        }
        let remainder = repeated[paid]
          .difference(model[paid])
          .difference(adjustment[paid])
        gap.difference(remainder).is_zero()
      }
      for m in 1..<=self.grand {
        let rest = m & kept
        let discount = repeated[m].difference(model[m])
        let opposite = discount.binary.value() * adjustment[m].binary.value() >
          0.0
        if opposite &&
          (
            !discount.decimal.integral_ticks() ||
            !adjustment[m].decimal.integral_ticks()
          ) &&
          reversed(m, discount.difference(adjustment[m])) {
          base[m] = repeated[m]
        } else if rest != m && all[m] == all[rest] {
          // Do not promote a partial credit to a full refund
          // merely because a larger, unrelated order obscured its last tick.
          let extra = invoice[m].difference(invoice[rest])
          // A rounded standalone refund may itself carry an unpaid
          // fraction. Removing it here would mask a different credit
          // on a shared line, even if the conditional bill looks exact.
          if extra.decimal.value() == 0.0 &&
            invoice[m ^ rest].decimal.value() == 0.0 {
            base[m] = base[rest].difference(repeated[rest]).merge(repeated[m])
          }
        }
      }
    }
  }
  combined.with_pool(Some(pool))
}

///|
/// Subtract the standalone prices without posting the subtotal again.
fn net_prices(invoice : Array[Fees], size : Int32) -> Array[Fees] {
  let sums = [Fees::zero()]
  for i in 0..<size {
    let bit = 1 << i
    for m in 0..<bit {
      sums.push(sums[m].merge(invoice[bit]))
    }
  }
  Array::makei(sums.length(), m => invoice[m].difference(sums[m]))
}

///|
/// A large binary price can also round-trip as a shorter decimal.
/// Classify the entire invoice before lifting an individual row, for
/// both absolute and net amounts, regardless of the sign of the bill.
fn Game::binary_invoice(self : Game) -> Array[Fees] {
  self.values.map(x => {
    if money_grid(x) == 0.0 {
      Fees::binary_line(x)
    } else {
      Fees::line(x)
    }
  })
}

///|
/// A batch has the same two price bases as a resource pool, but may be
/// a refund rather than a purchase. Read it without changing its role.
fn Game::invoice_pool(self : Game) -> Pool {
  if self.pooled is Some(pool) {
    return pool
  }
  let invoice = if self.credits.is_empty() {
    // A credit can reverse a resource fee as posted, even when its
    // net schedule is binary. Keep the original line for matching.
    self.values.map(Fees::line)
  } else {
    self.credits
  }
  { base: self.invoice_changes(), lines: [], invoice, origin: [], }
}

///|
/// Compare partitions and derive savings from the same net invoices.
/// Rounded subtotals of independent credits need not be additive.
fn Game::contract_model(self : Game) -> Game {
  if self.pooled is None && !self.credits.is_empty() {
    self.with_pool(Some(self.invoice_pool()))
  } else {
    self
  }
}

///|
/// Literal adjustments are already rounded quotes. Cancel recurring
/// standalone refunds at invoice precision, before merging them with
/// any unrounded network or resource lines. Keep decimal fees separate.
fn Game::invoice_changes(self : Game) -> Array[Fees] {
  if !self.credit_net.is_empty() {
    return self.credit_net
  }
  // A batch of separate credits is not a newly quoted price. Accumulate
  // each change against its own standalone prices before combining them:
  // rounding the batch first can introduce a spurious shared discount.
  if !self.bills.is_empty() && !self.credits.is_empty() {
    let base = Array::make(self.values.length(), Fees::zero())
    for (g, count) in self.bills {
      let changes = g.invoice_changes()
      for m, item in changes {
        base[m] = base[m].merge(item.times(count))
      }
    }
    return base
  }
  // A combined quote can retain its absolute prices without an order list.
  if !self.credits.is_empty() {
    return net_prices(self.credits, self.size)
  }
  // If every standalone quote is zero there is no subtraction to do.
  // Keep a posted reimbursement on its invoice basis, including when
  // participation of a sponsor activates several private refunds.
  if Array::makei(self.size, i => self.values[1 << i]).all(x => x == 0.0) {
    return self.values.map(Fees::line)
  }
  if posted_grid(self.values, []) is Binary {
    return net_prices(self.binary_invoice(), self.size)
  }
  // Both charges and refunds can occur on the same schedule. Keep
  // their common basis intact across member changes and exact reversals.
  if self.values.any(x => x < 0.0) && self.values.any(x => x > 0.0) {
    return net_prices(self.values.map(Fees::line), self.size)
  }
  let standalone = [Fees::zero()]
  let base = [Fees::zero()]
  for i in 0..<self.size {
    let bit = 1 << i
    let fee = Fees::line(-self.values[bit])
    for j in 0..<bit {
      let subtotal = standalone[j].merge(fee)
      standalone.push(subtotal)
      let quoted = self.values[bit | j]
      // A difference of rounded invoices can look like a fine decimal
      // even when the underlying adjustment is recurring. Require the
      // same spare bits as money_grid at the *original* magnitude.
      let billed = subtotal.amount()
      let net = amount_add(quoted, billed)
      let scale = if subtotal.mixed { decimal_grid([net]) } else { 0.0 }
      let magnitude = quoted.abs().max(billed.abs())
      let row = Fees::line(quoted)
      let change = row.merge(subtotal)
      // If the quoted bill cancels the grid-priced orders exactly,
      // the remaining lines keep their own precision. Rounding their
      // subtotal first could turn a full shared refund into a partial one.
      let tail = change.irregular
      // A recurring quote equal to the posted standalone sum is not a
      // grid-price reversal. Its rounding remainder is not a discount.
      let off_grid = !(row.unscaled && net == 0.0) &&
        tail.value() != 0.0 &&
        change.decimal.add_multiple(tail, -1.0e12).value() == 0.0
      if !off_grid &&
        scale > 0.0 &&
        (next_above(magnitude) - magnitude) * scale <= 1.0 / 256.0 {
        base.push(Fees::line(net))
      } else {
        base.push(change)
      }
    }
  }
  base
}

///|
/// Reformulate cost sharing as division of savings over standalone purchases.
pub fn Game::savings(self : Game) -> Game raise Problem {
  if self.kind != Cost {
    raise MixedKinds
  }
  let self = self.contract_model()
  let costs = self.contract_costs()
  let (terms, scale, mixed) = posted_terms(costs)
  let totals = sum_subsets(Array::makei(self.size, i => terms[1 << i]))
  let raw = if mixed {
    subset_totals(Array::makei(self.size, i => costs[1 << i]), 0.0)
  } else {
    []
  }
  let values = Array::makei(totals.length(), i => {
    let gap = totals[i].add_multiple(terms[i], -1.0)
    if raw.is_empty() {
      gap.quotient(scale)
    } else {
      gap.contract_net(raw[i].add(-costs[i]), scale)
    }
  })
  let result = game(Benefit, self.size, values)
  // Switching to savings negates the costs up to an additive standalone
  // amount. Keep the same resource lines for exact partition comparisons.
  if self.pooled is Some(pool) {
    result.with_pool(
      Some({
        ..pool,
        base: pool.base.map(x => x.negate()),
        invoice: pool.net(Cost, self.size).map(x => x.negate()),
        origin: [],
      }),
    )
  } else {
    // A later combination or fixed purchase may cancel part of this
    // saving. Preserve both terms, not just their rounded difference.
    { ..result, credits: self.invoice_changes().map(x => x.negate()), }
  }
}
