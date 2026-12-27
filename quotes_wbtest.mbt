///|
test "unordered quotes and standalone savings" {
  let g = from_quotes(Cost, 2, [
    { group: [1, 0], value: 8.0, },
    { group: [1], value: 6.0, },
    { group: [0], value: 5.0, },
  ])
  assert_true(g.savings().total() == 3.0 && g.combine(g).amount(2) == 12.0)
}

///|
test "missing is distinct from zero" {
  let r = Ok(from_quotes(Benefit, 2, [{ group: [1], value: 0.0, }])) catch {
    e => Err(e)
  }
  guard r is Err(MissingQuote(1)) else { fail("missing") }
}

///|
test "dyadic private costs with an exact grand-only coupon" {
  let d = 1048576.0
  let a = 300000.0 + 3.0 / d
  let b = 100000.0 + 27.0 / d
  let c = 10000.0
  let z = 400000.0 + 30.0 / d
  assert_true(a + b == z && z - a == b && z - b == a)
  let fees = shared_cost(3, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: c, },
  ])
  let exact = game(Cost, 3, [0.0, a, b, z, c, a + c, b + c, z + c])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for model in [exact, fees] {
    assert_true(model.amount(3) == z)
    let g = model.combine(coupon)
    let h = g.savings()
    let r = h.region().unwrap()
    let bill = h.settle(r.mean, 0.01)

    assert_true(r.vertices.length() == 3 && bill.units == [10000, 10000, 10000])
  }
}

///|
test "a private third-party fee cannot change the split of a decimal rebate" {
  let a = 60000.00000003
  let b = 60000.00000004
  let g = game(Cost, 3, [0.0, a, b, 120000.00000007, 0.0, a, b, 90000.00000007])
  let extra = shared_cost(3, [{ users: 4, fee: 10000.0, }])
  let direct = network(3, [
    { a: 0, b: 3, cost: 0.0, },
    { a: 1, b: 3, cost: 0.0, },
    { a: 2, b: 3, cost: 10000.0, },
  ]).connection_cost()
  for fee in [extra, direct] {
    for h in [fee.combine(g), g.combine(fee)] {
      let s = h.savings()
      assert_true(s.values == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 30000.0])
      let r = s.region().unwrap()
      assert_eq(r.vertices.length(), 3)
      assert_true(s.settle(r.mean, 0.01).paid == [10000.0, 10000.0, 10000.0])
    }
  }
}

///|
test "decimal credits agree before and after fixing the refund sponsor" {
  let x = 100000.00000001
  let y = 100000.00000002
  let direct = shared_cost(4, [{ users: 1, fee: x, }, { users: 2, fee: y, }])
  let q = game(Cost, 4, [
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    -x,
    -y,
    -200000.00000003,
    0.0,
    -x,
    -y,
    -230000.00000003,
  ])
  let (_, applied) = direct.combine(q).conditional(8)
  let (_, prices) = direct.conditional(8)
  let (_, refund) = q.conditional(8)
  for g in [applied, prices.combine(refund)] {
    let s = g.savings()
    assert_eq(s.amount(3), 0.0)
    assert_eq(s.total(), 30000.0)
    assert_true(s.region().unwrap().mean == [10000.0, 10000.0, 10000.0])
  }
}

///|
test "recoverable prices stay decimal near the last distinguishable tick" {
  let a = 2250.000000000001
  let b = 2250.000000000003
  let c = 4500.000000000004
  let g = game(Cost, 3, [0.0, a, b, c, 0.0, a, b, 4200.000000000004])
  let fee = shared_cost(3, [{ users: 4, fee: 100.0, }])
  let s = g.combine(fee).savings()
  assert_true(s.values == g.savings().values)
  assert_true(s.region().unwrap().mean == [100.0, 100.0, 100.0])
}

///|
test "a net price on two grids cannot move an inclusive audit boundary" {
  let x = game(Cost, 2, [
    0.0, 5001.001200675965, 5020.001147270203, 5118.001371383667,
  ])
  let credit = game(Cost, 2, [
    0.0, -4900.000976562501, -4900.0009765625, -4900.0009765625,
  ])
  for g in [x.combine(credit), credit.combine(x)] {
    let s = g.savings()
    let target = [0.0, 2.9999999]
    assert_eq(s.total(), 3.0)
    assert_true(s.audit(target).stable)
    assert_true(s.settle(target, 0.01).paid == [0.0, 3.0])
  }
}

