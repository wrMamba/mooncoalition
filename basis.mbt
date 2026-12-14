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
