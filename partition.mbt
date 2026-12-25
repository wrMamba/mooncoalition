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
  let score = self.values.copy()
  let parts = Array::make(self.grand + 1, 1)
  let first = Array::makei(self.grand + 1, i => i)
  let sign = self.direction()
  for mask in 1..<=self.grand {
    let anchor = mask & -mask
    let free = mask ^ anchor
    let mut remainder = free
    while remainder != 0 {
      let head = mask ^ remainder
      let trial = self.values[head] + score[remainder]
      let count = 1 + parts[remainder]
      let tied = roundoff_equal(trial, score[mask])
      if (!tied && sign * (trial - score[mask]) > 0.0) ||
        (tied && count < parts[mask]) {
        score[mask] = trial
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
  let value = score[self.grand]
  { groups, value, improvement: sign * (value - self.total()), }
}
