///|
test "balanced but blocked by pair" {
  let g = game(Cost, 3, [0.0, 8.0, 8.0, 7.0, 9.0, 15.0, 15.0, 15.0])
  let a = g.audit([5.0, 5.0, 5.0])
  assert_true(
    !a.stable && a.blockers == [3] && a.maximum == 3.0 && a.residual == 0.0,
  )
}

///|
test "benefit direction and budget are independent" {
  let g = game(Benefit, 2, [0.0, 3.0, 4.0, 9.0])
  assert_true(g.audit([3.0, 6.0]).tight == [1])
  let a = g.audit([8.0, 8.0])
  assert_true(a.blockers.is_empty() && !a.stable && a.residual == 7.0)
}

///|
test "large decimal subtotals preserve the audit boundary in any order" {
  let high = 100000000.0
  for n in [6, 10, 16] {
    let g = game(Cost, n, Array::make(1 << n, 0.0))
    for low in [-99999999.9999999, -99999999.9999998] {
      let grouped = Array::makei(n, i => {
        if i < n / 2 {
          high
        } else if i == n / 2 {
          low
        } else {
          -high
        }
      })
      let paired = Array::makei(n, i => {
        if i % 2 == 0 {
          high
        } else if i == 1 {
          low
        } else {
          -high
        }
      })
      let expected = if low == -99999999.9999999 { 1.0e-7 } else { 2.0e-7 }
      for x in [grouped, paired] {
        assert_true(g.audit(x).residual == expected)
        assert_true(g.audit(x.map(v => -v)).residual == -expected)
      }
    }
  }
}

///|
test "audit boundary after binary offset" {
  let d = 1.0 / 8589934592.0
  for a in [3.0, 262144.0] {
    let g = game(Cost, 2, [0.0, a + d, a - d, 2.0 * a])
    let x = [a + 860.0 * d, a - 860.0 * d]
    let gap = x[0] - (a + d)
    assert_true(gap == 859.0 * d && gap > 1.0e-7)
    assert_true(x[0] + x[1] == 2.0 * a)
    let r = g.audit(x)
    assert_true(!r.stable && r.blockers == [1])
  }
}

///|
test "verify infeasible allocation after binary offset" {
  let d = 1.0 / 8589934592.0
  let a = 262144.0
  let g = game(Cost, 2, [0.0, a + d, a - d, 2.0 * a])
  let x = [a + 860.0 * d, a - 860.0 * d]
  let p = g.certificate(g.least_core())
  assert_true(!g.verify(x, 0.0, p))
}

///|
test "equal dyadic gaps choose closer bill" {
  let d = 1.0 / 8589934592.0
  for a in [3.0, 262144.0] {
    let g = game(Cost, 2, [0.0, a + d, 3.0 + d, a + 4.0])
    assert_true(a + 1.0 - (a + d) == 4.0 - (3.0 + d))
    let s = g.settle([a + 0.75, 3.25], 1.0)
    assert_true(s.units == [a.to_int() + 1, 3] && s.squared_distance == 0.125)
  }
}

///|
test "strictly below blocker threshold in decimal and binary, including shocks" {
  let w = 524288.000000006
  let x = 524287.00000000605
  let y = 1.000000099948
  let allocation = [x, y, 0.999999900052]
  // Binary: w-x=1 exactly. Decimal: 0.00000000005+0.000000099948=0.000000099998.
  assert_true(w - x == 1.0 && y - 1.0 < 0.0000001 && y + allocation[2] == 2.0)
  let prices = [0.0, 524288.0, 2.0, w, 1.0, 524290.0, 3.0, w + 1.0]
  let g = game(Cost, 3, prices)
  prices[3] = 524289.0
  let original = game(Cost, 3, prices)
  let a = g.audit(allocation)
  let (changes, after) = original.shocks(g, allocation)

  assert_true(a.stable && changes.is_empty() && after.stable)
}

