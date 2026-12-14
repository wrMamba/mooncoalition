///|
/// Return inclusion-minimal blocking sets. A subset OR transform propagates
/// blocking witnesses through all supersets, including non-blocking ones.
pub fn Game::minimal_blockers(
  self : Game,
  allocation : Array[Double],
) -> Array[Int32] raise Problem {
  let gaps = self.excesses(allocation)
  let contains = Array::make(self.grand + 1, false)
  let out = []
  for mask in 1..<self.grand {
    let mut bits = mask
    while bits != 0 {
      let bit = bits & -bits
      if contains[mask ^ bit] {
        contains[mask] = true
        break
      }
      bits = bits ^ bit
    }
    if gaps[mask] > 0.0000001 && !contains[mask] {
      out.push(mask)
      contains[mask] = true
    }
  }
  out
}

///|
#derive(Debug)
pub struct Objection {
  player : Int32
  against : Int32
  group : Int32
  excess : Double
}

///|
/// For each ordered pair find the strongest objection including the first
/// player and excluding the second. Results are ordered by (player, against).
pub fn Game::objections(
  self : Game,
  allocation : Array[Double],
) -> Array[Objection] raise Problem {
  let gaps = self.excesses(allocation)
  let out = []
  for player in 0..<self.size {
    let bit = 1 << player
    for against in 0..<self.size {
      if player == against {
        continue
      }
      let free = self.grand ^ bit ^ (1 << against)
      let mut extra = free
      let mut group = bit
      while extra != 0 {
        let trial = bit | extra
        if gaps[trial] > gaps[group] ||
          (gaps[trial] == gaps[group] && trial < group) {
          group = trial
        }
        extra = (extra - 1) & free
      }
      out.push({ player, against, group, excess: gaps[group], })
    }
  }
  out
}