///|
test "a rounded additive total does not erase the quoted surcharge" {
  let a = 4599.000000000006
  let b = 2498.000000000008
  let quote = game(Cost, 2, [0.0, 1.0, 2.0, 3.000000000001])
  let fees = shared_cost(2, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let wire = network(2, [{ a: 2, b: 0, cost: a, }, { a: 2, b: 1, cost: b, }]).connection_cost()
  for g in [fees, wire] {
    for sum in [g.combine(quote), quote.combine(g)] {
      assert_eq(sum.best_partition().groups, [1, 2])
      assert_eq(sum.savings().total(), -1.0e-12)
    }
  }
}

///|
test "keeping a sub-ulp pair surcharge preserves the cent allocation" {
  let a = 4599.005000000007
  let b = 2498.01
  let quote = game(Cost, 3, [
    0.0, 1.0, 2.0, 3.000000000001, 100.0, 100.954999999993, 102.0, 102.984999999993,
  ])
  let fees = shared_cost(3, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let wire = network(3, [
    { a: 3, b: 0, cost: a, },
    { a: 3, b: 1, cost: b, },
    { a: 3, b: 2, cost: 0.0, },
  ]).connection_cost()
  for g in [fees, wire] {
    for sum in [g.combine(quote), quote.combine(g)] {
      let (_, prices) = sum.conditional(1)
      assert_eq(prices.amount(1), 2500.010000000001)
      assert_eq(sum.settle(sum.serial([0, 1, 2]), 0.01).units, [
        460000, 250002, 9998,
      ])
    }
  }
}

///|
test "a fixed credit must cancel between invoices, including its rounding remainder" {
  let a = 1.0 / 3.0
  let b = 20000.0 / 3.0
  let t = 2000.005
  let charges : Array[Resource] = [{ users: 3, fee: a, }, { users: 1, fee: b, }]
  let extra : Array[Resource] = [{ users: 2, fee: t, }, { users: 4, fee: t, }]
  let original = shared_cost(3, charges)
  let credit = game(Cost, 3, original.values.map(x => -x))
  let invoice = shared_cost(3, charges + extra)
  for
    g in [
      invoice.combine(credit),
      credit.combine(invoice),
      original.combine(shared_cost(3, extra)).combine(credit),
    ] {
    let (_, h) = g.conditional(1)
    assert_eq(h.settle([2000.001, 2000.009], 0.01).units, [200000, 200001])
    assert_eq(h.values, [0.0, t, t, 4000.01])
    assert_eq(h.savings().total(), 0.0)
    assert_eq(h.best_partition().groups, [3])
    assert_eq(g.serial([0, 1, 2]), [0.0, t, t])
  }
}

///|
test "a partial credit survives fixing an unrelated large account" {
  let q = game(
    Cost,
    4,
    Array::makei(16, m => {
      if (m & 1) == 0 {
        0.0
      } else if (m & 12) == 4 {
        -1023.999999999999
      } else {
        -1024.0
      }
    }),
  )
  for
    (b, target, unit, expected) in [
      (2050.035, [2050.031, 2050.039], 0.01, [205004, 205003]),
      (2500.0, [2100.0, 2900.0], 1000.0, [3, 2]),
    ] {
    let fee = shared_cost(4, [
      { users: 1, fee: 1024.0, },
      { users: 2, fee: 15000.0, },
      { users: 4, fee: b, },
      { users: 8, fee: b, },
    ])
    let wire = network(4, [
      { a: 4, b: 0, cost: 1024.0, },
      { a: 4, b: 1, cost: 15000.0, },
      { a: 4, b: 2, cost: b, },
      { a: 4, b: 3, cost: b, },
    ]).connection_cost()
    for source in [fee, wire] {
      let (_, prices) = source.conditional(3)
      let (_, credit) = q.conditional(3)
      let reference = prices.combine(credit)
      for g in [source.combine(q), q.combine(source)] {
        let (_, direct) = g.conditional(3)
        let (_, left) = g.conditional(1)
        let (_, twice) = left.conditional(1)
        let (_, teams) = g.quotient([3, 4, 8]).conditional(1)
        for h in [reference, direct, twice, teams] {
          assert_eq(h.settle(target, unit).units, expected)
          assert_eq(h.values, reference.values)
          assert_eq(h.savings().total(), 1.0e-12)
        }
      }
    }
  }
}

///|
test "a sponsor refund leaves just the three-way coupon after conditioning" {
  let a = 1.0 / 3.0
  let b = 2.0 / 3.0
  let fees = shared_cost(4, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let wire = network(4, [
    { a: 4, b: 0, cost: a, },
    { a: 4, b: 1, cost: b, },
    { a: 4, b: 2, cost: 0.0, },
    { a: 4, b: 3, cost: 0.0, },
  ]).connection_cost()
  let credit = game(Cost, 4, [
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    -a,
    -b,
    -1.0,
    0.0,
    -a,
    -b,
    -301.0,
  ])
  for g in [fees, wire] {
    let (_, before) = g.conditional(8)
    let (_, coupon) = credit.conditional(8)
    let (_, left) = g.combine(credit).conditional(8)
    let (_, right) = credit.combine(g).conditional(8)
    for h in [left, right, before.combine(coupon)] {
      let s = h.savings()
      let r = s.region().unwrap()
      assert_eq(s.settle(r.mean, 0.01).units, [10000, 10000, 10000])
      assert_eq(r.vertices.length(), 3)
      assert_eq(s.amount(3), 0.0)
      assert_eq(h.values, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
    }
  }
}

///|
test "fixing a paying sponsor reverses only the charges on its credit" {
  for n in [1.0, 1000.0, 100000.0] {
    let a = n / 3.0
    let b = 2.0 * n / 3.0
    let credit = game(Cost, 4, [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      -a,
      -b,
      -(a + b),
      0.0,
      -a,
      -b,
      -(a + b) - 300.0,
    ])
    for c in [0.0, 1.0, 5000.123] {
      for sponsor in [0.2, 100.0, 25000.0 / 3.0] {
        let fees = shared_cost(4, [
          { users: 1, fee: a, },
          { users: 2, fee: b, },
          { users: 4, fee: c, },
          { users: 8, fee: sponsor, },
        ])
        let g = fees.combine(credit)
        let (_, h) = g.conditional(8)
        let s = h.savings()
        let r = s.region().unwrap()
        assert_eq(s.settle(r.mean, 0.01).units, [10000, 10000, 10000])
        assert_eq(h.amount(3), 0.0)
        assert_true(s.audit([100.0, 100.0, 99.9999999]).stable)
        assert_eq(s.total(), 300.0)
        assert_eq(h.total(), amount_add(c, -300.0))
        assert_eq(g.quotient([8, 3, 4]).serial([0, 1, 2])[1], 0.0)
      }
    }
  }
}

///|
test "combining an independent large charge preserves the surcharge after refund" {
  let e = game(Cost, 3, [
    0.0, -100.0, 0.0, -99.999999999999, 0.0, -99.98, 0.0, -99.98,
  ])
  let small = [{ users: 1, fee: 100.0, }, { users: 4, fee: 100.0, }]
  let large = [{ users: 2, fee: 8500.02, }]
  let full = shared_cost(3, small + large).combine(e)
  let split = shared_cost(3, small).combine(e).combine(shared_cost(3, large))
  assert_eq(full.values, split.values)
  for g in [full, split] {
    let pair = g.restrict([0, 1])
    assert_eq(pair.best_partition().groups, [1, 2])
    assert_eq(pair.savings().total(), -1.0e-12)
    assert_eq(g.settle(g.serial([1, 0, 2]), 0.01).units, [1, 850002, 10001])
  }
}

///|
test "a posted joint refund removes the same invoice before or after fixing its sponsor" {
  for n in [1.0, 1000.0, 100000.0] {
    let a = n / 3.0
    let b = 2.0 * n / 3.0
    let c = 0.01
    let r = shared_cost(4, [
      { users: 1, fee: a, },
      { users: 2, fee: b, },
      { users: 4, fee: c, },
      { users: 8, fee: 100.0, },
    ])
    let q = game(Cost, 4, [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      -a,
      -b,
      -n,
      0.0,
      -a,
      -b,
      -n,
    ])
    let (_, fees) = r.conditional(8)
    let (_, rebate) = q.conditional(8)
    let g = r.combine(q)
    let (_, direct) = g.conditional(8)
    for h in [direct, fees.combine(rebate), rebate.combine(fees)] {
      assert_eq(h.best_partition().groups, [7])
      assert_eq(h.values, [0.0, 0.0, 0.0, 0.0, c, c, c, c])
      assert_eq(h.savings().values, Array::make(8, 0.0))
    }
    assert_eq(g.quotient([8, 3, 4]).serial([0, 1, 2]), [100.0, 0.0, c])
  }
}

///|
test "grouping a sponsor with one refunded customer preserves the other team's bill" {
  let a = 100000.0 / 3.0
  let b = 200000.0 / 3.0
  let credit = game(
    Cost,
    5,
    Array::makei(32, m => {
      if (m & 8) != 0 {
        [0.0, -a, -b, -100000.0][m & 3]
      } else {
        0.0
      }
    }),
  )
  for
    (c, t, q, expected) in [
      (2500.0, [2100.0, 2900.0], 1000.0, [2, 3]),
      (2050.035, [2050.031, 2050.039], 0.01, [205003, 205004]),
    ] {
    for sponsor in [100.0, a, b] {
      let r = shared_cost(5, [
        { users: 1, fee: a, },
        { users: 2, fee: b, },
        { users: 4, fee: c, },
        { users: 8, fee: sponsor, },
        { users: 16, fee: c, },
      ])
      let g = r.combine(credit)
      let (_, h) = g.conditional(8)
      let (_, k) = g.quotient([9, 6, 16]).conditional(1)
      let (_, j) = h.quotient([1, 6, 8]).conditional(1)
      let (_, l) = g.quotient([8, 7, 16]).conditional(1)
      for bill in [j, k, l] {
        assert_eq(bill.settle(t, q).units, expected)
        assert_eq(bill.values, [0.0, c, c, 2.0 * c])
      }
    }
  }
}

///|
test "two equal-price pairs each activate just one reimbursement" {
  let a = 1.0 / 11.0
  let b = 2.0 / 11.0
  let r = shared_cost(6, [
    { users: 1, fee: a, },
    { users: 2, fee: b, },
    { users: 4, fee: a, },
    { users: 8, fee: b, },
    { users: 16, fee: 0.005, },
    { users: 32, fee: 0.005, },
  ])
  for mode in 0..<3 {
    let credit = game(
      Cost,
      6,
      Array::makei(64, m => {
        let orders = match mode {
          0 => m & 3 & (m >> 2)
          1 => if (m & 12) == 12 { m & 3 } else { 0 }
          _ => if (m & 12) != 0 { m & 3 } else { 0 }
        }
        -r.values[orders]
      }),
    )
    let g = r.combine(credit)
    let (_, h) = g.conditional(12)
    let (_, other) = g.quotient([13, 18, 32]).conditional(1)
    for bill in [h.quotient([7, 8]), other] {
      assert_eq(bill.settle([0.001, 0.009], 0.01).units, [0, 1])
      assert_eq(bill.values, [0.0, 0.005, 0.005, 0.01])
    }
    assert_eq(h.savings().values, Array::make(16, 0.0))
    assert_eq(h.best_partition().groups, [15])
  }
}

///|
test "savings fixed together must agree with successive fixing" {
  let s = shared_cost(4, [
    { users: 3, fee: 100000.0 / 3.0, },
    { users: 5, fee: 10000.035, },
    { users: 9, fee: 20000.045, },
  ]).savings()
  let (_, direct) = s.conditional(3)
  let (_, one) = s.conditional(1)
  let (_, twice) = one.conditional(1)
  let x = [10000.031, 20000.049]
  assert_eq(twice.settle(x, 0.01).units, [1000003, 2000005])
  assert_eq(direct.settle(x, 0.01).units, [1000003, 2000005])
}

///|
test "exact dyadic partial credit must survive a private customer" {
  let r = shared_cost(4, [
    { users: 1, fee: 128.0, },
    { users: 2, fee: 15000.0, },
    { users: 4, fee: 2500.0, },
    { users: 8, fee: 2500.0, },
  ])
  let partial = -128.0 + 1.0 / 1099511627776.0
  let q = game(Cost, 4, [
    0.0, -128.0, 0.0, -128.0, 0.0, partial, 0.0, partial, 0.0, -128.0, 0.0, -128.0,
    0.0, -128.0, 0.0, -128.0,
  ])
  let g = r.combine(q)
  let (_, direct) = g.conditional(3)
  let (_, one) = g.conditional(1)
  let (_, twice) = one.conditional(1)
  let x = [2100.0, 2900.0]
  assert_eq(twice.settle(x, 1000.0).units, [3, 2])
  assert_eq(direct.settle(x, 1000.0).units, [3, 2])
}

///|
test "an exactly split shared fee must not erase a surcharge" {
  let d = 1.0 / 1048576.0
  let r = shared_cost(3, [
    { users: 3, fee: 0.25 - d, },
    { users: 3, fee: 0.25 + d, },
    { users: 4, fee: 40000.0, },
  ])
  let q = game(Cost, 3, [
    0.0, 0.0, 0.0, 0.500000000001, 0.0, 0.0, 0.0, 0.500000000001,
  ])
  let (_, h) = r.combine(q).conditional(4)
  assert_eq([h.amount(1), h.amount(2), h.total()], [0.5, 0.5, 1.000000000001])
  assert_eq(h.best_partition().groups, [1, 2])
  assert_eq(h.savings().total(), -1.0e-12)
}

///|
test "a refunded customer can also have an unrelated private charge" {
  let a = 1.0 / 3.0
  let b = 2.0 / 3.0
  let fees = shared_cost(4, [{ users: 1, fee: a, }, { users: 2, fee: b, }])
  let credit = game(Cost, 4, [
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    -a,
    -b,
    -1.0,
    0.0,
    -a,
    -b,
    -301.0,
  ])
  let base = fees.combine(credit)
  let extra = shared_cost(4, [{ users: 1, fee: 1.0, }])
  let (_, early) = base.combine(extra).conditional(8)
  let (_, x) = base.conditional(8)
  let (_, y) = extra.conditional(8)
  let (_, middle) = fees.combine(extra).combine(credit).conditional(8)
  let (_, late) = credit.combine(extra).combine(fees).conditional(8)
  let (_, joined) = shared_cost(4, [
      { users: 1, fee: a, },
      { users: 2, fee: b, },
      { users: 1, fee: 1.0, },
    ])
    .combine(credit)
    .conditional(8)
  let charge = game(Cost, 4, extra.values)
  let prepaid = shared_cost(4, [{ users: 9, fee: 2.0, }])
  let (_, literal) = fees.combine(charge).combine(credit).conditional(8)
  let (_, last) = credit.combine(charge).combine(fees).conditional(8)
  let (_, paid) = fees
    .combine(extra)
    .combine(prepaid)
    .combine(credit)
    .conditional(8)
  let shared = shared_cost(4, [
    { users: 9, fee: 2.0 / 7.0, },
    { users: 10, fee: 1000.0 / 3.0, },
  ])
  let (_, both) = fees
    .combine(extra)
    .combine(shared)
    .combine(credit)
    .conditional(8)
  for
    g in [early, x.combine(y), middle, late, joined, literal, last, paid, both] {
    assert_eq(g.values, [0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, -299.0])
    let s = g.savings()
    let r = s.region().unwrap()
    assert_eq(s.settle(r.mean, 0.01).units, [10000, 10000, 10000])
    assert_eq(s.amount(3), 0.0)
    assert_eq(r.vertices.length(), 3)
  }
}

///|
test "reversing a shared line keeps its exact last bit beside a private purchase" {
  let x = 0.1 + 0.2
  for users in [6, 7] {
    let r = shared_cost(3, [{ users, fee: x, }, { users: 2, fee: 5.21, }])
    let extra = shared_cost(3, [{ users: 4, fee: 100.0, }])
    let v = r.values.map(t => -t)
    v[7] -= 300.0
    let credit = game(Cost, 3, v)
    for
      g in [
        r.combine(extra).combine(credit),
        extra.combine(credit).combine(r),
        r.combine(credit).combine(extra),
      ] {
      assert_eq(g.values, [0.0, 0.0, 0.0, 0.0, 100.0, 100.0, 100.0, -200.0])
      let s = g.savings()
      let region = s.region().unwrap()
      assert_eq(region.mean, [100.0, 100.0, 100.0])
      assert_eq(region.vertices.length(), 3)
      assert_eq(s.amount(6), 0.0)
    }
  }
}

///|
test "an adjacent shared price is not a complete credit" {
  let x = next_above(0.3)
  let r = shared_cost(3, [{ users: 6, fee: x, }, { users: 2, fee: 5.21, }])
  let extra = shared_cost(3, [{ users: 4, fee: 100.0, }])
  let v = shared_cost(3, [{ users: 6, fee: 0.3, }, { users: 2, fee: 5.21, }]).values.map(t => {
      -t
    },
  )
  let credit = game(Cost, 3, v)
  for
    g in [
      r.combine(extra).combine(credit),
      extra.combine(credit).combine(r),
      r.combine(credit).combine(extra),
    ] {
    assert_eq(g.savings().amount(6), x - 0.3)
  }
}

///|
test "a posted refund covers the whole shared invoice before or after private orders" {
  let a = 1.0 / 3.0
  let b = 5.0 / 3.0
  let base = shared_cost(3, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 200.0, },
    { users: 4, fee: 200.0, },
  ])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
  for (first, second) in [(3, 3), (3, 7), (7, 5), (7, 7)] {
    let fees = shared_cost(3, [
      { users: first, fee: a, },
      { users: second, fee: b, },
    ])
    let reverse = game(Cost, 3, fees.values.map(t => -t))
    let credit = reverse.combine(coupon)
    for
      g in [
        fees.combine(credit).combine(base),
        base.combine(fees).combine(credit),
        base.combine(credit).combine(fees),
        base.combine(fees).combine(reverse).combine(coupon),
        fees.combine(base.combine(reverse)).combine(coupon),
      ] {
      assert_eq(g.values, [0.0, 200.0, 200.0, 400.0, 200.0, 400.0, 400.0, 300.0])
      let s = g.savings()
      let r = s.region().unwrap()
      assert_eq(s.settle(r.mean, 0.01).units, [10000, 10000, 10000])
      assert_eq(r.vertices.length(), 3)
      assert_eq(s.values, coupon.savings().values)
    }
  }
}

///|
test "a charge without standalone credits is not a posted reimbursement" {
  let tiny = 1.0 / 1152921504606846976.0
  let fees = shared_cost(3, [
    { users: 3, fee: 0.5, },
    { users: 3, fee: tiny, },
    { users: 4, fee: 200.0, },
  ])
  let charge = game(Cost, 3, [0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.5])
  let g = fees.combine(charge)
  assert_eq(g.savings().total(), tiny)
  let (_, pair) = g.conditional(4)
  assert_eq(pair.savings().total(), tiny)
}

///|
test "a private refund equal to a posted shared fee is not a shared refund" {
  let x = 1.0 / 3.0
  let y = 2.0 / 3.0
  let items = shared_cost(3, [
    { users: 3, fee: x, },
    { users: 3, fee: y, },
    { users: 1, fee: 1.0, },
  ])
  fn credit(mask : Int32, fee : Double) -> Game raise Problem {
    game(
      Cost,
      3,
      Array::makei(8, m => if (m & mask) != 0 { -fee } else { 0.0 }),
    )
  }
  let a = credit(1, 1.0)
  let b = credit(3, y)
  let c = credit(3, x)
  let base = game(Cost, 3, [
    0.0, 180.0, 210.0, 390.0, 240.0, 420.0, 450.0, 360.0,
  ])
  for
    (p, q, r) in [
      (a, b, c),
      (a, c, b),
      (b, a, c),
      (b, c, a),
      (c, a, b),
      (c, b, a),
    ] {
    let g = items.combine(p).combine(q).combine(r).combine(base)
    assert_eq(g.values, base.values)
    let s = g.savings()
    let region = s.region().unwrap()
    let bill = g.settle(
      Array::makei(3, i => base.values[1 << i] - region.mean[i]),
      0.01,
    )
    assert_eq(bill.units, [9000, 12000, 15000])
    assert_eq(s.values, base.savings().values)
    assert_eq(region.vertices.length(), 3)
  }
}

///|
test "shared and private items on the same credit leave unrelated orders intact" {
  let items = shared_cost(3, [
    { users: 3, fee: 1.0 / 3.0, },
    { users: 3, fee: 5.0 / 3.0, },
    { users: 1, fee: 2.0, },
  ])
  let refund = game(Cost, 3, items.values.map(x => -x))
  let base = shared_cost(3, [
    { users: 1, fee: 180.0, },
    { users: 2, fee: 210.0, },
    { users: 4, fee: 240.0, },
  ])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -270.0])
  for
    r in [
      items.combine(refund).combine(base),
      base.combine(items).combine(refund),
      base.combine(refund).combine(items),
    ] {
    let g = r.combine(coupon)
    let s = g.savings()
    assert_eq(s.region().unwrap().mean, [90.0, 90.0, 90.0])
    assert_eq(s.values, coupon.savings().values)
    assert_eq(g.values, base.combine(coupon).values)
  }
}

