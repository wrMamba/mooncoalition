///|
/// Vertices of the uniform epsilon-core in original amount coordinates.
/// For costs a positive relaxation raises every proper coalition's cap.
pub fn Game::core_vertices(
  self : Game,
  epsilon~ : Double = 0.0,
) -> Array[Array[Double]] raise Problem {
  if self.size > 5 {
    raise InvalidSize(self.size)
  }
  check_relaxation(epsilon)
  let vertices = []
  combinations(self.grand - 1, self.size - 1, fn(active) {
    let rows = [self.equation(self.grand, None)]
    for mask in active {
      rows.push(self.equation(mask, Some(epsilon)))
    }
    guard solve(rows) is Some(candidate) else { return }
    if !self.feasible(candidate, epsilon) {
      return
    }
    for other in vertices {
      if near_point(candidate, other) {
        return
      }
    }
    vertices.push(candidate)
  })
  vertices
}

///|
fn Game::equation(
  self : Game,
  mask : Int32,
  epsilon : Double?,
) -> Array[Double] {
  let row = Array::makei(self.size, i => {
    if (mask & (1 << i)) != 0 {
      1.0
    } else {
      0.0
    }
  })
  let mut rhs = self.values[mask]
  match epsilon {
    Some(e) => rhs -= self.direction() * e
    None => ()
  }
  row.push(rhs)
  row
}

///|
fn near_point(a : Array[Double], b : Array[Double]) -> Bool {
  for i, x in a {
    if (x - b[i]).abs() > 0.0000001 {
      return false
    }
  }
  true
}

///|
fn Game::feasible(self : Game, point : Array[Double], epsilon : Double) -> Bool {
  let sums = subset_sums(point)
  if (sums[self.grand] - self.total()).abs() > 0.0000001 {
    return false
  }
  for mask in 1..<self.grand {
    if self.direction() * (self.values[mask] - sums[mask]) > epsilon + 0.0000001 {
      return false
    }
  }
  true
}
