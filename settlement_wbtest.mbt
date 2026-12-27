///|
test "rounding to whole units takes exit incentives into account" {
  let g = game(Cost, 2, [0.0, 1.75, 3.0, 4.0])
  let s = g.settle([1.7, 2.3], 1.0)
  assert_true(s.units == [1, 3] && s.status.stable)
}

///|
test "rounding supports negative transfers and rejects uneven budgets" {
  let g = game(Benefit, 2, [0.0, -5.0, 0.0, 1.0])
  assert_true(g.settle([-0.7, 1.7], 1.0).units == [-1, 2])
  let r = Ok(g.settle([0.5, 0.5], 0.3)) catch { e => Err(e) }
  guard r is Err(InvalidQuantum) else { fail("quantum") }
}

///|
test "settlement agrees with the audited residual across decimal carry orders" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let v = Array::make(8, 400000.0 * s)
    v[0] = 0.0
    v[7] = 300001.0 * s
    let g = game(kind, 3, v)
    for
      (b, residual) in [
        (0.9000000995, 9.99e-8),
        (0.9000000996, 1.0e-7),
        (0.9000000997, 1.001e-7),
      ] {
      let x = [300000.0, 0.1000000004, b]
      for
        order in [
          [0, 1, 2],
          [0, 2, 1],
          [1, 0, 2],
          [1, 2, 0],
          [2, 0, 1],
          [2, 1, 0],
        ] {
        let target = order.map(i => s * x[i])
        let a = g.audit(target)
        assert_true(a.residual == s * residual)
        let bill = Ok(g.settle(target, 1.0)) catch { e => Err(e) }
        if residual <= 1.0e-7 {
          guard bill is Ok(y) else { fail("balanced target rejected") }
          assert_true(
            a.stable &&
            y.status.stable &&
            y.paid == order.map(i => s * [300000.0, 0.0, 1.0][i]),
          )
        } else {
          assert_false(a.stable)
          guard bill is Err(Unbalanced) else {
            fail("unbalanced target accepted")
          }
        }
      }
    }
  }
}

///|
test "adjacent amounts are open unless the payment really rounds to the input" {
  for q in [1.0, 262144.0] {
    let d = q / 2251799813685248.0
    let g = peak_cost([2.0 * q, 0.0])
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      let r = h.settle(order.map(i => [q + d, q - d][i]), q)
      assert_true(r.status.stable && r.units == order.map(i => [2, 0][i]))
      // Already aligned shares must not be reopened to repair stability.
      assert_true(h.settle([q, q], q).units == [1, 1])
    }
  }
  let g = peak_cost([0.6, 0.0])
  for x in [0.3, 3.0 * 0.1] {
    assert_true(g.settle([x, x], 0.1).units == [3, 3])
  }
}

///|
test "budget divisibility compares the unrounded payment on both sides" {
  let q = 0.100000000001
  for sign in [1.0, -1.0] {
    for i in [-1, 0, 1] {
      let t = (1000000000009.0 + i.to_double() * 1000000.0) / 1.0e7
      let g = game(Cost, 2, [0.0, t * sign, t * sign, t * sign])
      let x = if i == 1 {
        [100000.000001 * sign, 0.0999999 * sign]
      } else {
        [t * sign, 0.0]
      }
      let result = Ok(g.settle(x, q)) catch { e => Err(e) }
      if i > 0 {
        guard result is Err(InvalidQuantum) else {
          fail("product exceeds budget tolerance by one trillionth")
        }
      } else {
        guard result is Ok(b) else {
          fail("product is within budget tolerance")
        }
        assert_true(
          b.units[0] == sign.to_int() * (1000000 + i) && b.units[1] == 0,
        )
      }
    }
  }
}

///|
test "a rounded recurring rate retains the nearer binary bill" {
  let g = game(Cost, 3, [
    0.0, -5882.35294117647, -94117.64705882352, -47058.82352941176, 0.0, 11764.70588235294,
    0.0, 17647.058823529413,
  ])
  let s = g.settle(
    [-4411.764705882353, -69117.64705882352, 91176.47058823529],
    5882.35294117647,
  )
  assert_true(
    s.units == [-1, -11, 15] && s.status.stable == g.audit(s.paid).stable,
  )
}

///|
test "settle must break exact ties by squared distance" {
  let a = 100000.5000000004
  let b = 99999.5000000004
  let g = game(Cost, 2, [0.0, a, b, 600000.0])
  let x = [300000.875, 299999.125]
  let r = g.settle(x, 1.0)
  let p = g.audit([300001.0, 299999.0])
  let q = g.audit([300000.0, 300000.0])
  assert_true(a - b == 1.0 && p.maximum == q.maximum)
  assert_true(r.units == [300001, 299999] && r.squared_distance == 0.03125)
}

///|
test "exact tied surcharge" {
  let g = game(Cost, 2, [0.0, 10.500000000001, 9.500000000001, 20.0])
  let x = [10.1251220703125, 9.8748779296875]
  let r = g.settle(x, 1.0)
  let p = g.audit([11.0, 9.0])
  let q = g.audit([10.0, 10.0])
  assert_true(x[0] + x[1] == 20.0 && g.amount(1) - g.amount(2) == 1.0)
  assert_true(p.maximum == q.maximum)
  assert_true(r.units == [10, 10])
}

///|
test "all three members pay; only a slack price changes" {
  let a = 100000.50000001
  let b = 99999.50000001
  let x = [100000.875, 99999.125, 100000.0]
  let mut ok = true
  for cap in [100001.0, 100001.00048828125] {
    let g = game(Cost, 3, [
      0.0, a, b, 200000.0, cap, 200001.0, 200000.0, 300000.0,
    ])
    let p = g.audit([100001.0, 99999.0, 100000.0])
    let q = g.audit([100000.0, 100000.0, 100000.0])
    let bill = g.settle(x, 1.0)
    // Exactly equal worst positive gaps for the only two admissible bills.
    assert_true(p.maximum == q.maximum)
    assert_true(a - b == 1.0 && 100001.0 - a == 100000.0 - b)
    if bill.units != [100001, 99999, 100000] {
      ok = false
    }
  }
  assert_true(ok)
}

///|
test "a whole unit difference is independent of the number of integer digits" {
  for a in [1000.0, 10000.0, 100000.0] {
    for j in 1..<=48 {
      let x = ((a - 0.5).reinterpret_as_uint64() + j.to_uint64()).reinterpret_as_double()
      let y = x + 1.0
      if y - x != 1.0 {
        continue
      }
      let c = 1.0001220703125
      let g = game(Cost, 3, [0.0, y, x, 2.0 * a, c, 2.0 * a, 2.0 * a, 2.0 * a])
      let bill = g.settle([a + 0.875, a - 0.875, 0.0], 1.0)
      assert_true(bill.units == [a.to_int() + 1, a.to_int() - 1, 0])
      let h = game(Cost, 3, [0.0, c, x, y, x, y, 2.0 * a + c, 2.0 * a - 1.0])
      let t = h.weighted_split([1.0, 1.0, 1.0])
      assert_true(t == [0.0, a - 0.5, a - 0.5])
    }
  }
}

///|
test "one exact unit difference, two decimal lengths" {
  let q = 1.0009765625
  let g = game(Cost, 2, [0.0, 10.3009765625, 9.3, 20.01953125])
  let x = [10.1348876953125, 9.8846435546875]
  let r = g.settle(x, q)
  let p = g.audit([11.0 * q, 9.0 * q])
  let s = g.audit([10.0 * q, 10.0 * q])
  assert_true(
    g.amount(1) - g.amount(2) == q &&
    g.total() == 20.0 * q &&
    x[0] + x[1] == g.total(),
  )

  assert_true(p.maximum == s.maximum && r.units == [10, 10])
}

///|
test "literal target and price: both binary and decimal are exact ties" {
  let q = 1.0000000048
  let a = 1.5000000072
  let b = 0.5000000024
  let g = game(Cost, 2, [0.0, a, b, 2.0000000096])
  let x = [1.9998779392875, 0.0001220703125]
  assert_true(
    a - b == q && a + b == 2.0 * q && 2.0 * q - a == q - b && q - b == b,
  )
  assert_true(x[0] + x[1] == g.total() && g.total() - x[0] == x[1])
  let p = g.audit([2.0 * q, 0.0])
  let r = g.audit([q, q])
  assert_true(p.maximum == r.maximum && p.maximum == b)
  let bill = g.settle(x, q)

  assert_true(bill.units == [2, 0])
}

///|
test "whole rate offsets do not create marginal charges or break price ties" {
  for x in [9.3, 999.3, 99999.3] {
    for k in [10, 13, 17, 25, 30] {
      let d = 1.0 / (1UL << k).to_double()
      let q = 1.0 + d
      let a = x + q
      let u = x.floor() + 1.0
      let z = 2.0 * u * q
      assert_true(a - x == q && a - q == x)
      let g = game(Cost, 2, [0.0, a, x, z])
      let b = g.settle([(u + 0.125) * q, (u - 0.125) * q], q)
      assert_true(
        g.audit([u * q, u * q]).maximum ==
        g.audit([(u + 1.0) * q, (u - 1.0) * q]).maximum,
      )
      assert_true(b.units == [u.to_int(), u.to_int()])
      let c = 2.0001220703125
      let top = 2.0 * u - 1.0
      let last = top + c + q
      assert_true(last - top == c + q)
      let h = game(Cost, 3, [0.0, c, x, a, x, a, last, top])
      let w = h.weighted_split([1.0, 1.0, 1.0])
      assert_true(w == [0.0, u - 0.5, u - 0.5])
    }
  }
}

///|
test "a strict trillionth in a price comparison takes priority over distance" {
  let a = 50000.2000000001
  let b = 2.200000000099
  let q = 0.3
  // 166660 * q - a + b is -1 trillionth, also negative in binary.
  assert_true(wide_product(166660.0, q).add(-a).add(b).value() < 0.0)
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, s * a, s * b, s * 50003.1])
    for t in [0.64, 0.46] {
      let r = g.settle([s * (50000.0 + t), s * (3.1 - t)], q)
      assert_true(r.units == [s.to_int() * 166669, s.to_int() * 8])
    }
  }
}