///|
test "licence equal to activation charge cancels from relay savings" {
  let x = 1000.0 / 3.0
  let r = shared_cost(3, [
    { users: 5, fee: x, },
    { users: 5, fee: 500.0, },
    { users: 6, fee: 500.0, },
  ])
  let t = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, x, 0.0, x])
  for
    g in [
      r.combine(t).savings(),
      r.savings().combine(t.savings()),
      t.savings().combine(r.savings()),
    ] {
    let u = g.settle([900.0, 100.0, 0.0], 1000.0).units
    assert_eq(g.amount(5), g.amount(6))
    assert_eq(u, [1, 0, 0])
  }
}

///|
test "compute the same relay and subscription discounts together or separately" {
  let a = 513.0 / 8192.0
  let b = 511.0 / 8192.0
  let r = shared_cost(3, [
    { users: 5, fee: a, },
    { users: 5, fee: 0.02, },
    { users: 6, fee: 0.125, },
  ])
  let n = network(3, [
    { a: 3, b: 0, cost: b, },
    { a: 3, b: 1, cost: 0.02, },
    { a: 3, b: 2, cost: 0.0, },
    { a: 0, b: 2, cost: 0.0, },
    { a: 1, b: 2, cost: 0.0, },
  ]).connection_cost()
  for
    g in [
      r.combine(n).savings(),
      r.savings().combine(n.savings()),
      n.savings().combine(r.savings()),
    ] {
    let u = g.settle([0.141, 0.149, 0.0], 0.01).units
    assert_eq(g.amount(5), g.amount(6))
    assert_eq(u, [14, 15, 0])
  }
}

