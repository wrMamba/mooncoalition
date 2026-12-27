///|
test "prefer two cheaper tenders" {
  let g = game(Cost, 3, [0.0, 4.0, 5.0, 6.0, 4.0, 9.0, 9.0, 15.0])
  let p = g.best_partition()
  assert_true(p.groups == [3, 4] && p.improvement == 5.0)
}

///|
test "benefit maximization prefers fewer groups at equal value" {
  let g = game(Benefit, 2, [0.0, 4.0, 5.0, 9.0])
  assert_true(g.best_partition().groups == [3])
}

///|
test "a small net contract gain survives a large intermediate tie in any order" {
  for sign in [1.0, -1.0] {
    for tail in [0.9999999999, 1.0, 1.0000000001] {
      let values = [
        0.0, -1000000.0, 999999.0, -1000000.0, tail, -1000000.0, 1000000.0, 0.0,
      ]
      for other in [-1000000.0, -999999.0 - 1.0 / 3.0] {
        values[5] = other
        let g = game(
          if sign > 0.0 {
            Benefit
          } else {
            Cost
          },
          3,
          values.map(x => sign * x),
        )
        for
          order in [
            [0, 1, 2],
            [0, 2, 1],
            [1, 0, 2],
            [1, 2, 0],
            [2, 0, 1],
            [2, 1, 0],
          ] {
          let r = g.restrict(order).best_partition()
          if tail > 1.0 {
            assert_true(r.groups == [1, 2, 4])
            assert_true(r.improvement == 1.0e-10 && r.value == sign * 1.0e-10)
          } else {
            assert_true(
              r.groups == [7] && r.improvement == 0.0 && r.value == 0.0,
            )
          }
        }
      }
    }
  }
}

///|
test "binary net gains are not contractual ties" {
  let t = 1.0 / 2147483648.0
  let g = game(Benefit, 3, [
    0.0,
    -1000000.0,
    999999.0,
    -1000000.0,
    1.0 + t,
    -1000000.0,
    1000000.0,
    0.0,
  ])
  for
    order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
    let p = g.restrict(order).best_partition()
    assert_true(p.improvement == t && p.value == t && p.groups == [1, 2, 4])
  }
}

///|
test "fine decimal contracts use the same units for scores, ties and savings" {
  for sign in [1.0, -1.0] {
    let kind = if sign > 0.0 { Cost } else { Benefit }
    for price in [999988.0, 12.300000000006] {
      let g = game(
        kind,
        2,
        [0.0, 0.3, 12.000000000006, price].map(x => sign * x),
      )
      for order in [[0, 1], [1, 0]] {
        let p = g.restrict(order).best_partition()
        assert_true(p.value == sign * 12.300000000006)
        if price == 999988.0 {
          assert_true(p.groups == [1, 2] && p.improvement == 999975.7)
        } else {
          assert_true(p.groups == [3] && p.improvement == 0.0)
        }
      }
    }
    let g = game(
      kind,
      2,
      [0.0, -1000000.0, 999984.0, 10.000000000005].map(x => sign * x),
    )
    let p = g.best_partition()
    assert_true(p.value == -16.0 * sign && p.improvement == 26.000000000005)
  }
}

///|
test "same offset in two contracts gives no savings or epsilon" {
  for s in [1.0, -1.0] {
    let v = [0.0, 140000.0, 75004.00000003, 215004.00000003].map(x => s * x)
    let g = game(if s > 0.0 { Cost } else { Benefit }, 2, v)
    assert_true(v[3] - v[2] == v[1] && v[3] - v[1] == v[2])
    let p = g.best_partition()
    assert_true(p.groups == [3] && p.improvement == 0.0)
    assert_true(
      g.least_core().epsilon == 0.0 && g.core_vertices() == [[v[1], v[2]]],
    )
    assert_true(g.nearest([v[1], v[2]]).unwrap().squared_distance == 0.0)
  }
}

///|
test "additive prices keep zero savings across a decimal order boundary" {
  let g = game(Cost, 2, [0.0, 1.0, 99999.50000003, 100000.50000003])
  let s = g.savings()
  assert_true(s.total() == 0.0 && s.core_vertices() == [[0.0, 0.0]])
  assert_true(s.nearest([0.0, 0.0]).unwrap().squared_distance == 0.0)
  assert_true(g.best_partition().improvement == s.total())
}