///|
test "unambiguously dominated two-member bill" {
  let x = 99999.50000003
  let y = 100000.50000003
  let q = 1.000000000003
  assert_true(y - x == 1.0 && q > 1.0)
  let g = game(Cost, 2, [0.0, x, y, 200000.0000006])
  let t = [99999.75, 100000.2500006]
  let b = g.settle(t, q)
  assert_true(b.squared_distance < 0.126)

  assert_true(b.units == [100000, 100000])
}

///|
test "only distance breaks a tie for two large bills" {
  let x = 99999.50000003
  let y = 100000.50000003
  let q = 1.000000000003
  let g = game(Cost, 3, [
    0.0, 150000.0, 150000.0, 220000.0, 1.0, 150000.0, 150000.0, 200000.0000006,
  ])
  let t = [x, y, 0.00000054]
  let b = g.settle(t, q)

  assert_true(b.units == [100000, 100000, 0])
}

///|
test "irrelevant quote cannot invalidate a rate" {
  let q = 75000.00000024
  let w = 225000.00000082
  // decimal w - 3*q = 1e-7 inclusive, exact binary 9.998620953410864e-8
  for price in [33.0, 100.0 / 3.0] {
    let g = game(Cost, 2, [0.0, 500000.0, price, w])
    assert_true(g.audit([w, 0.0]).stable)

    let b = g.settle([w, 0.0], q)

    assert_true(b.units == [3, 0])
  }
}

///|
test "across a tick boundary a strict rate increment wins over a whole unit gap" {
  let x = 225179.5000000004
  let y = 225180.5000000004
  let q = 1.000000000005
  let t = [225179.75, 225180.2500022518]
  let g = game(Cost, 2, [0.0, x, y, 450360.0000022518])
  assert_true(y - x == 1.0 && q > 1.0)
  let bill = g.settle(t, q)
  assert_true(bill.units == [225180, 225180])
}

///|
test "equal stable bills compare the full target difference across tick boundaries" {
  let t = [225179.5000000004, 225180.5000000004, 0.000002251]
  let g = game(Cost, 3, [
    0.0, 300000.0, 300000.0, 450360.0000022518, 1.0, 300001.0, 300001.0, 450360.0000022518,
  ])
  let b = g.settle(t, 1.000000000005)
  assert_true(b.status.stable && b.units == [225180, 225180, 0])
}

///|
test "a strict improvement at the upper tick range must decide the bill" {
  let a = 500001.1000000001
  let b = 3.100000000097
  let q = 0.3
  let g = game(Cost, 2, [0.0, a, b, 500004.9])
  let r = g.settle([500001.54, 3.36], q)
  assert_true(500001.6 - a < 3.6 - b)
  assert_true(r.units == [1666672, 11])
}

///|
test "a high rate cannot be reassigned by rounding one price independently" {
  let a = 500002.1000000002
  let b = 0.600000000203
  let q = 100000.3
  let g = game(Cost, 2, [0.0, a, b, 600001.8])
  let r = g.settle([520001.56, 80000.24], q)
  assert_true(600001.8 - a > q - b)
  assert_true(r.units == [5, 1])
}

///|
test "a slack third price must not reverse a strict cent decision" {
  let x = 225179.9813684752
  let y = 225179.9913684752
  for loose in [33.0, 100.0 / 3.0] {
    let h = game(Cost, 3, [
      0.0, x, y, 500000.0, loose, 550000.0, 550000.0, 450359.98,
    ])
    let s = h.settle([225179.982, 225179.998, 0.0], 0.01)
    assert_true(s.units == [22517998, 22518000, 0])
  }
}

///|
test "divisibility is inclusive at a high-precision total despite a recurring quote" {
  let q = 75061.0000000003
  let w = 225183.0000001009
  for price in [33.0, 100.0 / 3.0] {
    let g = game(Cost, 2, [0.0, 500000.0, price, w])
    assert_true(g.settle([w, 0.0], q).units == [3, 0])
  }
}

///|
test "a binary unit shift across a power of two preserves the strict rate increment" {
  let x = 16383.500000000018
  let y = 16384.50000000002
  let q = 1.000000000001
  let z = 32768.0 * q
  assert_true(y - x == 1.0 && q > 1.0)
  // Moving one unit from the first to the second raises the worst excess
  // by q - (y - x). Both allocations would otherwise be admissible.
  for order in [[0, 1], [1, 0]] {
    let g = game(Cost, 2, [0.0, x, y, z]).restrict(order)
    let t = [16383.75, z - 16383.75]
    assert_true(g.settle(order.map(i => t[i]), q).units == [16384, 16384])
  }
}

///|
test "distance ranking preserves a binary unit shift between two open targets" {
  let x = 16383.500000000018
  let y = 16384.50000000002
  let q = 1.000000000001
  let z = 32768.0 * q
  let g = game(Cost, 3, [0.0, z, z, z, z, z, z, z])
  let s = g.settle([x, y, z - x - y], q)
  assert_true(s.status.stable && s.units == [16384, 16384, 0])
}

///|
test "large billing rates cannot reverse two long price offsets" {
  // 7q - (a - b) is positive in both decimal and binary. Charging
  // the eighth unit to the first member increases the worst excess.
  let a = 800001.7000000004
  let b = 99999.60000000041
  let q = 100000.3
  for sign in [1, -1] {
    let s = sign.to_double()
    for order in [[0, 1], [1, 0]] {
      let g = game(if sign > 0 { Cost } else { Benefit }, 2, [
        0.0,
        a * s,
        b * s,
        800002.4 * s,
      ]).restrict(order)
      let r = g.settle(order.map(i => [720002.16, 80000.24][i] * s), q)
      assert_true(r.units == order.map(i => [7, 1][i] * sign))
      assert_true(
        r.status.maximum <=
        g.audit(order.map(i => [700002.1, 100000.3][i] * s)).maximum,
      )
    }
  }
}

///|
test "divisibility cannot mix a long rate with an unscaled budget" {
  let q = 1412.637324231861
  // 431 * q = 608846.686743932091. The gap is 0.000000100009.
  for s in [1.0, -1.0] {
    let w = 608846.6867440321 * s
    let g = game(Cost, 2, [0.0, 700000.0, 100.0, w])
    let r = Ok(g.settle([w, 0.0], q)) catch { e => Err(e) }
    guard r is Err(InvalidQuantum) else { fail("indivisible budget accepted") }
    let v = 608846.686744032 * s
    assert_true(
      game(Cost, 2, [0.0, 700000.0, 100.0, v]).settle([v, 0.0], q).units ==
      [431 * s.to_int(), 0],
    )
  }
}

///|
test "a long unit rate and two shorter quotes cannot switch the payer" {
  // The first cap exceeds n times the unit price by more than the second
  // cap. Both the exact decimal and the supplied binary inputs agree.
  for
    (q, n, a, b) in [
      (65535.99999999996, 3, 196607.9999999999, 1.0e-11),
      (8192.000000000005, 13, 106496.0000000001, 3.0e-11),
    ] {
    let z = (n + 1).to_double() * q
    let g = game(Cost, 2, [0.0, a, b, z])
    for f in [0.25, 0.75] {
      let x = (n.to_double() + f) * q
      assert_true(g.settle([x, z - x], q).units == [n + 1, 0])
    }
  }
}

///|
test "a recurring price does not let just one offset switch to decimal ticks" {
  // a - b > n*q for both the exact rational rate and the supplied Double.
  for
    (q, n, a, b) in [
      (1.0 / 3.0, 2, 0.75000000006, 0.08333333339333333),
      (700.0 / 9.0, 5, 420.00000000001, 31.11111111112111),
    ] {
    let z = (n + 1).to_double() * q
    let g = game(Cost, 2, [0.0, a, b, z])
    for f in [0.25, 0.75] {
      let x = (n.to_double() + f) * q
      assert_true(g.settle([x, z - x], q).units == [n + 1, 0])
    }
  }
}

///|
test "whole tariff shift at a recurring invoice rate" {
  let x = 187500.0000000003
  let y = 312500.0000000003
  assert_true(y - x == 125000.0)
  let g = game(Cost, 2, [0.0, x, y, 500000.0])
  let q = 125000.0 / 3.0
  let r = g.settle([175000.0, 325000.0], q)
  assert_true(r.squared_distance < 140000000.0)
  assert_true(r.units == [4, 8])
  assert_true(g.settle([200000.0, 300000.0], q).units == [5, 7])
}

///|
test "nondivisible invoice must be rejected" {
  let w = 301000.0000001001
  let q = 1000.0000000000003
  let g = game(Cost, 2, [0.0, 500000.0, 33.0, w])
  let invalid = try {
    ignore(g.settle([w, 0.0], q))
    false
  } catch {
    InvalidQuantum => true
    _ => false
  }
  assert_true(invalid)
}

///|
test "divisible invoice must be accepted" {
  let w = 301000.0000001034
  let q = 1000.0000000000113
  let g = game(Cost, 2, [0.0, 500000.0, 33.0, w])
  let b = g.settle([w, 0.0], q)
  assert_true(b.units == [301, 0])
}

///|
test "rounding the ten-unit product must not tie two strict excesses" {
  let prices = [0.0, 720000.7000000001, 119999.70000000007, 780001.3]
  let target = [672001.12, 108000.18]
  let g = game(Cost, 2, prices)
  for order in [[0, 1], [1, 0]] {
    let b = g.restrict(order).settle(order.map(i => target[i]), 60000.1)
    assert_true(b.units == order.map(i => [12, 1][i]))
    assert_true(b.status.maximum < g.audit([660001.1, 120000.2]).maximum)
  }
}

///|
test "unrelated caps cannot break a decimal tariff tie" {
  for cap in [900000.0, 910000.0, 1000000.0 / 3.0] {
    let g = game(Cost, 3, [
      0.0, 550000.5000000007, 250000.0000000007, 840001.4, cap, 850000.0, 850000.0,
      840001.4,
    ])
    let b = g.settle([552000.92, 288000.48, 0.0], 60000.1)
    assert_true(b.units == [9, 5, 0])
  }
}

///|
test "lifting the rate alone cannot create a tie between off-grid prices" {
  for
    (a, b, q, w, x, y, n) in [
      (
        604001.1700000002, 4000.1700000001583, 60000.1, 660001.1, 612001.02, 48000.08,
        11,
      ),
      (
        601001.0000000005, 1000.0000000004657, 60000.1, 660001.1, 612001.02, 48000.08,
        11,
      ),
      (
        600001.1000000001, 0.10000000009313226, 60000.1, 660001.1, 612001.02, 48000.08,
        11,
      ),
      (0.7900000000000001, 0.29000000000000015, 0.1, 1.0, 0.78, 0.22, 7),
    ] {
    for s in [1, -1] {
      let sign = s.to_double()
      let g = game(if s == 1 { Cost } else { Benefit }, 2, [
        0.0,
        a * sign,
        b * sign,
        w * sign,
      ])
      for order in [[0, 1], [1, 0]] {
        let paid = g.restrict(order).settle(order.map(i => [x, y][i] * sign), q)
        assert_true(paid.units[order[0]] == s * n)
      }
    }
  }
}

