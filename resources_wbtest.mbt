///|
test "overlapping resources, duplicated user group" {
  let g = shared_cost(3, [
    { users: 3, fee: 2.0, },
    { users: 3, fee: 1.0, },
    { users: 6, fee: 5.0, },
  ])
  assert_true(g.values == [0.0, 3.0, 8.0, 8.0, 5.0, 8.0, 8.0, 8.0])
}

///|
test "peak does not sum coincident levels" {
  let g = peak_cost([1.0, 4.0, 4.0])
  assert_true(g.amount(6) == 4.0 && g.amount(1) == 1.0)
}

///|
test "invoice order must not introduce a false discount or exceed the limit" {
  // The four amounts sum to 500000 in both decimal and binary.
  let a = 399000.0000000106
  let b = 999.9999999917
  let c = 91000.0000000089
  let d = 8999.9999999888
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for prices in [[a, c, b, d], [a, b, c, d], [d, b, c, a]] {
    let fees : Array[Resource] = prices.map(fee => { users: 1, fee, })
    fees.push({ users: 2, fee: 100000.0, })
    fees.push({ users: 4, fee: 10000.0, })
    let g = shared_cost(3, fees)
    let h = g.combine(coupon).savings()
    let r = h.region().unwrap()
    let bill = h.settle(r.mean, 0.01)
    assert_true(
      g.amount(1) == 500000.0 && h.amount(3) == 0.0 && h.total() == 300.0,
    )
    assert_true(bill.units == [10000, 10000, 10000])
  }
}

///|
test "two exact half-million accounts fit regardless of invoice order" {
  let a = 399000.0000000106
  let b = 999.9999999917
  let c = 91000.0000000089
  let d = 8999.9999999888
  for prices in [[a, c, b, d], [a, b, c, d]] {
    let fees : Array[Resource] = []
    for users in [1, 2] {
      for fee in prices {
        fees.push({ users, fee, })
      }
    }
    let g = shared_cost(2, fees)
    assert_true(g.total() == 1000000.0)
  }
}

///|
test "two disjoint high precision invoices have no splitting benefit" {
  let a = 300000.0000000004
  let b = 200000.4
  let g = shared_cost(2, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let graph = network(2, [{ a: 0, b: 2, cost: a, }, { a: 1, b: 2, cost: b, }]).connection_cost()
  for h in [g, graph] {
    assert_true(
      h.total() == 500000.4000000004 &&
      h.best_partition().groups == [3] &&
      h.savings().total() == 0.0,
    )
  }
}

///|
test "five separate prices add to the same exact total as the two subcontracts" {
  let a = 34000.00000000023
  let c = 34000.00000000087
  let b = 131075.001
  let total = 461225.0030000011
  let g = shared_cost(2, [
    { users: 1, fee: a, },
    { users: 1, fee: c, },
    { users: 1, fee: b, },
    { users: 2, fee: b, },
    { users: 2, fee: b, },
  ])
  let graph = network(5, [
    { a: 0, b: 5, cost: a, },
    { a: 1, b: 5, cost: c, },
    { a: 2, b: 5, cost: b, },
    { a: 3, b: 5, cost: b, },
    { a: 4, b: 5, cost: b, },
  ]).connection_cost()
  assert_true(
    g.amount(1) == 199075.0010000011 &&
    g.amount(2) == 262150.002 &&
    g.amount(1) + g.amount(2) == total,
  )
  assert_true(
    g.total() == total &&
    graph.total() == total &&
    g.best_partition().groups == [3] &&
    g.savings().total() == 0.0,
  )
}

///|
test "separate fees preserve exact binary subtotals before applying a group coupon" {
  let a = 300000.0 + 25.0 / 2097152.0
  let b = 100000.0 + 3.0 / 2097152.0
  let z = 400000.0 + 28.0 / 2097152.0
  let r = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: 10000.0, },
  ])
  let graph = network(3, [
    { a: 0, b: 3, cost: a, },
    { a: 1, b: 3, cost: b, },
    { a: 2, b: 3, cost: 10000.0, },
  ]).connection_cost()
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for g in [r, graph] {
    assert_true(g.amount(3) == z)
    let h = g.combine(coupon).savings()
    assert_true(
      h.amount(3) == 0.0 && h.region().unwrap().mean == [100.0, 100.0, 100.0],
    )
  }
}

