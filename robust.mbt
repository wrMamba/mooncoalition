///|
/// Intersection of stable regions for alternative quote sheets. A common
/// budget is necessary because efficiency is an equality in every scenario.
pub fn Game::robust(self : Game, scenarios : Array[Game]) -> Game raise Problem {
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
  game(self.kind, self.size, values)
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