///|
test "identical dyadic offsets cannot break a whole decimal tariff tie" {
  for d in [0.0, 1.0 / 2048.0, 1.0 / 8192.0] {
    let g = game(Cost, 2, [0.0, 100000.0 + d, 4999.0 + d, 180501.9])
    let b = g.settle([140601.48, 39900.42], 9500.1)
    assert_true(b.units == [15, 4])
    assert_true(g.settle([134901.42, 45600.48], 9500.1).units == [14, 5])
  }
}

///|
test "a coincidental long fraction must not break a strict price comparison" {
  let g = game(Cost, 2, [0.0, 637171.6509888886, 37170.65098888858, 660001.1])
  let b = g.settle([612001.02, 48000.08], 60000.1)
  assert_true(b.units == [11, 0])
  assert_true(b.status.maximum < g.audit([600001.0, 60000.1]).maximum)
}

///|
test "tariff ties preserve a common fine offset beyond the single tick range" {
  for k in 20..<=34 {
    let d = 1.0 / (1UL << k).to_double()
    let g = game(Cost, 2, [0.0, 235001.0 + d, 140000.0 + d, 465504.9])
    let b = g.settle([283102.98, 182401.92], 9500.1)
    assert_true(b.units == [30, 19])
    assert_true(g.settle([277402.92, 188101.98], 9500.1).units == [29, 20])
  }
}

///|
test "exact tariff differences survive common sub-tick binary offsets" {
  for k in 20..<=39 {
    let d = 1.0 / (1UL << k).to_double()
    let g = game(Cost, 2, [0.0, 3.0 + d, 2.0 + d, 6.9])
    assert_true(g.settle([3.98, 2.92], 0.1).units == [40, 29])
    assert_true(g.settle([3.92, 2.98], 0.1).units == [39, 30])
  }
}

///|
test "round-tripping recurring offsets keep equal tariff gaps tied" {
  let d = 4.0 / 7.0
  let g = game(Cost, 2, [0.0, 3.0 + d, 2.0 + d, 6.9])
  assert_true(g.settle([3.98, 2.92], 0.1).units == [40, 29])
  assert_true(g.settle([3.92, 2.98], 0.1).units == [39, 30])
}

///|
test "whole unit translations keep small fractional price gaps tied" {
  for d in [1.0 / 7.0, 1.0 / 2097152.0] {
    let g = game(Cost, 2, [0.0, 2.0 + d, 1.0 + d, 4.9])
    assert_true(g.audit([3.0, 1.9]).maximum == g.audit([2.9, 2.0]).maximum)
    assert_true(g.settle([2.98, 1.92], 0.1).units == [30, 19])
    assert_true(g.settle([2.92, 1.98], 0.1).units == [29, 20])
  }
}

///|
test "equal unit gaps across a binary exponent boundary are billed by distance" {
  for b in [1.7320508075688772, 1.0 + 7.0 / 15.0] {
    let g = game(Cost, 2, [0.0, b + 1.0, b, 4.9])
    assert_true(g.settle([2.98, 1.92], 0.1).units == [30, 19])
    assert_true(g.settle([2.92, 1.98], 0.1).units == [29, 20])
  }
}

///|
test "a small exact offset is shared across five decimal service units" {
  let r = 1.0 / 2097152.0
  let h = game(Cost, 2, [0.0, 5000.5 + r, r, 6000.6])
  assert_true(h.settle([5900.59, 100.01], 1000.1).units == [6, 0])
}

///|
test "billing offsets kept as short binary ticks at larger rates" {
  for q in [1000.1, 10000.1, 100000.1] {
    let d = 1.0 / 2097152.0
    let step = payment(5.0, q, 10.0)
    let g = game(Cost, 2, [0.0, step + d, d, payment(6.0, q, 10.0)])
    assert_true(step + d - step == d)
    assert_true(g.settle([step + 0.8 * q, 0.2 * q], q).units == [6, 0])
    assert_true(g.settle([step + 0.2 * q, 0.8 * q], q).units == [5, 1])
  }
}

///|
test "exactly translated payment gaps decide half-unit ties by distance" {
  for b in [1.7320508075688772, 1.0 + 6.0 / 7.0] {
    let g = game(Cost, 2, [0.0, b + 0.5, b, 4.4])
    assert_true(g.audit([2.5, 1.9]).maximum == g.audit([2.4, 2.0]).maximum)
    assert_true(g.settle([2.48, 1.92], 0.1).units == [25, 19])
    assert_true(g.settle([2.42, 1.98], 0.1).units == [24, 20])
  }
}

///|
test "exact dyadic base on each side of a high billing rate" {
  let r = 1.0 / 2097152.0
  let g = game(Cost, 2, [0.0, 11002.0 + r, 1000.0 + r, 12002.4])
  assert_true(g.settle([11802.36, 200.04], 2000.4).units == [6, 0])
}

///|
test "a common half-unit offset survives independently rounded payments" {
  let b = 1.7320508075688772
  let g = game(Cost, 2, [0.0, b + 0.5, b, 4.0])
  assert_true(g.settle([2.28, 1.72], 0.1).units == [23, 17])
  assert_true(g.settle([2.22, 1.78], 0.1).units == [22, 18])
}

///|
test "five equal tariff increments with a common high precision binary price" {
  let r = 1.0 / 1073741824.0
  let g = game(Cost, 2, [0.0, 51001.0 + r, 1000.0 + r, 60001.2])
  assert_true(g.settle([60000.0, 1.2], 10000.2).units == [6, 0])
  assert_true(g.settle([50002.0, 9999.2], 10000.2).units == [5, 1])
}

///|
test "a rounded binary product cannot hide a one-tick tariff deficit" {
  let q = 2000.1
  let cap = 6000.299999999999
  assert_true(cap == 3.0 * q && cap < 6000.3)
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, s * cap, s * q, s * 6000.3])
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      for x in [[6000.0, 0.3], [cap, 1.0e-12]] {
        let b = h.settle(order.map(i => x[i] * s), q)
        assert_true(
          b.units == order.map(i => [2, 1][i] * s.to_int()) &&
          b.status.maximum == 0.0,
        )
      }
      let a = h.settle(order.map(i => [6000.3, 0.0][i] * s), q)
      assert_true(a.units == order.map(i => [3, 0][i] * s.to_int()))
    }
  }
}

///|
test "a binary product can exactly equal the tick below the decimal bill" {
  for
    (q, n, w) in [
      (1100.1, 6, 6600.6),
      (1100.12, 5, 5500.6),
      (1100.12, 6, 6600.72),
    ] {
    let cap = n.to_double() * q
    assert_true(
      wide_product(n.to_double(), q).add(-cap).value() == 0.0 && cap < w,
    )
    for (kind, s) in [(Cost, 1), (Benefit, -1)] {
      let f = s.to_double()
      let g = game(kind, 2, [0.0, cap * f, q * f, w * f])
      let b = g.settle([(w - 0.2) * f, 0.2 * f], q)
      assert_true(b.units == [(n - 1) * s, s] && b.status.maximum == 0.0)
    }
  }
}

///|
test "a recoverable fraction cannot lock a distinct decimal payment" {
  let q = 20000.000546875
  let p = 40000.00109375
  let g = game(Cost, 2, [0.0, p, p, 80000.0021875])
  let b = g.settle([60000.00164062499, 20000.00054687501], q)
  assert_true(b.units == [2, 2] && b.status.stable && b.status.maximum == 0.0)
}

///|
test "a competing fraction must not reduce a three-unit decimal payment" {
  let q = 2576.341917503653
  let g = game(Cost, 2, [0.0, 7729.025752510958, q, 7729.025752510959])
  let b = g.settle([6700.0, 1029.025752510959], q)
  assert_true(
    b.units == [2, 1] && b.status.maximum == 0.0 && b.status.residual == 0.0,
  )
}

///|
test "independent ticks preserve an open payment outside a common grid" {
  let g = game(Cost, 2, [0.0, 38000.0, 26000.0, 63000.00000000036])
  let b = g.settle([42000.00000000023, 21000.00000000013], 4200.000000000024)
  assert_true(b.units == [9, 6] && b.status.stable)
}

///|
test "a recurring approximation cannot consume a full tick of payment" {
  let q = 2100.175648702595
  let w = 6300.526946107785
  let cap = 6300.526946107784
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 2, [0.0, cap * f, q * f, w * f])
    for order in [[0, 1], [1, 0]] {
      let b = g
        .restrict(order)
        .settle(order.map(i => [6300.0, 0.526946107785][i] * f), q)
      assert_true(b.units == order.map(i => [2, 1][i] * sign))
      assert_true(b.status.maximum == 0.0 && b.status.residual == 0.0)
    }
  }
}

///|
test "a recurring approximation cannot freeze an open target" {
  let q = 2026.857142857143
  let p = 4053.714285714286
  let g = game(Cost, 2, [0.0, p, p, 8107.428571428572])
  for order in [[0, 1], [1, 0]] {
    let b = g
      .restrict(order)
      .settle(order.map(i => [6080.571428571428, 2026.857142857144][i]), q)
    assert_true(b.units == [2, 2] && b.paid == [p, p] && b.status.stable)
  }
}

///|
test "individually resolvable prices straddling the stability cutoff decide the bill" {
  for (kind, f) in [(Cost, 1.0), (Benefit, -1.0)] {
    let g = game(kind, 2, [
      0.0,
      f * 6000.129999899999,
      f * 500000.1299999,
      f * 506000.25,
    ])
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      let b = h.settle(order.map(i => f * [6000.121, 500000.129][i]), 0.01)
      assert_eq(b.paid, order.map(i => f * [6000.12, 500000.13][i]))
      assert_true(b.status.stable && b.status.maximum == 1.0e-7)
      assert_true(!h.audit(order.map(i => f * [6000.13, 500000.12][i])).stable)
    }
  }
}

