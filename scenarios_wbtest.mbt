///|
test "subgroup reindexing and fixed member marginal costs" {
  let g = peak_cost([2.0, 3.0, 5.0])
  let (ids, h) = g.conditional(2)
  assert_true(ids == [0, 2] && h.values == [0.0, 0.0, 2.0, 2.0])
  assert_true(g.restrict([2, 0]).values == [0.0, 5.0, 2.0, 5.0])
}

///|
test "merged teams preserve total" {
  let g = peak_cost([2.0, 3.0, 5.0])
  assert_true(g.quotient([5, 2]).values == [0.0, 5.0, 3.0, 5.0])
}

///|
test "an independent sponsor cannot change the winning cent allocation" {
  for fixed in [160000.1234567891, 460000.1234567891] {
    let g = shared_cost(3, [
      { users: 1, fee: fixed, },
      { users: 2, fee: 10000.005, },
      { users: 4, fee: 20000.015, },
    ])
    let reference = g.restrict([1, 2])
    for h in [g, g.robust([g])] {
      let (_, t) = h.conditional(1)
      let bill = t.settle([10000.001, 20000.019], 0.01)
      assert_true(bill.paid == [10000.0, 20000.02])
      assert_true(t.values == reference.values)
    }
  }
}

///|
test "conditioning preserves an exact point and zero transfer above 2^52 ticks" {
  for first in [10000.01, 10000.03, 10000.09] {
    for last in [20000.01, 20000.02, 20000.06] {
      let g = shared_cost(3, [
        { users: 1, fee: 450000.12, },
        { users: 1, fee: 10000.0034567891, },
        { users: 2, fee: first, },
        { users: 4, fee: last, },
      ])
      let (_, h) = g.conditional(1)
      let p = [first, last]
      assert_true(h.region().unwrap().mean == p)
      assert_true(h.nearest(p).unwrap().allocation == p)
      let range = h.transfer(p, 0, 1).unwrap()
      assert_true(range.low == 0.0 && range.high == 0.0)
    }
  }
}

///|
test "a common fixed charge must not create a pair discount on overlapping grids" {
  let a = 460000.0000014305
  let b = 470000.0000023842
  let c = 480000.000002861
  let z = 490000.0000038147
  let w = 484000.0000038147
  for d in [1.0e10, 2097152.0] {
    assert_true(b * d - a * d == z * d - c * d && z * d - w * d == 6000.0 * d)
  }
  let original = game(Cost, 4, [
    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, a, b, c, z, a, b, c, w,
  ])
  let (_, after) = original.conditional(8)
  let prices = game(Cost, 3, [0.0, b, c, z, a, b, c, w])
  let credit = game(Cost, 3, [0.0, -a, -a, -a, -a, -a, -a, -a])
  for net in [after, prices.combine(credit), credit.combine(prices)] {
    let g = net.savings()
    assert_true(g.values == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 6000.0])
    let r = g.region().unwrap()
    assert_eq(r.vertices.length(), 3)
    assert_true(g.settle(r.mean, 0.01).paid == [2000.0, 2000.0, 2000.0])
  }
}

///|
test "a nondecimal row cannot displace a whole-cent change" {
  let x = 460000.1234567891
  let y = 470000.1334567891
  let w = next_above(500000.0)
  let g = game(Cost, 3, [0.0, x, 10000.01, y, w, w, w, 490000.1534567891])
  let (_, t) = g.conditional(1)
  let h = game(Cost, 2, [0.0, x, x, x])
  let p = game(Cost, 2, [0.0, -y, -w, -490000.1534567891])
  assert_eq(t.amount(1), 10000.01)
  assert_eq(p.combine(h).amount(1), -10000.01)
  assert_eq(g.serial([0, 1, 2])[1], 10000.01)
}

///|
test "a recurring private fee cannot change other players' half-cent charges" {
  let a = 100000.0 / 3.0
  let b = 10000.035
  let c = 20000.045
  let fees = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: c, },
  ])
  let links = network(3, [
    { a: 3, b: 0, cost: a, },
    { a: 3, b: 1, cost: b, },
    { a: 3, b: 2, cost: c, },
  ]).connection_cost()
  for g in [fees, links, fees.robust([links])] {
    let (_, h) = g.conditional(1)
    assert_true(
      h.settle([10000.031, 20000.049], 0.01).paid == [10000.03, 20000.05],
    )
    assert_true(h.values == g.restrict([1, 2]).values)
    assert_true(g.serial([0, 1, 2]) == [a, b, c])
    let m = g.marginal_range(1)
    assert_true(m.minimum == b && m.maximum == b)
  }
}