///|
test "an additive pair must not gain a phantom vertex or bias the mean bill" {
  let values = [
    0.0, 100000.2, 100000.00000001, 200000.20000001, 10000.0, 110000.2, 110000.00000001,
    209700.20000001,
  ]
  let h = game(Cost, 3, values).savings()
  let r = h.region().unwrap()
  assert_true(
    h.amount(3) == 0.0 &&
    r.vertices.length() == 3 &&
    r.mean == [100.0, 100.0, 100.0],
  )
  assert_true(h.settle(r.mean, 0.01).units == [10000, 10000, 10000])
  // An unrelated non-decimal quote must not change an additive pair.
  values[5] = 1.0 / 3.0
  assert_true(game(Cost, 3, values).savings().amount(3) == 0.0)
}

///|
test "savings preserves exact standalone feasibility" {
  let b = 99999.5000000004
  let c = 99999.4999999996
  let g = game(Cost, 3, [
    0.0, 1.0, b, 100000.5000000004, c, 500000.0, 199999.0, 200000.0,
  ])
  assert_true(
    1.0 + b == g.amount(3) && b + c == 199999.0 && 1.0 + b + c == g.total(),
  )
  let s = g.savings()
  let x = [0.0, 0.0, 0.0]
  assert_true(
    s.amount(3) == 0.0 && s.core_vertices() == [x] && s.nearest(x) is Some(_),
  )
}

///|
test "real client: standalone resources and a discount only for all three" {
  let base = shared_cost(3, [
    { users: 1, fee: 200000.3, },
    { users: 2, fee: 290000.0, },
    { users: 2, fee: 10000.0000000001, },
    { users: 4, fee: 10000.0, },
  ])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  let g = base.combine(coupon)
  let a = g.amount(1)
  let b = g.amount(2)
  let c = g.amount(4)
  assert_true(
    g.amount(3) - a == b &&
    g.amount(3) - b == a &&
    g.amount(5) - a == c &&
    g.amount(6) - b == c &&
    g.total() - g.amount(3) == c - 300.0,
  )
  let orig = g.region().unwrap()
  let h = g.savings()
  let r = h.region().unwrap()
  let bill = h.settle(r.mean, 0.01)
  let p = g.restrict([0, 1]).best_partition()
  assert_true(
    orig.vertices.length() == 3 &&
    orig.mean == [a - 100.0, b - 100.0, c - 100.0],
  )
  assert_true(
    h.amount(3) == 0.0 && h.total() == 300.0 && r.vertices.length() == 3,
  )
  assert_true(
    bill.units == [10000, 10000, 10000] &&
    p.groups == [3] &&
    p.improvement == 0.0,
  )
  let pair = g.restrict([0, 1])
  assert_true(
    pair.least_core().epsilon == 0.0 && pair.core_vertices() == [[a, b]],
  )
  assert_true(pair.weighted_split([1.0, 2.0]) == [a, b])
}

///|
/// The operands have the same fractional offset in both binary64 and
/// decimal. The subtotal crosses the largest consecutive Double integer
/// after conversion to tenths of a nanounit.
test "an additive pair straddling the tick range remains a tie" {
  for b in [550000.0000000001, 550000.0000000005] {
    let a = 400000.25
    let z = a + b
    let g = game(Cost, 3, [
      0.0,
      a,
      b,
      z,
      10000.0,
      a + 10000.0,
      b + 10000.0,
      z + 9700.0,
    ])
    assert_true(z - a == b && z - b == a)
    let p = g.restrict([0, 1]).best_partition()
    assert_true(p.groups == [3] && p.improvement == 0.0)
    let h = g.savings()
    assert_true(h.amount(3) == 0.0 && h.total() == 300.0)
    let r = h.region().unwrap()
    assert_true(r.vertices.length() == 3 && r.mean == [100.0, 100.0, 100.0])
    assert_true(h.settle(r.mean, 0.01).units == [10000, 10000, 10000])
  }
}