///|
test "when access and peak charges add to equal caps, give B the fifth unit" {
  let a = shared_cost(2, [{ users: 1, fee: 513.0 / 8192.0, }])
  let b = shared_cost(2, [{ users: 1, fee: 0.02, }, { users: 2, fee: 0.125, }])
  let p = peak_cost([511.0 / 8192.0, 0.02])
  for
    g in [
      b.combine(a.combine(p)),
      b.combine(a).combine(p),
      p.combine(b.combine(a)),
      a.combine(b.combine(p)),
    ] {
    let u = g.settle([0.123, 0.147], 0.03).units
    assert_eq(g.amount(1), g.amount(2))
    assert_eq(u, [4, 5])
  }
}

///|
test "an unrelated shared order cannot prevent another group's refund" {
  let items = shared_cost(5, [
    { users: 3, fee: 1.0 / 3.0, },
    { users: 3, fee: 5.0 / 3.0, },
    { users: 1, fee: 2.0, },
  ])
  let refund = game(Cost, 5, items.values.map(x => -x))
  let purchases = shared_cost(5, [
    { users: 24, fee: 11.0, },
    { users: 1, fee: 180.0, },
    { users: 2, fee: 210.0, },
    { users: 4, fee: 240.0, },
  ])
  let coupon = game(
    Cost,
    5,
    Array::makei(32, m => if (m & 7) == 7 { -270.0 } else { 0.0 }),
  )
  let expected = purchases.combine(coupon)
  for
    p in [
      items.combine(refund).combine(purchases),
      items.combine(purchases).combine(refund),
      purchases.combine(refund).combine(items),
    ] {
    let g = p.combine(coupon)
    let (_, h) = g.conditional(24)
    for q in [g.restrict([0, 1, 2]), h] {
      let s = q.savings()
      let mean = s.region().unwrap().mean
      assert_eq(s.settle(mean, 0.01).units, [9000, 9000, 9000])
      assert_eq(mean, [90.0, 90.0, 90.0])
      assert_eq(s.amount(3), 0.0)
    }
    assert_eq(g.values, expected.values)
    assert_eq(g.savings().values, expected.savings().values)
  }
}

