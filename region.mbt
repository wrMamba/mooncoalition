///|
/// Each displayed bound is attainable. Different coordinates need not reach
/// their extrema simultaneously. The witness splits are copied by value.
#derive(Debug)
pub struct Range {
  minimum : Double
  maximum : Double
  at_min : Array[Double]
  at_max : Array[Double]
}

///|
#derive(Debug)
pub struct Region {
  vertices : Array[Array[Double]]
  ranges : Array[Range]
  mean : Array[Double]
}

///|
/// Do not replace a short decimal with another fraction simply because
/// both round to a large coordinate. Their small differences need not
/// round to the same payment. Use common fractional ticks only if they
/// preserve every known decimal exactly.
fn coordinate_grid(xs : Array[Double]) -> Double {
  if xs.all(on_amount_grid) {
    return decimal_grid(xs)
  }
  let d = rational_grid(xs)
  if d == 0.0 {
    return 0.0
  }
  for x in xs {
    let grid = decimal_grid([x], limit=DECIMAL_LIMIT)
    if grid > 0.0 &&
      wide_product(ticks(x, grid), d)
      .add_multiple(wide_product(ticks(x, d), grid), -1.0)
      .value() !=
      0.0 {
      return 0.0
    }
  }
  d
}

///|
/// Arithmetic mean of distinct vertices, not a volume centroid.
pub fn Game::region(
  self : Game,
  epsilon~ : Double = 0.0,
) -> Region? raise Problem {
  let vertices = self.core_vertices(epsilon~)
  if vertices.is_empty() {
    return None
  }
  let ranges = []
  let mean = []
  for i in 0..<self.size {
    let mut low = 0
    let mut high = 0
    let coordinates = vertices.map(x => x[i])
    let grid = coordinate_grid(coordinates)
    let scale = if grid > 0.0 { grid } else { solver_scale(coordinates, []) }
    let mut sum = Sum::zero()
    for j, x in vertices {
      if x[i] < vertices[low][i] {
        low = j
      }
      if x[i] > vertices[high][i] {
        high = j
      }
      // Delay division until all vertices have the same weight.
      sum = if grid > 0.0 {
        sum.add(ticks(x[i], grid))
      } else {
        sum.add_multiple(lifted(x[i], scale), 1.0)
      }
    }
    mean.push(sum.quotient(vertices.length().to_double() * scale))
    ranges.push({
      minimum: vertices[low][i],
      maximum: vertices[high][i],
      at_min: vertices[low].copy(),
      at_max: vertices[high].copy(),
    })
  }
  Some({ vertices, ranges, mean, })
}

///|
/// Find a feasible split meeting a fixed share by interpolating two vertices.
pub fn Game::with_share(
  self : Game,
  player : Int32,
  amount : Double,
  epsilon~ : Double = 0.0,
) -> Array[Double]? raise Problem {
  if player < 0 || player >= self.size {
    raise InvalidMember(player)
  }
  if !(amount >= -100000000.0 && amount <= 100000000.0) {
    raise InvalidAmount(player)
  }
  guard self.region(epsilon~) is Some(set) else { return None }
  let range = set.ranges[player]
  if amount <= range.minimum || amount >= range.maximum {
    let endpoint = if amount <= range.minimum {
      range.at_min
    } else {
      range.at_max
    }
    let delta = amount - endpoint[player]
    if delta == 0.0 {
      return Some(endpoint)
    }
    // A large complementary balance cannot relax a much smaller direct
    // cap or floor. Check it on its own scale before restoring the point.
    let quote = self.values[1 << player]
    let violation = self.direction() * amount_add(quote, -amount) - epsilon
    let quote_scale = quote.abs().max(amount.abs()).max(epsilon.abs())
    if violation > endpoint_error(quote_scale) {
      return None
    }
    // If the complementary coalition alone costs the full budget,
    // its implied bound is exactly zero before relaxation.
    if self.values[self.grand ^ (1 << player)] == self.total() &&
      self.direction() * amount - epsilon >
      endpoint_error(amount.abs().max(epsilon.abs())) {
      return None
    }
    // A de-duplicated vertex can retain the representation obtained by
    // subtracting a large complementary share. Restore the requested value
    // exactly, offsetting it on the largest other coordinate.
    let mut other = if player == 0 { 1 } else { 0 }
    for i, x in endpoint {
      if i != player && x.abs() > endpoint[other].abs() {
        other = i
      }
    }
    // Compare on the selected coordinate's scale when neither endpoint
    // nor request carries cancellation noise. A loose recurring quote in
    // another coalition cannot turn two distinct decimal amounts into one.
    let scale = if endpoint[player] == 0.0 ||
      (on_amount_grid(endpoint[player]) && on_amount_grid(amount)) ||
      self.grid_faces(epsilon).all(ok => ok) {
      endpoint[player].abs().max(amount.abs())
    } else {
      endpoint[other].abs().max(endpoint[player].abs()).max(epsilon.abs())
    }
    if delta.abs() > endpoint_error(scale) {
      return None
    }
    let point = endpoint.copy()
    point[player] = amount
    point[other] -= delta
    if !self.feasible(
        point,
        epsilon,
        tolerance=geometry_tolerance(point, epsilon),
      ) {
      return None
    }
    return Some(point)
  }
  // Form the barycentric numerator before dividing. Rounding the
  // fraction first can move an exact payable amount into the next bin.
  let values = range.at_min + range.at_max + [amount]
  // Preserve exact endpoint budget identities. A large vertex can
  // round-trip as decimal coordinates yet lose that identity when lifted.
  let binary = binary_allocation(values) &&
    [range.at_min, range.at_max].all(v => {
      v.fold(init=Sum::zero(), (s, x) => s.add(x)).add(-self.total()).value() ==
      0.0
    })
  let grid = if binary { 0.0 } else { coordinate_grid(values) }
  let scale = if grid > 0.0 { grid } else { solver_scale(values, []) }
  let separate = grid == 0.0 && !binary && values.all(separate_grid)
  let lift = fn(x : Double) {
    if grid > 0.0 {
      Sum::zero().add(ticks(x, grid))
    } else if separate {
      contract_term(x, scale)
    } else {
      wide_product(x, scale)
    }
  }
  // Compute the interpolation in a single system of units.
  let low = lift(range.minimum)
  let high = lift(range.maximum)
  let fixed = lift(amount)
  let a = high.add_multiple(fixed, -1.0)
  let b = fixed.add_multiple(low, -1.0)
  let width = high.add_multiple(low, -1.0)
  let den = Sum::zero().add_multiple(width, scale)
  let split = Array::makei(self.size, i => {
    let left = lift(range.at_min[i])
    let right = lift(range.at_max[i])
    if width.value().abs() < 1.0e-140 {
      let t = (amount - range.minimum) / (range.maximum - range.minimum)
      range.at_min[i] * (1.0 - t) + range.at_max[i] * t
    } else {
      let num = Sum::zero()
        .add_multiple(left, a.hi)
        .add_multiple(left, a.lo)
        .add_multiple(right, b.hi)
        .add_multiple(right, b.lo)
      let q = num.value() / den.value()
      q + num.add_multiple(den, -q).value() / den.value()
    }
  })
  split[player] = amount
  Some(split)
}
