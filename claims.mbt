///|
/// Shortfall model with transferable claims. Each coalition guarantees what
/// remains after all outsiders receive their nominal claims.
pub struct Claims {
  estate : Double
  priv face : Array[Double]
}

///|
pub fn claims(estate : Double, face : Array[Double]) -> Claims raise Problem {
  ignore(capacity(face.length()))
  check_amount(estate, 0)
  let mut sum = Sum::zero()
  for i, x in face {
    check_amount(x, i)
    if x < 0.0 {
      raise InvalidAmount(i)
    }
    sum = sum.credit(x)
  }
  let total = sum.value()
  if estate < 0.0 || (estate > total && !roundoff_equal(estate, total)) {
    raise Unbalanced
  }
  { estate, face: face.copy(), }
}

///|
pub fn Claims::guarantees(self : Claims) -> Game raise Problem {
  let promises = subset_totals(self.face)
  let all = promises.length() - 1
  let values = Array::makei(all + 1, mask => {
    (-promises[all ^ mask].credit(-self.estate).value()).max(0.0)
  })
  values[0] = 0.0
  game(Benefit, self.face.length(), values)
}

///|
/// Water filling with a cap per claimant. Freeze every saturated claimant
/// before recalculating the common level for the remaining ones.
fn fill_caps(caps : Array[Double], pool : Double) -> Array[Double] {
  let result = Array::make(caps.length(), 0.0)
  let pending = Array::make(caps.length(), true)
  let mut count = caps.length()
  let mut rest = Sum::zero().credit(pool)
  while count > 0 {
    let level = rest.value().max(0.0) / count.to_double()
    let mut changed = false
    for i, x in caps {
      if pending[i] && x <= level {
        pending[i] = false
        rest = rest.credit(-x)
        count -= 1
        result[i] = x
        changed = true
      }
    }
    if !changed {
      for i in 0..<caps.length() {
        if pending[i] {
          result[i] = level
        }
      }
      break
    }
  }
  result
}

///|
pub fn Claims::equal_awards(self : Claims) -> Array[Double] {
  fill_caps(self.face, self.estate)
}

///|
pub fn Claims::equal_losses(self : Claims) -> Array[Double] {
  // Lower the common loss threshold from the largest face amount.
  // Spend the estate directly instead of first subtracting a tiny estate
  // from the sum of all claims. Each step admits another distinct level.
  let mut level = self.face.fold(init=0.0, (a, b) => a.max(b))
  let mut remaining = Sum::zero().add(self.estate)
  while level > 0.0 {
    let mut next = 0.0
    let mut count = 0
    for x in self.face {
      if x >= level {
        count += 1
      } else {
        next = next.max(x)
      }
    }
    let mut after = remaining
    for _ in 0..<count {
      after = after.credit(-level).credit(next)
    }
    if after.value() <= 0.0 {
      let part = remaining.value() / count.to_double()
      return self.face.map(x => {
        if x < level {
          0.0
        } else {
          amount_add(amount_add(x, -level), part).min(x)
        }
      })
    }
    remaining = after
    level = next
  }
  self.face.copy()
}