///|
test "fixing an independent order cannot expose a decimal refund as a discount" {
  for (a, b) in [(0.1, 0.2), (1.0 / 3.0, 5.0 / 3.0)] {
    let items = shared_cost(5, [
      { users: 3, fee: a, },
      { users: 3, fee: b, },
      { users: 4, fee: 1.0, },
    ])
    let refund = game(Cost, 5, items.values.map(x => -x))
    let coupon = game(
      Cost,
      5,
      Array::makei(32, m => if (m & 7) == 7 { -270.0 } else { 0.0 }),
    )
    for fee in [1.0e-18, 1.0 / 3.0] {
      let purchases = shared_cost(5, [
        { users: 24, fee, },
        { users: 1, fee: 180.0, },
        { users: 2, fee: 210.0, },
        { users: 4, fee: 240.0, },
      ])
      let expected = purchases.combine(coupon)
      for
        p in [
          items.combine(purchases).combine(refund),
          purchases.combine(refund).combine(items),
        ] {
        let g = p.combine(coupon)
        let (_, h) = g.conditional(24)
        let s = h.savings()
        assert_eq(s.settle(s.region().unwrap().mean, 0.01).units, [
          9000, 9000, 9000,
        ])
        assert_eq(s.values, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 270.0])
        assert_eq(g.values, expected.values)
        assert_eq(g.savings().values, expected.savings().values)
      }
    }
  }
}

///|
test "separately billed surcharge survives a posted reversal in either order" {
  let r = shared_cost(3, [
    { users: 3, fee: 1.0 / 3.0, },
    { users: 3, fee: 5.0 / 3.0, },
  ])
  let reverse = game(Cost, 3, r.values.map(x => -x))
  let x = shared_cost(3, [
    { users: 1, fee: 180.0, },
    { users: 2, fee: 210.0, },
    { users: 4, fee: 240.0, },
  ])
  let rx = r.combine(x)
  for amount in [1.0e-18, 1.0e-12, 0.005] {
    let charge = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, amount])
    for
      g in [
        rx.combine(charge).combine(reverse),
        reverse.combine(rx.combine(charge)),
        rx.combine(reverse).combine(charge),
      ] {
      let plan = g.best_partition()
      assert_true(plan.groups.length() == 2)
      assert_eq(plan.improvement, amount)
      assert_eq(g.savings().total(), -amount)
    }
  }
}

///|
test "a rounded joint reversal is not an extra four-tick discount" {
  for (a, b) in [(5, 2), (1, 6)] {
    let r = shared_cost(3, [
      { users: a, fee: 100000.0 / 3.0, },
      { users: b, fee: 0.3, },
    ])
    let x = shared_cost(3, [{ users: 1, fee: 100.0, }])
    let reverse = game(Cost, 3, r.values.map(x => -x))
    let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -300.0])
    for
      p in [
        r.combine(x).combine(reverse),
        r.combine(reverse).combine(x),
        x.combine(reverse).combine(r),
      ] {
      let s = p.combine(coupon).savings()
      assert_eq(s.settle(s.region().unwrap().mean, 0.01).units, [
        10000, 10000, 10000,
      ])
      assert_eq(s.values, coupon.savings().values)
    }
  }
}

///|
test "a cancelled decimal contract cannot offset a new off-grid charge" {
  let r = shared_cost(3, [{ users: 3, fee: 0.1, }, { users: 3, fee: 0.2, }])
  let reverse = game(Cost, 3, r.values.map(x => -x))
  let x = shared_cost(3, [
    { users: 1, fee: 180.0, },
    { users: 2, fee: 210.0, },
    { users: 4, fee: 240.0, },
  ])
  for amount in [1.0e-18, 1.0 / 1099511627776.0] {
    let charge = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, amount])
    for
      g in [
        r.combine(x).combine(reverse),
        r.combine(reverse).combine(x),
        x.combine(reverse).combine(r),
      ] {
      assert_eq(g.combine(charge).savings().total(), -amount)
    }
  }
}

///|
test "a posted reversal covers overlapping subscriptions and private items" {
  let x = shared_cost(3, [
    { users: 1, fee: 180.0, },
    { users: 2, fee: 210.0, },
    { users: 4, fee: 240.0, },
  ])
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -270.0])
  for fee in [0.25, 1.0, 1.0 / 7.0, 5.21] {
    let r = shared_cost(3, [
      { users: 3, fee: 1.0 / 3.0, },
      { users: 5, fee: 2.0 / 3.0, },
      { users: 2, fee, },
    ])
    let reverse = game(Cost, 3, r.values.map(x => -x))
    for
      g in [
        r.combine(reverse).combine(x).combine(coupon),
        r.combine(x).combine(reverse).combine(coupon),
        x.combine(reverse).combine(r).combine(coupon),
        x.combine(r).combine(coupon).combine(reverse),
      ] {
      let s = g.savings()
      assert_eq(s.settle(s.region().unwrap().mean, 0.01).units, [
        9000, 9000, 9000,
      ])
      assert_eq(s.values, coupon.savings().values)
      assert_eq(g.values, x.combine(coupon).values)
    }
  }
}

///|
test "refunding several private items keeps their original subtotal" {
  for
    (a, b, k, fee) in [
      ((3, 1.0 / 3.0), (3, 5.0 / 3.0), 2, 2.0),
      ((3, 1.0 / 3.0), (3, 2.0 / 3.0), 4, 1.0),
      ((3, 0.1), (6, 0.2), 2, 0.25),
    ] {
    let r = shared_cost(3, [
      { users: a.0, fee: a.1, },
      { users: b.0, fee: b.1, },
      { users: k, fee, },
      { users: 4, fee: 1.0 / 7.0, },
      { users: 2, fee: 0.1, },
    ])
    let x = shared_cost(3, [
      { users: 1, fee: 180.0, },
      { users: 2, fee: 210.0, },
      { users: 4, fee: 240.0, },
    ])
    let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -270.0])
    let reverse = game(Cost, 3, r.values.map(x => -x))
    for
      g in [
        r.combine(x).combine(reverse).combine(coupon),
        x.combine(reverse).combine(r).combine(coupon),
        r.combine(x).combine(coupon).combine(reverse),
      ] {
      let s = g.savings()
      assert_eq(s.region().unwrap().mean, [90.0, 90.0, 90.0])
      assert_eq(s.values, coupon.savings().values)
    }
  }
}

///|
test "opposite peak bands give the same price in either order" {
  let x = 1000.0 / 3.0
  let a = peak_cost([x, 1000.0])
  let b = peak_cost([1000.0, 1000.0])
  let c = peak_cost([1000.0, x])
  let n = network(2, [
    { a: 2, b: 0, cost: 1100.0, },
    { a: 2, b: 1, cost: 1000.0, },
    { a: 1, b: 0, cost: 0.0, },
  ]).connection_cost()
  for middle in [b, b.robust([n])] {
    for
      g in [
        a.combine(middle).combine(c),
        a.combine(c).combine(middle),
        a.combine(middle.combine(c)),
      ] {
      assert_eq(g.settle([2700.0, 300.0], 3000.0).units, [1, 0])
      assert_eq(g.settle([300.0, 2700.0], 3000.0).units, [0, 1])
      assert_eq(g.amount(1), g.amount(2))
    }
  }
}

///|
test "reserve capacity and two peak bands settle on their original rates" {
  let a = shared_cost(2, [{ users: 1, fee: 513.0 / 8192.0, }])
  let b = peak_cost([0.02, 0.125])
  let p = peak_cost([511.0 / 8192.0, 0.02])
  for
    g in [
      b.combine(p).combine(a),
      b.combine(a.combine(p)),
      b.combine(a).combine(p),
    ] {
    assert_eq(g.settle([0.105, 0.145], 0.05).units, [2, 3])
    assert_eq(g.values, [0.0, 0.145, 0.145, 0.25])
  }
}