///|
test "the closest signed bill is independent of a slack cap's tick range" {
  let target = [8180.025000000001, -8173.025000000001]
  // Each share is one decimal tick past its midpoint, in opposite directions.
  for cap in [8500.0, 9500.0] {
    let g = game(Cost, 2, [0.0, cap, 8500.0, 7.0])
    assert_true(g.audit([8180.06, -8173.06]).stable)
    assert_true(g.audit([8179.99, -8172.99]).stable)
    let bill = g.settle(target, 0.07)
    assert_eq(bill.units, [116858, -116758])
    assert_true(bill.status.stable)
  }
}

///|
test "a slack cap cannot reverse a one-tick distance advantage on positive charges" {
  let target = [8174.985000000001, 7.035, 69.999999999999]
  // The first remainder exceeds the second by one tick. The third share
  // rounds up in both bills.
  for cap in [1000.0, 9500.0] {
    let g = game(Cost, 3, [
      0.0, 8500.0, cap, 8800.0, 1100.0, 8800.0, 2000.0, 8252.02,
    ])
    assert_true(g.audit([8175.02, 7.0, 70.0]).stable)
    assert_true(g.audit([8174.95, 7.07, 70.0]).stable)
    let bill = g.settle(target, 0.07)
    assert_eq(bill.units, [116786, 100, 1000])
    assert_true(bill.status.stable)
  }
}

///|
test "large payments leave both sides of a decimal midpoint distinct" {
  // At the third share's magnitude a Double cannot distinguish consecutive
  // trillionths. Exercise both fixed and open payments at that scale.
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let caps = Array::make(16, f * 25000.0)
    caps[0] = 0.0
    caps[15] = f * 14014.0
    let g = game(kind, 4, caps)
    for
      (a, b, first) in [
        (7000.070000000001, -6986.070000000001, 50001),
        (7000.069999999999, -6986.069999999999, 50000),
      ] {
      let expected = [first, 100 - first, 100000, 0]
      for
        target in [[a, b, 14000.0, 0.0], [a, b, 13999.9999999999, 0.0000000001]] {
        for order in [[0, 1, 2, 3], [1, 2, 3, 0]] {
          let bill = g
            .restrict(order)
            .settle(order.map(i => f * target[i]), 0.14)
          assert_eq(bill.units, order.map(i => sign * expected[i]))
          assert_true(bill.status.stable)
        }
      }
    }
  }
}

///|
test "a one-tick distance advantage survives a long decimal rate" {
  let q = 1025.000000000069
  let total = 7175.000000000483
  let g = game(Cost, 2, [0.0, 8000.0, 8000.0, total])
  let left = [6150.000000000414, q]
  let right = [total, 0.0]
  assert_true(g.audit(left).stable && g.audit(right).stable)
  // The two remainders differ by exactly one trillionth in either direction.
  for order in [[0, 1], [1, 0]] {
    let h = g.restrict(order)
    let a = h.settle(
      order.map(i => [6662.500000000448, 512.500000000035][i]),
      q,
    )
    let b = h.settle(
      order.map(i => [6662.500000000449, 512.500000000034][i]),
      q,
    )
    assert_eq(a.units, order.map(i => [6, 1][i]))
    assert_eq(b.units, order.map(i => [7, 0][i]))
    assert_eq(a.paid, order.map(i => left[i]))
    assert_eq(b.paid, order.map(i => right[i]))
  }
}

///|
test "unchanged open payments cannot reverse a one-tick distance advantage" {
  let caps = Array::make(16, 8252.02)
  caps[0] = 0.0
  let g = game(Cost, 4, caps)
  for tail in [[35.001, 34.998999999999], [35.0010000000005, 34.9989999999985]] {
    let b = g.settle([8174.985000000001, 7.035] + tail, 0.07)
    assert_eq(b.units, [116786, 100, 500, 500])
    assert_eq(b.paid, [8175.02, 7.0, 35.0, 35.0])
    assert_true(b.status.stable)
  }
}

///|
test "distinct adjacent ticks can survive even when the spacing exceeds a tick" {
  // Both neighbours of the first share decode to different Doubles. Its
  // remainder is one tick larger, despite the opposite binary product order.
  let q = 0.001954463607
  let total = 8942.114665263789
  let t = [8942.113688031981, 0.000977231798, 0.00000000001]
  let caps = Array::make(8, total)
  caps[0] = 0.0
  let g = game(Cost, 3, caps)
  assert_eq(g.settle(t, q).units, [4575227, 0, 0])
}

///|
test "off-grid competitors cannot change the distance order between bills" {
  // Six stable bills choose two upward steps. The first three remainders
  // differ from half a step by +1e-12, 0, and -1e-13. Switching
  // between decimal and binary products per pair gives a three-way cycle.
  let target = [8174.985000000001, 7.035, 7.0349999999999, 34.9649999999991]
  let expected = [116786, 101, 100, 499]
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let caps = Array::make(16, f * 8224.02)
    caps[0] = 0.0
    let g = game(kind, 4, caps)
    for order in [[0, 1, 2, 3], [2, 0, 1, 3], [1, 2, 0, 3]] {
      let b = g.settle(order.map(i => f * target[i]), 0.07)
      assert_eq(b.units, order.map(i => sign * expected[i]))
      assert_true(b.status.stable)
    }
  }
}

///|
test "the common squared charge cannot absorb a small target difference" {
  // The two zero caps force the single charge onto one of the first two
  // members. Their upward costs differ by 2*q*u, not by the common q^2.
  let caps = Array::make(32, 0.07)
  caps[0] = 0.0
  caps[4] = 0.0
  caps[8] = 0.0
  let g = game(Cost, 5, caps)
  for u in [1.0e-36, 1UL.reinterpret_as_double()] {
    let t = [u, 2.0 * u, 0.035, 0.035, -3.0 * u]
    assert_eq(g.settle(t, 0.07).units, [0, 1, 0, 0, 0])
  }
}

///|
test "a round-tripping cycle must not hide a strictly smaller excess" {
  let q = 1024.142857142857
  let a = 6144.857142757142
  let b = -1024.142857242858
  // Only [6,-2] and [5,-1] meet the budget. In trillionths the posted
  // prices differ by 7169, but seven units cost one tick less. The
  // supplied binary numbers agree on the strict order: split 6q into
  // powers of two so each subtraction between nearby values is exact.
  let rate = 1024142857142857L
  assert_eq(6L * rate - 6144857142757142L, 100000L)
  assert_eq(-rate + 1024142857242858L, 100001L)
  assert_true(2.0 * q - (a - 4.0 * q) < -q - b)
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 2, [0.0, a, b, 4096.571428571428].map(x => f * x))
    let target = [5200.0, -1103.428571428572]
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      let bill = h.settle(order.map(i => f * target[i]), q)
      assert_eq(bill.units, order.map(i => sign * [6, -2][i]))
      assert_true(bill.status.stable && bill.status.residual == 0.0)
      assert_eq(bill.status.maximum, 1.0e-7)
      assert_true(
        !h.audit(order.map(i => f * [5120.714285714285, -q][i])).stable,
      )
    }
  }
}

///|
test "a third competing excess cannot make a tariff tie depend on member order" {
  // Exactly one member rounds up from [5,-2,-1]. Pair caps are slack.
  // The three possible maxima are 100000, 100001 and 100001 ticks;
  // treating the first two as a cycle would give A=B, B=C, A<C.
  let q = 1024.142857142857
  let values = [
    0.0, 6144.857142757142, -1024.142857242858, 8000.0, -1.00001e-7, 8000.0, 8000.0,
    3072.428571428571,
  ]
  let target = [5300.0, -1800.0, -427.571428571429]
  let expected = [6, -2, -1]
  let orders = [
    [0, 1, 2],
    [1, 2, 0],
    [2, 0, 1],
    [1, 0, 2],
    [2, 1, 0],
    [0, 2, 1],
  ]
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 3, values.map(x => f * x))
    for order in orders {
      let bill = g.restrict(order).settle(order.map(i => f * target[i]), q)
      assert_eq(bill.units, order.map(i => sign * expected[i]))
      assert_true(bill.status.stable && bill.status.residual == 0.0)
      assert_eq(bill.status.maximum, 1.0e-7)
    }
  }
}

///|
test "a resolved decimal rate outranks a whole-cycle match even at short caps" {
  // Seven decimal units are one tick below 7169. The short caps do not
  // erase that tick, even away from the stability boundary.
  let q = 7169.0 / 7.0
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    for order in [[0, 1], [1, 0]] {
      for
        (a, x, first) in [
          (7168.85, 6.25, 7),
          (7168.85, 6.75, 7),
          (7168.850000000001, 6.25, 7),
          (7168.849999999998, 6.75, 6),
        ] {
        let g = game(kind, 2, [0.0, a, -0.15, 6.0 * q].map(v => f * v))
        let t = [x * q, (6.0 - x) * q]
        let bill = g.restrict(order).settle(order.map(i => f * t[i]), q)
        assert_eq(bill.units, order.map(i => sign * [first, 6 - first][i]))
      }
    }
  }
}

///|
test "a cycle cannot split a posted tie with a third candidate" {
  // Even with two short quotes, the proposed cycle would tie A to B
  // but exclude C. At the posted rate A is one tick below BOTH B and C.
  let q = 7169.0 / 7.0
  let v = [
    0.0,
    7168.85,
    -0.15,
    8000.0,
    1023.992857142857,
    8000.0,
    8000.0,
    6.0 * q,
  ]
  let t = [6.125 * q, -0.25 * q, 0.125 * q]
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 3, v.map(x => f * x))
    for
      order in [
        [0, 1, 2],
        [1, 2, 0],
        [2, 0, 1],
        [1, 0, 2],
        [2, 1, 0],
        [0, 2, 1],
      ] {
      let bill = g.restrict(order).settle(order.map(i => f * t[i]), q)
      assert_eq(bill.units, order.map(i => sign * [7, -1, 0][i]))
    }
  }
}

///|
test "a one-tick overcharge at a short cap must not win on distance" {
  let q = 1024.857142857143
  let total = 6149.142857142858
  let target = [7000.0, -850.857142857142]
  // In trillionths, the first excess at [7,-1] exceeds the second at
  // [6,0] by exactly one. Check the returned payments independently.
  assert_eq(7L * 1024857142857143L - 7173999999900000L, 100001L)
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 2, [0.0, 7173.9999999, -1.0e-7, total].map(x => f * x))
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      let other = h.audit(order.map(i => f * [7174.000000000001, -q][i]))
      assert_true(!other.stable && other.maximum == 1.00001e-7)
      let bill = h.settle(order.map(i => f * target[i]), q)
      assert_eq(bill.units, order.map(i => sign * [6, 0][i]))
      assert_eq(bill.paid, order.map(i => f * [total, 0.0][i]))
      assert_true(bill.status.stable && bill.status.maximum == 1.0e-7)
    }
  }
}

