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
    let mut average = 0.0
    for j, x in vertices {
      if x[i] < vertices[low][i] {
        low = j
      }
      if x[i] > vertices[high][i] {
        high = j
      }
      average += (x[i] - average) / (j + 1).to_double()
    }
    mean.push(average)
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
  let t = (amount - range.minimum) / (range.maximum - range.minimum)
  let split = Array::makei(self.size, i => {
    range.at_min[i] + t * (range.at_max[i] - range.at_min[i])
  })
  split[player] = amount
  Some(split)
}
