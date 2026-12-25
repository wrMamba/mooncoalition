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
  let common = decimal_grid(self.values, extra=[epsilon], limit=1.0e13)
  let vertices = []
  combinations(self.grand - 1, self.size - 1, fn(active) {
    // A slack constraint with a repeating price is not in this system.
    let scale = if common > 0.0 {
      common
    } else {
      decimal_grid(
        active.map(m => self.values[m]),
        extra=[self.total(), epsilon],
        limit=1.0e13,
      )
    }
    let rows = [self.equation(self.grand, None, scale~)]
    for mask in active {
      rows.push(self.equation(mask, Some(epsilon), scale~))
    }
    guard solve(rows) is Some(candidate) else { return }
    if scale > 1.0 {
      for i in 0..<self.size {
        candidate[i] /= scale
      }
    }
    let tolerance = geometry_tolerance(candidate, epsilon)
    if !self.feasible(candidate, epsilon, tolerance~) {
      return
    }
    for other in vertices {
      if near_point(candidate, other, tolerance~) {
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
  scale~ : Double = 0.0,
) -> Array[Double] {
  let row = Array::makei(self.size, i => {
    if (mask & (1 << i)) != 0 {
      1.0
    } else {
      0.0
    }
  })
  let mut rhs = ticks(self.values[mask], scale)
  match epsilon {
    Some(e) => rhs -= self.direction() * ticks(e, scale)
    None => ()
  }
  row.push(rhs)
  row
}

///|
/// The audit threshold is an upper bound, not a grid size for the solver.
/// Preserve distinct tiny vertices and faces, allowing elimination roundoff.
fn geometry_tolerance(xs : Array[Double], initial : Double) -> Double {
  let mut magnitude = initial.abs()
  for x in xs {
    magnitude = magnitude.max(x.abs())
  }
  (4.0e-14 * magnitude).min(1.0e-7)
}

///|
fn near_point(
  a : Array[Double],
  b : Array[Double],
  tolerance~ : Double = 1.0e-7,
) -> Bool {
  for i, x in a {
    if (x - b[i]).abs() > tolerance {
      return false
    }
  }
  true
}

///|
fn Game::feasible(
  self : Game,
  point : Array[Double],
  epsilon : Double,
  tolerance~ : Double = 1.0e-7,
) -> Bool {
  let sums = subset_sums(point, money=true)
  if amount_add(sums[self.grand], -self.total()).abs() > tolerance {
    return false
  }
  for mask in 1..<self.grand {
    let excess = self.direction() * amount_add(self.values[mask], -sums[mask])
    if amount_add(excess, -epsilon) > tolerance {
      return false
    }
  }
  true
}
