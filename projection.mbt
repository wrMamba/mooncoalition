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
) -> (
  (Int32) -> Sum,
  Double,
  (Int32, Array[(Sum, Sum)], Array[Sum?], Double) -> Bool,
  (Int32, Int32) -> Bool,
)? {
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
  fn target_weight(mask : Int32, coeffs : Array[Double], j : Int32) -> Double {
    let mut coeff = if (mask & (1 << j)) != 0 { den } else { 0.0 }
    for k, row in rows {
      coeff -= coeffs[k] * row[j]
    }
    coeff
  }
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
      let coeff = target_weight(mask, coeffs, j)
      if coeff != 0.0 {
        x = x.add_multiple(y, coeff)
      }
    }
    x
  }
  // A coordinate fixed by decimal equations must retain their result,
  // even if other targets or inactive caps require binary arithmetic.
  let decimal = fn(
    i : Int32,
    prices : Array[(Sum, Sum)],
    shares : Array[Sum?],
    scale : Double,
  ) {
    let coeffs = normal_map[i]
    // Both the active caps and the target can contain cancelling
    // off-grid terms. Inspect their exact contribution to this one
    // coordinate instead of rejecting the entire basis.
    let mut offset = Sum::zero()
    let mut scaled = Sum::zero()
    for k, price in prices {
      let (raw, ticks) = price
      offset = offset.add_multiple(raw, coeffs[k])
      scaled = scaled.add_multiple(ticks, coeffs[k])
    }
    for j, share in shares {
      if share is Some(x) {
        let weight = target_weight(1 << i, coeffs, j)
        offset = offset.add_multiple(target[j], weight)
        scaled = scaled.add_multiple(x, weight)
      }
    }
    // A common shift can also leave an exact short difference (e.g.
    // one quarter). Only accept it when no binary remainder was lost.
    let v = offset.value()
    v == 0.0 ||
    (
      offset.add(-v).value() == 0.0 &&
      on_amount_grid(v) &&
      scaled.add_multiple(offset, -scale).value() == 0.0
    )
  }
  // The orthogonal projector is symmetric. A zero diagonal means a
  // pinned coordinate; a nonzero cross term links two moving targets.
  let linked = fn(i, j) { target_weight(1 << i, normal_map[i], j) != 0.0 }
  Some((subtotal, den, decimal, linked))
}

///|
/// A round-tripping common grid only needs distinct ticks: the face
/// equations subtract their integer counts, not rounded differences.
/// When adjacent ticks can alias, keep the binary translation path.
fn distinct_ticks(xs : Array[Double], unit : Double) -> Bool {
  unit > 0.0 && xs.all(x => (next_above(x.abs()) - x.abs()) * unit < 1.0)
}

