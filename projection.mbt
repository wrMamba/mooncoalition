///|
/// Nearest point on the stable region under squared Euclidean distance.
#derive(Debug)
pub struct Projection {
  allocation : Array[Double]
  squared_distance : Double
  active : Array[Int32]
}

///|
/// For the affine space A x = b, solve (A A^T) lambda = A target - b.
/// Dependent systems are covered by smaller active sets.
fn project_face(
  rows : Array[Array[Double]],
  bounds : Array[Sum],
  target : Array[Sum],
  direction : Double,
) -> ((Int32) -> Sum, Double)? {
  let width = target.length()
  let gram = []
  for row in rows {
    let line = []
    for other in rows {
      let mut dot = 0.0
      for i in 0..<width {
        dot += row[i] * other[i]
      }
      line.push(dot)
    }
    gram.push(line)
  }
  // A full-rank Gram matrix has positive leading minors, so the common
  // denominator is positive. Keep it until after subtracting the normals:
  // a large shift along the budget normal must cancel out, not buy slack.
  guard invert_scaled(gram) is Some(den) else { return None }
  let n = rows.length()
  let residual = Array::makei(n, j => {
    let mut rhs = Sum::zero().add(-bounds[j].hi).add(-bounds[j].lo)
    for i in 0..<width {
      if rows[j][i] != 0.0 {
        rhs = rhs.add(target[i].hi).add(target[i].lo)
      }
    }
    rhs
  })
  let normal_map = Array::makei(width, _ => Array::make(n, 0.0))
  for j, row in rows {
    let mut weight = Sum::zero()
    for k in 0..<n {
      weight = weight.add_multiple(residual[k], gram[j][n + k])
    }
    // Only the budget multiplier is free (KKT).
    if j > 0 && direction * weight.value() > 0.0 {
      return None
    }
    for i in 0..<width {
      if row[i] != 0.0 {
        for k in 0..<n {
          normal_map[i][k] += gram[j][n + k]
        }
      }
    }
  }
  // A tight subtotal, just like a fixed coordinate, has no contribution
  // from the target. Sum the small integer coefficients first so even
  // wildly different target scales cancel before the amounts are used.
  let subtotal = fn(mask : Int32) {
    let coeffs = Array::make(n, 0.0)
    for i in 0..<width {
      if (mask & (1 << i)) != 0 {
        for k in 0..<n {
          coeffs[k] += normal_map[i][k]
        }
      }
    }
    let mut x = Sum::zero()
    for k, b in bounds {
      x = x.add_multiple(b, coeffs[k])
    }
    for j, y in target {
      let mut coeff = if (mask & (1 << j)) != 0 { den } else { 0.0 }
      for k, row in rows {
        coeff -= coeffs[k] * row[j]
      }
      if coeff != 0.0 {
        x = x.add_multiple(y, coeff)
      }
    }
    x
  }
  Some((subtotal, den))
}

///|
/// Consider the interior and all face dimensions. Projecting onto vertices
/// alone would miss a minimum lying in the relative interior of an edge.
pub fn Game::nearest(
  self : Game,
  target : Array[Double],
  epsilon~ : Double = 0.0,
) -> Projection? raise Problem {
  if self.size > 5 {
    raise InvalidSize(self.size)
  }
  check_length(target.length(), self.size)
  for i, x in target {
    check_amount(x, i)
  }
  check_relaxation(epsilon)
  let mut answer = None
  let scale = solver_scale(self.values, target).max(decimal_grid([epsilon]))
  let bounds = self.bounds(epsilon, scale)
  let y = target.map(x => lifted(x, scale))
  let grid = self.grid_faces(epsilon)
  let budget = self.normal(self.grand)
  for width in 0..<self.size {
    combinations(self.grand - 1, width, fn(active) {
      if answer is Some(_) {
        return
      }
      let rows = [budget]
      let rhs = [bounds[self.grand]]
      for mask in active {
        rows.push(self.normal(mask))
        rhs.push(bounds[mask])
      }
      guard project_face(rows, rhs, y, self.direction())
        is Some((subtotal, den)) else {
        return
      }
      if grid[self.grand] &&
        active.all(m => grid[m]) &&
        !self.check_faces(den, subtotal, bounds, grid) {
        return
      }
      let point = Array::makei(self.size, i => {
        subtotal(1 << i).quotient(den * scale)
      })
      let mut distance = 0.0
      for i, x in point {
        let diff = x - target[i]
        distance += diff * diff
      }
      let tolerance = geometry_tolerance(point, epsilon)
      if !self.feasible(point, epsilon, tolerance~, geometric=true) {
        return
      }
      answer = Some({
        allocation: point,
        squared_distance: distance,
        active: active.copy(),
      })
    })
    if answer is Some(_) {
      break
    }
  }
  answer
}