///|
test "shared and tree, independent invoices plus a group rebate" {
  let a = 999.9999999999836
  let b = 999.9999999999928
  let c = 5000.000000000024
  let f = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 1, fee: b, },
    { users: 1, fee: c, },
    { users: 2, fee: 4000.0, },
    { users: 4, fee: 5000.0, },
  ])
  let n = network(5, [
      { a: 0, b: 5, cost: a, },
      { a: 1, b: 5, cost: b, },
      { a: 2, b: 5, cost: c, },
      { a: 3, b: 5, cost: 4000.0, },
      { a: 4, b: 5, cost: 5000.0, },
    ])
    .connection_cost()
    .quotient([7, 8, 16])
  let oracle = game(Cost, 3, [
    0.0, 7000.0, 4000.0, 11000.0, 5000.0, 12000.0, 9000.0, 16000.0,
  ])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for g in [oracle, f, n] {
    let h = g.combine(coupon).savings()
    let reg = h.region().unwrap()
    let z = h.settle(reg.mean, 0.01)
    assert_true(z.units == [10000, 10000, 10000])
  }
  assert_true(f.amount(1) == 7000.0 && n.amount(1) == 7000.0)
}

///|
test "rounded independent fees do not generate extra vertices after a discount" {
  let discount = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3])
  let fees = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.0]).weighted_split([
      1.0, 2.0, 3.0,
    ],
  )
  for charges in [fees, [0.1 + 0.2, 0.2, 1.0]] {
    let s = shared_cost(3, [
      { users: 1, fee: charges[0], },
      { users: 2, fee: charges[1], },
      { users: 4, fee: charges[2], },
    ])
    let h = s.combine(discount).savings()
    for mask in [3, 5, 6] {
      assert_true(h.amount(mask) == 0.0)
    }
    let region = h.region().unwrap()
    assert_true(region.vertices.length() == 3)
    assert_true(h.settle(region.mean, 0.01).units == [10, 10, 10])
  }
}

///|
test "private fees are neutral to partition gains and shared savings" {
  let a = 1.0 / 3.0
  let lines : Array[Resource] = [
    { users: 1, fee: a, },
    { users: 2, fee: 2.0 * a, },
    { users: 4, fee: 1.0, },
  ]
  let g = shared_cost(3, lines)
  let p = g.best_partition()
  assert_true(p.groups == [7] && p.improvement == 0.0 && p.value == 2.0)
  let h = shared_cost(3, lines + [{ users: 3, fee: 0.3, }])
  let z = h.savings()
  assert_true(z.amount(3) == 0.3 && z.amount(5) == 0.0 && z.total() == 0.3)
  assert_true(h.restrict([2, 1, 0]).savings().amount(6) == 0.3)
  assert_true(h.quotient([3, 4]).savings().total() == 0.0)
  let (_, rest) = h.conditional(4)
  assert_true(rest.savings().total() == 0.3)
  let extra = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.4])
  for model in [extra.combine(h), h.combine(extra)] {
    let best = model.best_partition()
    assert_true(
      best.groups == [3, 4] && best.value == 2.3 && best.improvement == 0.4,
    )
    assert_true(model.savings().total() == -0.1)
  }
}

///|
test "an invoice and its exact refund leave no hidden saving" {
  let g = shared_cost(3, [
    { users: 1, fee: 1.0 / 3.0, },
    { users: 2, fee: 2.0 / 3.0, },
    { users: 4, fee: 1.0, },
  ])
  let refund = game(Cost, 3, g.values.map(x => -x))
  let zero = g.combine(refund)
  assert_true(zero.values.all(x => x == 0.0))
  let discount = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3])
  assert_true(zero.savings().values == zero.values)
  assert_true(
    zero.combine(discount).savings().values == discount.savings().values,
  )
}

///|
test "membership changes can turn shared fees into independent invoices" {
  let a = 1000.0 / 3.0
  let r = shared_cost(4, [
    { users: 9, fee: a, },
    { users: 10, fee: 2.0 * a, },
    { users: 12, fee: 1000.0, },
  ])
  let q = shared_cost(6, [
    { users: 3, fee: a, },
    { users: 12, fee: 2.0 * a, },
    { users: 48, fee: 1000.0, },
  ])
  let rebate = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for g in [r.restrict([0, 1, 2]), q.quotient([3, 12, 48])] {
    assert_true(g.best_partition().groups == [7])
    let s = g.combine(rebate).savings()
    assert_true(s.region().unwrap().mean == [100.0, 100.0, 100.0])
  }
  let (ids, free) = r.conditional(8)
  assert_true(ids == [0, 1, 2] && free.savings().values.all(x => x == 0.0))
}