///|
test "mixed decimal precision must not create a blocking pair" {
  let a = 50000.2000000003
  let b = 1.100000099699
  let c = 50001.3
  for z in [0.699999900001, 0.699999900001 + 1.0 / 140737488355328.0] {
    let x = [a, b, z]
    let g = game(Cost, 3, [0.0, 60000.0, 10.0, c, 10.0, 60000.0, 10.0, 50002.0])
    let t = g.audit(x)
    // In trillionths the gap is 99999, not 100001.
    assert_true(a - c + b < 1.0e-7)
    assert_true(t.stable && t.blockers.is_empty())
    assert_true(t.maximum < 1.0e-7 && t.worst == 3)
  }
}

///|
test "a loose quote cannot change the budget or make a settlement unbalanced" {
  let x = [50000.3009765625, 0.9990235375]
  let z = 50001.3
  assert_true(z - x[0] == 0.9990234375 && x[1] - (z - x[0]) < 1.0e-7)
  for cap in [10.0, 10.0001220703125] {
    let g = game(Cost, 2, [0.0, 60000.0, cap, z])
    let a = g.audit(x)
    assert_true(a.stable && a.residual == 1.0e-7)
    assert_true(g.settle(x, 0.1).units == [500003, 10])
  }
}

///|
test "strictly sub-threshold both in decimal and binary" {
  let x = 32767.500000004
  let w = 32768.500000004
  let y = 0.999999900001
  assert_true(w - x == 1.0 && 1.0 - y < 0.0000001)
  let g = game(Benefit, 3, [0.0, 32767.0, 0.9, w, 0.5, 32768.0, 1.9, w + 1.0])
  let a = g.audit([x, y, 1.000000099999])

  assert_true(a.stable)
}

///|
test "budget and billing reject excess beyond the high precision decimal boundary" {
  let a = 500001.1000000001
  let b = 1.000000099903
  let c = 500002.1
  let g = game(Cost, 2, [0.0, 600000.0, 10.0, c])
  let r = g.audit([a, b])
  let ok = (Ok(g.settle([a, b], 0.1)) catch {
      Unbalanced => Err(Unbalanced)
      e => raise e
    })
    is Ok(_)
  // Both binary and decimal exceed the cutoff; the decimal gap is 100003 trillionths.
  assert_true(a - c + b > 1.0e-7)
  assert_true(!r.stable && !ok)
}

///|
test "a high precision third term must not break an exact difference" {
  let x = 32767.500000004
  let w = 32768.500000004
  let y = 0.9999999000007
  assert_true(w - x == 1.0 && 1.0 - y < 0.0000001)
  let g = game(Benefit, 3, [0.0, 32767.0, 0.9, w, 0.5, 32768.0, 1.9, w + 1.0])
  assert_true(g.audit([x, y, 1.0000000999993]).stable)
  let h = game(Cost, 3, [0.0, x, y, w, 100.0 / 3.0, x + 20.0, y + 20.0, w + 5.0])
  assert_true(h.convexity_witness() is None)
}

///|
test "adjacent powers of two cannot introduce a tick in a unit offset" {
  let x = 65535.50000000039
  let w = x + 1.0
  let y = 0.999999900001
  assert_true(w - x == 1.0 && 1.0 - y < 1.0e-7)
  let g = game(Benefit, 3, [0.0, 65535.0, 0.9, w, 0.5, 65536.0, 1.9, w + 1.0])
  assert_true(g.audit([x, y, 1.000000099999]).stable)
  let h = game(Cost, 3, [0.0, x, y, w, 100.0 / 3.0, x + 20.0, y + 20.0, w + 5.0])
  assert_true(h.convexity_witness() is None)
}

