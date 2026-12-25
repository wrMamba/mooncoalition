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
  target : Array[Double],
  direction : Double,
) -> Array[Double]? {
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
  let scale = decimal_grid(target, extra=rows.map(row => row[width]))
  let y = target.map(x => ticks(x, scale))
  let residual = rows.map(row => {
    let mut rhs = Sum::zero().add(-ticks(row[width], scale))
    for i in 0..<width {
      if row[i] != 0.0 {
        rhs = rhs.add(y[i])
      }
    }
    rhs
  })
  let result = y.map(x => wide_product(x, den))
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
        result[i] = result[i].add(-weight.hi).add(-weight.lo)
      }
    }
  }
  Some(result.map(x => x.value() / (den * scale.max(1.0))))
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
  let budget = self.equation(self.grand, None)
  for width in 0..<self.size {
    combinations(self.grand - 1, width, fn(active) {
      if answer is Some(_) {
        return
      }
      let rows = [budget]
      for mask in active {
        rows.push(self.equation(mask, Some(epsilon)))
      }
      guard project_face(rows, target, self.direction()) is Some(point) else {
        return
      }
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
