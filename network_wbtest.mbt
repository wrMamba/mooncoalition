///|
test "cheaper common route uses only participants" {
  let n = network(2, [
    { a: 0, b: 2, cost: 7.0, },
    { a: 2, b: 1, cost: 5.0, },
    { a: 0, b: 1, cost: 3.0, },
    { a: 1, b: 0, cost: 1.0, },
  ])
  assert_true(n.connection_cost().values == [0.0, 7.0, 5.0, 6.0])
  guard n.tree(3) is Some(t) else { fail("tree") }
  assert_true(t.links.length() == 2 && t.price == 6.0)
}

///|
test "disconnected is not zero cost" {
  let n = network(2, [{ a: 0, b: 2, cost: 0.0, }])
  assert_true(n.tree(2) is None && n.tree(1) is Some(_))
  let r = Ok(n.connection_cost()) catch { e => Err(e) }
  guard r is Err(MissingQuote(2)) else { fail("missing") }
}

///|
test "direct lines do not change rebate shares or hide a cheaper relay" {
  let discount = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3])
  for costs in [[1.0 / 3.0, 2.0 / 3.0, 1.0], [0.1 + 0.2, 0.2, 1.0]] {
    let lines : Array[Link] = Array::makei(3, i => {
      a: i,
      b: 3,
      cost: costs[i],
    })
    let g = network(3, lines).connection_cost()
    let p = g.best_partition()
    assert_true(p.groups == [7] && p.improvement == 0.0)
    let h = g.combine(discount).savings()
    let r = h.region().unwrap()
    assert_true(r.vertices.length() == 3)
    assert_true(h.settle(r.mean, 0.01).units == [10, 10, 10])
    let relay = network(3, lines + [{ a: 0, b: 2, cost: 0.8, }]).connection_cost()
    let benefit = relay.savings()
    assert_true(benefit.amount(5) == 0.2 && benefit.total() == 0.2)
    assert_true(benefit.amount(3) == 0.0 && benefit.amount(6) == 0.0)
  }
}

///|
test "conditioning on a relay replaces the independent connection fees" {
  let n = network(4, [
    { a: 4, b: 3, cost: 0.0, },
    { a: 4, b: 0, cost: 1000.0 / 3.0, },
    { a: 4, b: 1, cost: 2000.0 / 3.0, },
    { a: 4, b: 2, cost: 100.0, },
    { a: 3, b: 0, cost: 100.0, },
    { a: 3, b: 1, cost: 100.0, },
  ])
  let (_, g) = n.connection_cost().conditional(8)
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  let h = g.combine(coupon).savings()
  let r = h.region().unwrap()
  assert_true(h.amount(3) == 0.0 && r.vertices.length() == 3)
  assert_true(h.settle(r.mean, 0.01).units == [10000, 10000, 10000])
}

///|
test "a genuine relay discount can be smaller than one invoice ulp" {
  let lower = -next_above(-100000.0)
  let n = network(2, [
    { a: 2, b: 0, cost: 100000.0, },
    { a: 2, b: 1, cost: 100000.0, },
    { a: 0, b: 1, cost: lower, },
  ])
  let g = n.connection_cost()
  assert_true(g.total() == 200000.0)
  assert_true(g.savings().total() == 100000.0 - lower)
}

///|
test "an unrelated direct line cannot change the benefit of a fixed relay" {
  let a = 1000.0 / 3.0
  let n = network(4, [
    { a: 4, b: 3, cost: 0.0, },
    { a: 4, b: 0, cost: a, },
    { a: 4, b: 1, cost: 2.0 * a, },
    { a: 4, b: 2, cost: a, },
    { a: 3, b: 0, cost: 100.0, },
    { a: 3, b: 1, cost: 100.0, },
  ])
  let (_, g) = n.connection_cost().conditional(8)
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  let h = g.combine(coupon).savings()
  assert_true(h.region().unwrap().mean == [100.0, 100.0, 100.0])
}

///|
test "a relay replacing a fraction of each line creates no group saving" {
  let a = 1000.0 / 3.0
  for d in [2.0, 4.0, 8.0] {
    let n = network(4, [
      { a: 4, b: 3, cost: 0.0, },
      { a: 4, b: 0, cost: a, },
      { a: 4, b: 1, cost: 2.0 * a, },
      { a: 4, b: 2, cost: 100.0, },
      { a: 3, b: 0, cost: a / d, },
      { a: 3, b: 1, cost: 2.0 * a / d, },
    ])
    let (_, g) = n.connection_cost().conditional(8)
    let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
    let h = g.combine(coupon).savings()
    let r = h.region().unwrap()
    assert_true(r.vertices.length() == 3 && r.mean == [100.0, 100.0, 100.0])
  }
}

