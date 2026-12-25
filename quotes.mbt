///|
/// Quoted prices or promised receipts supplied in arbitrary order.
pub(all) struct Quote {
  group : Array[Int32]
  value : Double
}

///|
pub fn from_quotes(
  kind : Kind,
  size : Int32,
  quotes : Array[Quote],
) -> Game raise Problem {
  let count = capacity(size)
  let empty = game(kind, size, Array::make(count, 0.0))
  let seen = Array::make(count, false)
  seen[0] = true
  for q in quotes {
    let mask = empty.mask(q.group)
    if seen[mask] {
      raise DuplicateQuote(mask)
    }
    check_amount(q.value, mask)
    seen[mask] = true
    empty.values[mask] = q.value
  }
  for mask in 1..<count {
    if !seen[mask] {
      raise MissingQuote(mask)
    }
  }
  empty
}

///|
/// Combine components in the same units and the same member order.
pub fn Game::combine(self : Game, other : Game) -> Game raise Problem {
  check_length(other.size, self.size)
  if self.kind != other.kind {
    raise MixedKinds
  }
  let all = self.values.copy()
  for i in 1..<=self.grand {
    all[i] = amount_add(all[i], other.values[i])
  }
  game(self.kind, self.size, all)
}

///|
/// Reformulate cost sharing as division of savings over standalone purchases.
pub fn Game::savings(self : Game) -> Game raise Problem {
  if self.kind != Cost {
    raise MixedKinds
  }
  let alone = Array::makei(self.size, i => self.values[1 << i])
  let totals = subset_totals(alone)
  let values = Array::makei(totals.length(), i => {
    totals[i].credit(-self.values[i]).value()
  })
  game(Benefit, self.size, values)
}
