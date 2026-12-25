///|
/// Solve a small augmented system in place. Constraints have integer
/// coefficients of magnitude at most one. Pivoting only touches the suffix.
fn solve(rows : Array[Array[Double]]) -> Array[Double]? {
  let n = rows.length()
  for col in 0..<n {
    let mut best = col
    for i in (col + 1)..<n {
      if rows[i][col].abs() > rows[best][col].abs() {
        best = i
      }
    }
    let pivot = rows[best]
    let divisor = pivot[col]
    if divisor.abs() < 0.0000000001 {
      return None
    }
    rows[best] = rows[col]
    rows[col] = pivot
    for k in col..<=n {
      pivot[k] = pivot[k] / divisor
    }
    for i in 0..<n {
      if i == col {
        continue
      }
      let scale = rows[i][col]
      if scale == 0.0 {
        continue
      }
      for k in col..<=n {
        rows[i][k] = rows[i][k] - scale * pivot[k]
      }
    }
  }
  Some(Array::makei(n, i => rows[i][n]))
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
/// the integer Gram and balance matrices of order <= 5. Every intermediate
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
