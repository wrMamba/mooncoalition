///|
/// Restrict a game to a list of players. List order defines new bit positions.
pub fn Game::restrict(self : Game, order : Array[Int32]) -> Game raise Problem {
  let count = capacity(order.length())
  ignore(self.mask(order))
  let expand = [0]
  for i in order {
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | (1 << i))
    }
  }
  game(
    self.kind,
    order.length(),
    Array::makei(count, k => self.values[expand[k]]),
  )
}

///|
/// Fix the participation of a group and price the incremental game for the rest.
/// Original ids of the remaining players are returned in the new order.
pub fn Game::conditional(
  self : Game,
  fixed : Int32,
) -> (Array[Int32], Game) raise Problem {
  let base = self.amount(fixed)
  let order = self.members(self.grand ^ fixed)
  let count = capacity(order.length())
  let expand = [fixed]
  for i in order {
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | (1 << i))
    }
  }
  let new_values = Array::makei(count, k => {
    amount_add(self.values[expand[k]], -base)
  })
  (order, game(self.kind, order.length(), new_values))
}

///|
/// Treat disjoint teams as indivisible players. Every original member must appear.
pub fn Game::quotient(self : Game, teams : Array[Int32]) -> Game raise Problem {
  ignore(capacity(teams.length()))
  let expand = [0]
  let mut covered = 0
  for team in teams {
    if team <= 0 || team > self.grand || (covered & team) != 0 {
      raise InvalidMask(team)
    }
    covered = covered | team
    let n = expand.length()
    for k in 0..<n {
      expand.push(expand[k] | team)
    }
  }
  if covered != self.grand {
    raise InvalidMask(covered)
  }
  game(self.kind, teams.length(), expand.map(mask => self.values[mask]))
}