///|
test "a shared fee or cheaper relay still changes a conditional price" {
  let fees = shared_cost(3, [
    { users: 3, fee: 5.0, },
    { users: 2, fee: 4.0, },
    { users: 4, fee: 1.0, },
  ])
  let links = network(3, [
    { a: 3, b: 0, cost: 5.0, },
    { a: 3, b: 1, cost: 9.0, },
    { a: 3, b: 2, cost: 1.0, },
    { a: 0, b: 1, cost: 4.0, },
  ]).connection_cost()
  for g in [fees, links] {
    let (_, h) = g.conditional(1)
    assert_true(h.values == [0.0, 4.0, 1.0, 5.0])
    assert_true(g.serial([0, 1, 2]) == [5.0, 4.0, 1.0])
    let m = g.marginal_range(1)
    assert_true(m.minimum == 4.0 && m.maximum == 9.0)
  }
}

///|
test "reordering, fixing and forming teams preserve an unrelated full refund" {
  let x = 1000.0 / 3.0
  let r = shared_cost(4, [{ users: 1, fee: 0.1, }, { users: 1, fee: x, }])
  let keep = shared_cost(4, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 200.0, },
    { users: 4, fee: 200.0, },
    { users: 8, fee: 201.0, },
  ])
  let undo = game(Cost, 4, r.values.map(t => -t))
  let g = r.combine(keep)
  let (_, smaller) = g.conditional(8)
  let reversed = [2, 1, 0]
  let teams = [1, 2, 12]
  let h = g.restrict([0, 1, 2])
  let (_, same) = h.conditional(0)
  for
    (net, expected) in [
      (smaller.combine(undo.restrict([0, 1, 2])), keep.restrict([0, 1, 2])),
      (h.combine(undo.restrict([0, 1, 2])), keep.restrict([0, 1, 2])),
      (
        same.restrict(reversed).combine(undo.restrict(reversed)),
        keep.restrict(reversed),
      ),
      (g.quotient(teams).combine(undo.quotient(teams)), keep.quotient(teams)),
    ] {
    let pay = Array::makei(3, i => expected.values[1 << i])
    assert_true(net.region() is Some(_))
    assert_eq(net.nearest(pay).unwrap().allocation, pay)
    assert_eq(net.values, expected.values)
  }
}

///|
test "nonwinning capacity quote must not change who pays for the line" {
  let x = 49.0 / 3.0
  let plan = game(Cost, 2, [0.0, 49.99, 49.99, 60.0])
  let discount = game(Cost, 2, [0.0, -x, 0.0, 0.0])
  let line = network(2, [
    { a: 2, b: 0, cost: x, },
    { a: 2, b: 1, cost: 0.0, },
    { a: 1, b: 0, cost: 0.0, },
  ]).connection_cost()
  let h = plan.combine(discount)
  let checked = h.robust([peak_cost([60.0, 60.0])])
  for m in 0..<4 {
    assert_eq(checked.amount(m), h.amount(m))
  }
  let direct = h.combine(line).settle([54.0, 6.0], 60.0).units
  assert_eq(direct, [1, 0])
  let final_bill = checked.combine(line)
  let u = final_bill.settle([54.0, 6.0], 60.0).units
  assert_eq(u, [1, 0])
}

///|
test "forming a real purchasing team before netting the network line" {
  let x = 49.0 / 3.0
  let plan = game(Cost, 3, [0.0, 40.0, 49.99, 57.0, 20.0, 49.99, 55.0, 60.0])
  let discount = game(Cost, 3, [0.0, -x, 0.0, 0.0, 0.0, -x, 0.0, 0.0])
  let line = network(3, [
    { a: 3, b: 0, cost: x, },
    { a: 3, b: 1, cost: 0.0, },
    { a: 1, b: 0, cost: 0.0, },
    { a: 3, b: 2, cost: 0.0, },
  ]).connection_cost()
  let h = plan.combine(discount)
  let direct = h.combine(line).quotient([5, 2])
  let grouped = h.quotient([5, 2]).combine(line.quotient([5, 2]))
  assert_eq(direct.settle([54.0, 6.0], 60.0).units, [1, 0])
  let u = grouped.settle([54.0, 6.0], 60.0).units
  assert_eq(u, [1, 0])
}

