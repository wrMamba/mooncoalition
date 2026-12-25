///|
/// Shortfall model with transferable claims. Each coalition guarantees what
/// remains after all outsiders receive their nominal claims.
pub struct Claims {
  estate : Double
  priv face : Array[Double]
  priv total : Double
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
  { estate, face: face.copy(), total, }
}

///|
pub fn Claims::guarantees(self : Claims) -> Game raise Problem {
  let promises = subset_sums(self.face, money=true)
  let all = promises.length() - 1
  let values = Array::makei(all + 1, mask => {
    amount_add(self.estate, -promises[all ^ mask]).max(0.0)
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
  let lost = fill_caps(self.face, amount_add(self.total, -self.estate).max(0.0))
  Array::makei(self.face.length(), i => amount_add(self.face[i], -lost[i]))
}