///|
test "whole-cycle prices above the common tick range preserve a strict excess" {
  // The best bill rounds the first target down. An ideal rational tariff
  // would instead send the choice to distance and round it up.
  for
    (q, total, cap, x, y, units) in [
      (
        4105.666666666667, 8211.333333333334, 12316.9999999, 12316.900000000001,
        -4105.566666666667, 2,
      ),
      (
        1417.909090909091, 14179.09090909091, 15596.9999999, 15596.900000000001,
        -1417.809090909091, 10,
      ),
      (
        5092.434782608696, 112033.56521739131, 117125.9999999, 117125.90000000001,
        -5092.334782608696, 22,
      ),
      (
        7150.42718446602, 729343.5728155341, 736493.9999999, 736493.9, -7150.32718446602,
        102,
      ),
    ] {
    for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
      let f = sign.to_double()
      let g = game(kind, 2, [0.0, cap, -1.0e-7, total].map(v => f * v))
      for order in [[0, 1], [1, 0]] {
        let bill = g.restrict(order).settle(order.map(i => f * [x, y][i]), q)
        assert_eq(bill.units, order.map(i => sign * [units, 0][i]))
        assert_true(bill.status.stable && bill.status.maximum == 1.0e-7)
      }
    }
  }
}

///|
test "a fractional period can still have a terminating price" {
  // 72163 / 54 also rounds to q. At 27 units its half period is
  // finite, but 27 * q is 36081.500000000004 on the posted grid.
  let q = 1336.351851851852
  let t = [35914.45601851852, -37250.80787037037]
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    for (a, b) in [(36081.4999999, -36081.5000001), (36081.35, -36081.65)] {
      let g = game(kind, 2, [0.0, a, b, -q].map(x => f * x))
      for order in [[0, 1], [1, 0]] {
        let bill = g.restrict(order).settle(order.map(i => f * t[i]), q)
        assert_eq(bill.units, order.map(i => sign * [26, -27][i]))
        assert_eq(bill.status.stable, a == 36081.4999999)
      }
    }
  }
}

///|
test "a translated recurring tie cannot span the stability cutoff" {
  // Unit counts 226 and -1653 differ by the full period of 610831/1879.
  // Posted excesses in trillionths: 99938 at 226, 100011 at -1653.
  let q = 325.083022884513
  let v = [0.0, 73468.7631718, -537362.2368282, -464218.55667908455]
  let t = [73184.31552687599, -537402.8722059606]
  for (kind, sign) in [(Cost, 1), (Benefit, -1)] {
    let f = sign.to_double()
    let g = game(kind, 2, v.map(x => x * f))
    for order in [[0, 1], [1, 0]] {
      let h = g.restrict(order)
      let bill = h.settle(order.map(i => f * t[i]), q)
      assert_eq(bill.units, order.map(i => sign * [226, -1654][i]))
      assert_true(bill.status.stable)
    }
  }
}

///|
test "an already paid relay cannot break a tie on the shared edge price" {
  // The two maximum overcharges are both 1 - 5/7. The candidate
  // charging the second member has squared loss 1/8 instead of 9/8.
  let x = 5.0 / 7.0
  for (first, expected) in [(x, [0, 1, 1]), (next_above(x), [1, 0, 1])] {
    let g = network(3, [
      { a: 3, b: 0, cost: 2.0, },
      { a: 3, b: 1, cost: x, },
      { a: 3, b: 2, cost: 1.0, },
      { a: 0, b: 2, cost: first, },
      { a: 1, b: 0, cost: 4.0 / 7.0, },
    ]).connection_cost()
    let (_, h) = g.conditional(4)
    assert_eq(h.settle([0.25, 0.75], 1.0).units, [expected[0], expected[1]])
    assert_eq(g.settle([0.25, 0.75, 1.0], 1.0).units, expected)
  }
}

///|
test "a strict edge increment survives a rounded relay subtotal" {
  // AC and BC are both posted at 1.75, but AC costs strictly more.
  // The two candidate bills must not be tied by that last rounding.
  let g = network(3, [
    { a: 3, b: 0, cost: 2.0, },
    { a: 3, b: 1, cost: 0.75, },
    { a: 3, b: 2, cost: 1.0, },
    { a: 0, b: 2, cost: next_above(0.75), },
    { a: 1, b: 0, cost: 0.5, },
  ]).connection_cost()
  assert_eq(g.amount(5), g.amount(6))
  let (_, h) = g.conditional(4)
  assert_eq(h.settle([0.25, 0.75], 1.0).units, [1, 0])
  assert_eq(g.settle([0.25, 0.75, 1.0], 1.0).units, [1, 0, 1])
}

///|
test "a rounded whole relay price does not erase an overcharge" {
  // The AC invoice costs 1 + z < 2. BC and ABC cost exactly 2.
  // Prepaying C must not be necessary to see that only B can pay 1.
  let z = -next_above(-1.0)
  let g = network(3, [
    { a: 3, b: 0, cost: 2.0, },
    { a: 3, b: 1, cost: 1.0, },
    { a: 3, b: 2, cost: 1.0, },
    { a: 0, b: 2, cost: z, },
    { a: 1, b: 0, cost: 1.0 - z, },
  ]).connection_cost()
  assert_eq(g.amount(5), g.amount(6))
  let (_, h) = g.conditional(4)
  assert_eq(h.settle([0.75, 0.25], 1.0).units, [0, 1])
  assert_eq(g.settle([0.75, 0.25, 1.0], 1.0).units, [0, 1, 1])
}

///|
test "settle checks the invoice behind a whole shared fee" {
  // The private fee completes B's price to 1. A pays only the two
  // shared lines, whose sum rounds to 1 but is strictly smaller.
  let z = -next_above(-0.5)
  let g = shared_cost(2, [
    { users: 3, fee: 0.5, },
    { users: 3, fee: z, },
    { users: 2, fee: 0.5 - z, },
  ])
  assert_eq(g.amount(1), g.amount(2))
  for order in [[0, 1], [1, 0]] {
    let bill = g.restrict(order).settle(order.map(i => [0.75, 0.25][i]), 1.0)
    assert_eq(bill.units, order.map(i => [0, 1][i]))
  }
}

///|
test "a unit with a short denominator retains small invoice lines" {
  // Both 12-place decimals and exact binary fractions recover q.
  // Only B's invoice contains the line completing the last unit.
  let q = 10.0 + 1.0 / 4096.0
  let z = -next_above(-1.0)
  let g = shared_cost(2, [
    { users: 3, fee: q - 1.0, },
    { users: 3, fee: z, },
    { users: 2, fee: 1.0 - z, },
  ])
  assert_eq(g.settle([q * 0.75, q * 0.25], q).units, [0, 1])
}

///|
test "a private charge translates a noninteger invoice even across a whole price" {
  let p = next_above(1.0)
  let g = game(Cost, 2, [0.0, p, p, 3.0])
  let fee = game(Cost, 2, [0.0, 3.0, 0.0, 3.0])
  assert_eq(g.settle([1.75, 1.25], 1.0).units, [2, 1])
  for h in [g.combine(fee), fee.combine(g)] {
    // Both maxima are 2 - p. Translating the target keeps the loss 1/8.
    assert_eq(h.settle([4.75, 1.25], 1.0).units, [5, 1])
  }
}

///|
test "a recurring license fee and its fractions use one billing unit" {
  let q = 100.0 / 3.0
  let fixed = shared_cost(2, [{ users: 1, fee: q, }])
  for shared in [0.0, q / 2.0] {
    let half = (q - shared) / 2.0
    let fees = [
      { users: 1, fee: half, },
      { users: 2, fee: half, },
      { users: 3, fee: shared, },
    ]
    let base = shared_cost(2, fees)
    let all = shared_cost(2, [{ users: 1, fee: q, }] + fees)
    // A costs exactly one unit more than B. Both maxima equal half.
    for g in [all, fixed.combine(base), base.combine(fixed)] {
      assert_eq(g.settle([1.25 * q, 0.75 * q], q).units, [1, 1])
    }
  }
}

///|
test "a joint discount keeps its exact price basis when billed in one order" {
  let x = 11.0 / 13.0
  let r = -2.0 / 13.0
  let s = -9.0 / 13.0
  let g = from_dividends(Cost, 3, [0.0, 1.0, x, 0.0, 1.0, r, 0.0, s])
  let base = from_dividends(Cost, 3, [0.0, 1.0, x, 0.0, 1.0, 0.0, 0.0, 0.0])
  let rebate = from_dividends(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, r, 0.0, s])
  for h in [base.combine(rebate), g, g.robust([g])] {
    // Every pair costs 24/13. All maxima are 2/13; the least loss is 7/32.
    let bill = h.settle([0.375, 0.75, 0.875], 1.0)
    assert_eq(bill.units, [0, 1, 1])
    assert_eq(bill.squared_distance, 0.21875)
  }
}

///|
test "exporting relay discounts keeps the price of a private connection" {
  let x = 9.0 / 13.0
  let g = network(3, [
      { a: 3, b: 0, cost: 2.0, },
      { a: 3, b: 1, cost: 2.0, },
      { a: 3, b: 2, cost: 1.0, },
      { a: 0, b: 2, cost: x, },
      { a: 1, b: 2, cost: x, },
      { a: 0, b: 1, cost: 1.0 - x, },
    ])
    .connection_cost()
    .combine(shared_cost(3, [{ users: 1, fee: 1.0, }]))
  let rebuilt = from_dividends(Cost, 3, g.dividends())
  assert_eq(g.values, rebuilt.values)
  for h in [g, rebuilt] {
    assert_eq(h.settle([1.25, 0.75, 1.0], 1.0).units, [1, 1, 1])
  }
}