///|
test "prepaying one capacity tier before combining orders cannot change who pays" {
  for (x, y) in [(10.0 / 3.0, 10.0), (0.10, 4097.0 / 8192.0)] {
    let a = peak_cost([y, x, x])
    let b = peak_cost([x, y, 0.0])
    let c = peak_cost([x, x, 0.0])
    let (_, joint) = a.combine(b).combine(c).conditional(4)
    let (_, p) = a.conditional(4)
    let (_, r) = b.conditional(4)
    let (_, s) = c.conditional(4)
    for
      sheet in [
        joint,
        p.combine(r).combine(s),
        r.combine(s).combine(p),
        s.combine(p).combine(r),
      ] {
      let q = 2.0 * y
      assert_eq(sheet.settle([1.5 * y, 0.5 * y], q).units, [1, 0])
      assert_eq(sheet.settle([0.5 * y, 1.5 * y], q).units, [0, 1])
      assert_eq(sheet.amount(1), sheet.amount(2))
    }
  }
}

///|
test "an independent fixed revenue does not change the remaining unit split" {
  let f = 5.0 / 3.0
  let a = game(Benefit, 3, [0.0, 1.0, 0.0, 2.0, 0.0, 1.0, 0.0, 2.0])
  let b = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, f, f, f, f])
  for g in [a.combine(b), b.combine(a)] {
    let (_, h) = g.conditional(4)
    assert_eq(h.settle([1.25, 0.75], 1.0).units, [1, 1])
    assert_eq(h.values, [0.0, 1.0, 0.0, 2.0])
  }
}

///|
test "settlement after a recurring fixed receipt also passes the full audit" {
  let f = 1.0 / 37.0
  let x = 2.0000001
  let y = 0.0000001
  let a = game(Benefit, 3, [0.0, x, y, 3.0, 0.0, x, y, 3.0])
  let b = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, f, f, f, f])
  let g = a.combine(b)
  let (_, h) = g.conditional(4)
  let s = h.settle([2.75, 0.25], 1.0)
  assert_eq(s.units, [3, 0])
  assert_true(s.status.stable && g.audit([s.paid[0], s.paid[1], f]).stable)
}

///|
test "a signed quote and its reversal still cancel after merging two buyers" {
  let a = shared_cost(4, [
    { users: 1, fee: 187.0, },
    { users: 2, fee: 238.0, },
    { users: 3, fee: 25.0, },
    { users: 4, fee: 291.0, },
    { users: 8, fee: 18.0, },
  ])
  let x = 4097.0 / 8192.0
  let y = 0.005
  let d = game(
    Cost,
    4,
    Array::makei(16, m => {
      (if (m & 9) != 0 { x } else { 0.0 }) -
      (if (m & 4) != 0 { y } else { 0.0 })
    }),
  )
  let undo = game(Cost, 4, d.values.map(u => -u))
  let teams = [9, 2, 4]
  let joint = a.combine(d).quotient(teams)
  let discount = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -109.0])
  let g = joint.combine(undo.quotient(teams)).combine(discount)
  assert_eq(g.values, a.quotient(teams).combine(discount).values)
  let s = g.savings()
  let r = s.region().unwrap()
  let invoice = g.settle(
    Array::makei(3, i => g.values[1 << i] - r.mean[i]),
    0.01,
  )
  assert_eq(invoice.units, [19025, 22325, 23650])
  assert_eq(s.values, [0.0, 0.0, 0.0, 25.0, 0.0, 0.0, 0.0, 134.0])
}

///|
test "opposite credits with teams before fixing or fixing before teams" {
  let prices = [0.0, 200.0, 263.0, 438.0, 291.0, 491.0, 554.0, 620.0]
  let x = 4097.0 / 8192.0
  let y = 0.005
  let d = game(
    Cost,
    5,
    Array::makei(32, m => {
      (if (m & 5) != 0 { x } else { 0.0 }) -
      (if (m & 24) != 0 { y } else { 0.0 })
    }),
  )
  let e = game(Cost, 5, d.values.map(t => -t))
  let bids = [1, 2].map(k => {
    game(
      Cost,
      5,
      Array::makei(32, m => {
        prices[m & 7] + (if (m & 7) == k { 1.0 } else { 0.0 })
      }),
    )
    .combine(shared_cost(5, [{ users: 16, fee: 12.0, }]))
    .combine(d)
  })
  let (_, h) = bids[0].robust([bids[1]]).conditional(8)
  let (_, u) = e.quotient([17, 2, 4, 8]).conditional(8)
  let (_, w) = e.conditional(8)

  for z in [w.quotient([9, 2, 4]), u] {
    let g = h.quotient([9, 2, 4]).combine(z)
    let s = g.savings()
    let v = s.region().unwrap()
    let p = g.settle(Array::makei(3, t => g.values[1 << t] - v.mean[t]), 0.01)
    assert_eq(p.units, [17225, 22325, 23650])
  }
}

