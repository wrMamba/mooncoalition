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
  let scale = solver_scale(self.values, [epsilon])
  let bounds = self.bounds(epsilon, scale)
  let grid = self.grid_faces(epsilon)
  let vertices = []
  let exact = []
  let bases = []
  combinations(self.grand - 1, self.size - 1, fn(active) {
    let rows = [self.normal(self.grand)]
    let rhs = [bounds[self.grand]]
    for mask in active {
      rows.push(self.normal(mask))
      rhs.push(bounds[mask])
    }
    guard solve_basis(rows, rhs) is Some(p) else { return }
    let decimal = grid[self.grand] && active.all(m => grid[m])
    if decimal &&
      !self.check_faces(p.den, mask => p.subtotal(mask), bounds, grid) {
      return
    }
    let candidate = p.amounts(scale)
    let tolerance = geometry_tolerance(candidate, epsilon)
    if !self.feasible(candidate, epsilon, tolerance~, geometric=true) {
      return
    }
    for i, other in vertices {
      if candidate == other {
        return
      }
      if !(decimal && exact[i]) &&
        near_point(candidate, other, tolerance~) &&
        (
          self.on_faces(candidate, bases[i], epsilon) ||
          self.on_faces(other, active, epsilon)
        ) {
        return
      }
    }
    vertices.push(candidate)
    bases.push(active.copy())
    exact.push(decimal)
  })
  vertices
}

///|
fn Game::grid_faces(self : Game, epsilon : Double) -> Array[Bool] {
  let exact = on_amount_grid(epsilon)
  self.values.map(x => exact && on_amount_grid(x))
}

///|
/// Test decimal constraints in numerator units, before rounding shares.
fn Game::check_faces(
  self : Game,
  den : Double,
  subtotal : (Int32) -> Sum,
  bounds : Array[Sum],
  grid : Array[Bool],
) -> Bool {
  for mask in 1..<self.grand {
    if !grid[mask] {
      continue
    }
    let gap = subtotal(mask).add_multiple(bounds[mask], -den)
    let excess = -self.direction() * gap.value()
    if (if den > 0.0 { excess } else { -excess }) > 0.0 {
      return false
    }
  }
  true
}

///|
fn Game::normal(self : Game, mask : Int32) -> Array[Double] {
  Array::makei(self.size, i => ((mask >> i) & 1).to_double())
}

///|
fn Game::bounds(self : Game, epsilon : Double, scale : Double) -> Array[Sum] {
  let slack = lifted(-self.direction() * epsilon, scale)
  Array::makei(self.grand + 1, mask => {
    let b = lifted(self.values[mask], scale)
    if mask == self.grand {
      b
    } else {
      b.add(slack.hi).add(slack.lo)
    }
  })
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
/// A vertex is determined by the budget and its independent tight faces.
/// Compare those equations rather than a nearly zero residual coordinate
/// obtained by subtracting rounded shares. If a quote equals the budget,
/// test the complementary sum against zero on its own scale.
fn Game::on_faces(
  self : Game,
  point : Array[Double],
  active : Array[Int32],
  epsilon : Double,
) -> Bool {
  for mask in active {
    let complement = self.values[mask] == self.total()
    let group = if complement { self.grand ^ mask } else { mask }
    let mut total = Sum::zero()
    let mut magnitude = 0.0
    for i, x in point {
      if (group & (1 << i)) != 0 {
        total = total.credit(x)
        magnitude += x.abs()
      }
    }
    let delta = if complement {
      -total.value()
    } else {
      total.credit(-self.values[mask]).value()
    }
    if amount_add(delta, self.direction() * epsilon).abs() >
      endpoint_error(magnitude.max(epsilon.abs())) {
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
  geometric~ : Bool = false,
) -> Bool {
  let sums = subset_totals(point)
  if sums[self.grand].credit(-self.total()).value().abs() > tolerance {
    return false
  }
  let magnitudes = if geometric {
    subset_sums(point.map(x => x.abs()))
  } else {
    []
  }
  for mask in 1..<self.grand {
    let quote = self.values[mask]
    let excess = -self.direction() * sums[mask].credit(-quote).value()
    let limit = if geometric {
      // Opposite signs can cancel differences computed earlier at a
      // larger scale. Propagate only the errors of tight individual caps.
      let mut error = endpoint_error(magnitudes[mask].max(epsilon.abs()))
      if magnitudes[mask] > sums[mask].value().abs() {
        for i, x in point {
          let bit = 1 << i
          if (mask & bit) != 0 {
            let delta = amount_add(self.values[bit], -x)
            let bound = self.face_error(bit, x.abs(), epsilon)
            if amount_add(self.direction() * delta, -epsilon).abs() <= bound {
              error = error.max(bound)
            }
          }
        }
      }
      // An exact zero bound must not inherit the scale of a loose cap
      // on the other side of the interval.
      if self.values[self.grand ^ mask] == self.total() &&
        amount_add(self.direction() * sums[mask].value(), -epsilon) > error {
        return false
      }
      tolerance.min(error.max(self.face_error(mask, magnitudes[mask], epsilon)))
    } else {
      tolerance
    }
    if amount_add(excess, -epsilon) > limit {
      return false
    }
  }
  true
}

///|
/// Only a nearly coincident opposite bound can introduce the scale of a
/// large complementary payment into a small direct constraint. If the
/// opposite quote is the budget, that subtraction is exact instead.
fn Game::face_error(
  self : Game,
  mask : Int32,
  magnitude : Double,
  epsilon : Double,
) -> Double {
  let quote = self.values[mask]
  let other = self.values[self.grand ^ mask]
  let direct = magnitude.max(quote.abs()).max(epsilon.abs())
  let error = endpoint_error(direct)
  if other == self.total() {
    return error
  }
  let opposite = amount_add(self.total(), -other)
  let width = amount_add(
    amount_add(quote, -opposite),
    -2.0 * self.direction() * epsilon,
  )
  let roundoff = endpoint_error(self.total().abs().max(other.abs()))
  if width.abs() <= roundoff {
    error.max(roundoff)
  } else {
    error
  }
}