///|
test "waiving a capacity fee leaves the original private order" {
  let x = 1000.0 / 3.0
  let p = peak_cost([x, 500.0])
  let r = shared_cost(2, [{ users: 1, fee: 500.0, }])
  let c = game(Cost, 2, [0.0, -x, 0.0, 0.0])
  for
    g in [
      p.combine(r).combine(c),
      p.combine(c).combine(r),
      r.combine(c).combine(p),
    ] {
    assert_eq(g.settle([900.0, 100.0], 1000.0).units, [1, 0])
    assert_eq(g.values, [0.0, 500.0, 500.0, 1000.0])
  }
}

///|
test "a fully refunded private order cannot create a fifth savings vertex" {
  let x = 0.25
  let y = 1.5
  let z = 1.0 / 3.0
  let bill = shared_cost(3, [
    { users: 1, fee: x, },
    { users: 2, fee: y, },
    { users: 2, fee: z, },
  ])
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, 0.0, -x, 0.0, -x])
  let b = game(Cost, 3, [0.0, 0.0, -y, -y, 0.0, 0.0, -y, -y])
  let c = game(Cost, 3, [0.0, 0.0, -z, -z, 0.0, 0.0, -z, -z])
  let posted = game(Cost, 3, bill.values.map(t => -t))
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  for
    g in [
      bill.combine(posted),
      bill.combine(a.combine(b).combine(c)),
      bill.combine(a).combine(b).combine(c),
    ] {
    let h = g.combine(keep)
    let s = h.savings()
    let r = s.region().unwrap()
    assert_eq(r.vertices.length(), 4)
    assert_eq(r.mean, [90.0, 51.0, 51.0])
    assert_eq(
      h.settle(Array::makei(3, i => h.values[1 << i] - r.mean[i]), 0.01).units,
      [5400, 15300, 20100],
    )
    assert_eq(g.values, Array::make(8, 0.0))
  }
}

///|
test "an exact credit leaves the other invoice feasible" {
  let keep = shared_cost(3, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 200.0, },
    { users: 4, fee: 200.0, },
  ])
  for users in [1, 3, 7] {
    let bill = shared_cost(3, [
      { users, fee: 1000.0 / 3.0, },
      { users: 1, fee: 0.1, },
    ])
    let undo = game(Cost, 3, bill.values.map(t => -t))
    for
      g in [
        bill.combine(keep).combine(undo),
        keep.combine(undo).combine(bill),
        bill.combine(undo).combine(keep),
      ] {
      let target = [200.0, 200.0, 200.0]
      assert_true(g.region() is Some(_))
      assert_eq(g.nearest(target).unwrap().allocation, target)
      assert_eq(g.values, keep.values)
    }
  }
}

///|
test "three separate credits retain the same four savings vertices in every order" {
  let x = 1.0 / 3.0
  let y = 2.0 / 3.0
  let bill = shared_cost(3, [
    { users: 1, fee: x, },
    { users: 2, fee: y, },
    { users: 2, fee: 0.3, },
  ])
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, 0.0, -x, 0.0, -x])
  let b = game(Cost, 3, [0.0, 0.0, -y, -y, 0.0, 0.0, -y, -y])
  let c = game(Cost, 3, [0.0, 0.0, -0.3, -0.3, 0.0, 0.0, -0.3, -0.3])
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  for
    (p, q, r) in [
      (a, b, c),
      (a, c, b),
      (b, a, c),
      (b, c, a),
      (c, a, b),
      (c, b, a),
    ] {
    let net = bill.combine(p.combine(q).combine(r))
    let h = net.combine(keep)
    let region = h.savings().region().unwrap()
    assert_eq(region.mean, [90.0, 51.0, 51.0])
    assert_eq(region.vertices.length(), 4)
    assert_eq(
      h.settle(Array::makei(3, i => h.values[1 << i] - region.mean[i]), 0.01).units,
      [5400, 15300, 20100],
    )
    assert_eq(net.values, Array::make(8, 0.0))
  }
}

///|
test "an independent group charge or rebate survives a full cancellation" {
  let bill = shared_cost(3, [
    { users: 1, fee: 1.0 / 3.0, },
    { users: 2, fee: 2.0 / 3.0, },
    { users: 2, fee: 0.3, },
  ])
  let undo = game(Cost, 3, bill.values.map(x => -x))
  for amount in [1.0e-18, -1.0e-18, 0.005, -0.005] {
    let extra = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, amount])
    for
      g in [
        bill.combine(extra).combine(undo),
        extra.combine(undo).combine(bill),
        undo.combine(extra).combine(bill),
        bill.combine(undo).combine(extra),
      ] {
      assert_eq(
        g.best_partition().groups.length(),
        if amount > 0.0 {
          2
        } else {
          1
        },
      )
      assert_eq(g.savings().total(), -amount)
      assert_eq(g.values, extra.values)
    }
  }
}

///|
test "a refund can span several unrelated invoices on either side" {
  let r = shared_cost(3, [
    { users: 1, fee: 0.1, },
    { users: 1, fee: 1000.0 / 3.0, },
  ])
  let undo = game(Cost, 3, r.values.map(t => -t))
  let a = shared_cost(3, [{ users: 1, fee: 200.0, }])
  let b = shared_cost(3, [{ users: 2, fee: 200.0, }, { users: 4, fee: 200.0, }])
  let z = game(Cost, 3, Array::make(8, 0.0))
  for
    g in [
      r.combine(a).combine(b).combine(undo),
      r.combine(a).combine(b.combine(undo)),
      undo.combine(a).combine(b).combine(r),
      r.combine(a).combine(z).combine(undo).combine(b),
    ] {
    let target = [200.0, 200.0, 200.0]
    assert_true(g.nearest(target) is Some(_))
    assert_true(g.region() is Some(_))
    assert_eq(g.values, a.combine(b).values)
  }
}

///|
test "a cancellation across subtotals leaves every separately priced group charge" {
  let r = shared_cost(3, [{ users: 3, fee: 0.1, }, { users: 3, fee: 0.2, }])
  let undo = game(Cost, 3, r.values.map(t => -t))
  let c = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0e-18])
  let e = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.0e-18])
  for
    g in [
      r.combine(c).combine(e).combine(undo),
      c.combine(undo).combine(e).combine(r),
      r.combine(c).combine(undo.combine(e)),
    ] {
    let plan = g.best_partition()
    assert_eq(plan.groups.length(), 2)
    assert_eq(plan.improvement, c.total() + e.total())
    assert_eq(g.savings().total(), -plan.improvement)
  }
}

///|
test "a whole refund can cover several purchases, or several credits one purchase" {
  let x = 1.0 / 3.0
  let y = 2.0 / 3.0
  let r = shared_cost(3, [
    { users: 1, fee: x, },
    { users: 2, fee: y, },
    { users: 2, fee: 1.0, },
  ])
  let items = shared_cost(3, [{ users: 1, fee: x, }])
    .combine(shared_cost(3, [{ users: 2, fee: y, }]))
    .combine(shared_cost(3, [{ users: 2, fee: 1.0, }]))
  let undo = game(Cost, 3, r.values.map(t => -t))
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, 0.0, -x, 0.0, -x])
  let b = game(Cost, 3, [0.0, 0.0, -y, -y, 0.0, 0.0, -y, -y])
  let c = game(Cost, 3, [0.0, 0.0, -1.0, -1.0, 0.0, 0.0, -1.0, -1.0])
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  for
    g in [
      items.combine(keep).combine(undo),
      r.combine(a.combine(b).combine(keep)).combine(c),
      r.combine(a.combine(b).combine(c).combine(keep)),
    ] {
    let region = g.savings().region().unwrap()
    assert_eq(region.mean, [90.0, 51.0, 51.0])
    assert_eq(region.vertices.length(), 4)
    assert_eq(g.values, keep.values)
  }
}