///|
test "an exact binary cancellation leaves an inclusive decimal charge" {
  let w = 524288.000000004
  let x = w - 1.0
  assert_true(w - x == 1.0)
  for y in [1.000000099999, 1.0000001, 1.000000100001] {
    let g = game(Cost, 3, [0.0, 524288.0, 2.0, w, 1.0, 524290.0, 3.0, w + 1.0])
    let a = g.audit([x, y, 2.0 - y])
    assert_true(a.stable == (y <= 1.0000001))
    let h = game(Cost, 2, [0.0, 524288.0, 2.0, w])
    assert_true(h.audit([x, y]).stable == (y <= 1.0000001))
  }
}

///|
test "exact long offsets leave the same decimal cutoff in squares and proofs" {
  let w = 524288.000000004
  let x = w - 1.0
  for y in [1.0000001, 1.000000100001] {
    let g = game(Benefit, 2, [0.0, x, y, w])
    assert_true((g.convexity_witness() is None) == (y == 1.0000001))
  }
  let cert : Certificate = { groups: [1, 2], weights: [0.5, 0.5], }
  for y in [0.9999998, 0.999999799999] {
    let h = game(Benefit, 2, [0.0, x, y, w])
    assert_true(h.verify([x, 1.0], 0.0, cert) == (y == 0.9999998))
  }
}

///|
test "a composite charge must retain the strict overrun after a long offset" {
  let w = 950000.0000000002
  let x = 450000.00000000023
  let bill = [x, 499999.9, 0.1000001]
  // The residual is 1.0003e-7 in decimal and 1.00023283e-7 in binary.
  let g = game(Cost, 3, [
    0.0, 600000.0, 600000.0, 960000.0, 5.0, 600000.0, 600000.0, w,
  ])
  for order in [[0, 1, 2], [2, 1, 0], [1, 2, 0]] {
    let a = g.restrict(order).audit(order.map(i => bill[i]))
    assert_true(a.residual > 1.0e-7 && !a.stable)
  }
  let v = Array::make(16, 980000.0)
  v[0] = 0.0
  v[7] = w
  v[15] = 950001.0
  let b = game(Cost, 4, v).audit(bill + [0.9999999])
  assert_true(!b.stable && b.blockers == [7])
}

///|
test "a strict mixed overrun invalidates both the square and the dual bound" {
  let w = 950000.0000000002
  let x = 450000.00000000023
  let h = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, 0.1999999, x, 500000.2, w])
  assert_true(h.convexity_witness() is Some(_))
  let y = 499999.9
  let g = game(Cost, 3, [0.0, x, y, 980000.0, 0.1000003, 980000.0, 980000.0, w])
  let cert : Certificate = {
    groups: [1, 2, 4],
    weights: [1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0],
  }
  assert_true(!g.verify([x, y, 0.1], 0.0, cert))
}

///|
test "an unchanged decimal cap cannot become a blocker after a shock" {
  let v = [
    0.0, 550000.5000000007, 250000.0000000007, 840001.4, 900000.0, 850000.0, 850000.0,
    840001.4,
  ]
  let before = game(Cost, 3, v)
  let x = [550000.5000001007, 250000.0, 40000.8999998993]
  assert_true(before.audit(x).stable)
  for cap in [910000.0, 1000000.0 / 3.0] {
    v[4] = cap
    let g = game(Cost, 3, v)
    let (changes, a) = before.shocks(g, x)
    assert_true(a.stable && a.maximum == 1.0e-7 && changes.is_empty())
    assert_true(
      g.transfer([550000.5000000008, 250000.0, 40000.8999999992], 1, 2) is None,
    )
  }
}

