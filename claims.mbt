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
  let mut sum = Fees::zero()
  for i, x in face {
    check_amount(x, i)
    if x < 0.0 {
      raise InvalidAmount(i)
    }
    sum = sum.merge(Fees::line(x))
  }
  let total = sum.amount()
  if estate < 0.0 || (estate > total && !roundoff_equal(estate, total)) {
    raise Unbalanced
  }
  { estate, face: face.copy(), }
}

///|
pub fn Claims::guarantees(self : Claims) -> Game raise Problem {
  let (terms, scale, mixed) = posted_terms(self.face + [self.estate])
  let estate = terms.pop().unwrap()
  let promises = sum_subsets(terms)
  let raw = if mixed { subset_totals(self.face, 0.0) } else { [] }
  let all = promises.length() - 1
  // Each promise is a sum of original claims minus the same deficit,
  // not an independently rounded group price. Keep these components
  // if the result is later combined with advances or compensation.
  let credits = [Fees::zero()]
  for i, x in self.face {
    let line = Fees::line(x)
    for j in 0..<(1 << i) {
      credits.push(credits[j].merge(line))
    }
  }
  if !raw.is_empty() && raw[all].add(-self.estate).value() == 0.0 {
    let full = game(Benefit, self.face.length(), raw.map(s => s.value()))
    return { ..full, credits, }
  }
  let values = Array::makei(all + 1, mask => {
    let gap = estate.add_multiple(promises[all ^ mask], -1.0)
    let amount = if raw.is_empty() {
      gap.quotient(scale)
    } else {
      gap.contract_net(
        Sum::zero().add(self.estate).add_multiple(raw[all ^ mask], -1.0),
        scale,
      )
    }
    // Outsiders cannot leave this coalition more than its total face
    // value, even if two different rounding grids meet at full payment.
    if raw.is_empty() || mask == all {
      amount.max(0.0)
    } else {
      amount.max(0.0).min(promises[mask].contract_net(raw[mask], scale))
    }
  })
  values[0] = 0.0
  let result = game(Benefit, self.face.length(), values)
  let loss = credits[all].difference(Fees::line(self.estate))
  for m, value in values {
    credits[m] = if value == 0.0 {
      Fees::zero()
    } else {
      credits[m].difference(loss)
    }
  }
  { ..result, credits, }
}

///|
/// Water filling with a cap per claimant. Freeze every saturated claimant
/// before recalculating the common level for the remaining ones.
fn fill_caps(caps : Array[Double], pool : Double) -> Array[Double] {
  let result = Array::make(caps.length(), 0.0)
  let pending = Array::make(caps.length(), true)
  let mut count = caps.length()
  let (terms, scale, mixed) = posted_terms(caps + [pool])
  let mut rest = terms.pop().unwrap()
  let mut raw = Sum::zero().add(pool)
  while count > 0 {
    let n = count.to_double()
    let level = (if mixed {
      rest.contract_net(raw, scale, divisor=n)
    } else {
      rest.quotient(scale * n)
    }).max(0.0)
    let mut changed = false
    for i, x in caps {
      if pending[i] && x <= level {
        pending[i] = false
        rest = rest.add_multiple(terms[i], -1.0)
        raw = raw.add(-x)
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
fn Claims::paid_in_full(self : Claims) -> Bool {
  self.face
  .fold(init=Sum::zero(), (sum, x) => sum.add(x))
  .add(-self.estate)
  .value() ==
  0.0
}

///|
pub fn Claims::equal_awards(self : Claims) -> Array[Double] {
  if self.paid_in_full() {
    self.face.copy()
  } else {
    fill_caps(self.face, self.estate)
  }
}

///|
pub fn Claims::equal_losses(self : Claims) -> Array[Double] {
  // Lower the common loss threshold from the largest face amount.
  // Spend the estate directly instead of first subtracting a tiny estate
  // from the sum of all claims. Each step admits another distinct level.
  let mut level = self.face.fold(init=0.0, (a, b) => a.max(b))
  if self.paid_in_full() {
    return self.face.copy()
  }
  let (terms, scale, partial) = posted_terms(self.face + [self.estate])
  let mut remaining = terms.pop().unwrap()
  let largest = level.max(self.estate)
  let mut raw = Sum::zero().add(self.estate)
  while level > 0.0 {
    let mut next = 0.0
    let mut count = 0
    let mut high = Sum::zero()
    let mut low = Sum::zero()
    for i, x in self.face {
      if x >= level {
        count += 1
        if x == level {
          high = terms[i]
        }
      } else if x > next {
        next = x
        low = terms[i]
      }
    }
    let n = count.to_double()
    let step = low.add_multiple(high, -1.0)
    let after = remaining.add_multiple(step, n)
    let raw_after = raw.add_multiple(Sum::zero().add(next).add(-level), n)
    // A binary loss can move a decimal award by one ulp even when
    // every subtraction is exact. Prefer unique ticks on a common
    // grid; claims below the loss must not change that decision.
    let mixed = if partial {
      let active = self.face.filter(x => x >= level)
      let grid = decimal_grid(active, extra=[self.estate])
      grid == 0.0 || (next_above(largest) - largest) * grid >= 1.0
    } else {
      false
    }
    if after.value() <= 0.0 || (mixed && raw_after.value() == 0.0) {
      // When every affected claimant admits the same loss exactly in
      // the supplied binary amounts, converting just one of the faces
      // to decimal must not change an already aligned award.
      if mixed && count > 1 && raw_after.value() <= 0.0 {
        let loss = wide_product(level, n).add_multiple(raw, -1.0)
        let shift = loss.quotient(n)
        if shift >= next &&
          shift <= level &&
          loss.add_multiple(wide_product(shift, n), -1.0).value() == 0.0 &&
          self.face.all(x => {
            x < level ||
            Sum::zero().add(x).add(-shift).add(-(x - shift)).value() == 0.0
          }) {
          return self.face.map(x => (x - shift).max(0.0))
        }
      }
      // Defer division until the difference in face amounts has been
      // included. Rounded per-person losses can move an aligned award.
      return Array::makei(self.face.length(), i => {
        let x = self.face[i]
        if x < level {
          0.0
        } else {
          let extra = terms[i].add_multiple(high, -1.0)
          let award = remaining.add_multiple(extra, n)
          if mixed {
            let unscaled = raw.add_multiple(Sum::zero().add(x).add(-level), n)
            award.contract_net(unscaled, scale, divisor=n).min(x).max(0.0)
          } else {
            award.quotient(scale * n).min(x)
          }
        }
      })
    }
    raw = raw_after
    remaining = after
    level = next
  }
  self.face.copy()
}