///|
test "a posted refund excludes an unrelated smaller invoice inside its price range" {
  let x = 1000.0 / 3.0
  let y = 2.0 / 3.0
  let items = shared_cost(3, [{ users: 5, fee: x, }])
    .combine(shared_cost(3, [{ users: 3, fee: y, }]))
    .combine(shared_cost(3, [{ users: 6, fee: 334.0, }]))
  let undo = game(Cost, 3, items.values.map(t => -t))
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  for
    h in [
      items.combine(keep).combine(undo),
      keep.combine(items).combine(undo),
      undo.combine(keep).combine(items),
    ] {
    assert_eq(h.savings().region().unwrap().mean, [90.0, 51.0, 51.0])
    assert_eq(h.values, keep.values)
  }
}

///|
test "several identical orders are refundable whether or not the object was reused" {
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  let a = shared_cost(3, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 200.0, },
    { users: 4, fee: 200.0, },
  ])
  for (users, y) in [(3, 2.0 / 3.0), (1, 1000.0 / 3.0)] {
    let lines = [{ users, fee: 0.1, }, { users, fee: y, }]
    let r = shared_cost(3, lines)
    let mut same = r
    let mut fresh = r
    for _ in 2..<=5 {
      same = same.combine(r)
      fresh = fresh.combine(shared_cost(3, lines))
      assert_eq(same.values, fresh.values)
      let undo = game(Cost, 3, same.values.map(t => -t))
      for orders in [same, fresh] {
        let h = orders.combine(keep).combine(undo)
        assert_eq(h.savings().region().unwrap().mean, [90.0, 51.0, 51.0])
        assert_eq(h.values, keep.values)
        let g = orders.combine(a).combine(undo)
        assert_true(g.nearest([200.0, 200.0, 200.0]) is Some(_))
        assert_eq(g.values, a.values)
      }
    }
  }
}

///|
test "a shared resource that did not enter the refund still prevents a split" {
  let a = shared_cost(2, [{ users: 3, fee: 1.0, }])
  let b = shared_cost(2, [{ users: 3, fee: 2.0, }])
  let c = shared_cost(2, [{ users: 3, fee: 1.0e-18, }])
  let undo = game(Cost, 2, [0.0, -3.0, -3.0, -3.0])
  let fee = game(Cost, 2, [0.0, 0.0, 0.0, 0.5e-18])
  for
    g in [
      c.combine(a).combine(b).combine(undo),
      a.combine(c).combine(b).combine(undo),
      a.combine(b).combine(c).combine(undo),
      a.combine(b).combine(undo).combine(c),
    ] {
    let h = g.combine(fee)
    assert_eq(h.best_partition().groups, [3])
    assert_eq(g.values, c.values)
    assert_eq(h.savings().total(), 0.5e-18)
  }
}

///|
test "merging credits for shared lines cannot change the savings region or who pays" {
  let x = 1.0 / 3.0
  let y = 0.25
  let f = shared_cost(3, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 240.0, },
    { users: 4, fee: 280.0, },
    { users: 5, fee: x, },
    { users: 5, fee: y, },
  ])
  let k = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -120.0])
  fn credit(t : Double) -> Game raise Problem {
    game(Cost, 3, [0.0, -t, 0.0, -t, -t, -t, -t, -t])
  }
  let a = credit(x)
  let b = credit(y)
  for
    g in [
      f.combine(a).combine(b).combine(k),
      f.combine(a.combine(b)).combine(k),
      f.combine(a.combine(k).combine(b)),
      k.combine(f).combine(b.combine(a)),
    ] {
    let s = g.savings()
    let v = s.region().unwrap()
    let p = g.settle(Array::makei(3, i => g.amount(1 << i) - v.mean[i]), 0.01)
    assert_eq(p.units, [16000, 20000, 24000])
    assert_eq(s.amount(5), 0.0)
    assert_eq(v.vertices.length(), 3)
    assert_eq(v.mean, [40.0, 40.0, 40.0])
  }
}

///|
test "a credit for part of a repeated order must leave the other copies intact" {
  let items = [{ users: 1, fee: 0.1, }, { users: 2, fee: 5.0 / 3.0, }]
  let r = shared_cost(3, items)
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  let two = r.combine(r)
  let undo = game(Cost, 3, two.values.map(t => -t))
  let three = two.combine(r)
  for
    g in [
      three.combine(undo),
      undo.combine(three),
      two.combine(shared_cost(3, items)).combine(undo),
      three
      .combine(three)
      .combine(undo.combine(undo))
      .combine(game(Cost, 3, r.values.map(t => -t))),
    ] {
    let h = g.combine(keep)
    let region = h.savings().region().unwrap()
    assert_eq(region.mean, [90.0, 51.0, 51.0])
    assert_eq(g.values, r.values)
  }
}

///|
test "an independent purchase between two refunded lines stays on the bill" {
  let a = shared_cost(3, [{ users: 3, fee: 0.1, }])
  let b = shared_cost(3, [{ users: 3, fee: 2.0 / 3.0, }])
  let c = shared_cost(3, [{ users: 1, fee: 0.0625, }])
  let keep = game(Cost, 3, [
    0.0, 144.0, 204.0, 348.0, 252.0, 396.0, 444.0, 408.0,
  ])
  let refund = game(Cost, 3, a.combine(b).values.map(x => -x))
  let target = c.combine(keep)
  for
    ordered in [
      a.combine(c).combine(b),
      b.combine(c).combine(a),
      a.combine(b).combine(c),
    ] {
    let g = ordered.combine(keep).combine(refund)
    assert_eq(g.savings().region().unwrap().mean, [90.0, 51.0, 51.0])
    assert_eq(g.values, target.values)
  }
  let mut ordered = a
  let mut remaining = keep
  for j in 1..<=13 {
    let extra = shared_cost(3, [{ users: 1, fee: j.to_double() / 8192.0, }])
    ordered = ordered.combine(extra)
    remaining = remaining.combine(extra)
  }
  let net = ordered.combine(b).combine(keep).combine(refund)
  assert_eq(net.savings().region().unwrap().mean, [90.0, 51.0, 51.0])
  assert_eq(net.values, remaining.values)
}

///|
test "unique procurement split, mirrored service rebates and one unit for AB" {
  let x = 4097.0 / 8192.0
  let p = game(Cost, 3, [0.0, 1.2, 1.2, 1.25, 0.125, 1.25, 1.25, 1.25])
  let a = game(Cost, 3, [0.0, -x, -0.1, -0.125, 0.0, 0.0, 0.0, 0.0])
  let b = game(Cost, 3, [0.0, -0.1, -x, -0.125, 0.0, 0.0, 0.0, 0.0])
  let batch = p.combine(a.combine(b))
  let serial = p.combine(a).combine(b)
  for g in [batch, serial, p.combine(b).combine(a)] {
    let best = g.best_partition()
    assert_eq(best.groups, [3, 4])
    assert_eq(best.value, 1.125)
    let ab = g.restrict(g.members(best.groups[0]))
    let u = ab.settle([0.75, 0.25], 1.0).units
    assert_eq(u, [1, 0])
  }
}

