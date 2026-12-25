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
  if roundoff_equal(amount, range.minimum) {
    return Some(range.at_min)
  }
  if roundoff_equal(amount, range.maximum) {
    return Some(range.at_max)
  }
  if amount < range.minimum || amount > range.maximum {
    return None
  }
  let t = (amount - range.minimum) / (range.maximum - range.minimum)
  let split = Array::makei(self.size, i => {
    range.at_min[i] + t * (range.at_max[i] - range.at_min[i])
  })
  split[player] = amount
  Some(split)
}