///|
test "refunding a common surcharge after prepayment keeps the same buyers" {
  let prices = [0.0, 212.0, 263.0, 450.0, 291.0, 503.0, 554.0, 632.0]
  let x = 1.0 / 3.0
  let d = game(
    Cost,
    4,
    Array::makei(16, m => {
      (if (m & 5) != 0 { x } else { 0.0 }) +
      (if (m & 8) != 0 { 0.25 } else { 0.0 })
    }),
  )
  let e = game(Cost, 4, d.values.map(t => -t))
  let bids = [1, 2].map(k => {
    game(
      Cost,
      4,
      Array::makei(16, m => {
        prices[m & 7] + (if (m & 7) == k { 1.0 } else { 0.0 })
      }),
    ).combine(d)
  })
  let (_, h) = bids[0].robust([bids[1]]).conditional(8)
  let (_, u) = e.conditional(8)
  let g = h.combine(u)
  let v = g.savings().region().unwrap()
  let p = g.settle(Array::makei(3, t => g.values[1 << t] - v.mean[t]), 0.01)
  assert_eq(p.units, [17225, 22325, 23650])
}

///|
test "reversing a volume rebate after a merger and prepayment" {
  let prices = [0.0, 200.0, 263.0, 438.0, 291.0, 491.0, 554.0, 620.0]
  for (i, j, x, y) in [(21, 8, 1.0 / 3.0, 0.25), (5, 24, 1.0 / 7.0, 2.0 / 3.0)] {
    let d = game(
      Cost,
      5,
      Array::makei(32, m => {
        -(if (m & i) != 0 { x } else { 0.0 }) -
        (if (m & j) != 0 { y } else { 0.0 })
      }),
    )
    let e = game(Cost, 5, d.values.map(t => -t))
    let bids = [1, 2].map(k => {
      game(
        Cost,
        5,
        Array::makei(32, m => {
          prices[m & 7] + (if (m & 7) == k { 1.0 } else { 0.0 })
        }),
      )
      .combine(shared_cost(5, [{ users: 16, fee: 12.0, }]))
      .combine(d)
    })
    let (_, h) = bids[0].robust([bids[1]]).conditional(8)
    let (_, u) = e.quotient([17, 2, 4, 8]).conditional(8)
    let (_, w) = e.conditional(8)

    for z in [w.quotient([9, 2, 4]), u] {
      let g = h.quotient([9, 2, 4]).combine(z)
      let s = g.savings()
      let v = s.region().unwrap()
      let p = g.settle(Array::makei(3, t => g.values[1 << t] - v.mean[t]), 0.01)
      assert_eq(p.units, [17225, 22325, 23650])
    }
  }
}

///|
test "redundant alternative must not determine who pays" {
  let x = 8193.0 / 8192.0
  let n = network(3, [
    { a: 3, b: 0, cost: x, },
    { a: 3, b: 1, cost: 1.0, },
    { a: 3, b: 2, cost: 0.5, },
    { a: 0, b: 1, cost: 0.16, },
  ]).connection_cost()
  let d = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, -0.09, -x, -1.0, -1.125])
  let other = shared_cost(3, [{ users: 4, fee: 0.125, }]).combine(
    game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1.25]),
  )
  let r = d.robust([other])
  for m in 0..<=7 {
    assert_true(other.amount(m) >= d.amount(m))
    assert_eq(r.amount(m), d.amount(m))
  }
  let (_, a) = n.conditional(4)
  let (_, b) = d.conditional(4)
  let (_, c) = r.conditional(4)
  let (_, h) = n.combine(d).conditional(4)
  let target = [0.09375, 0.03125]
  for g in [h, a.combine(b), a.combine(c)] {
    assert_eq(g.best_partition().groups, [3])
    assert_eq(g.settle(target, 0.125).units, [1, 0])
  }
}

///|
test "fixing a sponsor separately preserves the recipient of a combined reward" {
  let x = 1025.0 / 8192.0
  let s = shared_cost(3, [{ users: 5, fee: x, }, { users: 3, fee: 0.07, }]).savings()
  let b = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, 0.07, 1.0 - x, 1.0, 2.0 - x])
  let (_, a) = s.conditional(4)
  let (_, d) = b.conditional(4)
  let (_, h) = s.combine(b).conditional(4)
  let t = [1.5, 0.5]
  assert_eq(h.settle(t, 2.0).units, [1, 0])
  assert_eq(a.combine(d).settle(t, 2.0).units, [1, 0])
}