///|
test "a refund combined with a coupon must agree with the public net invoice" {
  let a = 1000.0 / 3.0
  let b = 2000.0 / 3.0
  let g = shared_cost(3, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let refund = game(Cost, 3, [0.0, -a, -b, -1000.0, 0.0, -a, -b, -1300.0])
  for combined in [g.combine(refund), refund.combine(g)] {
    let h = combined.savings()
    assert_true(h.values == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 300.0])
    assert_true(h.region().unwrap().mean == [100.0, 100.0, 100.0])
  }
}

///|
test "a refunded pair does not depend on a third private resource" {
  let a = 1000.0 / 3.0
  let b = 2000.0 / 3.0
  let refund = game(Cost, 3, [0.0, -a, -b, -1000.0, 0.0, -a, -b, -1300.0])
  let g = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: a, },
  ])
  let h = g.combine(refund).savings()
  assert_true(h.region().unwrap().mean == [100.0, 100.0, 100.0])
}

///|
test "an unrelated charge does not change a pair of refunds" {
  let a = 1000.0 / 3.0
  let b = 2000.0 / 3.0
  let g = shared_cost(3, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  for c in [10.0, 1.0 / 8192.0, 1.0 / 16384.0] {
    let invoices = game(Cost, 3, [
      0.0,
      -a,
      -b,
      -1000.0,
      c,
      c - a,
      c - b,
      c - 1300.0,
    ])
    let h = g.combine(invoices)
    assert_true(h.values == [0.0, 0.0, 0.0, 0.0, c, c, c, c - 300.0])
    assert_true(h.savings().region().unwrap().mean == [100.0, 100.0, 100.0])
  }
}

///|
test "fractional refunds stay independent of the group coupon" {
  let a = 1000.0 / 3.0
  let b = 2000.0 / 3.0
  let g = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: 100.0, },
  ])
  for d in [2.0, 4.0, 8.0] {
    let x = -a / d
    let y = -b / d
    let z = -1000.0 / d
    let adjust = game(Cost, 3, [0.0, x, y, z, 0.0, x, y, z - 300.0])
    let h = g.combine(adjust).savings()
    let r = h.region().unwrap()
    assert_true(r.vertices.length() == 3 && r.mean == [100.0, 100.0, 100.0])
  }
}