///|
test "splitting or cancelling unrelated payments cannot hide a strict overrun" {
  let w = 950000.0000000002
  let x = 450000.00000000023
  let y = 500000.0000001
  let v = Array::make(16, 980000.0)
  v[0] = 0.0
  v[3] = w
  v[15] = 950000.5000001
  let g = game(Cost, 4, v)
  for tail in [[0.25, 0.25], [0.2, 0.3]] {
    let a = g.audit([x, y] + tail)
    assert_true(!a.stable && a.blockers == [3])
  }
  v[3] = 980000.0
  v[15] = w
  let h = game(Cost, 4, v)
  for z in [0.0, 0.2] {
    let a = h.audit([x, y, z, -z])
    assert_true(a.residual > 1.0e-7 && !a.stable)
  }
  assert_true(game(Benefit, 2, [0.0, x, y, w]).convexity_witness() is Some(_))
  let cert : Certificate = { groups: [1, 2], weights: [0.5, 0.5], }
  assert_true(
    !game(Cost, 2, [0.0, x, 500000.0000002, w]).verify([x, 500000.0], 0.0, cert),
  )
}

///|
test "unrelated price shocks preserve exact dyadic allocations at a decimal cap" {
  let x = [200000.0009765625, 599999.9990234375]
  let before = game(Cost, 2, [0.0, 200000.0009764625, 900000.0, 800000.0])
  for cap in [910000.0, 1000000.0 / 3.0 + 600000.0] {
    let g = game(Cost, 2, [0.0, 200000.0009764625, cap, 800000.0])
    let (changes, a) = before.shocks(g, x)
    assert_true(a.stable && a.maximum == 1.0e-7 && changes.is_empty())
  }
}

///|
test "large binary offsets cannot erase strict overruns from smaller charges" {
  let w = 524288.5000000002
  let x = 523264.50000000023
  let y = 1024.0000001
  let g = game(Cost, 2, [0.0, 600000.0, 2000.0, w])
  assert_true(x - w + y > 1.0e-7)
  let a = g.audit([x, y])
  assert_true(!a.stable && a.residual > 1.0e-7)
  assert_true(game(Benefit, 2, [0.0, x, y, w]).convexity_witness() is Some(_))
  let cert : Certificate = { groups: [1, 2], weights: [0.5, 0.5], }
  let a2 = w - 2048.0
  assert_true(
    !game(Cost, 2, [0.0, a2, 2048.0000002, w]).verify([a2, 2048.0], 0.0, cert),
  )
}

///|
test "dyadic shares elsewhere do not prevent a local decimal comparison" {
  let v = [
    0.0, 199999.9999999, 600000.0, 700000.0, 900000.0, 700000.0, 700000.0, 800000.0,
  ]
  let before = game(Cost, 3, v)
  v[4] = 910000.0
  let after = game(Cost, 3, v)
  for k in [10, 13, 18, 21, 30] {
    let d = 1.0 / (1UL << k).to_double()
    let (changes, a) = before.shocks(after, [
      200000.0,
      300000.0 + d,
      300000.0 - d,
    ])
    assert_true(a.stable && changes.is_empty() && a.maximum == 1.0e-7)
  }
}

///|
test "unchanged decimal shares keep their own precision under redistribution" {
  let g = game(Cost, 3, [
    0.0, 200000.0999999, 600000.0, 700000.0, 900000.0, 700000.0, 700000.0, 800000.1,
  ])
  for k in [0, 11, 13, 21, 33] {
    let d = 1.0 / (1UL << k).to_double()
    let a = g.audit([200000.1, 300000.0 + d, 300000.0 - d])
    assert_true(a.stable && a.maximum == 1.0e-7 && a.residual == 0.0)
  }
}

///|
test "binary shares elsewhere cannot change a multi-member decimal subtotal" {
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[3] = 200000.0999999
  v[15] = 800000.1
  let g = game(Cost, 4, v)
  for d in [0.0, 1.0 / 7.0, 1.0 / 8192.0, 1.0 / 2048.0] {
    let a = g.audit([140000.2, 59999.9, 300000.0 + d, 300000.0 - d])
    assert_true(a.stable && a.maximum == 1.0e-7)
  }
}

