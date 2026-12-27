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
  let raw = if epsilon == 0.0 { bounds } else { self.bounds(0.0, scale) }
  let grid = self.grid_faces(epsilon)
  let quotes = self.grid_faces(0.0)
  let all_exact = grid.all(x => x)
  let every = Array::make(self.grand + 1, true)
  let mut priority = 0
  let proper = Array::makei(self.grand - 1, i => i + 1)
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
    // A tolerance is only a recovery path for nearly inconsistent
    // supplied prices. Never add a merely nearby point to a nonempty
    // polytope with strictly feasible unrounded vertices.
    let strict = all_exact ||
      (
        self.check_faces(p.den, mask => p.subtotal(mask), bounds, every) &&
        (
          on_amount_grid(epsilon) ||
          self.basis_faces(
            p,
            rows,
            active,
            proper,
            raw,
            epsilon,
            scale,
            quotes,
            equality=false,
            strict=true,
          )
        )
      )
    // A rounded optimum may miss its own lower bound by a fraction
    // of an ulp of epsilon. Recover that first, without granting a
    // second allowance on much larger, unrelated contract prices.
    let rank = if strict {
      3
    } else if priority == 3 {
      return
    } else if !on_amount_grid(epsilon) &&
      self.basis_faces(
        p,
        rows,
        active,
        proper,
        raw,
        epsilon,
        scale,
        quotes,
        equality=false,
        only_slack=true,
      ) {
      2
    } else if priority >= 2 ||
      !self.basis_faces(
        p,
        rows,
        active,
        proper,
        raw,
        epsilon,
        scale,
        quotes,
        equality=false,
      ) {
      return
    } else {
      1
    }
    if rank > priority {
      vertices.clear()
      bases.clear()
      exact.clear()
      priority = rank
    }
    for i, other in vertices {
      if candidate == other {
        return
      }
      if !(decimal && exact[i]) &&
        near_point(candidate, other, tolerance~) &&
        self.basis_faces(
          p,
          rows,
          active,
          bases[i],
          raw,
          epsilon,
          scale,
          quotes,
          equality=true,
          only_slack=rank == 2,
          recovered=rank == 1,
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
/// A decimal relaxation must share the interpretation of the prices it
/// cancels, even when a separate target needs a finer scale.
fn Game::slack_term(self : Game, epsilon : Double, scale : Double) -> Sum {
  let x = -self.direction() * epsilon
  if !on_amount_grid(x) && decimal_grid(self.values, extra=[x]) > 0.0 {
    contract_term(x, scale)
  } else {
    lifted(x, scale)
  }
}

///|
fn Game::bounds(self : Game, epsilon : Double, scale : Double) -> Array[Sum] {
  let slack = self.slack_term(epsilon, scale)
  let grid = decimal_grid(self.values)
  // If a fine cap is only available in binary, keep all fine bounds
  // on that lattice together. Otherwise even a linear combination of
  // individually tight constraints can gain a fictitious last tick.
  let binary = grid == 0.0 && self.values.any(x => !separate_grid(x))
  Array::makei(self.grand + 1, mask => {
    let b = if grid > 0.0 {
      wide_product(ticks(self.values[mask], grid), scale / grid)
    } else {
      // Keep a common price grid for a direct cap and its complement
      // even when a loose recurring quote is present. Do not reinterpret
      // a high-precision binary bound as a long decimal.
      let x = self.values[mask]
      if !binary {
        contract_term(x, scale)
      } else {
        // A non-repeating nanounit quote still has multiple binary
        // values per tick anywhere in the allowed contract range.
        let d = decimal_grid([x])
        if d > 0.0 && d <= 1.0e9 {
          contract_term(x, scale)
        } else {
          lifted(x, scale)
        }
      }
    }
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
/// Check feasibility or incidence at the *unrounded* point. For each
/// face form its linear dependency on the current basis using the integer
/// inverse. The roundoff scale belongs to that whole equation, not to the
/// particular (possibly tiny) member eliminated last. Unrelated large
/// quotes have zero coefficient and a repeated budget cancels exactly.
fn Game::basis_faces(
  self : Game,
  point : BasisPoint,
  inverse : Array[Array[Double]],
  active : Array[Int32],
  other : Array[Int32],
  raw : Array[Sum],
  epsilon : Double,
  scale : Double,
  quotes : Array[Bool],
  equality~ : Bool,
  only_slack~ : Bool = false,
  recovered~ : Bool = false,
  strict~ : Bool = false,
) -> Bool {
  // Fractional caps computed from a decimal budget include rounding
  // in the budget conversion and intermediate products. A binary-exact
  // budget has no such conversion error; keep distinct fine offsets.
  let d = decimal_grid([self.total()], limit=DECIMAL_LIMIT)
  let converted = d > 0.0 && wide_product(self.total(), d).lo != 0.0
  for mask in other {
    if active.contains(mask) {
      continue
    }
    // Evaluate the face dependency in the original prices. Lifting
    // epsilon into each large bound first can round away a different
    // low part on every row, even when those large terms cancel.
    let mut residual = Sum::zero()
    let mut budget = 0.0
    let mut slack = 0.0
    let mut uncertainty = 0.0
    for j in 0..<=self.size {
      let mut coeff = 0.0
      if j == self.size {
        coeff = -point.den
      } else {
        for i, row in inverse {
          if (mask & (1 << i)) != 0 {
            coeff += row[self.size + j]
          }
        }
      }
      if j == 0 {
        residual = residual.add_multiple(raw[self.grand], coeff)
        budget += coeff
        continue
      }
      let group = if j == self.size { mask } else { active[j - 1] }
      slack += coeff
      residual = residual.add_multiple(raw[group], coeff)
      if self.values[group] == self.total() {
        budget += coeff
      } else if !quotes[group] {
        let quote = self.values[group]
        let opposite = self.values[self.grand ^ group]
        // A supplied floating difference (e.g. 10 - 9.99) can carry
        // roundoff from its actual operands, not just from the result.
        let unit = if quote == self.total() - opposite {
          quote.abs().max(self.total().abs()).max(opposite.abs())
        } else if quote == self.total() - self.values[mask] ||
          active.any(m => m != group && quote == self.total() - self.values[m]) {
          quote.abs().max(self.total().abs())
        } else {
          quote.abs()
        }
        // A single directly supplied quote has at most half an ulp of
        // input rounding. Inflating it by an unrelated budget can erase
        // a genuine clipped corner with two distinct endpoints.
        let error = if unit > quote.abs() {
          endpoint_error(unit)
        } else if converted && equality && !recovered {
          // Decimal conversion, scaling, and final division can each
          // contribute a rounding. Only a recovered, inconsistent
          // system warrants the wider endpoint fallback.
          (next_above(unit) - unit) * 1.5
        } else if converted {
          endpoint_error(unit)
        } else {
          (next_above(unit) - unit) * 0.5
        }
        uncertainty += coeff.abs() * error
      }
    }
    // For an uncertain relaxation, the half-ulp interval is centred on
    // the supplied Double, not on a decimal which rounds to that Double.
    // The latter may already be almost half an ulp away (e.g. a third
    // of a cent). Keep exact decimal incidences before trying recovery.
    // Renormalize after cancellation, then add the shared slack only
    // once. A rounded basis subtotal can otherwise appear strictly
    // feasible in one member order but not another.
    residual = Sum::zero().add(residual.hi).add(residual.lo)
    let aligned = residual.add_multiple(self.slack_term(epsilon, scale), slack)
    if strict && self.direction() * aligned.value() * point.den < 0.0 {
      return false
    }
    if aligned.value() == 0.0 {
      continue
    }
    residual = if on_amount_grid(epsilon) {
      aligned
    } else {
      residual.add_multiple(
        wide_product(-self.direction() * epsilon, scale),
        slack,
      )
    }
    if residual.value() == 0.0 ||
      (!equality && self.direction() * residual.value() * point.den >= 0.0) {
      continue
    }
    // Exact decimal terms are summed in ticks; even an enormous such
    // term cannot supply roundoff to an unrelated nondecimal quote.
    if !quotes[self.grand] {
      let mut unit = self.total().abs()
      // A signed sum supplied as the budget may nearly cancel. When
      // it is exactly the floating sum of the two prices in this
      // equation, use the scale of those operands, not their tiny net.
      for group in active {
        if group == (self.grand ^ mask) &&
          self.values[group] + self.values[mask] == self.total() {
          unit = unit.max(self.values[group].abs()).max(self.values[mask].abs())
        }
      }
      uncertainty += budget.abs() *
        (if unit > self.total().abs() {
          endpoint_error(unit)
        } else {
          (next_above(unit) - unit) * 0.5
        })
    }
    if only_slack {
      uncertainty = 0.0
    }
    if !on_amount_grid(epsilon) {
      // The same input epsilon is shared by every bound. Only its
      // rounding interval propagates, with the net coefficient.
      uncertainty += slack.abs() *
        (next_above(epsilon.abs()) - epsilon.abs()) *
        0.5
    }
    if residual.value().abs() > uncertainty.min(1.0e-7) * scale {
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
  if !geometric {
    let gaps = self.measured_gaps(point, epsilon)
    if gaps[self.grand].abs() > tolerance {
      return false
    }
    for mask in 1..<self.grand {
      if gaps[mask] > tolerance {
        return false
      }
    }
    return true
  }
  let scale = solver_scale(point, self.values).max(decimal_grid([epsilon]))
  let sums = subset_totals(point, scale)
  if sums[self.grand].less_quote(self.total(), scale).abs() > tolerance {
    return false
  }
  let slack = lifted(-self.direction() * epsilon, scale)
  let magnitudes = subset_sums(point.map(x => x.abs()))
  for mask in 1..<self.grand {
    // Cancel the relaxation against the quote before rounding a large
    // excess. Otherwise a real violation may round down to the cutoff.
    let excess = -self.direction() *
      sums[mask]
      .add(-slack.hi)
      .add(-slack.lo)
      .less_quote(self.values[mask], scale)
    let limit = {
      // Opposite signs can cancel differences computed earlier at a
      // larger scale. Propagate only the errors of tight individual caps.
      let mut error = endpoint_error(magnitudes[mask].max(epsilon.abs()))
      if magnitudes[mask] > sums[mask].quotient(scale).abs() {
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
        amount_add(self.direction() * sums[mask].quotient(scale), -epsilon) >
        error {
        return false
      }
      tolerance.min(error.max(self.face_error(mask, magnitudes[mask], epsilon)))
    }
    if excess > limit {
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