///|
/// One input requires 17 significant digits, but the source Double
/// values cancel exactly. No discount exists until player three joins.
test "a binary subtotal is not a new contract or a clipped discount" {
  for b in [55000.000000000015, 55000.000000000146] {
    let a = 40000.25
    let z = a + b
    assert_true(z - a == b && z - b == a)
    let g = game(Cost, 3, [
      0.0,
      a,
      b,
      z,
      1000.0,
      a + 1000.0,
      b + 1000.0,
      z + 700.0,
    ])
    for order in [[0, 1, 2], [2, 1, 0], [1, 0, 2]] {
      let h = g.restrict(order).savings()
      let r = h.region().unwrap()
      assert_true(
        h.total() == 300.0 &&
        r.vertices.length() == 3 &&
        r.mean == [100.0, 100.0, 100.0],
      )
      assert_true(h.settle(r.mean, 0.01).units == [10000, 10000, 10000])
    }
    for sign in [-1.0, 1.0] {
      let p = game(if sign > 0.0 { Cost } else { Benefit }, 2, [
        0.0,
        sign * a,
        sign * b,
        sign * z,
      ]).best_partition()
      assert_true(p.groups == [3] && p.improvement == 0.0)
    }
    let c = claims(z, [a, b, 0.0])
    let guarantee = c.guarantees()
    assert_true(
      guarantee.amount(4) == 0.0 &&
      guarantee.amount(1) == a &&
      guarantee.amount(2) == b,
    )
    assert_true(
      c.equal_awards() == [a, b, 0.0] && c.equal_losses() == [a, b, 0.0],
    )
    assert_true(claims(a, [z, b]).equal_losses() == [a, 0.0])
  }
}

///|
test "strictly cheaper split is not displaced by an exact tie" {
  let a = 4999.999999999985
  let b = 50000.0
  let z = 54999.999999999985
  let c = 1023.9999999999998
  let d = 53975.999999999985
  assert_true(z - b == a && z - a == b && z - d == 1024.0 && c < 1024.0)
  let g = game(Cost, 3, [0.0, c, 70000.0, a, b, 70000.0, d, z])
  for order in [[0, 1, 2], [2, 1, 0], [1, 0, 2], [0, 2, 1]] {
    let p = g.restrict(order).best_partition()
    let single = if order[0] == 0 { 1 } else if order[1] == 0 { 2 } else { 4 }
    assert_true(
      p.groups.length() == 2 &&
      p.groups.contains(single) &&
      p.improvement == 1024.0 - c,
    )
  }
  let p = g.best_partition()
  assert_true(p.groups == [1, 6] && p.improvement > 0.0)
}

///|
test "all separate contracts cost strictly more than the grand contract" {
  let a = 4999.999999999985
  let b = 48976.0
  let c = 1024.0000000000002
  let z = 54999.999999999985
  assert_true(
    z - a == 50000.0 && z - 50000.0 == a && 50000.0 - b == 1024.0 && c > 1024.0,
  )
  let g = game(Cost, 3, [0.0, a, b, 60000.0, c, 60000.0, 60000.0, z])
  let p = g.best_partition()
  let s = g.savings()

  assert_true(
    p.groups == [7] && p.improvement == 0.0 && s.total() == c - 1024.0,
  )
}

///|
test "private fees and a group coupon; all eight prices exact, all sums reversible" {
  let mut failed = 0
  for k in [0, 1] {
    let a = 300000.0 + 3.0 / 4096.0
    let b = 300000.0 + 7.0 / 4096.0
    let c = 10000.0
    let prices = if k == 0 { [a, b, c] } else { [c, b, a] }
    let base = shared_cost(3, [
      { users: 1, fee: prices[0], },
      { users: 2, fee: prices[1], },
      { users: 4, fee: prices[2], },
    ])
    let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
    let g = base.combine(coupon)
    for mask in 0..<=7 {
      let mut ticks = 0L
      for i, fee in prices {
        if (mask & (1 << i)) != 0 {
          ticks += (fee * 4096.0).to_int64()
        }
      }
      let expected = if mask == 7 {
        610000.0 + 10.0 / 4096.0 - 300.0
      } else {
        ticks.to_double() / 4096.0
      }
      assert_true(g.amount(mask) == expected)
    }
    let h = g.savings()
    let r = h.region().unwrap()
    let bill = h.settle(r.mean, 0.01)

    if h.total() != 300.0 ||
      h.amount(3) != 0.0 ||
      h.amount(5) != 0.0 ||
      h.amount(6) != 0.0 ||
      bill.units != [10000, 10000, 10000] {
      failed += 1
    }
  }
  assert_true(failed == 0)
}

