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
    // Solve the 0/1 equations without intermediate rounded pivots. A
    // large constant component must not set the precision of a small one.
    let rhs = rows.map(row => row[self.size])
    for row in rows {
      ignore(row.pop())
    }
    guard invert_scaled(rows) is Some(den) else { return }
    let candidate = rows.map(row => {
      let mut amount = Sum::zero()
      for j, b in rhs {
        let term = wide_product(row[self.size + j], b)
        amount = amount.add(term.hi).add(term.lo)
      }
      amount.value() / (den * scale.max(1.0))
    })
    let tolerance = geometry_tolerance(candidate, epsilon)
    if !self.feasible(candidate, epsilon, tolerance~, geometric=true) {
      return
    }
    for other in vertices {
      if near_point(candidate, other, tolerance~, geometric=true) {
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
    Some(e) =>
      if scale == 0.0 {
        rhs = amount_add(rhs, -self.direction() * e)
      } else {
        rhs -= self.direction() * ticks(e, scale)
      }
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
  geometric~ : Bool = false,
) -> Bool {
  for i, x in a {
    let limit = if geometric {
      tolerance.min(endpoint_error(x.abs().max(b[i].abs())))
    } else {
      tolerance
    }
    if (x - b[i]).abs() > limit {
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