///|
test "a precise decimal quote keeps its own share grid after redistribution" {
  let v = [
    0.0, 199999.99999991, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 700000.00000001,
  ]
  let g = game(Cost, 3, v)
  for d in [0.0, 1.0 / 2048.0, 1.0 / 8192.0, 1.0 / 7.0] {
    let a = g.audit([200000.00000001, 250000.0 + d, 250000.0 - d])
    assert_true(a.stable && a.maximum == 1.0e-7)
  }
}

///|
test "a zero-sum redistribution preserves the budget and the same subtotal cap" {
  let x = 200000.00000001
  let cap = 699999.99999991
  let h = game(Cost, 3, [
    0.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, cap,
  ])
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[7] = cap
  v[15] = 700001.00000001
  let g = game(Cost, 4, v)
  for d in [0.0, 1.0 / 2048.0, 1.0 / 8192.0, 1.0 / 7.0] {
    let p = [x, 250000.0 + d, 250000.0 - d]
    let a = h.audit(p)
    let b = g.audit(p + [1.0])
    assert_true(a.stable && a.residual == 1.0e-7)
    assert_true(b.stable && b.maximum == 1.0e-7)
    let more = [200000.000000011, p[1], p[2]]
    assert_true(!h.audit(more).stable && !g.audit(more + [1.0]).stable)
  }
}

///|
test "a balanced pair preserves an inclusive budget in audit and settlement" {
  let g = game(Cost, 3, [
    0.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 400000.0,
  ])
  for d in [0.0, 1.0 / 2048.0] {
    let x = [200000.0000001, 100000.0 + d, 100000.0 - d]
    assert_true(g.audit(x).stable && g.settle(x, 1.0).status.stable)
    assert_true(g.transfer(x, 1, 2) is Some(_))
  }
}

///|
test "a cancelling pair preserves a two-member decimal cap" {
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[3] = 200000.3009764625
  v[15] = 700000.3009765625
  let g = game(Cost, 4, v)
  for d in [0.0, 1.0 / 2048.0] {
    let a = g.audit([140000.0009765625, 60000.3, 250000.0 + d, 250000.0 - d])
    assert_true(a.stable && a.maximum == 1.0e-7)
  }
}

///|
test "a cancelling transfer need not use equal base amounts" {
  let h = game(Cost, 3, [
    0.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 301000.0,
  ])
  for d in [0.0, 1.0 / 2048.0, 1.0 / 8192.0] {
    let x = [200000.0000001, 1000.0 + d, 100000.0 - d]
    assert_true(h.audit(x).stable && h.settle(x, 1.0).status.stable)
    assert_true(h.transfer(x, 1, 2) is Some(_))
  }
}

///|
test "a cancelling transfer at two scales preserves the subtotal cap" {
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[7] = 301000.0999999
  v[15] = 351000.1
  let g = game(Cost, 4, v)
  for d in [0.0, 1.0 / 2048.0, 1.0 / 8192.0] {
    let a = g.audit([200000.1, 1000.0 + d, 100000.0 - d, 50000.0])
    assert_true(a.stable && a.maximum == 1.0e-7)
  }
}

///|
test "different scales and equal dyadic offsets preserve decimal budgets and caps" {
  let h = game(Cost, 3, [
    0.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 301000.0,
  ])
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[7] = 301000.0999999
  v[15] = 351000.1
  let g = game(Cost, 4, v)
  let a = 1000.0 + 1.0 / 2048.0
  let b = 100000.0 + 1.0 / 2048.0
  let x = [199999.9990235375, a, b]
  let y = [200000.0990234375, a, b, 50000.0]
  assert_true(
    h.audit(x).stable &&
    h.settle(x, 1.0).status.stable &&
    h.transfer(x, 1, 2) is Some(_),
  )
  assert_true(g.audit(y).stable && g.audit(y).maximum == 1.0e-7)
}

