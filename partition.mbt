///|
#derive(Debug)
pub struct Partition {
  groups : Array[Int32]
  value : Double
  improvement : Double
}

///|
/// Retain the low bits of repeated fees when comparing a split against
/// one contract. Rounding the full invoice first would let two disjoint
/// groups gain from paying exactly the same resource lines separately.
fn Game::partition_terms(self : Game) -> (Array[Sum], Array[Sum], Double, Bool) {
  if self.pooled is Some(pool) {
    let repeat = pool.repeated(self.size)
    let binary = []
    let decimal = []
    let mut mixed = false
    for i, cost in pool.base {
      mixed = mixed || cost.mixed || repeat[i].mixed
      binary.push(cost.binary.add_multiple(repeat[i].binary, self.direction()))
      decimal.push(
        cost.decimal.add_multiple(repeat[i].decimal, self.direction()),
      )
    }
    return (decimal, binary, 1.0e12, mixed)
  }
  let costs = self.contract_costs()
  let (terms, scale, mixed) = posted_terms(costs)
  (terms, costs.map(x => Sum::zero().add(x)), scale, mixed)
}

///|
/// The first uncovered player anchors each block, avoiding permutations.
/// At equal values prefer fewer separate contracts.
pub fn Game::best_partition(self : Game) -> Partition raise Problem {
  if self.size > 13 {
    raise InvalidSize(self.size)
  }
  // Align each contract separately. The whole table may not fit one
  // exact grid, but a subtotal of up to 13 decimal contracts still fits
  // a compensated pair. Do not turn an exact gain into a relative tie
  // before a later contract cancels the large subtotal.
  // Private resource fees occur exactly once in every split. Compare
  // the remaining contracts and restore the full prices for the result.
  let self = self.contract_model()
  let (prices, costs, scale, mixed) = self.partition_terms()
  let score = prices.copy()
  let raw = costs.copy()
  let parts = Array::make(self.grand + 1, 1)
  let first = Array::makei(self.grand + 1, i => i)
  let sign = self.direction()
  for mask in 1..<=self.grand {
    let anchor = mask & -mask
    let free = mask ^ anchor
    let mut remainder = free
    while remainder != 0 {
      let head = mask ^ remainder
      let trial = score[remainder].add(prices[head].hi).add(prices[head].lo)
      let count = 1 + parts[remainder]
      let current = score[mask]
      let binary = raw[remainder].merge(costs[head])
      // Compare every challenger against the same unsplit reference.
      // Otherwise A=B in binary and A=C in decimal can make a tie with
      // the original contract displace a strictly better split.
      let diff = if mixed &&
        binary.add_multiple(costs[mask], -1.0).value() == 0.0 {
        prices[mask].add(-current.hi).add(-current.lo).value()
      } else if mixed &&
        binary.add(-raw[mask].hi).add(-raw[mask].lo).value() == 0.0 {
        0.0
      } else {
        let delta = trial.add(-current.hi).add(-current.lo)
        let original = binary.add(-raw[mask].hi).add(-raw[mask].lo)
        if mixed && delta.mixed_difference(original) {
          original.value()
        } else {
          delta.value()
        }
      }
      // An exact binary increment can be much smaller than the subtotal
      // too. Compare the compensated difference, not the rounded scores.
      if sign * diff > 0.0 || (diff == 0.0 && count < parts[mask]) {
        score[mask] = trial
        raw[mask] = binary
        parts[mask] = count
        first[mask] = head
      }
      remainder = (remainder - 1) & free
    }
  }
  let groups = []
  let mut pending = self.grand
  while pending != 0 {
    let head = first[pending]
    groups.push(head)
    pending = pending ^ head
  }
  let net = score[self.grand].add_multiple(prices[self.grand], -1.0)
  let value = if self.pooled is Some(_) {
    groups
    .fold(init=Fees::zero(), (s, m) => s.merge(Fees::line(self.values[m])))
    .amount()
  } else if mixed {
    score[self.grand].contract_net(raw[self.grand], scale)
  } else {
    score[self.grand].quotient(scale)
  }
  let improvement = sign *
    (if mixed {
      net.contract_net(
        raw[self.grand].add_multiple(costs[self.grand], -1.0),
        scale,
      )
    } else {
      net.quotient(scale)
    })
  { groups, value, improvement, }
}
