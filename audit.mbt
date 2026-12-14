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
fn subset_sums(xs : Array[Double]) -> Array[Double] {
  let out = [0.0]
  for x in xs {
    let width = out.length()
    for k in 0..<width {
      out.push(out[k] + x)
    }
  }
  out
}

///|
fn Game::checked_sums(
  self : Game,
  allocation : Array[Double],
) -> Array[Double] raise Problem {
  check_length(allocation.length(), self.size)
  for i, x in allocation {
    if !(x >= -100000000.0 && x <= 100000000.0) {
      raise InvalidAmount(i)
    }
  }
  subset_sums(allocation)
}

///|
/// Includes the empty and grand coalitions for convenient table indexing.
pub fn Game::excesses(
  self : Game,
  allocation : Array[Double],
) -> Array[Double] raise Problem {
  let sums = self.checked_sums(allocation)
  let sign = self.direction()
  for i in 0..<sums.length() {
    sums[i] = sign * (self.values[i] - sums[i])
  }
  sums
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