///|
test "a precise binary subtotal can exceed the spare decimal tick range" {
  let h = game(Cost, 3, [
    0.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 900000.0, 501000.0,
  ])
  let v = Array::make(16, 900000.0)
  v[0] = 0.0
  v[7] = 501000.0999999
  v[15] = 551000.1
  let g = game(Cost, 4, v)
  let a = 1000.0 + 1.0 / 2048.0
  let b = 300000.0 + 1.0 / 2048.0
  let x = [199999.9990235375, a, b]
  let y = [200000.0990234375, a, b, 50000.0]
  assert_true(
    h.audit(x).stable &&
    h.settle(x, 1.0).status.stable &&
    h.transfer(x, 1, 2) is Some(_),
  )
  assert_true(g.audit(y).stable && g.audit(y).maximum == 1.0e-7)
}

///|
test "a whole budget need not fit a single decimal tick count" {
  for b in [650000.0, 700000.0, 799000.0] {
    let v = Array::make(8, 1000000.0)
    v[0] = 0.0
    v[7] = 201000.0 + b
    let g = game(Cost, 3, v)
    let a = 1000.0 + 1.0 / 2048.0
    let z = b + 1.0 / 2048.0
    let x = [199999.9990235375, a, z]
    assert_true(g.audit(x).stable && g.audit(x).residual == 1.0e-7)
    assert_true(!g.audit([199999.9990235376, z, a]).stable)
  }
}

///|
test "adding a zero share cannot change the budget or subtotal decision" {
  for t in [901000.0, 951000.0, 1000000.0] {
    let g = game(Cost, 2, [0.0, 1000000.0, 1000000.0, t])
    let cap = t - 200000.0 + 1.0 / 1024.0
    let x = [199999.9990235375, cap]
    let v = Array::make(8, 1000000.0)
    v[0] = 0.0
    v[3] = t
    v[7] = t
    let padded = game(Cost, 3, v).audit(x + [0.0])
    let a = g.audit(x)
    assert_true(
      a.stable && a.residual == 1.0e-7 && a.residual == padded.residual,
    )
    assert_true(padded.stable && padded.maximum == a.residual)
    assert_true(
      g.settle(x, 1.0).status.stable && g.transfer(x, 0, 1) is Some(_),
    )
    assert_true(!g.audit([199999.9990235376, cap]).stable)
  }
}

///|
test "a unit transfer across a binary exponent preserves the budget limit" {
  let g = game(Cost, 2, [0.0, 1000000.0, 1000000.0, 901000.0])
  for
    x in [
      [262143.9990235375, 638856.0009765625],
      [262144.9990235375, 638855.0009765625],
    ] {
    let r = g.audit(x)
    assert_true(r.stable && r.residual == 1.0e-7)
    assert_true(
      g.settle(x, 1.0).status.stable && g.transfer(x, 1, 0) is Some(_),
    )
  }
}

///|
test "a loose third payment does not choose the first pair's decimal scale" {
  let g = game(Cost, 3, [
    0.0, 700000.0, 700000.0, 600000.0, 700000.0, 700000.0, 700000.0, 601000.0,
  ])
  for z in [999.9999999, 999.99999990001] {
    let r = g.audit([299999.9990235375, 300000.0009765625, z])
    assert_true(r.stable && r.worst == 3 && r.maximum == 1.0e-7)
  }
}

///|
test "adding a zero payment cannot change a fully decimal budget" {
  for size in [3, 4, 5] {
    let v = Array::make(1 << size, 1000000.0)
    v[0] = 0.0
    v[(1 << size) - 1] = 930000.0
    let g = game(Cost, size, v)
    let x = [100000.0000000001, 100000.1000000999, 729999.9] +
      Array::make(size - 3, 0.0)
    let r = g.audit(x)
    assert_true(r.stable && r.residual == 1.0e-7)
    assert_true(
      g.settle(x, 1.0).status.stable && g.transfer(x, 0, 1) is Some(_),
    )
    x[1] = 100000.1000001000
    assert_true(!g.audit(x).stable)
  }
}

