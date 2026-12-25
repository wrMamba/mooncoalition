///|
#derive(Debug)
pub struct Partition {
  groups : Array[Int32]
  value : Double
  improvement : Double
}

///|
/// The first uncovered player anchors each block, avoiding permutations.
/// At equal values prefer fewer separate contracts.
pub fn Game::best_partition(self : Game) -> Partition raise Problem {
  if self.size > 13 {
    raise InvalidSize(self.size)
  }
  let scale = decimal_grid(
    self.values,
    limit=TICK_LIMIT / self.size.to_double(),
  )
  let prices = self.values.map(x => ticks(x, scale))
  // A tiny contract can disappear from a rounded subtotal, then become
  // the entire improvement once a later block offsets the large amount.
  let score = prices.map(x => Sum::zero().add(x))
  let fees = prices.map(x => if x == 0.0 { 1.0e16 } else { x.abs() })
  let smallest = fees.copy()
  let parts = Array::make(self.grand + 1, 1)
  let first = Array::makei(self.grand + 1, i => i)
  let sign = self.direction()
  for mask in 1..<=self.grand {
    let anchor = mask & -mask
    let free = mask ^ anchor
    let mut remainder = free
    while remainder != 0 {
      let head = mask ^ remainder
      let trial = if scale == 0.0 {
        score[remainder].credit(prices[head])
      } else {
        score[remainder].add(prices[head])
      }
      let fee = smallest[remainder].min(fees[head])
      let count = 1 + parts[remainder]
      let current = score[mask]
      let diff = trial.add(-current.hi).add(-current.lo).value()
      let tied = if scale > 0.0 ||
        fee.min(smallest[mask]) <= endpoint_error(current.value().abs()) {
        diff == 0.0
      } else {
        roundoff_equal(trial.value(), current.value())
      }
      if (!tied && sign * diff > 0.0) || (tied && count < parts[mask]) {
        score[mask] = trial
        smallest[mask] = fee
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
  let value = score[self.grand].value() / scale.max(1.0)
  let improvement = sign *
    score[self.grand].add(-prices[self.grand]).value() /
    scale.max(1.0)
  { groups, value, improvement, }
}