///|
/// A binding subtotal can split the face into independent teams.
/// Choose the target grid within each connected block, ignoring pinned
/// coordinates and other teams' offsets. A single block spanning all
/// players was already handled before the search.
fn target_blocks(
  target : Array[Double],
  linked : (Int32, Int32) -> Bool,
  translate : Bool,
) -> (Int32, Int32) {
  let mut seen = 0
  let mut decimal = 0
  let mut binary = 0
  for i in 0..<target.length() {
    if (seen & (1 << i)) != 0 || !linked(i, i) {
      continue
    }
    let mut block = 1 << i
    let queue = [i]
    let mut k = 0
    while k < queue.length() {
      for j in 0..<target.length() {
        if (block & (1 << j)) == 0 && linked(queue[k], j) {
          block = block | (1 << j)
          queue.push(j)
        }
      }
      k += 1
    }
    if block == (1 << target.length()) - 1 {
      break
    }
    seen = seen | block
    let xs = queue.map(j => target[j])
    if distinct_ticks(xs, decimal_grid(xs)) {
      decimal = decimal | block
    } else if translate ||
      (
        !xs.all(separate_grid) &&
        xs.all(x => {
          let diff = Sum::zero().add(x).add(-xs[0])
          diff.add(-diff.value()).value() == 0.0 &&
          exact_dyadic(diff.value()) &&
          separate_grid(diff.value())
        })
      ) {
      binary = binary | block
    }
  }
  (decimal, binary)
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
  let mut fallback = None
  let every = Array::make(self.grand + 1, true)
  let scale = contract_scale(target, [self.total()]).max(
    solver_scale(self.values, [epsilon]),
  )
  let bounds = self.bounds(epsilon, scale)
  // The target and the prices are independent vectors. In particular a
  // loose recurring cap cannot disturb exact differences in the target.
  let unit = decimal_grid(target)
  let initial = target.map(x => {
    if unit > 0.0 {
      wide_product(ticks(x, unit), scale / unit)
    } else {
      contract_term(x, scale)
    }
  })
  // A target which balances exactly in its original units must be a
  // fixed point. A separately rounded large budget and the same total
  // accumulated from smaller amounts may use different tick grids.
  // Require the actual inequalities, never just audit tolerance.
  let direct = sum_subsets(initial)
  // Include the prices: even with an entirely decimal target, one
  // off-grid quote can change how a different, active cap was lifted.
  let unscaled = target.map(x => Sum::zero().add(x))
  let original = self.values.map(x => {
    Sum::zero().add(x).add(-self.direction() * epsilon)
  })
  original[self.grand] = Sum::zero().add(self.total())
  let binary_sums = sum_subsets(unscaled)
  let binary_balance = binary_sums[self.grand].add(-self.total()).value() == 0.0
  let balanced = direct[self.grand]
    .add_multiple(contract_term(self.total(), scale), -1.0)
    .value() ==
    0.0
  // Match the interpretation of the target and the caps. Testing a
  // decimal target against a binary copy of itself can create a gap.
  if (
      (balanced || binary_balance) &&
      self.check_faces(1.0, mask => direct[mask], bounds, every)
    ) ||
    (
      binary_balance &&
      self.check_faces(1.0, mask => binary_sums[mask], original, every)
    ) {
    return Some({
      allocation: target.copy(),
      squared_distance: 0.0,
      active: [],
    })
  }
  // A common translation is along the budget normal and cannot
  // change the minimizer. Remove it before lifting if every difference
  // is exact in both units. Retain the original target for the initial
  // feasibility check and the reported squared distance.
  let shifted = unscaled.map(x => x.add(-target[0]))
  // If a target already has a short binary expansion, there is no
  // common fine offset to discard. Preserve independent decimal ticks
  // unless all relative coordinates have short exact expansions too.
  let fine = !target.any(exact_dyadic)
  let unique_ticks = distinct_ticks(target, unit)
  let translate = !unique_ticks &&
    !target.all(separate_grid) &&
    shifted.all(x => {
      x.add(-x.value()).value() == 0.0 &&
      (if fine {
        binary_grid(x.value())
      } else {
        exact_dyadic(x.value()) && separate_grid(x.value())
      })
    })
  let source = if translate { shifted.map(x => x.value()) } else { target }
  let raw = if translate { shifted } else { unscaled }
  let y = if translate {
    source.map(x => wide_product(x, scale))
  } else {
    initial
  }
  let mixed = decimal_grid(self.values, extra=source + [epsilon]) == 0.0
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
      guard project_face(rows, rhs, y, self.direction()) is Some(face) else {
        return
      }
      let (_, _, _, linked) = face
      let (decimal, binary) = if !unique_ticks &&
        !active.is_empty() &&
        rows.length() < self.size {
        target_blocks(target, linked, translate)
      } else {
        (0, 0)
      }
      let changed = if translate { decimal != 0 } else { binary != 0 }
      // Keep the original magnitude of every target for the KKT sign check.
      let y = if changed {
        Array::makei(self.size, i => {
          if (binary & (1 << i)) != 0 {
            wide_product(target[i], scale)
          } else {
            initial[i]
          }
        })
      } else {
        y
      }
      let (subtotal, den, _, _) = if changed {
        guard project_face(rows, rhs, y, self.direction()) is Some(resolved) else {
          return
        }
        resolved
      } else {
        face
      }
      if grid[self.grand] &&
        active.all(m => grid[m]) &&
        !self.check_faces(den, subtotal, bounds, grid) {
        return
      }
      let point = Array::makei(self.size, i => {
        subtotal(1 << i).quotient(den * scale)
      })
      let tolerance = geometry_tolerance(point, epsilon)
      if !self.feasible(point, epsilon, tolerance~, geometric=true) {
        // A dependent tight cap can be recovered more accurately from
        // another basis (e.g. 1 - 1/3 - 2/3 versus a direct zero cap).
        // Keep the original KKT normals and check their tightness again.
        if active.is_empty() ||
          (grid[self.grand] && active.all(m => grid[m])) ||
          !self.feasible(point, epsilon, tolerance~) {
          return
        }
        guard self.rebase_projection(point, active, bounds, y, epsilon, scale)
          is Some(fixed) else {
          return
        }
        for i, x in fixed {
          point[i] = x
        }
      }
      // A common shift can disappear from each of the face equations
      // exactly in binary, but not after converting only some targets.
      // Accept a fully exact vector after checking the original KKT
      // problem. For partially representable points require independent
      // agreement with the projection using each contract's own grid.
      // A full-rank face is already a vertex determined by the lifted
      // contracts alone. Do not reinterpret it from the binary target.
      if mixed && rows.length() < self.size {
        let rb = [original[self.grand]]
        for m in active {
          rb.push(original[m])
        }
        if project_face(rows, rb, raw, self.direction())
          is Some((total, d, cancels, _)) &&
          self.check_faces(d, total, original, every) {
          let binary = Array::makei(self.size, i => total(1 << i).quotient(d))
          let mut exact = true
          for i, x in binary {
            if total(1 << i).add_multiple(Sum::zero().add(x), -d).value() != 0.0 {
              exact = false
              break
            }
          }
          // For a resolved target, even an exactly representable binary
          // solution must agree with the contract-by-contract projection.
          if exact && !unique_ticks && decimal == 0 {
            // The cap and the relaxation are separate input amounts.
            // Only the off-grid parts can cancel an off-grid target.
            let slack = self.slack_term(epsilon, scale)
            let prices = ([self.grand] + active).map(m => {
              let mut raw = original[m]
              let mut scaled = bounds[m]
              if on_amount_grid(self.values[m]) {
                raw = raw.add(-self.values[m])
                scaled = scaled.add_multiple(
                  contract_term(self.values[m], scale),
                  -1.0,
                )
              }
              if m != self.grand && on_amount_grid(epsilon) {
                raw = raw.add(self.direction() * epsilon)
                scaled = scaled.add_multiple(slack, -1.0)
              }
              (raw, scaled)
            })
            let shares = Array::makei(self.size, j => {
              if on_amount_grid(source[j]) ||
                (exact_dyadic(source[j]) && separate_grid(source[j])) {
                None
              } else {
                Some(y[j])
              }
            })
            for i, x in point {
              if cancels(i, prices, shares, scale) {
                binary[i] = x
              }
            }
            if self.feasible(binary, epsilon, tolerance~, geometric=true) {
              for i, x in binary {
                point[i] = x
              }
            }
          } else if binary != point && near_point(binary, point, tolerance~) {
            // An off-grid *inactive* quote must not disturb a cancelling
            // offset on the current face. Certify the same normals and
            // all inequalities before recovering any individual amount.
            let caps = self.values.map(x => {
              contract_term(x, scale).add_multiple(
                contract_term(epsilon, scale),
                -self.direction(),
              )
            })
            caps[self.grand] = contract_term(self.total(), scale)
            let prices = [caps[self.grand]] + active.map(m => caps[m])
            if project_face(rows, prices, y, self.direction())
              is Some((net, k, _, _)) &&
              self.check_faces(k, net, caps, every) {
              let recovered = point.copy()
              for i, x in binary {
                if net(1 << i).quotient(k * scale) == x {
                  recovered[i] = x
                }
              }
              if self.feasible(recovered, epsilon, tolerance~, geometric=true) {
                for i, x in recovered {
                  point[i] = x
                }
              }
            }
          }
        }
      }
      let mut distance = 0.0
      for i, x in point {
        let diff = x - target[i]
        distance += diff * diff
      }
      let candidate : Projection = {
        allocation: point,
        squared_distance: distance,
        active: active.copy(),
      }
      // A large target with cancelling signs can make an infeasible
      // face look close. Prefer the exact KKT result; retain tolerance
      // only for roundoff-inconsistent systems without such a result.
      if self.check_faces(den, subtotal, bounds, every) {
        answer = Some(candidate)
      } else if fallback is None {
        fallback = Some(candidate)
      }
    })
    if answer is Some(_) {
      break
    }
  }
  if answer is Some(_) {
    return answer
  }
  // A tolerance-only point cannot certify a nonempty polytope. A
  // bounded nonempty core always has a vertex; use the very same
  // feasibility policy for this degenerate case as region/with_share.
  if fallback is Some(_) && !self.core_vertices(epsilon~).is_empty() {
    fallback
  } else {
    None
  }
}