///|
test "a zero payment leaves the same exactly cancelling subtotal and certificate" {
  let v = Array::make(16, 200000.1)
  v[0] = 0.0
  v[3] = 199999.9999999
  v[7] = v[3]
  v[12] = 0.1000001
  let g = game(Cost, 4, v)
  let proof : Certificate = { groups: [3, 12], weights: [0.5, 0.5], }
  for d in [0.0, 1.0 / 2048.0] {
    let x = [100000.0 + d, 100000.0 - d, 0.0, 0.1]
    let gap = g.excesses(x)
    assert_eq(gap[3], gap[7])
    assert_eq(gap[3], 1.0e-7)
    assert_true(g.audit(x).stable && g.minimal_blockers(x).is_empty())
    assert_true(g.verify(x, 0.0, proof))
  }
}

///|
test "redistributing equal outside payments preserves a dyadic subtotal and its certificate" {
  let v = Array::make(16, 200001.0)
  v[0] = 0.0
  v[3] = 100000.00390615
  v[12] = 100000.1250001
  v[15] = 200000.12890625
  let g = game(Cost, 4, v)
  let proof : Certificate = { groups: [3, 12], weights: [0.5, 0.5], }
  for tail in [[50000.0625, 50000.0625], [50000.05, 50000.075]] {
    let x = [50000.00048828125, 50000.00341796875] + tail
    let a = g.audit(x)
    assert_eq(a.residual, 0.0)
    assert_eq(g.excesses(x)[3], 1.0e-7)
    assert_eq(a.tight, [3, 12])
    assert_true(a.stable && g.minimal_blockers(x).is_empty())
    assert_true(g.verify(x, 0.0, proof))
  }
}

///|
test "a finer outside split cannot hide a one-ulp change in a benefit subtotal" {
  let v = Array::make(16, -600000.0)
  v[0] = 0.0
  v[5] = -500000.0009764625
  v[10] = -0.1250001
  v[15] = -500000.1259765625
  let g = game(Benefit, 4, v)
  let proof : Certificate = { groups: [5, 10], weights: [0.5, 0.5], }
  let a = 250000.0009765625
  for tail in [[0.0625, 0.0625], [0.06249999999, 0.06250000001]] {
    let x = [-a, -tail[0], -250000.0, -tail[1]]
    assert_eq(g.excesses(x)[5], 1.0e-7)
    assert_true(g.audit(x).stable && g.verify(x, 0.0, proof))
    // The rounded subtotal is unchanged; its low part is not.
    x[0] = -next_above(a)
    assert_eq(x[0] + x[2], -a + x[2])
    assert_eq(g.minimal_blockers(x), [5])
    assert_false(g.audit(x).stable || g.verify(x, 0.0, proof))
    x[0] = next_above(-a)
    assert_true(g.excesses(x)[5] < 1.0e-7)
    assert_true(g.audit(x).stable && g.verify(x, 0.0, proof))
  }
}

///|
test "a rebate can make a compensated binary subtotal exact in either order" {
  let v = Array::make(32, 900000.0)
  v[0] = 0.0
  v[7] = 100000.00390615
  v[24] = 100000.1250001
  v[31] = 200000.12890625
  let g = game(Cost, 5, v)
  let proof : Certificate = { groups: [7, 24], weights: [0.5, 0.5], }
  // Half an ulp at 524288, but exactly representable after the rebate.
  let d = 1.0 / 17179869184.0
  let charge = 100000.0 - d
  let rebate = -524287.99609375 + d
  for pair in [[charge, rebate], [rebate, charge]] {
    let x = [524288.0] + pair + [50000.05, 50000.075]
    assert_eq(g.excesses(x)[7], 1.0e-7)
    assert_true(g.audit(x).stable && g.verify(x, 0.0, proof))
  }
}