///|
test "rebuilding a bill cannot change an exact tariff translation" {
  // In both the posted decimals and the supplied doubles, A costs
  // exactly one unit more. Only the grand coalition has a subtotal.
  let a = 0.3050000000000001
  let b = 0.1050000000000001
  let q = 0.2
  assert_eq(Sum::zero().add(a).add(-b).add(-q).value(), 0.0)
  let g = game(Cost, 2, [0.0, a, b, 0.4])
  let h = from_dividends(Cost, 2, g.dividends())
  assert_eq(g.values, h.values)
  for model in [g, h] {
    for order in [[0, 1], [1, 0]] {
      let bill = model
        .restrict(order)
        .settle(order.map(i => [0.25, 0.15][i]), q)
      assert_eq(bill.units, [1, 1])
    }
  }
}

///|
test "a slack offer cannot change a common billing offset" {
  let a = 0.11050000000000001
  let b = 0.01050000000000001
  let g = game(Cost, 3, [0.0, a, b, 0.2, 1.0, 1.2, 1.2, 0.2])
  let fee = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 1.0e-18, 0.0, 0.0, 0.0])
  for h in [g, g.combine(fee), fee.combine(g)] {
    assert_eq(g.values, h.values)
    assert_eq(h.settle([0.125, 0.075, 0.0], 0.1).units, [1, 1, 0])
    assert_eq(h.settle([0.175, 0.025, 0.0], 0.1).units, [2, 0, 0])
  }
}

///|
test "a strict price change inside a unit survives reconstruction" {
  // 0.11800000000000035 - 0.018000000000000353 < 0.1, both as
  // written and in binary. Rounding only the rate reverses that order.
  let a = 0.11800000000000035
  let b = 0.018000000000000353
  let q = 0.1
  assert_true(Sum::zero().add(a).add(-b).add(-q).value() < 0.0)
  let g = game(Cost, 2, [0.0, a, b, 0.2])
  let rebuilt = from_dividends(Cost, 2, g.dividends())
  assert_eq(rebuilt.values, g.values)
  for h in [g, rebuilt] {
    assert_eq(h.settle([0.175, 0.025], q).units, [1, 1])
  }
}

///|
test "splitting an exact fee into two half ticks cannot change the payer" {
  let p = 0.1000000000005
  let g = shared_cost(2, [
    { users: 1, fee: p, },
    { users: 1, fee: p, },
    { users: 2, fee: 2.0 * p, },
    { users: 3, fee: 0.599999999998, },
  ])
  assert_eq(g.amount(1), g.amount(2))
  assert_eq(g.total(), 1.0)
  assert_eq(g.settle([0.75, 0.25], 1.0).units, [1, 0])
  assert_eq(g.settle([0.25, 0.75], 1.0).units, [0, 1])
}

///|
test "private thirds and fifths exhaust one unit exactly" {
  // 3/15 + 5/15 + 7/15 is also exactly one in the input doubles.
  let g = shared_cost(2, [
    { users: 1, fee: 1.0, },
    { users: 2, fee: 1.0 / 5.0, },
    { users: 2, fee: 1.0 / 3.0, },
    { users: 2, fee: 7.0 / 15.0, },
  ])
  assert_eq(g.values, [0.0, 1.0, 1.0, 2.0])
  for order in [[0, 1], [1, 0]] {
    let bill = g.restrict(order).settle([0.5, 1.5], 2.0)
    assert_eq(bill.units, [0, 1])
    assert_eq(bill.squared_distance, 0.5)
  }
}

///|
test "a prepaid period is the exact price of nine recurring units" {
  let q = 100.0 / 9.0
  let g = shared_cost(2, [
    { users: 1, fee: 100.0, },
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  // The half-unit excess is the same; only the distance can decide.
  for m in [g, from_dividends(Cost, 2, g.dividends())] {
    assert_eq(m.settle([9.25 * q, 0.75 * q], q).units, [9, 1])
  }
}

///|
test "one complete billing period translates a four-party license" {
  let q = 100.0 / 9.0
  let d = [0, 5, 5, -4, 5, -4, -4, 4, 5, -4, -4, 4, -4, 4, 4, -4].map(i => {
    i.to_double() * 25.0 / 9.0
  })
  let b = from_dividends(Cost, 4, d)
  let g = b.combine(shared_cost(4, [{ users: 1, fee: 100.0, }]))
  let h = from_dividends(Cost, 4, g.dividends())
  assert_eq(g.values, h.values)
  for m in [g, h] {
    assert_eq(m.settle([q * 9.125, q * 0.375, q * 0.625, q * 0.875], q).units, [
      9, 0, 1, 1,
    ])
  }
}

///|
test "one fixed period and an extra unit have a common tariff" {
  let q = 1.0 / 3.0
  let fees = [{ users: 1, fee: q / 2.0, }, { users: 2, fee: q / 2.0, }]
  let fixed = shared_cost(
    2,
    [{ users: 1, fee: 1.0, }, { users: 1, fee: q, }] + fees,
  )
  let monthly = shared_cost(2, Array::make(4, { users: 1, fee: q, }) + fees)
  assert_eq(fixed.values, monthly.values)
  // Both bills have half a unit of excess. Paying the last unit
  // on B's account is nine times closer to the first target.
  for g in [fixed, monthly] {
    assert_eq(g.settle([4.25 * q, 0.75 * q], q).units, [4, 1])
    assert_eq(g.settle([4.75 * q, 0.25 * q], q).units, [5, 0])
  }
}

///|
test "a separate surcharge survives splitting a private price" {
  let p = 0.1000000000005
  let g = shared_cost(2, [
    { users: 1, fee: p, },
    { users: 1, fee: p, },
    { users: 2, fee: 2.0 * p, },
    { users: 3, fee: 0.599999999998, },
  ])
  for i in [1, 2] {
    let raised = g.combine(shared_cost(2, [{ users: i, fee: 1.0e-18, }]))
    let joined = shared_cost(2, [
      { users: 1, fee: 2.0 * p, },
      { users: 2, fee: 2.0 * p, },
      { users: 3, fee: 0.599999999998, },
      { users: i, fee: 1.0e-18, },
    ])
    // The larger private price makes paying that member strictly better,
    // even when this is further from the requested target.
    for target in [[0.25, 0.75], [0.75, 0.25]] {
      assert_eq(
        joined.settle(target, 1.0).units,
        raised.settle(target, 1.0).units,
      )
      assert_eq(
        raised.settle(target, 1.0).units,
        if i == 1 {
          [1, 0]
        } else {
          [0, 1]
        },
      )
    }
  }
}

///|
test "exactly cancelling fractional fees leave the actual extra charge" {
  let g = shared_cost(2, [
    { users: 1, fee: 1.0, },
    { users: 2, fee: 1.0 / 5.0, },
    { users: 2, fee: 1.0 / 3.0, },
    { users: 2, fee: 7.0 / 15.0, },
  ])
  for i in [1, 2] {
    let raised = g.combine(shared_cost(2, [{ users: i, fee: 1.0e-18, }]))
    assert_eq(
      raised.settle([0.5, 1.5], 2.0).units,
      if i == 1 {
        [1, 0]
      } else {
        [0, 1]
      },
    )
  }
}

///|
test "a private whole unit preserves the order of split half ticks" {
  let p = 0.1000000000005
  let g = shared_cost(2, [
    { users: 1, fee: p, },
    { users: 1, fee: p, },
    { users: 2, fee: 2.0 * p, },
    { users: 3, fee: 0.599999999998, },
    { users: 1, fee: 1.0, },
  ])
  assert_eq(g.settle([1.75, 0.25], 1.0).units, [2, 0])
  let h = g.combine(shared_cost(2, [{ users: 2, fee: 1.0e-18, }]))
  assert_eq(h.settle([1.75, 0.25], 1.0).units, [1, 1])
}

///|
test "a deposit and its exact balance are one contract price" {
  let deposit = 1.2
  for shared in [0.0, 0.5] {
    let g = shared_cost(2, [
      { users: 1, fee: deposit, },
      { users: 1, fee: 1.5 - shared / 2.0 - deposit, },
      { users: 2, fee: 0.5 - shared / 2.0, },
      { users: 3, fee: shared, },
    ])
    let y = if shared == 0.0 { [1.25, 0.75] } else { g.serial([1, 0]) }
    assert_eq(y, [1.25, 0.75])
    for h in [g, from_dividends(Cost, 2, g.dividends())] {
      assert_eq(h.settle(y, 1.0).units, [1, 1])
      assert_eq(h.settle([1.75, 0.25], 1.0).units, [2, 0])
    }
  }
}

///|
test "adding one unit to a fractional private order preserves the tied excess" {
  let g = shared_cost(2, [
    { users: 1, fee: 3.0, },
    { users: 2, fee: 1.0 / 5.0, },
    { users: 2, fee: 1.0 / 3.0, },
    { users: 2, fee: 7.0 / 15.0, },
  ])
  assert_eq(g.settle([2.5, 1.5], 2.0).units, [1, 1])
  assert_eq(g.settle([3.5, 0.5], 2.0).units, [2, 0])
}

///|
test "a weighted subscription is billed by distance after a tariff shift" {
  let g = shared_cost(2, [
    { users: 1, fee: 2.25, },
    { users: 3, fee: 1.5, },
    { users: 2, fee: 1.0 / 20.0, },
    { users: 2, fee: 1.0 / 12.0, },
    { users: 2, fee: 7.0 / 60.0, },
  ])
  let x = g.weighted_split([5.0, 1.0])
  assert_eq(x, [2.5, 1.5])
  assert_eq(g.settle(x, 2.0).units, [1, 1])
}

///|
test "a prepaid period can be split into an exact deposit and balance" {
  let q = 1.0 / 3.0
  let deposit = 0.7
  let split = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 1.0 - deposit, },
  ])
  let prepaid = shared_cost(2, [{ users: 1, fee: 1.0, }])
  let base = shared_cost(2, [
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  let g = base.combine(split)
  assert_eq(g.values, base.combine(prepaid).values)
  // Both maximum overcharges are q/2. Splitting a period of three
  // units cannot make the bill nine times farther in squared distance.
  assert_eq(g.settle([3.25 * q, 0.75 * q], q).units, [3, 1])
  assert_eq(g.settle([3.75 * q, 0.25 * q], q).units, [4, 0])
}

///|
test "a split prepaid term and renewal retain a separate real fee" {
  let q = 1.0 / 3.0
  let deposit = 0.7
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 1.0 - deposit, },
    { users: 1, fee: q, },
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  for side in [2, 1] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for x in [0.25, 0.75] {
      let bill = h.settle([(4.0 + x) * q, (1.0 - x) * q], q)
      assert_eq(bill.units, if side == 1 { [5, 0] } else { [4, 1] })
    }
  }
  assert_eq(g.settle([4.25 * q, 0.75 * q], q).units, [4, 1])
}