///|
test "crossed tenders with a common rider before connecting" {
  let x = 4097.0 / 8192.0
  let a = game(Cost, 2, [0.0, 0.16, 0.75, 1.5])
  let b = game(Cost, 2, [0.0, 0.75, 0.16, 1.5])
  let d = game(Cost, 2, [0.0, x, 0.0, -0.25])
  let n = network(2, [
    { a: 2, b: 0, cost: 0.5, },
    { a: 2, b: 1, cost: 0.5 + x, },
    { a: 0, b: 1, cost: 0.25, },
  ]).connection_cost()
  let plain = a.robust([b]).combine(d).combine(n)
  let crossed = a.combine(d).robust([b.combine(d)]).combine(n)
  let v = plain.settle([0.25, 1.75], 2.0).units
  let u = crossed.settle([0.25, 1.75], 2.0).units
  assert_eq(plain.values, crossed.values)
  assert_eq(v, [0, 1])
  assert_eq(u, [0, 1])
}

///|
test "reverse a signed rider in either order" {
  let x = 4097.0 / 8192.0
  let g = game(Cost, 2, [0.0, 0.6, 0.6, 1.0])
  let d = game(Cost, 2, [0.0, x, -0.125, 0.0])
  let e = game(Cost, 2, [0.0, -x, 0.125, 0.0])
  let target = [0.25, 0.75]
  assert_eq(g.settle(target, 1.0).units, [0, 1])
  assert_eq(g.combine(e).combine(d).settle(target, 1.0).units, [0, 1])
  assert_eq(g.combine(d.combine(e)).settle(target, 1.0).units, [0, 1])
  let h = g.combine(d).combine(e)
  let u = h.settle(target, 1.0).units
  assert_eq(h.values, g.values)
  assert_eq(u, [0, 1])
}

///|
test "a signed reversal restores the original benefit floors" {
  let x = 4097.0 / 8192.0
  let g = game(Benefit, 2, [0.0, -0.6, -0.6, -1.0])
  let d = game(Benefit, 2, [0.0, -x, 0.125, 0.0])
  let e = game(Benefit, 2, [0.0, x, -0.125, 0.0])
  for h in [g.combine(d).combine(e), g.combine(e).combine(d)] {
    assert_eq(h.settle([-0.25, -0.75], 1.0).units, [0, -1])
    assert_eq(h.values, g.values)
  }
}

///|
test "private refunds preserve the recipient of positive savings" {
  let a = game(Cost, 3, [0.0, 1.0, 2.0, 2.0, 1.0, 2.0, 3.0, 3.0])
  let f = -1.0 / 3.0
  let b = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, f, f, f, f])
  let s = a.combine(b).savings()
  assert_eq(s.settle([0.75, 0.25, 0.0], 1.0).units, [1, 0, 0])
  assert_eq(s.values, a.savings().values)
}

///|
test "private refunds preserve who bears a joint loss" {
  let a = game(Cost, 3, [0.0, 1.0, 2.0, 4.0, 1.0, 2.0, 3.0, 5.0])
  let f = -1.0 / 3.0
  let b = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, f, f, f, f])
  let s = a.combine(b).savings()
  assert_eq(s.settle([-0.25, -0.75, 0.0], 1.0).units, [0, -1, 0])
  assert_eq(s.values, a.savings().values)
}

///|
test "a private transfer does not change audit at the savings boundary" {
  let a = game(Cost, 3, [0.0, 1.0, 2.0, 2.0, 1.0, 2.0, 3.0, 3.0])
  let f = 1.0 / 3.0
  let b = game(Cost, 3, [0.0, f, 0.0, f, -f, 0.0, -f, 0.0])
  let s = a.combine(b).savings()
  assert_true(s.audit([1.0000001, -0.0000001, 0.0]).stable)
  assert_eq(s.values, a.savings().values)
}

///|
test "batching individual refunds does not split a vertex of a volume rebate" {
  let x = 1.0 / 3.0
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, 0.0, -x, 0.0, -x])
  let b = game(Cost, 3, [0.0, 0.0, -2.0, -2.0, 0.0, 0.0, -2.0, -98.0])
  let refunds = a.combine(b)
  let base = shared_cost(3, [
    { users: 1, fee: 100.0, },
    { users: 1, fee: x, },
    { users: 2, fee: 102.0, },
    { users: 4, fee: 100.0, },
  ])
  let bill = base.combine(refunds)
  for s in [refunds.savings(), a.savings().combine(b.savings()), bill.savings()] {
    let v = s.region().unwrap()
    assert_eq(bill.settle(v.mean.map(t => 100.0 - t), 0.01).units, [
      6800, 6800, 6800,
    ])
    assert_eq(v.vertices.length(), 3)
  }
}

///|
test "a redundant volume offer must not switch the payer" {
  let n = network(3, [
    { a: 3, b: 0, cost: 0.09, },
    { a: 3, b: 1, cost: 0.07, },
    { a: 3, b: 2, cost: 0.16, },
    { a: 0, b: 2, cost: 0.09, },
  ]).connection_cost()
  let x = 8193.0 / 8192.0
  let z = 2049.0 / 8192.0
  let p = peak_cost([x, 0.0, 0.75])
  let d = game(Cost, 3, [0.0, 0.0, 0.0, -z, 0.0, 0.0, 0.0, -z])
  let only_all = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -z - 0.125])
  let alt = shared_cost(3, [{ users: 6, fee: 0.125, }]).combine(only_all)
  let r = d.robust([alt])
  for m in 0..<=7 {
    assert_true(alt.amount(m) >= d.amount(m))
    assert_eq(r.amount(m), d.amount(m))
  }
  let invoice = n.combine(p)
  let target = [0.75, 0.0, 0.25]
  let direct = invoice.combine(d)
  let padded = invoice.combine(r)
  for g in [direct, padded, n.combine(d).combine(p), n.combine(p.combine(d))] {
    assert_eq(g.settle(target, 1.0).units, [1, 0, 0])
    assert_eq(g.amount(3), g.amount(4))
    assert_eq(g.quotient([3, 4]).settle([0.75, 0.25], 1.0).units, [1, 0])
  }
  let early = invoice.quotient([3, 4]).combine(d.quotient([3, 4]))
  assert_eq(early.settle([0.75, 0.25], 1.0).units, [1, 0])
}

///|
test "a common service charge offsets returns on the same binary grid" {
  let delta = 1.0 / 17179869184.0
  let x = 460000.0 + delta
  let y = 470000.0 + delta
  let c = 480000.0 + 2.0 * delta
  let z = 490000.0 + 2.0 * delta
  let returns = game(Cost, 3, [0.0, -y, -c, -z, -x, -y, -c, -z - 6000.0])
  let fee = game(Cost, 3, [0.0, x, x, x, x, x, x, x])
  for g in [returns.combine(fee), fee.combine(returns)] {
    let s = g.savings()
    let v = s.region().unwrap()
    let p = s.settle(v.mean, 1.0)
    assert_eq(p.units, [2000, 2000, 2000])
    assert_eq(s.amount(3), 0.0)
  }
}

///|
test "literal and shared savings agree on the award after fixing a buyer" {
  let x = 2049.0 / 8192.0
  let s = shared_cost(3, [{ users: 5, fee: x, }, { users: 3, fee: 0.54, }]).savings()
  let g = game(Cost, 3, [0.0, 1.0 - x, 1.0, 1.25, 1.21, 1.75, 1.75, 1.75])
  let (_, a) = s.combine(g.savings()).conditional(4)
  let (_, b) = s.combine(g.restrict([0, 1, 2]).savings()).conditional(4)
  assert_eq(b.settle([1.5, 0.5], 2.0).units, [1, 0])
  assert_eq(a.settle([1.5, 0.5], 2.0).units, [1, 0])
}
