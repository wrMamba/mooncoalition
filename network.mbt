///|
/// A network edge connects player ids or the common source, numbered size.
#derive(Debug)
pub(all) struct Link {
  a : Int32
  b : Int32
  cost : Double
}

///|
#derive(Debug)
pub struct Tree {
  links : Array[Link]
  price : Double
}

///|
/// Undirected network. Nonparticipating players may not be used as relays.
pub struct Network {
  size : Int32
  priv matrix : Array[Array[Double]]
}

///|
/// Parallel edges are reduced to the least charge. Missing links are distinct
/// from free links. Connectivity is checked separately for each request.
pub fn network(size : Int32, links : Array[Link]) -> Network raise Problem {
  ignore(capacity(size))
  let matrix = Array::makei(size + 1, _ => Array::make(size + 1, -1.0))
  for k, edge in links {
    let a = edge.a
    let b = edge.b
    if a < 0 || a > size {
      raise InvalidMember(a)
    }
    if b < 0 || b > size || a == b {
      raise InvalidMember(b)
    }
    check_amount(edge.cost, k)
    if edge.cost < 0.0 {
      raise InvalidAmount(k)
    }
    if matrix[a][b] < 0.0 || edge.cost < matrix[a][b] {
      matrix[a][b] = edge.cost
      matrix[b][a] = edge.cost
    }
  }
  { size, matrix, }
}

///|
/// Prim's algorithm on the induced subgraph including the source.
/// Return None when a coalition cannot be connected.
pub fn Network::tree(self : Network, group : Int32) -> Tree? raise Problem {
  if group < 0 || group >= 1 << self.size {
    raise InvalidMask(group)
  }
  let mut remaining = group
  let costs = self.matrix[self.size].copy()
  let parent = Array::make(self.size, self.size)
  let mut price = Sum::zero()
  let links = []
  while remaining != 0 {
    let mut nearest = -1
    for i in 0..<self.size {
      if (remaining & (1 << i)) == 0 || costs[i] < 0.0 {
        continue
      }
      if nearest < 0 || costs[i] < costs[nearest] {
        nearest = i
      }
    }
    if nearest < 0 {
      return None
    }
    price = price.credit(costs[nearest])
    links.push({ a: parent[nearest], b: nearest, cost: costs[nearest], })
    remaining = remaining ^ (1 << nearest)
    for i in 0..<self.size {
      let cost = self.matrix[nearest][i]
      if cost >= 0.0 && (costs[i] < 0.0 || cost < costs[i]) {
        parent[i] = nearest
        costs[i] = cost
      }
    }
  }
  Some({ links, price: price.value(), })
}

///|
/// Missing links to the source make some standalone costs undefined.
pub fn Network::connection_cost(self : Network) -> Game raise Problem {
  let costs = [0.0]
  for mask in 1..<(1 << self.size) {
    guard self.tree(mask) is Some(t) else { raise MissingQuote(mask) }
    costs.push(t.price)
  }
  game(Cost, self.size, costs)
}