///|
test "large standalone connections can share a hub without losing its edge prices" {
  let a = 600000.0 + 1.0 / 3.0
  let g = network(3, [
    { a: 3, b: 0, cost: a, },
    { a: 3, b: 1, cost: a, },
    { a: 3, b: 2, cost: a, },
    { a: 0, b: 1, cost: 2500.005, },
    { a: 0, b: 2, cost: 7000.095, },
    { a: 1, b: 2, cost: 10000.0, },
  ]).connection_cost()
  let (_, h) = g.conditional(1)
  assert_eq(h.settle([2500.001, 7000.099], 0.01).units, [250000, 700010])
  assert_eq(h.values, [0.0, 2500.005, 7000.095, 9500.1])
  assert_eq(g.serial([0, 1, 2]), [a, 2500.005, 7000.095])
}

///|
test "fixing a relay customer before merging cancels its unrounded tariff" {
  let x = 1000.0 / 3.0
  let r = shared_cost(3, [
    { users: 1, fee: 300.0, },
    { users: 1, fee: x, },
    { users: 2, fee: 400.0, },
  ])
  let n = network(3, [
    { a: 3, b: 0, cost: 100.0, },
    { a: 3, b: 1, cost: 100.0, },
    { a: 3, b: 2, cost: x, },
    { a: 0, b: 2, cost: 100.0, },
  ]).connection_cost()
  let (_, merged) = r.combine(n).conditional(4)
  let (_, orders) = r.conditional(4)
  let (_, relay) = n.conditional(4)
  for g in [merged, orders.combine(relay), relay.combine(orders)] {
    let u = g.settle([900.0, 100.0], 1000.0).units
    assert_eq(g.values, [0.0, 500.0, 500.0, 1000.0])
    assert_eq(u, [1, 0])
    assert_eq(g.settle([100.0, 900.0], 1000.0).units, [0, 1])
  }
}

///|
test "one invoice connecting to a network with capacity charge and joint discount" {
  let n = network(2, [
    { a: 2, b: 0, cost: 0.16, },
    { a: 2, b: 1, cost: 0.16, },
    { a: 0, b: 1, cost: 0.09, },
  ]).connection_cost()
  let x = 6657.0 / 8192.0
  let p = peak_cost([x, 0.0])
  let d = game(Cost, 2, [0.0, 0.03125, x + 0.03125, -257.0 / 8192.0])
  let target = [0.25, 0.78125]
  let first = n.combine(p).combine(d)
  for g in [first, n.combine(d).combine(p), n.combine(p.combine(d))] {
    assert_eq(g.best_partition().groups, [3])
    assert_eq(g.settle(target, 1.03125).units, [0, 1])
  }
}

///|
test "unawarded AC promotion changes who pays for AB" {
  let n = network(3, [
    { a: 3, b: 0, cost: 0.16, },
    { a: 3, b: 1, cost: 0.16, },
    { a: 3, b: 2, cost: 0.125, },
    { a: 0, b: 1, cost: 0.09, },
  ]).connection_cost()
  let x = 6657.0 / 8192.0
  let p = peak_cost([x, 0.0, 0.0])
  let target = [0.25, 0.875]
  for ac in [0.0, -0.125] {
    let d = game(Cost, 3, [
      0.0,
      0.03125,
      x + 0.03125,
      511.0 / 8192.0,
      0.0,
      ac,
      0.5,
      0.5,
    ])
    let g = n.combine(p).combine(d)
    let award = g.best_partition()
    assert_eq(award.groups, [3, 4])
    assert_eq(award.value, 1.25)
    let ab = g.restrict(g.members(award.groups[0]))
    let early = n.combine(p).restrict([0, 1]).combine(d.restrict([0, 1]))
    let u = ab.settle(target, 1.125).units
    let v = early.settle(target, 1.125).units
    assert_eq(v, [0, 1])
    assert_eq(u, [0, 1])
  }
}

///|
test "network retrofit: keep customer 0, group sites 2..4" {
  let n = network(5, [
    { a: 5, b: 0, cost: 7.0 / 6.0, },
    { a: 5, b: 1, cost: 1.0, },
    { a: 5, b: 2, cost: 0.2, },
    { a: 2, b: 3, cost: 0.8, },
    { a: 3, b: 4, cost: 1.0 / 3.0, },
    { a: 4, b: 0, cost: 5.0 / 6.0, },
    { a: 1, b: 2, cost: 0.0, },
    { a: 5, b: 3, cost: 9.0, },
    { a: 5, b: 4, cost: 9.0, },
  ]).connection_cost()
  let (_, h) = n.conditional(1)
  let g = h.quotient([1, 14])
  let plain = game(Cost, 2, [0.0, 1.0, 1.0, 1.0])
  for m in 0..<4 {
    assert_eq(g.amount(m), plain.amount(m))
  }
  let a = plain.settle([0.25, 0.75], 1.0)
  let b = g.settle([0.25, 0.75], 1.0)
  assert_eq(a.paid, [0.0, 1.0])
  assert_eq(b.paid, [0.0, 1.0])
}