///|
test "a decimal tariff covers the exact balance of a split order" {
  let deposit = 2.8
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 3.21875 - deposit, },
    { users: 2, fee: 2.21875, },
    { users: 3, fee: 0.0625, },
  ])
  let x = g.serial([0, 1])
  assert_eq(x, [3.28125, 2.21875])
  // The invoice difference equals exactly ten tenths. The two
  // overcharges are both 3/160; the squared losses are 9 vs 169 /12800.
  let bill = g.settle(x, 0.1)
  assert_eq(bill.units, [33, 22])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [32, 23])
}

///|
test "a deposit billed in whole days still has an exact term balance" {
  let q = 1.0 / 30.0
  let deposit = 0.7
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 1.0 - deposit, },
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  assert_eq(g.settle([30.25 * q, 0.75 * q], q).units, [30, 1])
  assert_eq(g.settle([30.75 * q, 0.25 * q], q).units, [31, 0])
}

///|
test "a prepaid tariff can have a noninteger period price" {
  let q = 1.0 / 24.0
  let deposit = 0.0875
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 0.125 - deposit, },
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  // Three units pay exactly 1/8, not a whole denominator of 24.
  assert_eq(g.settle([3.25 * q, 0.75 * q], q).units, [3, 1])
  assert_eq(g.settle([3.75 * q, 0.25 * q], q).units, [4, 0])
}

///|
test "a short term with a renewal preserves a sub-tick charge" {
  let q = 1.0 / 24.0
  let deposit = 0.0875
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 0.125 - deposit, },
    { users: 1, fee: q, },
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  for side in [2, 1] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for a in [0.25, 0.75] {
      let bill = h.settle([(4.0 + a) * q, (1.0 - a) * q], q)
      assert_eq(bill.units, if side == 1 { [5, 0] } else { [4, 1] })
    }
  }
  assert_eq(g.settle([4.25 * q, 0.75 * q], q).units, [4, 1])
}

///|
test "a split payment equals the exact difference between two posted payments" {
  let deposit = 0.324
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 0.6 - deposit, },
    { users: 1, fee: 0.35, },
    { users: 2, fee: 0.35, },
  ])
  // Both charges exceed the private price by the same amount,
  // even if the returned payments are compared as binary values.
  assert_eq(1.0 - g.values[1], 0.4 - g.values[2])
  assert_eq(g.settle([0.975, 0.325], 0.1).units, [10, 3])
  assert_eq(g.settle([0.925, 0.375], 0.1).units, [9, 4])
}

///|
test "a separate fee on either side outranks a posted payment tie" {
  let deposit = 0.324
  let g = shared_cost(2, [{ users: 1, fee: 0.35, }, { users: 2, fee: 0.35, }])
    .combine(shared_cost(2, [{ users: 1, fee: 0.6 - deposit, }]))
    .combine(shared_cost(2, [{ users: 1, fee: deposit, }]))
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for target in [[0.975, 0.325], [0.925, 0.375]] {
      assert_eq(
        h.settle(target, 0.1).units,
        if side == 1 {
          [10, 3]
        } else {
          [9, 4]
        },
      )
    }
  }
}

///|
test "a weekly three-cent prepayment and a daily renewal use the same price" {
  let q = 3.0 / 700.0
  let deposit = 0.021
  let base = shared_cost(2, [
    { users: 1, fee: q / 2.0, },
    { users: 2, fee: q / 2.0, },
  ])
  let split = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 0.03 - deposit, },
  ])
  let g = base.combine(split)
  assert_eq(
    g.values,
    base.combine(shared_cost(2, [{ users: 1, fee: 0.03, }])).values,
  )
  assert_eq(g.settle([7.75 * q, 0.25 * q], q).units, [8, 0])
  assert_eq(g.settle([7.25 * q, 0.75 * q], q).units, [7, 1])
  for side in [1, 2] {
    let h = g.combine(
      shared_cost(2, [{ users: 1, fee: q, }, { users: side, fee: 1.0e-18, }]),
    )
    for a in [0.25, 0.75] {
      let bill = h.settle([(8.0 + a) * q, (1.0 - a) * q], q)
      assert_eq(bill.units, if side == 1 { [9, 0] } else { [8, 1] })
    }
  }
}

///|
test "a private renewal cannot move to the other account after a split deposit" {
  let x = 8.7
  let g = shared_cost(2, [
    { users: 1, fee: x, },
    { users: 1, fee: 9.21875 - x, },
    { users: 1, fee: 0.1, },
    { users: 2, fee: 8.21875, },
    { users: 3, fee: 0.0625, },
  ])
  // The excess is 3/160 on either account. The two squared changes
  // are 9/12800 and 169/12800, in opposite order for the two targets.
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [94, 82])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [93, 83])
}

///|
test "two recurring charges differ from a quarter by exactly ten tenths" {
  let g = shared_cost(2, [
    { users: 1, fee: 0.25, },
    { users: 2, fee: 9.0 / 22.0, },
    { users: 2, fee: 37.0 / 44.0, },
  ])
  let h = network(3, [
      { a: 3, b: 0, cost: 0.25, },
      { a: 3, b: 1, cost: 9.0 / 22.0, },
      { a: 3, b: 2, cost: 37.0 / 44.0, },
    ])
    .connection_cost()
    .quotient([1, 6])
  for m in [g, h] {
    assert_eq(m.settle([0.275, 1.225], 0.1).units, [3, 12])
    assert_eq(m.settle([0.225, 1.275], 0.1).units, [2, 13])
  }
}

///|
test "split tenths and an independent surcharge are not a single rounded price" {
  let g = shared_cost(
    2,
    [
      { users: 1, fee: 0.25, },
      { users: 2, fee: 0.25, },
      { users: 2, fee: 1.0 / 31.0, },
      { users: 2, fee: 21.0 / 310.0, },
    ] +
    Array::make(9, { users: 2, fee: 0.1, }),
  )
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for target in [[0.275, 1.225], [0.225, 1.275]] {
      assert_eq(
        h.settle(target, 0.1).units,
        if side == 1 {
          [3, 12]
        } else {
          [2, 13]
        },
      )
    }
  }
  assert_eq(g.settle([0.275, 1.225], 0.1).units, [3, 12])
}

///|
test "charging the extra line before the deposit cannot move it to the other member" {
  let deposit = 0.324
  let g = shared_cost(2, [
      { users: 1, fee: 0.35, },
      { users: 2, fee: 0.35, },
      { users: 1, fee: 1.0e-18, },
    ])
    .combine(shared_cost(2, [{ users: 1, fee: 0.6 - deposit, }]))
    .combine(shared_cost(2, [{ users: 1, fee: deposit, }]))
  assert_eq(g.settle([0.975, 0.325], 0.1).units, [10, 3])
  assert_eq(g.settle([0.925, 0.375], 0.1).units, [10, 3])
}

///|
test "three renewals paid separately follow the same account as a single invoice" {
  let p = 0.21875
  let deposit = 0.57
  let base = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 1.0 - deposit, },
    { users: 1, fee: p, },
    { users: 2, fee: p, },
    { users: 3, fee: 0.0625, },
  ])
  let g = base.combine(shared_cost(2, Array::make(3, { users: 1, fee: 0.1, })))
  let h = base.combine(shared_cost(2, [{ users: 1, fee: 0.3, }]))
  assert_eq(g.values, h.values)
  for m in [g, h] {
    assert_eq(m.settle(m.serial([0, 1]), 0.1).units, [16, 2])
    assert_eq(m.settle(m.serial([1, 0]), 0.1).units, [15, 3])
  }
}

///|
test "a renewal can exceed the initial prepayment" {
  let deposit = 0.57
  let g = shared_cost(2, [
    { users: 1, fee: deposit, },
    { users: 1, fee: 1.0 - deposit, },
    { users: 1, fee: 0.21875, },
    { users: 2, fee: 0.21875, },
    { users: 3, fee: 0.0625, },
    { users: 1, fee: 1.2, },
  ])
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [25, 2])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [24, 3])
}

///|
test "a whole cash renewal still leaves an exact six-unit prepayment" {
  let x = 0.324
  let base = shared_cost(2, [
    { users: 1, fee: 0.35, },
    { users: 2, fee: 0.35, },
    { users: 1, fee: x, },
    { users: 1, fee: 0.6 - x, },
  ])
  let g = base.combine(shared_cost(2, [{ users: 1, fee: 1.0, }]))
  let h = base.combine(shared_cost(2, Array::make(10, { users: 1, fee: 0.1, })))
  for order in [g, h] {
    assert_eq(order.settle([1.975, 0.325], 0.1).units, [20, 3])
    assert_eq(order.settle([1.925, 0.375], 0.1).units, [19, 4])
    for side in [1, 2] {
      let bill = order.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
      for target in [[1.975, 0.325], [1.925, 0.375]] {
        assert_eq(
          bill.settle(target, 0.1).units,
          if side == 1 {
            [20, 3]
          } else {
            [19, 4]
          },
        )
      }
    }
  }
}

///|
test "two deposits of nine units and a renewal are not nineteen renewals" {
  let x = 0.9
  let parts = [{ users: 1, fee: x, }, { users: 1, fee: 1.0 - x, }]
  let g = shared_cost(
    2,
    parts +
    parts +
    [
      { users: 1, fee: 0.1, },
      { users: 1, fee: 0.21875, },
      { users: 2, fee: 0.21875, },
      { users: 3, fee: 0.0625, },
    ],
  )
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [24, 2])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [23, 3])
}

///|
test "several differently split prepaid terms still leave a single renewal" {
  let parts : Array[Resource] = [
    { users: 1, fee: 0.1, },
    { users: 1, fee: 0.21875, },
    { users: 2, fee: 0.21875, },
    { users: 3, fee: 0.0625, },
  ]
  for x in [0.9, 0.8, 0.9, 0.8, 0.9] {
    parts.push({ users: 1, fee: x, })
    parts.push({ users: 1, fee: 1.0 - x, })
  }
  let g = shared_cost(2, parts)
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [54, 2])
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for order in [[0, 1], [1, 0]] {
      assert_eq(
        h.settle(g.serial(order), 0.1).units,
        if side == 1 {
          [54, 2]
        } else {
          [53, 3]
        },
      )
    }
  }
}

