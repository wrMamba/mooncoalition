///|
test "a cent transfer stays attainable in either direction of preference" {
  for kind in [Cost, Benefit] {
    let g = game(kind, 2, [0.0, 100.0, 1.0, 101.0])
    guard g.transfer([100.01, 0.99], 0, 1) is Some(t) else { fail("transfer") }
    assert_true(t.low == 0.01 && t.high == 0.01)
    let h = game(kind, 2, [0.0, 100.0, 0.01, 100.01])
    assert_true(h.with_share(1, 0.01) == Some([100.0, 0.01]))
    assert_true(h.with_share(1, 0.010000001) is None)
  }
}

///|
test "settlement breaks ties by distance, not by binary noise" {
  let g = game(Cost, 2, [0.0, 0.35, 0.01, 0.35])
  let bill = g.settle([0.3499, 0.0001], 0.01)
  assert_true(bill.units == [35, 0] && bill.status.stable)
  let h = game(Cost, 2, [0.0, 0.349999999, 0.01, 0.35])
  assert_true(h.settle([0.3499, 0.0001], 0.01).units == [34, 1])
}

///|
test "long fee lists preserve audit, settlement and common budgets" {
  let g = shared_cost(2, Array::make(10000, { users: 3, fee: 99.94, }))
  guard g.region() is Some(r) else { fail("region") }
  assert_true(g.total() == 999400.0 && g.audit([499700.0, 499700.0]).stable)
  assert_true(g.settle(r.mean, 0.01).units == [49970000, 49970000])
  let a = shared_cost(2, Array::make(100, { users: 3, fee: 0.1, }))
  assert_true(a.robust([peak_cost([10.0, 10.0])]).audit([5.0, 5.0]).stable)
}

///|
test "full claims do not depend on the largest claimant's position" {
  for i in 0..<16 {
    let f = Array::make(16, 0.2)
    f[i] = 600000.0
    let c = claims(600003.0, f)
    assert_true(c.equal_losses() == f && near_point(c.equal_awards(), f))
  }
}

///|
test "net agreements prefer one contract only at a genuine tie" {
  let g = game(Benefit, 2, [0.0, 100.01, -100.0, 0.01])
  assert_true(g.best_partition().groups == [3])
  let h = game(Benefit, 2, [0.0, 100.01, -100.0, 0.009999999])
  assert_true(h.best_partition().groups == [1, 2])
}

///|
test "projection onto a face beats a vertex by two squared cents" {
  let g = game(Cost, 3, [
    0.0, 10000.0, 495000.0, 505000.0, 600000.0, 610000.0, 1000000.0, 1000000.0,
  ])
  guard g.nearest([979999.92, 10000.03, 10000.05]) is Some(p) else {
    fail("projection")
  }
  assert_true(near_point(p.allocation, [10000.0, 494999.99, 495000.01]))
  assert_true(
    g.settle(p.allocation, 0.01).units == [1000000, 49499999, 49500001],
  )
}

///|
test "signed and monotone sixteen-player dividends reconstruct every cent" {
  let signed = Array::make(65536, 999999.99)
  let seats = Array::make(65536, 0.0)
  for i in 1..<65536 {
    signed[i] = -signed[i & (i - 1)]
    seats[i] = (12345678 * ((population(i) + 1) / 2)).to_double() / 100.0
  }
  signed[0] = 0.0
  for table in [signed, seats] {
    let g = game(Cost, 16, table)
    let h = from_dividends(Cost, 16, g.dividends())
    assert_true(h.values == table)
  }
}

///|
test "derived models agree with a directly quoted one-cent budget" {
  let c = claims(100.01, [100.0, 0.01]).guarantees()
  assert_true(c.with_share(1, 0.01) == Some([100.0, 0.01]))
  let costs = game(Cost, 3, [
    0.0, 100.0, 0.01, 100.01, 0.01, 100.01, 0.01, 100.01,
  ])
  let (_, h) = costs.conditional(1)
  assert_true(h.robust([peak_cost([0.01, 0.01])]).total() == 0.01)
  let savings = game(Cost, 2, [0.0, 100.0, 0.01, 100.0]).savings()
  let a = game(Benefit, 2, [0.0, 100.01, 0.0, 100.01])
  let b = game(Benefit, 2, [0.0, -100.0, 0.0, -100.0])
  let expected = game(Benefit, 2, [0.0, 0.01, 0.0, 0.01])
  assert_true(expected.robust([savings, a.combine(b)]).total() == 0.01)
}

///|
test "unrelated repeating prices do not change exact binding constraints" {
  let cap = 1.0 / 3.0
  let a = game(Cost, 3, [0.0, 100.0, 1.0, 101.0, cap, 102.0, 2.0, 101.0])
  assert_true(a.transfer([100.01, 0.99, 0.0], 0, 1) is Some(_))
  let b = game(Cost, 3, [0.0, 0.1, 0.2, 0.3, cap, 1.0, 1.0, 0.3])
  assert_true(b.settle([0.1, 0.1999, 0.0001], 0.01).units == [10, 20, 0])
  let c = game(Benefit, 3, [
    0.0,
    100.01,
    -100.0,
    -1000.0,
    -cap,
    -1000.0,
    -100.0,
    0.01,
  ])
  assert_true(c.best_partition().groups == [7])
  let d = game(Cost, 3, [
    0.0,
    100.0,
    10.0,
    110.0 + cap,
    0.01,
    100.01,
    10.01,
    110.01,
  ])
  assert_true(d.with_share(2, 0.01) == Some([100.0, 10.0, 0.01]))
  let e = game(Cost, 2, [0.0, 100.0, cap, 100.01])
  assert_true(e.with_share(1, 0.01) == Some([100.0, 0.01]))
}

///|
test "charges for different masks retain the individual decimal caps" {
  let items : Array[Resource] = Array::make(3, { users: 2, fee: 0.1, })
  items.push({ users: 1, fee: 100.0, })
  let g = shared_cost(2, items)
  assert_true(g.with_share(1, 0.3) == Some([100.0, 0.3]))
}

///|
test "audit tolerance does not collapse the geometry of a tiny game" {
  let g = game(Cost, 2, [0.0, 1.0e-8, 1.0e-8, 1.0e-8])
  assert_true(g.with_share(0, 0.0) == Some([0.0, 1.0e-8]))
  assert_true(g.with_share(0, 1.0e-8) == Some([1.0e-8, 0.0]))
  guard g.nearest([2.0e-8, -1.0e-8]) is Some(p) else { fail("tiny edge") }
  assert_true((p.allocation[0] - 1.0e-8).abs() < 1.0e-15)
}