///|
test "a mixed-precision invoice and its refund cancel before the coupon" {
  let x = 1.0 / 3.0
  let y = 0.1
  let u = x + y
  let g = shared_cost(3, [{ users: 1, fee: x, }, { users: 2, fee: y, }])
  let a = game(Cost, 3, [0.0, -x, -y, -u, 0.0, -x, -y, -u - 300.0])
  for h in [g.combine(a), a.combine(g)] {
    assert_true(h.values == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
    let s = h.savings()
    assert_true(
      s.amount(3) == 0.0 && s.region().unwrap().mean == [100.0, 100.0, 100.0],
    )
  }
}

///|
test "an explicit credit for shared lines leaves no hidden pair discount" {
  let x = 1000.0 / 3.0
  let y = 2.0 / 3.0
  for users in [3, 6, 7] {
    let bill = shared_cost(3, [{ users, fee: x, }, { users: 2, fee: y, }])
    let credit = bill.values.map(t => -t)
    credit[7] -= 300.0
    let refund = game(Cost, 3, credit)
    for c in [0.0, 100.0] {
      let with_extra = bill.combine(shared_cost(3, [{ users: 4, fee: c, }]))
      for h in [refund.combine(with_extra), with_extra.combine(refund)] {
        let s = h.savings()
        assert_true(
          s.amount(3) == 0.0 && s.amount(5) == 0.0 && s.amount(6) == 0.0,
        )
        let m = s.region().unwrap().mean
        assert_true(m.all(v => (v - 100.0).abs() < 1.0e-10))
      }
    }
  }
}

///|
test "standalone and shared credits cancel on the posted resource or tree invoice" {
  let x = 1.0 / 3.0
  let u = 4.0 / 3.0
  let r = shared_cost(3, [{ users: 1, fee: x, }, { users: 3, fee: 1.0, }])
  let n = network(3, [
    { a: 3, b: 0, cost: u, },
    { a: 3, b: 1, cost: 1.0, },
    { a: 3, b: 2, cost: 0.0, },
    { a: 0, b: 1, cost: x, },
  ]).connection_cost()
  let a = game(Cost, 3, [0.0, -u, -1.0, -u, 0.0, -u, -1.0, -u - 300.0])
  for h in [r, n] {
    let s = h.combine(a).savings()
    assert_true(
      s.amount(3) == 0.0 && s.region().unwrap().mean == [100.0, 100.0, 100.0],
    )
  }
}

///|
test "a positive quote component cancels a real group discount" {
  let q = 1.0 / 3.0
  let a = 0.5 - q
  let r = shared_cost(3, [{ users: 3, fee: q, }])
  let n = network(3, [
    { a: 3, b: 0, cost: q, },
    { a: 3, b: 1, cost: q, },
    { a: 3, b: 2, cost: 0.0, },
    { a: 0, b: 1, cost: 0.0, },
  ]).connection_cost()
  let price = game(Cost, 3, [0.0, a, 1.0, 1.5, 0.0, a, 1.0, 0.3])
  for h in [r, n] {
    for c in [h.combine(price), price.combine(h)] {
      let s = c.savings()
      assert_true(
        s.amount(3) == 0.0 &&
        s.region().unwrap().mean.all(t => (t - 0.4).abs() < 1.0e-14),
      )
    }
  }
}

///|
test "a quote increase and a discount cancel on the exact public subtotal" {
  let q = 1.0 / 3.0
  let a = 0.5 - q
  let r = shared_cost(3, [{ users: 3, fee: q, }])
  let n = network(3, [
    { a: 3, b: 0, cost: q, },
    { a: 3, b: 1, cost: q, },
    { a: 3, b: 2, cost: 0.0, },
    { a: 0, b: 1, cost: 0.0, },
  ]).connection_cost()
  for b in [0.1, 0.3, 0.4, 0.75, 1.0] {
    let price = game(Cost, 3, [0.0, a, b, 0.5 + b, 0.0, a, b, 0.2 + b])
    for h in [r, n] {
      let c = h.combine(price)
      let s = c.savings()
      assert_true(
        s.amount(3) == 0.0 &&
        s.settle(s.region().unwrap().mean, 0.01).units == [10, 10, 10],
      )
    }
  }
}

///|
test "conditioning cancels a recurring private fee even with shared customers" {
  let a = 100000.0 / 3.0
  let b = 60000.125
  let c = 20000.375
  let common : Array[Resource] = [
    { users: 3, fee: 5.0, },
    { users: 2, fee: b, },
    { users: 4, fee: c, },
  ]
  let private_fees : Array[Resource] = [{ users: 1, fee: a, }]
  let raw = shared_cost(3, common)
  let private_game = shared_cost(3, private_fees)
  let together = shared_cost(3, common + private_fees)
  let wire = network(3, [
    { a: 3, b: 0, cost: a + 5.0, },
    { a: 3, b: 1, cost: b + 5.0, },
    { a: 3, b: 2, cost: c, },
    { a: 0, b: 1, cost: b, },
  ]).connection_cost()
  for
    g in [together, raw.combine(private_game), private_game.combine(raw), wire] {
    let (_, h) = g.conditional(1)
    assert_eq(h.amount(1), b)
    assert_eq(h.total(), b + c)
    assert_eq(g.serial([0, 1, 2])[1], b)
    assert_eq(g.marginal_range(1).minimum, b)
    assert_eq(h.settle([60000.121, 20000.379], 0.01).units, [6000012, 2000038])
  }
}

///|
test "an already paid shared line cannot move a half-cent split" {
  let a = 41000.01315307617
  let b = 2050.035
  let raw = shared_cost(3, [
    { users: 3, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: b, },
  ])
  let wire = network(3, [
    { a: 3, b: 0, cost: a, },
    { a: 3, b: 1, cost: 45000.0, },
    { a: 0, b: 1, cost: b, },
    { a: 3, b: 2, cost: b, },
  ]).connection_cost()
  for g in [raw, wire] {
    let (_, h) = g.conditional(1)
    assert_eq(h.amount(1), b)
    assert_eq(h.total(), 4100.07)
    assert_eq(g.serial([0, 1, 2])[1], b)
    assert_eq(g.marginal_range(1).minimum, b)
    assert_eq(h.settle([2050.031, 2050.039], 0.01).units, [205003, 205004])
  }
}

///|
test "multiple fixed sponsors leave two independent orders, not a surcharge" {
  let a = 1.0 / 3.0
  let b = 2.0 / 3.0
  let common : Array[Resource] = [
    { users: 5, fee: a, },
    { users: 10, fee: b, },
    { users: 15, fee: a, },
    { users: 4, fee: b, },
  ]
  let charges : Array[Resource] = [
    { users: 1, fee: 2500.015, },
    { users: 2, fee: 7000.015, },
  ]
  let refund = game(Cost, 4, shared_cost(4, common).values.map(x => -x))
  let g = shared_cost(4, common + charges).combine(refund)
  let (_, direct) = g.conditional(12)
  let (_, first) = g.conditional(4)
  let (_, twice) = first.conditional(4)
  let (_, teams) = g.quotient([12, 1, 2]).conditional(1)
  for h in [direct, twice, teams] {
    assert_eq(h.best_partition().groups, [3])
    assert_eq(h.savings().total(), 0.0)
    assert_eq(h.values, [0.0, 2500.015, 7000.015, 9500.03])
  }
}

///|
test "equal private purchases must have equal incremental caps" {
  let d = 1.0 / 8192.0
  let g = shared_cost(3, [
    { users: 7, fee: 1.0, },
    { users: 1, fee: 0.25 - d, },
    { users: 1, fee: 0.25 + d, },
    { users: 2, fee: 0.5, },
    { users: 1, fee: 0.195, },
    { users: 2, fee: 0.195, },
  ])
  assert_eq(g.amount(5), g.amount(6))
  let (_, h) = g.conditional(4)
  assert_eq(h.values, [0.0, 0.695, 0.695, 1.39])
  assert_eq(h.settle([0.691, 0.699], 0.01).units, [69, 70])
}

///|
test "split purchases survive paid fractional fees and changes of order" {
  let d = 1.0 / 1048576.0
  let q = 1.0 / 3.0
  for parts in [[q, 0.5 - q], [0.125 - d, 0.125 - d, 0.25 + 2.0 * d]] {
    let lines : Array[Resource] = [
      { users: 7, fee: 41000.01315307617, },
      { users: 1, fee: 0.195, },
      { users: 2, fee: 0.195, },
      { users: 2, fee: 0.5, },
    ]
    for fee in parts {
      lines.push({ users: 1, fee, })
    }
    for order in [lines, lines.rev()] {
      let g = shared_cost(3, order)
      let (_, h) = g.conditional(4)
      assert_eq(h.values, [0.0, 0.695, 0.695, 1.39])
      assert_eq(g.serial([2, 1, 0])[0], 0.695)
      assert_eq(g.marginal_range(0).minimum, 0.695)
      assert_eq(h.settle([0.699, 0.691], 0.01).units, [70, 69])
    }
  }
}

///|
test "a fixed relay gives the same price for split edges in either team order" {
  let q = 1.0 / 3.0
  let links : Array[Link] = [{ a: 6, b: 5, cost: 1.0 / 7.0, }]
  for i, cost in [q, 0.5 - q, 0.195, 0.5, 0.195] {
    links.push({ a: i, b: 6, cost: 2.0, })
    links.push({ a: i, b: 5, cost, })
  }
  let g = network(6, links).connection_cost()
  for teams in [[7, 24, 32], [24, 7, 32]] {
    let (_, h) = g.quotient(teams).conditional(4)
    assert_eq(h.values, [0.0, 0.695, 0.695, 1.39])
    assert_eq(h.settle([0.691, 0.699], 0.01).units, [69, 70])
  }
}

///|
test "a one-step change in a split fee still breaks the half-cent tie" {
  let d = 1.0 / 8192.0
  let a = 0.25 - d
  let b = next_above(0.25 + d)
  // Rounding the subtotal alone would lose the extra half ulp.
  assert_eq(a + b, 0.5)
  let g = shared_cost(3, [
    { users: 7, fee: 1.0 / 3.0, },
    { users: 1, fee: a, },
    { users: 1, fee: b, },
    { users: 2, fee: 0.5, },
    { users: 1, fee: 0.255, },
    { users: 2, fee: 0.255, },
  ])
  let (_, h) = g.conditional(4)
  assert_eq(h.amount(1), next_above(0.755))
  assert_eq(h.amount(2), 0.755)
  assert_eq(h.settle([0.751, 0.759], 0.01).units, [76, 75])
}

///|
test "a half tick hidden by scaling and a sub-ulp charge both survive" {
  // The product rounds to an integer, but its exact low part is 0.5.
  let x = 8192.0 + 1.0 / 8192.0
  let g = shared_cost(3, [
    { users: 7, fee: 1.0 / 3.0, },
    { users: 1, fee: x, },
    { users: 1, fee: 1024.005, },
    { users: 2, fee: 1.0e-22, },
  ])
  let (_, h) = g.conditional(4)
  assert_eq(h.amount(1), x + 1024.005)
  assert_eq(h.amount(2), 1.0e-22)
}

///|
test "a paid independent connection cannot change the weighted rebate bill" {
  let model = network(4, [
    { a: 4, b: 0, cost: 100000.0 / 3.0, },
    { a: 4, b: 1, cost: 10000.015, },
    { a: 4, b: 2, cost: 20000.095, },
    { a: 4, b: 3, cost: 1000.0, },
    { a: 1, b: 2, cost: 9000.0, },
  ]).connection_cost()
  let coupon = game(
    Cost,
    4,
    Array::makei(16, m => if (m & 14) == 14 { -0.625 } else { 0.0 }),
  )
  for g in [model.combine(coupon), coupon.combine(model)] {
    let direct = g.restrict([1, 2, 3]).savings()
    let (_, remaining) = g.conditional(1)
    let fixed = remaining.savings()
    let weights = [1.0, 2.0, 3.0]
    let target = direct.weighted_split(weights)
    assert_eq(target, [3666.8025, 7333.605, 0.3125])
    assert_eq(
      fixed.settle(fixed.weighted_split(weights), 0.005).units,
      direct.settle(target, 0.005).units,
    )
    assert_eq(fixed.total(), 11000.72)
    assert_eq(fixed.values, direct.values)
  }
}

///|
test "a posted credit covers all private orders even after a team is selected" {
  let x = 100000.0 / 11.0
  let fees : Array[Resource] = [
    { users: 1, fee: x, },
    { users: 2, fee: 2.0 * x, },
    { users: 4, fee: 8.0 * x, },
  ]
  let raw = shared_cost(5, fees)
  let credit = game(
    Cost,
    5,
    Array::makei(32, m => if (m & 8) != 0 { -raw.values[m & 7] } else { 0.0 }),
  )
  let order = shared_cost(
    5,
    fees + [{ users: 8, fee: 100.0, }, { users: 16, fee: 2500.0, }],
  )
  let g = order.combine(credit)
  let (_, h) = g.conditional(8)
  let a = h.restrict([0, 1, 3])
  let (_, q) = credit.conditional(8)
  let (_, b) = order.conditional(8)
  let special = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1.0e-12])
  for z in [a, b.combine(q).restrict([0, 1, 3])] {
    let u = z.combine(special)
    assert_eq(u.best_partition().groups, [7])
    assert_eq(u.savings().total(), 1.0e-12)
  }
}