///|
test "exact private sum: cannot need two contracts or split a zero discount" {
  let mut failures = 0
  for pair in [[1, 5], [3, 7]] {
    let a = 300000.0 + pair[0].to_double() / 4096.0
    let b = 300000.0 + pair[1].to_double() / 4096.0
    let g = shared_cost(2, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
    let z = g.total()
    assert_true(z - a == b && z - b == a && z == a + b)
    let h = g.savings()
    let p = g.best_partition()
    let c = claims(z, [a, b, 0.0])
    let k = c.guarantees().amount(4)
    let r = h.region() is Some(_)

    if p.groups != [3] || !r || k != 0.0 || h.total() != 0.0 {
      failures += 1
    }
  }
  assert_true(failures == 0)
}

///|
test "exact whole sums outrank accidental short decimal roundtrips" {
  for k in [21, 24, 25, 29, 32] {
    let d = 1.0 / (1UL << k).to_double()
    for i in 1..<=18 {
      let a = 40000.0 + i.to_double() * d
      let b = 40000.0 + (i + 4).to_double() * d
      let z = a + b
      assert_true(z - a == b && z - b == a)
      let g = game(Cost, 2, [0.0, a, b, z])
      assert_true(
        g.best_partition().groups == [3] && g.savings().total() == 0.0,
      )
      assert_true(claims(z, [a, b, 0.0]).guarantees().amount(4) == 0.0)
    }
  }
}

///|
test "cost strictly increases on splitting in decimal and binary" {
  let a = 1000.1
  let b = 1.00000000000012
  let z = 1001.1000000000001
  // Decimal: b - (z-a) = 0.00000000000002. Binary: z-a is exact by Sterbenz.
  assert_true(z - a < b && z - (z - a) == a)
  let g = game(Cost, 2, [0.0, a, b, z])
  let p = g.best_partition()
  let s = g.savings().total()
  let k = claims(z, [a, b]).guarantees().amount(2)
  assert_true(p.groups == [3] && p.improvement == 0.0 && s > 0.0 && k <= b)
}

///|
test "disjoint shared invoices cannot offer a gain from separate contracts" {
  for a in [1000.0 / 3.0, 2000.0 / 3.0, 1.0 / 7.0] {
    let g = shared_cost(4, [{ users: 3, fee: a, }, { users: 12, fee: 1000.0, }])
    let p = g.best_partition()
    assert_true(p.groups == [15] && p.improvement == 0.0)
    let surcharge = Array::make(16, 0.0)
    surcharge[15] = 0.01
    let q = g.combine(game(Cost, 4, surcharge)).best_partition()
    assert_true(q.groups == [3, 12] && q.improvement == 0.01)
  }
}

///|
test "disjoint resources stay tied after expressing prices as savings" {
  let g = shared_cost(4, [
    { users: 3, fee: 1000.0 / 3.0, },
    { users: 12, fee: 1000.0, },
  ])
  let p = g.savings().best_partition()
  assert_true(p.groups == [15] && p.improvement == 0.0)
}

///|
test "an independent fourth buyer cannot cancel an AB saving" {
  let p = 0.5 - 1.0 / 274877906944.0
  let g = shared_cost(4, [{ users: 3, fee: 0.5, }, { users: 8, fee: 65536.0, }])
  let q = game(Cost, 4, [
    0.0, 0.0, 0.0, p, 0.0, 0.0, 0.0, -0.5, 0.0, 0.0, 0.0, p, 0.0, 0.0, 0.0, -0.5,
  ])
  let r = g.combine(q)
  let (_, h) = r.conditional(8)
  let t = r.restrict([0, 1, 2])
  for m in 0..<=7 {
    assert_eq(h.amount(m), t.amount(m))
  }
  let x = [0.25, 0.125, 0.625]
  assert_eq(h.savings().amount(3), 0.5 - p)
  assert_eq(t.savings().settle(x, 1.0).units, [1, 0, 0])
  assert_eq(h.savings().settle(x, 1.0).units, [1, 0, 0])
}

///|
test "the same cancellation with the opposite sign changes grouping" {
  let p = 0.5 + 1.0 / 274877906944.0
  let g = shared_cost(3, [{ users: 3, fee: 0.5, }, { users: 4, fee: 65536.0, }])
  let q = game(Cost, 3, [0.0, 0.0, 0.0, p, 0.0, 0.0, 0.0, p])
  let (_, h) = g.combine(q).conditional(4)
  assert_true(h.amount(1) + h.amount(2) < h.total())
  assert_eq(h.total(), 0.5 + p)
  assert_eq(h.best_partition().groups, [1, 2])
}

///|
test "a balanced pair keeps the exact change in its shared or relay price" {
  let fee = 0.25 + 1.0 / 8192.0
  let a = 0.5 - fee
  let shared = shared_cost(3, [{ users: 3, fee, }, { users: 4, fee: 131072.0, }])
  let tree = network(3, [
    { a: 3, b: 0, cost: fee, },
    { a: 3, b: 1, cost: fee, },
    { a: 3, b: 2, cost: 131072.0, },
    { a: 0, b: 1, cost: 0.0, },
  ]).connection_cost()
  for k in [39, 46, 53] {
    let step = 1.0 / (1UL << k).to_double()
    for change in [-step, 0.0, step] {
      let p = 1.0 - fee + change
      let q = game(Cost, 3, [0.0, a, a, p, 0.0, a, a, p])
      for model in [shared, tree] {
        for g in [model.combine(q), q.combine(model)] {
          let (_, pair) = g.conditional(4)
          assert_eq(g.savings().total(), -change)
          assert_eq(pair.savings().total(), -change)
          let best = pair.best_partition()
          assert_eq(best.groups, if change > 0.0 { [1, 2] } else { [3] })
          assert_eq(best.improvement, change.max(0.0))
        }
      }
    }
  }
}

///|
test "an exact posted refund of a tree remains complete beside a private bill" {
  let u = 4.0 / 3.0
  let tree = network(3, [
    { a: 3, b: 0, cost: u, },
    { a: 3, b: 1, cost: 1.0, },
    { a: 3, b: 2, cost: 65536.0, },
    { a: 0, b: 1, cost: 1.0 / 3.0, },
  ]).connection_cost()
  let refund = game(Cost, 3, [0.0, -u, -1.0, -u, 0.0, -u, -1.0, -u])
  for g in [tree.combine(refund), refund.combine(tree)] {
    assert_eq(g.savings().values, Array::make(8, 0.0))
    assert_eq(g.best_partition().groups, [7])
  }
}

///|
test "exact decimal surcharges offset the recurring discount beside a large order" {
  let x = 1.0 / 3.0
  let a = 0.5 - x
  let model = shared_cost(3, [
    { users: 3, fee: x, },
    { users: 4, fee: 65536.0, },
  ])
  for b in [0.1, 0.3] {
    let q = game(Cost, 3, [0.0, a, b, 0.5 + b, 0.0, a, b, 0.5 + b])
    for g in [model.combine(q), q.combine(model)] {
      let (_, h) = g.conditional(4)
      assert_eq(h.savings().total(), 0.0)
      assert_eq(h.best_partition().groups, [3])
    }
  }
}

///|
test "independent refunds are indifferent to splitting the contract" {
  let x = -1.0 / 3.0
  let a = game(Cost, 2, [0.0, x, 0.0, x])
  let b = game(Cost, 2, [0.0, 0.0, -1.0, -1.0])
  let g = a.combine(b)
  let p = g.best_partition()
  assert_eq(p.groups, [3])
  assert_eq(p.value, g.total())
  assert_eq(p.improvement, 0.0)
}