///|
test "one eighth is a deposit and not part of the whole cash renewal" {
  let x = 0.125
  let g = shared_cost(2, [
    { users: 1, fee: x, },
    { users: 1, fee: 0.2 - x, },
    { users: 1, fee: 0.35, },
    { users: 2, fee: 0.35, },
    { users: 1, fee: 1.0, },
  ])
  assert_eq(g.settle([1.575, 0.325], 0.1).units, [16, 3])
  assert_eq(g.settle([1.525, 0.375], 0.1).units, [15, 4])
}

///|
test "both deposits with their balances differ by exactly one dollar" {
  let g = shared_cost(2, [
    { users: 1, fee: 2.8, },
    { users: 1, fee: 3.21875 - 2.8, },
    { users: 2, fee: 1.8, },
    { users: 2, fee: 2.21875 - 1.8, },
    { users: 3, fee: 0.0625, },
  ])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [32, 23])
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [33, 22])
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for order in [[1, 0], [0, 1]] {
      assert_eq(
        h.settle(g.serial(order), 0.1).units,
        if side == 1 {
          [33, 22]
        } else {
          [32, 23]
        },
      )
    }
  }
}

///|
test "three equalizing charges must cancel before recurring rate conversion" {
  let g = shared_cost(2, [
    { users: 2, fee: 0.4, },
    { users: 2, fee: 2.0 / 7.0, },
    { users: 2, fee: 11.0 / 35.0, },
  ]).combine(game(Cost, 2, [0.0, 1.0, 0.0, 2.0]))
  let q = 1.0 / 15.0
  assert_eq(g.settle([1.48, 1.52], q).units, [22, 23])
  assert_eq(g.settle([1.52, 1.48], q).units, [23, 22])
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for target in [[1.48, 1.52], [1.52, 1.48]] {
      assert_eq(
        h.settle(target, q).units,
        if side == 1 {
          [23, 22]
        } else {
          [22, 23]
        },
      )
    }
  }
}

///|
test "two recurring renewals added to equal split accounts" {
  // Both the original amounts and 3/40 + 21/40 + 8/27 + 14/135
  // sum to one. Only the two renewals distinguish the accounts.
  let q = 2.0 / 15.0
  let left = [
    { users: 1, fee: 1.0, },
    { users: 1, fee: q, },
    { users: 1, fee: q, },
  ]
  let right = [
    { users: 2, fee: 0.075, },
    { users: 2, fee: 0.525, },
    { users: 2, fee: 8.0 / 27.0, },
    { users: 2, fee: 14.0 / 135.0, },
  ]
  for
    g in [
      shared_cost(2, left + right),
      shared_cost(2, left).combine(shared_cost(2, right)),
    ] {
    let a = [9.25 * q, 7.75 * q]
    let b = [9.75 * q, 7.25 * q]
    assert_eq(g.settle(a, q).units, [9, 8])
    assert_eq(g.settle(b, q).units, [10, 7])
    for side in [1, 2] {
      let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
      for target in [a, b] {
        assert_eq(
          h.settle(target, q).units,
          if side == 1 {
            [10, 7]
          } else {
            [9, 8]
          },
        )
      }
    }
  }
}

///|
test "two refunded items plus one renewal" {
  let q = 1.0 / 70.0
  let plain = game(Cost, 2, [0.0, 0.0, q, 2.0 * q])
  let g = shared_cost(2, [
      { users: 2, fee: 2.0 / 7.0, },
      { users: 2, fee: 11.0 / 35.0, },
      { users: 2, fee: q, },
    ])
    .combine(game(Cost, 2, [0.0, 0.0, -0.6, -0.6]))
    .combine(game(Cost, 2, [0.0, 0.0, 0.0, q]))
  let target = [1.0 / 210.0, 1.0 / 42.0]
  for m in 0..<4 {
    assert_eq(g.amount(m), plain.amount(m))
  }
  assert_eq(plain.settle(target, q).units, [0, 2])
  assert_eq(g.settle(target, q).units, [0, 2])
}

///|
test "a renewal after two separately split principal payments" {
  let base : Array[Resource] = [
    { users: 1, fee: 2.8, },
    { users: 1, fee: 3.21875 - 2.8, },
    { users: 2, fee: 1.8, },
    { users: 2, fee: 2.21875 - 1.8, },
    { users: 3, fee: 0.0625, },
  ]
  // The principal amounts differ by exactly ten units. Three more
  // are billed either together or individually, not as a new deposit.
  for
    fees in [
      [{ users: 1, fee: 0.3, }],
      Array::make(3, { users: 1, fee: 0.1, }),
      [{ users: 1, fee: 0.1, }, { users: 1, fee: 0.2, }],
    ] {
    let g = shared_cost(2, base + fees)
    let a = g.serial([1, 0])
    let b = g.serial([0, 1])
    assert_eq(g.settle(a, 0.1).units, [35, 23])
    assert_eq(g.settle(b, 0.1).units, [36, 22])
    for side in [1, 2] {
      let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
      for target in [a, b] {
        assert_eq(
          h.settle(target, 0.1).units,
          if side == 1 {
            [36, 22]
          } else {
            [35, 23]
          },
        )
      }
    }
  }
}

///|
test "two distinct renewals leave the two principal amounts unchanged" {
  let g = shared_cost(2, [
    { users: 1, fee: 1.4, },
    { users: 1, fee: 2.21875 - 1.4, },
    { users: 2, fee: 0.9, },
    { users: 2, fee: 1.21875 - 0.9, },
    { users: 3, fee: 0.0625, },
    { users: 1, fee: 0.1, },
    { users: 1, fee: 0.2, },
  ])
  assert_eq(g.settle(g.serial([0, 1]), 0.1).units, [26, 12])
  assert_eq(g.settle(g.serial([1, 0]), 0.1).units, [25, 13])
}

///|
test "a refunded deposit on the same invoice as a full term and a renewal" {
  let q = 1.0 / 3.0
  let services : Array[Resource] = [
    { users: 2, fee: 1.0, },
    { users: 2, fee: q, },
  ]
  let deposits : Array[Resource] = [
    { users: 2, fee: 2.0 / 7.0, },
    { users: 2, fee: 11.0 / 35.0, },
  ]
  let joint = game(Cost, 2, [0.0, 0.0, 0.0, q])
  let refund = game(Cost, 2, [0.0, 0.0, -0.6, -0.6])
  let plain = shared_cost(2, services).combine(joint)
  let g = shared_cost(2, deposits + services).combine(refund).combine(joint)
  assert_eq(g.values, plain.values)
  // Both maximum excesses are 1/3; the squared changes are 1/72
  // and 1/8. The refunded 2/7 + 11/35 cannot change this ranking.
  let target = [0.25, 17.0 / 12.0]
  assert_eq(plain.settle(target, q).units, [1, 4])
  assert_eq(g.settle(target, q).units, [1, 4])
  assert_eq(g.settle([1.0 / 12.0, 19.0 / 12.0], q).units, [0, 5])
}

///|
test "a full term invoiced as three charges is separate from the renewal" {
  let q = 1.0 / 3.0
  let g = shared_cost(2, [
    { users: 2, fee: 0.4, },
    { users: 2, fee: 2.0 / 7.0, },
    { users: 2, fee: 11.0 / 35.0, },
    { users: 2, fee: q, },
  ]).combine(game(Cost, 2, [0.0, 0.0, 0.0, q]))
  let a = [0.25, 17.0 / 12.0]
  let b = [1.0 / 12.0, 19.0 / 12.0]
  assert_eq(g.settle(a, q).units, [1, 4])
  assert_eq(g.settle(b, q).units, [0, 5])
  for side in [1, 2] {
    let h = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for target in [a, b] {
      assert_eq(
        h.settle(target, q).units,
        if side == 1 {
          [1, 4]
        } else {
          [0, 5]
        },
      )
    }
  }
}

///|
test "one prepaid subscription; two stable assignments" {
  let g = shared_cost(2, [
    { users: 2, fee: 0.2, },
    { users: 2, fee: 0.8, },
    { users: 2, fee: 1.0 / 3.0, },
    { users: 2, fee: 5.0 / 6.0, },
  ]).combine(game(Cost, 2, [0.0, 1.0, -7.0 / 6.0, -7.0 / 6.0]))
  let plain = game(Cost, 2, [0.0, 1.0, 1.0, 1.0])
  for m in 0..<4 {
    assert_eq(g.amount(m), plain.amount(m))
  }
  let a = plain.settle([0.25, 0.75], 1.0)
  let b = g.settle([0.25, 0.75], 1.0)
  assert_eq(a.paid, [0.0, 1.0])
  assert_eq(b.paid, [0.0, 1.0])
}

///|
test "a replacement contract after a two-part refund preserves the closest bill" {
  let g = shared_cost(2, [
    { users: 1, fee: 2.21875, },
    { users: 2, fee: 2.21875, },
    { users: 3, fee: 0.0625, },
    { users: 1, fee: 2.8, },
    { users: 1, fee: 3.21875 - 2.8, },
  ])
  let d = 1.8 - 2.21875
  let net = g
    .combine(game(Cost, 2, [0.0, -1.8, 0.0, -1.8]))
    .combine(game(Cost, 2, [0.0, d, 0.0, d]))
  let target = net.serial([1, 0])
  assert_eq(target, [3.21875, 2.28125])
  assert_eq(net.settle(target, 0.1).units, [32, 23])
}

///|
test "a refunded deposit at the renewal price is not another renewal" {
  let q = 2.0 / 7.0
  let g = shared_cost(2, [
      { users: 2, fee: q, },
      { users: 2, fee: 11.0 / 35.0, },
      { users: 2, fee: 2.0, },
      { users: 2, fee: q, },
    ])
    .combine(game(Cost, 2, [0.0, 0.0, -0.6, -0.6]))
    .combine(game(Cost, 2, [0.0, 0.0, 0.0, q]))
  let a = [3.0 / 14.0, 33.0 / 14.0]
  let b = [1.0 / 14.0, 35.0 / 14.0]
  assert_eq(g.settle(a, q).units, [1, 8])
  assert_eq(g.settle(b, q).units, [0, 9])
  for side in [1, 2] {
    let charged = g.combine(shared_cost(2, [{ users: side, fee: 1.0e-18, }]))
    for target in [a, b] {
      assert_eq(
        charged.settle(target, q).units,
        if side == 1 {
          [1, 8]
        } else {
          [0, 9]
        },
      )
    }
  }
}