///|
test "a transfer outside a singleton preserves its last decimal tick" {
  let g = game(Cost, 3, [
    0.0, 4999.999999900006, 20000.0, 20000.0, 20000.0, 20000.0, 15000.0, 20000.0,
  ])
  let proof : Certificate = { groups: [1, 6], weights: [0.5, 0.5], }
  for tail in [[7999.999999999994, 7000.0], [4999.999999999994, 10000.0]] {
    let x = [5000.000000000006] + tail
    let a = g.audit(x)
    assert_eq(a.residual, 0.0)
    assert_eq(a.maximum, 1.0e-7)
    assert_eq(a.tight, [1, 6])
    assert_eq(g.excesses(x)[6], -6.0e-12)
    assert_true(a.stable && a.blockers.is_empty())
    assert_true(g.minimal_blockers(x).is_empty() && g.verify(x, 0.0, proof))
  }
}

///|
test "a transfer outside a singleton preserves a zero bound certificate" {
  let v = Array::make(16, 20000.0)
  v[0] = 0.0
  v[1] = 4999.999999900006
  v[3] = 10000.0
  v[12] = 10000.0
  let g = game(Cost, 4, v)
  let proof : Certificate = { groups: [3, 12], weights: [0.5, 0.5], }
  // The two disjoint caps exhaust the budget; zero is attainable.
  assert_eq(g.audit([4999.0, 5001.0, 5000.0, 5000.0]).maximum, 0.0)
  for tail in [[5000.0, 5000.0], [9999.0, 1.0]] {
    let x = [5000.000000000006, 4999.999999999994] + tail
    let a = g.audit(x)
    assert_eq(a.residual, 0.0)
    assert_eq(a.maximum, 1.0e-7)
    assert_eq(a.tight, [1, 3, 12])
    let gaps = g.excesses(x)
    assert_eq((gaps[3], gaps[12]), (0.0, 0.0))
    assert_true(a.stable && a.blockers.is_empty())
    assert_true(g.minimal_blockers(x).is_empty() && g.verify(x, 0.0, proof))
  }
}

///|
test "outside transfers preserve both sides of a two-member benefit cutoff" {
  let v = Array::make(16, -20000.0)
  v[0] = 0.0
  v[10] = -14000.0
  let proof : Certificate = { groups: [5, 10], weights: [0.5, 0.5], }
  for
    (cap, gap, relaxed) in [
      (-5999.999999900012, 9.9999e-8, -1.0e-12),
      (-5999.999999900011, 1.0e-7, 0.0),
      (-5999.999999900010, 1.00001e-7, 1.0e-12),
    ] {
    v[5] = cap
    let g = game(Benefit, 4, v)
    for (b, d) in [(6999.999999999989, 7000.0), (3999.999999999989, 10000.0)] {
      let x = [-4300.000000000011, -b, -1700.0, -d]
      let a = g.audit(x)
      assert_eq(a.residual, 0.0)
      assert_eq(a.worst, 5)
      assert_eq(a.maximum, gap)
      assert_eq(g.relaxed_gaps(x, 1.0e-7)[5], relaxed)
      assert_eq(a.stable, relaxed <= 0.0)
      assert_eq(g.verify(x, 0.0, proof), a.stable)
      assert_eq(g.minimal_blockers(x), if a.stable { [] } else { [5] })
    }
  }
}

///|
test "outside transfers cannot hide a strict binary excess at pinned caps" {
  let a = 262144.0
  let d = 1.0 / 8589934592.0
  let v = Array::make(8, 600000.0)
  v[0] = 0.0
  v[1] = a + d
  v[6] = a - d
  v[7] = 2.0 * a
  let g = game(Cost, 3, v)
  let proof : Certificate = { groups: [1, 6], weights: [0.5, 0.5], }
  for z in [0.0, 1.0, 3000.0] {
    let x = [a + 860.0 * d, a - 860.0 * d + z, -z]
    let r = g.audit(x)
    assert_eq(r.residual, 0.0)
    assert_eq(r.maximum, 859.0 * d)
    assert_eq(r.blockers, [1])
    assert_false(r.stable || g.verify(x, 0.0, proof))
  }
}