///|
fn Game::rebase_projection(
  self : Game,
  point : Array[Double],
  active : Array[Int32],
  bounds : Array[Sum],
  target : Array[Sum],
  epsilon : Double,
  scale : Double,
) -> Array[Double]? {
  let sums = subset_totals(point, scale)
  let tolerance = geometry_tolerance(point, epsilon)
  for m in 1..<self.grand {
    let violation = -self.direction() *
      sums[m].add_multiple(bounds[m], -1.0).value()
    // If m has the entire budget as a cap, its complement has a
    // direct zero floor. The violation can vanish in the rounded
    // subtotal for m while still being visible on the complement.
    let floor_gap = self.direction() *
      sums[self.grand ^ m]
      .add_multiple(self.slack_term(epsilon, scale), 1.0)
      .value()
    if active.contains(m) ||
      (violation <= 0.0 && (self.values[m] != self.total() || floor_gap <= 0.0)) {
      continue
    }
    let rows = [self.normal(self.grand), self.normal(m)]
    let rhs = [bounds[self.grand], bounds[m]]
    for k in active {
      rows.push(self.normal(k))
      rhs.push(bounds[k])
    }
    // Do not project onto an unrelated face, even if it happens to be
    // near the candidate. The augmented normals must be dependent.
    if rows.length() <= self.size &&
      project_face(rows, rhs, target, 0.0) is Some(_) {
      continue
    }
    for j, k in active {
      let r = rows.copy()
      let b = rhs.copy()
      ignore(r.remove(j + 2))
      ignore(b.remove(j + 2))
      guard project_face(r, b, target, 0.0) is Some((subtotal, den, _, _)) else {
        continue
      }
      let x = Array::makei(self.size, i => {
        subtotal(1 << i).quotient(den * scale)
      })
      if !near_point(x, point, tolerance~) {
        continue
      }
      let err = subtotal(k)
        .add_multiple(bounds[k], -den)
        .quotient(den * scale)
        .abs()
      let magnitude = subset_sums(x.map(a => a.abs()))[k]
      if err <= self.face_error(k, magnitude, epsilon) &&
        self.feasible(x, epsilon, tolerance~, geometric=true) {
        return Some(x)
      }
    }
  }
  None
}