///|
test "a posted joint refund covers decimal orders crossing a price grid" {
  let fees : Array[Resource] = [
    { users: 1, fee: 10000.0 / 33.0, },
    { users: 2, fee: 300000.0 / 33.0, },
  ]
  let orders = shared_cost(5, fees)
  let receipt = game(
    Cost,
    5,
    Array::makei(32, m => if (m & 4) != 0 { -orders.values[m & 3] } else { 0.0 }),
  )
  let g = shared_cost(
    5,
    fees + [{ users: 8, fee: 2500.0, }, { users: 16, fee: 2500.0, }],
  ).combine(receipt)
  let (_, u) = g.quotient([5, 10, 16]).conditional(1)
  assert_eq(u.settle([2100.0, 2900.0], 1000.0).units, [2, 3])
  assert_eq(u.values, [0.0, 2500.0, 2500.0, 5000.0])
  let (_, h) = g.conditional(4)
  assert_eq(h.best_partition().groups, [15])
}

///|
test "private refunds on joint invoices with a sponsor" {
  for (x, p) in [(80000.0, 47.0), (80000.0, 26.0)] {
    let a = x / p
    let b = 2.0 * x / p
    let c = (p - 3.0) * x / p
    let fees : Array[Resource] = [
      { users: 1, fee: a, },
      { users: 2, fee: b, },
      { users: 4, fee: c, },
    ]
    let raw = shared_cost(6, fees)
    let credit = game(
      Cost,
      6,
      Array::makei(64, m => if (m & 8) != 0 { -raw.values[m & 7] } else { 0.0 }),
    )
    let order = shared_cost(
      6,
      fees + [{ users: 16, fee: 2500.0, }, { users: 32, fee: 2500.0, }],
    )
    let g = order.combine(credit)
    let (_, h) = g.conditional(8)
    let (_, u) = g.quotient([9, 22, 32]).conditional(1)
    let t = u.settle([2100.0, 2900.0], 1000.0)
    assert_eq(t.units, [2, 3])
    assert_eq(h.savings().values, Array::make(32, 0.0))
  }
}
