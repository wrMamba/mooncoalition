///|
/// Inputs and outputs use the same units. Only the direction of preferences changes.
#derive(Eq, Debug)
pub(all) enum Kind {
  Cost
  Benefit
}

///|
#derive(Debug)
pub(all) suberror Problem {
  InvalidSize(Int32)
  InvalidAmount(Int32)
  InvalidMask(Int32)
  InvalidMember(Int32)
  DuplicateMember(Int32)
  WrongLength(Int32, Int32)
  NumericalFailure
  InvalidQuantum
  Unbalanced
  MixedKinds
  MissingQuote(Int32)
  DuplicateQuote(Int32)
  NonzeroEmpty
}

///|
/// An immutable snapshot indexed by the binary member mask.
pub struct Game {
  kind : Kind
  size : Int32
  grand : Int32
  priv values : Array[Double]
  // Preserve resource membership until the final teams are known.
  priv pooled : Pool?
  // Keep signed quote subtotals separate from original purchase invoices.
  priv credits : Array[Fees]
  // Subset sums proven to fit one lattice, before independent line lifting.
  priv component_grid : Double
  // Net changes when a tender selects rows, not whole invoices.
  priv credit_net : Array[Fees]
  // Flat, unmatched invoices only; repeated operands share one entry.
  priv bills : Array[(Game, Int32)]
}

///|
fn capacity(size : Int32) -> Int32 raise Problem {
  if size < 2 || size > 16 {
    raise InvalidSize(size)
  }
  1 << size
}

///|
fn check_length(actual : Int32, expected : Int32) -> Unit raise Problem {
  if actual != expected {
    raise WrongLength(actual, expected)
  }
}

///|
/// A few binary64 rounding units, not the absolute stability tolerance.
/// Keep the comparison relative so it never swallows a tiny nonzero fee.
fn roundoff_equal(a : Double, b : Double) -> Bool {
  (a - b).abs() <= 8.0e-16 * a.abs().max(b.abs())
}

///|
fn check_amount(x : Double, index : Int32) -> Unit raise Problem {
  if !(x >= -1000000.0 && x <= 1000000.0) {
    raise InvalidAmount(index)
  }
}

///|
/// Require every coalition, including a zero value for the empty set.
pub fn game(
  kind : Kind,
  size : Int32,
  values : Array[Double],
) -> Game raise Problem {
  let count = capacity(size)
  check_length(values.length(), count)
  if values[0] != 0.0 {
    raise NonzeroEmpty
  }
  for i, x in values {
    check_amount(x, i)
  }
  {
    kind,
    size,
    grand: count - 1,
    values: values.copy(),
    pooled: None,
    credits: [],
    component_grid: 0.0,
    credit_net: [],
    bills: [],
  }
}

///|
/// Offsetting rebates can leave a much larger internal subtotal than
/// the actual invoice. A fully cancelled table is exactly zero, and
/// unbounded auxiliary prices must not survive repeated combinations.
fn Game::with_pool(self : Game, pooled : Pool?) -> Game {
  guard pooled is Some(xs) else { return self }
  // An adjustment is a difference from up to size standalone bills,
  // not itself a publicly quoted price. A cheap hub can legitimately
  // replace several near-limit direct connections.
  let bound = (self.size + 1).to_double() * 1000000.0
  if self.values.all(x => x == 0.0) ||
    !xs.base.all(x => x.amount().abs() <= bound) {
    return self
  }
  { ..self, pooled, }
}

///|
pub fn Game::amount(self : Game, mask : Int32) -> Double raise Problem {
  if mask < 0 || mask > self.grand {
    raise InvalidMask(mask)
  }
  self.values[mask]
}

///|
pub fn Game::total(self : Game) -> Double {
  self.values[self.grand]
}

///|
pub fn Game::members(self : Game, mask : Int32) -> Array[Int32] raise Problem {
  ignore(self.amount(mask))
  let result = []
  for i in 0..<self.size {
    if (mask & (1 << i)) != 0 {
      result.push(i)
    }
  }
  result
}

///|
pub fn Game::mask(self : Game, members : Array[Int32]) -> Int32 raise Problem {
  let mut result = 0
  for i in members {
    if i < 0 || i >= self.size {
      raise InvalidMember(i)
    }
    let bit = 1 << i
    if (result & bit) != 0 {
      raise DuplicateMember(i)
    }
    result = result | bit
  }
  result
}

///|
/// A relaxation can exceed a single input quote when signed amounts are used.
fn check_relaxation(epsilon : Double) -> Unit raise Problem {
  if !(epsilon >= -3000000.0 && epsilon <= 3000000.0) {
    raise InvalidAmount(0)
  }
}
