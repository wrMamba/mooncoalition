///|
/// Keep common denominators through the feasibility check. Rounding a
/// large coordinate to Double first can hide a small, real budget deficit.
priv struct BasisPoint {
  nums : Array[Sum]
  den : Double
}

///|
fn BasisPoint::amounts(self : BasisPoint, scale : Double) -> Array[Double] {
  self.nums.map(x => x.quotient(self.den * scale))
}

///|
fn BasisPoint::subtotal(self : BasisPoint, mask : Int32) -> Sum {
  let mut total = Sum::zero()
  for i, x in self.nums {
    if (mask & (1 << i)) != 0 {
      total = total.add(x.hi).add(x.lo)
    }
  }
  total
}

///|
/// Apply a small integer inverse before dividing. A large common offset
/// must cancel out before we round a small share or the LP objective.
fn solve_basis(
  rows : Array[Array[Double]],
  rhs : Array[Sum],
  dual_sign~ : Double = 0.0,
) -> BasisPoint? {
  guard invert_scaled(rows) is Some(den) else { return None }
  let n = rows.length()
  // For a least-core basis the objective row gives the dual weights
  // (up to the cost/benefit sign). A negative weight cannot certify a
  // minimum; another basis covers that vertex if it is degenerate.
  if dual_sign != 0.0 {
    for j in 1..<n {
      if dual_sign * rows[n - 1][n + j] * den < 0.0 {
        return None
      }
    }
  }
  let nums = rows.map(row => {
    let mut amount = Sum::zero()
    for j, b in rhs {
      amount = amount.add_multiple(b, row[n + j])
    }
    amount
  })
  Some({ nums, den, })
}

///|
fn solve(
  rows : Array[Array[Double]],
  rhs~ : Array[Sum] = [],
  scale~ : Double = 1.0,
  dual_sign~ : Double = 0.0,
) -> Array[Double]? {
  let n = rows.length()
  let prices = if rhs.is_empty() {
    rows.map(row => Sum::zero().add(row.pop().unwrap()))
  } else {
    rhs
  }
  solve_basis(rows, prices, dual_sign~).map(p => {
    let amounts = p.amounts(scale)
    if dual_sign != 0.0 && on_amount_grid(amounts[n - 1]) {
      // A rounded LP optimum will itself be used as an exact decimal
      // constraint. Compare against the undivided bound in common ticks.
      let q = amounts[n - 1]
      let unit = scale.max(decimal_grid([q]))
      let gap = Sum::zero()
        .add_multiple(p.nums[n - 1], unit / scale)
        .add_multiple(lifted(q, unit), -p.den)
      if gap.value() * p.den > 0.0 {
        amounts[n - 1] = next_above(q)
      }
    }
    amounts
  })
}

///|
/// Enumerate ascending choices from 1..=limit without allocating a list of bases.
/// The callback must copy its argument if it needs to retain it.
fn combinations(
  limit : Int32,
  width : Int32,
  visit : (Array[Int32]) -> Unit,
) -> Unit {
  if width > limit {
    return
  }
  let basis = Array::makei(width, i => i + 1)
  while true {
    visit(basis)
    let mut i = width - 1
    while i >= 0 && basis[i] == limit - width + i + 1 {
      i -= 1
    }
    if i < 0 {
      break
    }
    basis[i] += 1
    for j in (i + 1)..<width {
      basis[j] = basis[j - 1] + 1
    }
  }
}

///|
/// Fraction-free elimination of [A | I] into [d I | d A^-1]. Only for
/// Gram/balance matrices of order <= 5 and 0/±1 systems of order <= 6. Every intermediate
/// entry is a minor (bounded by (5 sqrt(5))^5), so products are exact in
/// Double and divisions by the preceding pivot have integer results.
fn invert_scaled(rows : Array[Array[Double]]) -> Double? {
  let n = rows.length()
  for i, row in rows {
    for j in 0..<n {
      row.push(if i == j { 1.0 } else { 0.0 })
    }
  }
  let mut previous = 1.0
  for k in 0..<n {
    let mut r = k
    while r < n && rows[r][k] == 0.0 {
      r += 1
    }
    if r == n {
      return None
    }
    let pivot = rows[r]
    rows[r] = rows[k]
    rows[k] = pivot
    for i, row in rows {
      if i == k {
        continue
      }
      let multiplier = row[k]
      for j in 0..<(2 * n) {
        if j != k {
          row[j] = (pivot[k] * row[j] - multiplier * pivot[j]) / previous
        }
      }
      row[k] = 0.0
    }
    previous = pivot[k]
  }
  Some(previous)
}
