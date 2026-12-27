///|
test "reconstruct signed interactions" {
  let g = game(Cost, 3, [0.0, 2.0, 4.0, 5.0, 3.0, 4.0, 5.0, 6.0])
  let d = g.dividends()
  assert_true(d[3] == -1.0 && from_dividends(Cost, 3, d).values == g.values)
}

///|
test "allocate joint interactions only to their participants" {
  let g = from_dividends(Benefit, 3, [0.0, 1.0, 0.0, 8.0, 2.0, 0.0, 0.0, 0.0])
  assert_true(g.weighted_split([3.0, 1.0, 1.0]) == [7.0, 2.0, 2.0])
}

///|
test "opposite nondecimal fees cancel exactly at both quotation limits" {
  for cap in [1000000.0, -1000000.0] {
    for x in [1000000.0 / 7.0, -1000000.0 / 7.0] {
      let g = game(Cost, 2, [0.0, -x, x, cap])
      let d = g.dividends()
      assert_true(d == [0.0, -x, x, cap])
      assert_true(from_dividends(Cost, 2, d).values == g.values)
    }
  }
}

///|
test "rounded dividends from a valid boundary game can be consumed" {
  for s in [1.0, -1.0] {
    for x in [1000000.0 / 3.0, -100000.0] {
      let g = game(Benefit, 2, [0.0, s / 3.0, x * s, s * 1000000.0])
      let rebuilt = from_dividends(Benefit, 2, g.dividends())
      assert_true(near_point(rebuilt.values, g.values, tolerance=3.0e-10))
    }
    let r = Ok(from_dividends(Cost, 2, [0.0, 0.0, 0.0, 1000000.0000000001 * s])) catch {
      e => Err(e)
    }
    guard r is Err(InvalidAmount(3)) else { fail("outside quotation limit") }
  }
}

///|
test "high-order rounded interactions do not compound across supersets" {
  for size in [10, 11, 12] {
    let grand = (1 << size) - 1
    let values = Array::makei(grand + 1, mask => {
      if mask == 0 || mask == grand || population(mask) % 2 == 1 {
        0.0
      } else {
        999999.1234567
      }
    })
    let g = game(Cost, size, values)
    let h = from_dividends(Cost, size, g.dividends())
    let split = Array::make(size, 0.0)
    assert_true(g.audit(split).stable && h.audit(split).stable)
    assert_true(near_point(h.values, values, tolerance=1.0e-7))
  }
}

///|
test "rescaled weights preserve aligned shares and the resulting bill" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    let g = game(kind, 2, [0.0, 1.0, 3.0, 22.0].map(x => x * s.to_double()))
    for w in [0.000001, 0.01, 1.0, 3.0, 10.0, 500000.0] {
      let weights = [w, 2.0 * w]
      for order in [[0, 1], [1, 0]] {
        let h = g.restrict(order)
        let x = h.weighted_split(order.map(i => weights[i]))
        let expected = order.map(i => [7, 15][i] * s)
        assert_true(h.settle(x, 1.0).units == expected)
        assert_true(x == expected.map(k => k.to_double()))
      }
    }
  }
}

///|
test "independent decimal charges remain transferable after weighted splitting" {
  let g = shared_cost(2, [{ users: 1, fee: 0.01, }, { users: 2, fee: 100.0, }])
  for w in [[1.0, 1.0], [0.000001, 1000000.0], [3.0, 7.0]] {
    let x = g.weighted_split(w)
    assert_true(g.audit(x).stable)
    guard g.transfer(x, 0, 1) is Some(t) else { fail("no zero transfer") }
    assert_true(t.low == 0.0 && t.high == 0.0 && x == [0.01, 100.0])
  }
}

///|
test "a cancelling weighted share cannot open a full unit transfer" {
  for k in [1.0, 3.0, 0.01] {
    let g = game(Cost, 2, [0.0, -10.0, -35.0, 0.0])
    let x = g.weighted_split([2.0 * k, 7.0 * k])
    assert_true(g.settle(x, 1.0).units == [0, 0] && x == [0.0, 0.0])
    let tiny = game(Cost, 2, [0.0, 1.0e-30, 0.0, 1.0e-30])
    assert_true(tiny.weighted_split([2.0 * k, 7.0 * k]) == [1.0e-30, 0.0])
  }
}

///|
test "coarse common ticks survive the full sixteen player interaction transform" {
  let values = Array::makei(65536, i => {
    if i == 0 || i == 65535 || population(i) % 2 == 1 {
      0.0
    } else if i == 3 {
      1.0
    } else {
      999999.123456
    }
  })
  let g = game(Cost, 16, values)
  let h = from_dividends(Cost, 16, g.dividends())
  assert_true(h.audit(Array::make(16, 0.0)).stable)
  assert_true(h.values == values)
}

///|
test "small real charges survive cancellation of much larger weighted marginals" {
  for s in [1, -1] {
    for t in [6.0e-28, 6.0e-50, 6.0e-100] {
      let g = game(
        if s == 1 {
          Cost
        } else {
          Benefit
        },
        3,
        [0.0, 3.0, -t, 1.0, 0.0, 1.0, 5.0, 1.0].map(x => x * s.to_double()),
      )
      for order in [[0, 1, 2], [1, 2, 0]] {
        let h = g.restrict(order)
        let x = h.weighted_split([1.0, 1.0, 1.0])
        let bill = h.settle(x, 1.0)
        assert_true(
          bill.status.stable && bill.units == order.map(i => [s, 0, 0][i]),
        )
        assert_true(
          x[if order[0] == 0 { 0 } else { 2 }] == t / 6.0 * s.to_double(),
        )
      }
    }
  }
}

///|
test "a weighted midpoint rounds to the even share regardless of weight scale" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    let g = game(
      kind,
      3,
      [0.0, 4.0, 0.9999999999999993, 5.0, 0.0, 4.0, 8.0, 3.0].map(x => {
        x * s.to_double()
      }),
    )
    for k in [11.0, 1.0, 3.0, 0.000001, 1000000.0] {
      let x = g.weighted_split([k, k, k])
      assert_true(x[0] == s.to_double())
      let bill = g.settle(x, 1.0)
      assert_true(bill.units == [s, s, s] && !bill.status.stable)
    }
  }
}

///|
test "an additive fee must survive subnormal path probabilities" {
  for s in [1.0, -1.0] {
    let x = s * 1UL.reinterpret_as_double()
    let g = game(Cost, 2, [0.0, x, 0.0, x])
    for w in [[1.0, 1.0], [3.0, 7.0], [0.000001, 1000000.0]] {
      assert_true(g.weighted_split(w) == [x, 0.0])
    }
  }
}

///|
test "a shared rational lattice preserves the budget through sixteen interaction levels" {
  let values = Array::makei(65536, i => {
    if i == 0 || i == 65535 || population(i) % 2 == 1 {
      0.0
    } else if i == 3 {
      1.0
    } else {
      999999.1234567
    }
  })
  // Multiplying the largest quotient by 136963 rounds up to an exact
  // half-tick. Only the lower integer reproduces the supplied quotient.
  for s in [1.0, -1.0] {
    let g = game(
      if s == 1.0 {
        Cost
      } else {
        Benefit
      },
      16,
      values.map(x => s * x),
    )
    let h = from_dividends(g.kind, 16, g.dividends())
    assert_true(h.audit(Array::make(16, 0.0)).stable)
    assert_true(h.values == g.values)
  }
}

///|
test "the common interaction grid includes every quote denominator" {
  for
    prices in [
      [0.5, 999999.0 + 1.0 / 3.0],
      [999999.5, 5999995.0 / 6.0],
      [119999760001.0 / 120000.0, 2999998.0 / 3.0],
    ] {
    for pair in [3, 5] {
      let v = Array::makei(65536, m => {
        if m == 0 || m == 65535 || population(m) % 2 == 1 {
          0.0
        } else if m == pair {
          prices[0]
        } else {
          prices[1]
        }
      })
      let g = game(Cost, 16, v)
      let h = from_dividends(Cost, 16, g.dividends())
      assert_true(h.values == v && h.audit(Array::make(16, 0.0)).stable)
    }
  }
}

///|
test "tiny nonzero weight differences decide a subnormal midpoint" {
  let u = 1UL.reinterpret_as_double()
  let h = game(Cost, 2, [0.0, 0.0, 0.0, u])
  assert_true(h.weighted_split([1.0, 1.0]) == [0.0, 0.0])
  for w in [next_above(1.0), 1.000000001] {
    assert_true(h.weighted_split([w, 1.0]) == [u, 0.0])
    assert_true(h.weighted_split([1.0, w]) == [0.0, u])
    let base = [0.0, 3.0, 0.0, 1.0, 0.0, 1.0, 5.0, 1.0]
    let v = Array::makei(16, i => base[i % 8])
    v[2] = -6.0 * u
    let g = game(Cost, 4, v)
    // x0/u = w(w+5)/((w+2)(w+3)) is strictly above one half.
    let x = g.weighted_split([1.0, 1.0, 1.0, w])
    assert_true(x[0] == u)
    let bill = g.settle(x, 1.0)
    assert_true(bill.units == [1, 0, 0, 0] && bill.status.stable)
  }
}

///|
test "subnormal midpoint and binary weight survive a signed settlement" {
  let u = 1UL.reinterpret_as_double()
  let w = 1.0 + 1.0 / 1073741824.0
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 3.0 * u, 3.0 + 2.0 * w, 2.0, -1.0, 0.0])
  let x = g.weighted_split([1.0, 1.0, w])
  let bill = g.settle(x, 1.0)
  assert_true(x[0] == u && bill.units == [1, -2, 1] && bill.status.stable)
}

///|
test "nonfinite dividends terminate with the original invalid index" {
  for bits in [0x7ff8000000000000UL, 0x7ff0000000000000UL, 0xfff0000000000000UL] {
    let bad = bits.reinterpret_as_double()
    let r = Ok(from_dividends(Cost, 2, [0.0, bad, 1.0, 0.0])) catch {
      e => Err(e)
    }
    guard r is Err(InvalidAmount(1)) else { fail("expected invalid dividend") }
  }
}

///|
test "aligned marginal prices preserve an exact unit in weighted billing" {
  for s in [1.0, -1.0] {
    let g = game(
      if s > 0.0 {
        Cost
      } else {
        Benefit
      },
      3,
      [
        0.0, 215001.00000003, 5000.0, 155004.0, 5001.0, 155002.0, 75004.00000003,
        160002.0,
      ].map(x => s * x),
    )
    for w in [1.0, 0.03, 1000000.0] {
      let x = g.weighted_split([w, w, w])
      assert_true(x == [150000.5, 5001.0, 5000.5].map(y => s * y))
      let bill = g.settle(x, 1.0)
      assert_true(!bill.status.stable && bill.units[1] == s.to_int() * 5001)
    }
  }
}

///|
test "equal weights and exact zero marginal average" {
  let g = game(Cost, 3, [
    0.0, 2.0001220703125, 99999.50000004, 100000.50000004, 99999.50000004, 100000.50000004,
    200002.0001220703125, 199999.0,
  ])
  let x = g.weighted_split([1.0, 1.0, 1.0])
  let r = g.settle(x, 1.0)
  let p = g.settle([0.0, 99999.5, 99999.5], 1.0)
  let d1 = g.amount(3) - g.amount(2)
  let d2 = g.amount(5) - g.amount(4)
  let d3 = g.amount(7) - g.amount(6)
  assert_true(
    d1 == 1.0 && d2 == 1.0 && 2.0 * g.amount(1) + d1 + d2 + 2.0 * d3 == 0.0,
  )
  assert_true(x[0] == 0.0 && p.units == r.units)
}

///|
test "zero marginal average across 9-digit cut" {
  let g = game(Cost, 3, [
    0.0, 2.0001220703125, 9.3, 10.3009765625, 9.3, 10.3009765625, 22.0010986328125,
    19.0,
  ])
  let x = g.weighted_split([1.0, 1.0, 1.0])
  let r = g.settle(x, 1.0)
  let p = g.settle([0.0, 9.5, 9.5], 1.0)
  let d1 = g.amount(3) - g.amount(2)
  let d2 = g.amount(5) - g.amount(4)
  let d3 = g.amount(7) - g.amount(6)
  assert_true(
    d1 == 1.0009765625 &&
    d1 == d2 &&
    2.0 * g.amount(1) + d1 + d2 + 2.0 * d3 == 0.0,
  )

  assert_true(x == [0.0, 9.5, 9.5] && p.units == r.units && !r.status.stable)
}

///|
/// Twice the first and last marginals, plus both middle marginals:
/// 4 + 1.30 + 1 - 6.30 = 0. An independent recurring quote cancels.
test "exact decimal marginals cancel even with an unrelated recurring charge" {
  for base in [4.0, 9.0] {
    let y = base + 1.0 / 3.0
    assert_true(y + 1.0 - y == 1.0)
    let g = game(Cost, 3, [0.0, 2.0, 9.1, 10.4, y, y + 1.0, 22.15, 19.0])
    let x = g.weighted_split([1.0, 1.0, 1.0])
    for q in [0.25, 0.5, 1.0] {
      assert_true(g.settle(x, q).units[0] == 0 && x[0] == 0.0)
    }
  }
}

///|
test "integer ticks preserve a nonzero aligned share" {
  let v = [0.0, 3.0, 9.1, 11.4, 9.2501220703125, 11.2501220703125, 22.15, 20.0]
  let q = 40960.0
  let prices = v.map(x => x * q)
  for i, x in prices {
    assert_true(x == x.floor() && x / q == v[i])
  }
  let g = game(Cost, 3, v)
  let h = game(Cost, 3, prices)
  let w = [1.0, 1.0, 1.0]
  let x = g.weighted_split(w)
  let y = h.weighted_split(w)
  let p = g.settle(x, 1.0)
  let r = h.settle(y, q)
  let t = g.settle(y.map(a => a / q), 1.0)
  assert_true(
    y[0] == q && r.units == [1, 9, 10] && !r.status.stable && t.units == r.units,
  )
  assert_true(
    x[0] == 1.0 && p.units == r.units && p.status.stable == r.status.stable,
  )
}

///|
test "an exact mixed quote marginal does not open an adjacent billing unit" {
  // (2*3 + 2.3 + 2 - 2*2.15) / 6 = 1, irrespective of the base price u.
  for k in [15, 18, 21, 28, 36, 45] {
    let u = 9.25 + 1.0 / (1UL << k).to_double()
    for f in [0.125, 1.0, 2.0, 4.0, -1.0] {
      let a = [0.0, 3.0, 9.1, 11.4, u, u + 2.0, 22.15, 20.0].map(x => x * f)
      let g = game(if f > 0.0 { Cost } else { Benefit }, 3, a)
      let x = g.weighted_split([1.0, 1.0, 1.0])
      let r = g.settle(x, f.abs())
      assert_true(x[0] == f && r.units[0].to_double() * f.abs() == f)
    }
  }
}

///|
test "decimal and binary margins agree on a whole unit" {
  let a = 300000.0000000002
  let b = 300000.0000000062
  let c = 600000.000000006
  let g = game(Cost, 3, [0.0, 3.0, a, b, a, b, c, 600000.0])
  // Exact decimal b-a and c-600000 are both 0.000000006. Both differences are exact in binary too.
  assert_true(b - a == c - 600000.0 && 3.0 + (b - a) + (600000.0 - c) == 3.0)
  let split = g.weighted_split([1.0, 1.0, 1.0])
  let actual = g.settle(split, 1.0)
  let expected = g.settle([1.0, 299999.5, 299999.5], 1.0)

  assert_true(
    actual.units == expected.units &&
    split[0] == 1.0 &&
    actual.status.stable == expected.status.stable,
  )
}

///|
test "two candidate ticks cannot perturb an exact binary offset" {
  let a = 300000.0000000002
  let b = 300000.0000000069
  let c = 600000.0000000068
  assert_true(b - a == c - 600000.0)
  for s in [-1.0, 1.0] {
    let g = game(
      if s < 0.0 {
        Benefit
      } else {
        Cost
      },
      3,
      [0.0, 3.0, a, b, a, b, c, 600000.0].map(x => x * s),
    )
    let x = g.weighted_split([1.0, 1.0, 1.0])
    assert_true(x[0] == s && g.settle(x, 1.0).units[0] == s.to_int())
  }
}

///|
test "private fees do not reopen another buyer’s integral share" {
  let a = game(Cost, 3, [0.0, 3.0, 7.0, 9.0, 4.0, 4.0, 8.0, 10.0])
  let b = shared_cost(3, [
    { users: 1, fee: 3.0 / 11.0, },
    { users: 2, fee: 8.0 / 11.0, },
  ])
  let g = a.combine(b)
  let y = g.weighted_split([1.0, 1.0, 1.0])
  let s = g.settle(y, 1.0)
  let mut sum = 0.0
  for
    order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
    let serial = g.serial(order)
    sum += serial[2]
  }
  assert_eq(sum, 12.0)
  assert_eq(y[2], 2.0)
  assert_eq(s.units, [2, 7, 2])
}

///|
test "a private transfer cannot open a refund for a third member" {
  let a = game(Cost, 3, [0.0, 2.0, 2.0, 3.0, 2.0, 1.0, 1.0, 2.0])
  let f = 1.0 / 3.0
  let g = a.combine(game(Cost, 3, [0.0, f, -f, 0.0, 0.0, f, -f, 0.0]))
  let y = g.weighted_split([1.0, 1.0, 1.0])
  let s = g.settle(y, 1.0)
  let mut sum = 0.0
  for
    order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
    let serial = g.serial(order)
    sum += serial[2]
  }
  assert_eq(sum, 0.0)
  assert_eq(y[2], 0.0)
  assert_eq(s.units, [1, 1, 0])
}

///|
test "independent income cannot change the rounding of a weighted pair" {
  let g = game(Benefit, 3, [0.0, 3.0, 1.0, 0.0, 1.0, 4.0, 2.0, 1.0])
  for w in [1.0, 1.0 / 3.0, 0.1 / 4096.0, 0.3 / 8192.0] {
    assert_eq(g.settle(g.weighted_split([0.3, 0.1, w]), 1.0).units, [0, 0, 1])
  }
}

///|
test "a null member cannot change the stability of a weighted bill" {
  let g = game(Cost, 4, [
    0.0, 0.0, 0.0, 4.0, 6.0, 2.0, 1.0, 1.0, 0.0, 0.0, 0.0, 4.0, 6.0, 2.0, 1.0, 1.0,
  ])
  for w in [1.0, 8193.0 / 8192.0, 1.0 / 3.0] {
    let y = g.weighted_split([0.1, 0.2, 0.3, w])
    let p = g.settle(y, 1.0)
    assert_eq(p.units, [0, 1, 0, 0])
    assert_false(p.status.stable)
  }
}

///|
test "dividend prices preserve a grand discount without pair rebates" {
  let x = 200.0 / 3.0
  let g = from_dividends(Cost, 3, [
    0.0,
    x,
    100.0,
    0.0,
    100.0 - x,
    0.0,
    0.0,
    -24.0,
  ])
  let s = g.savings()
  let r = s.region().unwrap()
  assert_eq(s.settle(r.mean, 0.01).units, [800, 800, 800])
  assert_eq(r.vertices.length(), 3)
}

///|
test "exporting a joint discount does not invent two-person rebates" {
  let x = 600.0 / 11.0
  let base = shared_cost(3, [
    { users: 1, fee: x, },
    { users: 2, fee: 100.0, },
    { users: 4, fee: 100.0 - x, },
  ])
  let g = base.combine(
    game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -30.0]),
  )
  let copy = from_dividends(Cost, 3, g.dividends())
  for m in 0..<=7 {
    assert_eq(g.amount(m), copy.amount(m))
  }
  for h in [g, copy] {
    let s = h.savings()
    let r = s.region().unwrap()
    let p = s.settle(r.mean, 0.01)
    let b = h.settle(
      [x - r.mean[0], 100.0 - r.mean[1], 100.0 - x - r.mean[2]],
      0.01,
    )
    assert_eq(p.units, [1000, 1000, 1000])
    assert_eq(b.units, [4455, 9000, 3545])
  }
}

///|
test "changing the common weight unit cannot introduce a transfer" {
  let g = game(Benefit, 2, [0.0, 2.0, 4.0, 0.0])
  let w = 1.000000001638
  assert_eq(g.settle(g.weighted_split([w, 2.0 * w]), 1.0).units, [0, 0])
  let h = game(Benefit, 2, [0.0, 1.0, 3.0, 0.0])
  let t = 1.000000000004
  assert_eq(h.settle(h.weighted_split([t, 3.0 * t]), 1.0).units, [0, 0])
}

///|
test "scaling all weights by the same factor preserves the payer and stability" {
  let g = game(Cost, 3, [0.0, 0.0, 0.0, 4.0, 8.0, 3.0, 2.0, 1.0])
  for w in [1.0, 1.000000001638] {
    let s = g.settle(g.weighted_split([w, 2.0 * w, 4.0 * w]), 1.0)
    assert_eq(s.units, [0, 1, 0])
    assert_false(s.status.stable)
  }
}

///|
test "an unchanged team on a common price grid retains the same weighted bill" {
  let g = game(Cost, 3, [0.0, 2.0, 0.0, 1.0, -1.0 / 3.0, 8.0 / 3.0, 2.0, 0.0])
  for h in [g, g.restrict([0, 1, 2]), g.quotient([1, 2, 4])] {
    let bill = h.settle(h.weighted_split([1.0, 1.0, 1.0]), 1.0)
    assert_eq(bill.units, [1, -1, 0])
    assert_false(bill.status.stable)
  }
}

///|
test "losslessly rebuilt prices retain an exactly zero weighted share" {
  let g = game(Cost, 3, [
    0.0, 0.666708984375, 0.0, 2.6667724609375, 3.0001904296875, 1.0000634765625,
    3.0001904296875, 1.0,
  ])
  let h = from_dividends(Cost, 3, g.dividends())
  for m in 0..<8 {
    assert_eq(g.amount(m), h.amount(m))
  }
  for model in [g, h] {
    let s = model.settle(model.weighted_split([1.0, 2.0, 3.0]), 1.0)
    assert_eq(s.units, [1, 0, 0])
    assert_false(s.status.stable)
  }
}

///|
test "removing a dummy cannot make it possible to charge another member" {
  // In units of 1/204800 the exact weighted shares are 204800/3,
  // 409600/3 and zero. The third member has no adjacent unit to offer.
  let v = [
    0.0, 0.666708984375, 0.0, 2.6667724609375, 3.0001904296875, 1.0000634765625,
    3.0001904296875, 1.0,
  ]
  for kind in [Cost, Benefit] {
    let h = game(kind, 4, Array::makei(16, m => v[m & 7]))
    for g in [h.restrict([0, 1, 2]), h.conditional(8).1, h.quotient([1, 2, 12])] {
      assert_eq(g.values, v)
      let shares = g.weighted_split([1.0, 2.0, 3.0])
      let bill = g.settle(shares, 1.0)
      assert_eq(bill.units, if kind == Cost { [1, 0, 0] } else { [0, 1, 0] })
      assert_false(bill.status.stable)
      assert_eq(shares[2], 0.0)
    }
  }
}

///|
test "an empty reward schedule leaves the original interaction grid intact" {
  let g = game(Benefit, 3, [
    0.0, 0.666708984375, 0.0, 2.6667724609375, 3.0001904296875, 1.0000634765625,
    3.0001904296875, 1.0,
  ])
  let z = game(Benefit, 3, Array::make(8, 0.0))
  for source in [g, from_dividends(Benefit, 3, g.dividends())] {
    for model in [source.combine(z), z.combine(source)] {
      let s = model.weighted_split([1.0, 2.0, 3.0])
      assert_eq(model.settle(s, 1.0).units, [0, 1, 0])
      assert_eq(s[2], 0.0)
      assert_eq(model.dividends(), g.dividends())
    }
  }
}

///|
test "the sum of two weights exactly matches the remaining weight" {
  // The only interactions are +2 on AB, +1 on C and -2 on ABC.
  // In both the input doubles and the decimal weights, C gets zero.
  let g = game(Cost, 3, [0.0, 0.0, 0.0, 2.0, 1.0, 1.0, 1.0, 1.0])
  for
    w in [
      [1.000000002823, 2.000000000453, 3.000000003276],
      [1.0002197265625, 2.0006591796875, 3.00087890625],
    ] {
    assert_eq(Sum::zero().add(w[0]).add(w[1]).add(-w[2]).value(), 0.0)
    let q = g.weighted_split(w)
    let bill = g.settle(q, 1.0)
    assert_eq(bill.units, [0, 1, 0])
    assert_false(bill.status.stable)
    assert_eq(q[2], 0.0)
    let changed = g.weighted_split([w[0], w[1], next_above(w[2])])
    assert_true(changed[2] < 0.0)
  }
}

///|
test "prepaying an unrelated component keeps the exact interaction prices" {
  let delta = [
    0.0, 0.666708984375, 0.0, 2.0000634765625, 3.0001904296875, -2.6668359375, 0.0,
    -2.000126953125,
  ]
  for prepaid in [0.0, 1.0, 0.125, 1.0 / 3.0] {
    let d = delta + Array::make(8, 0.0)
    d[8] = prepaid
    let h = from_dividends(Cost, 4, d)
    let (_, g) = h.conditional(8)
    let q = g.weighted_split([1.0, 2.0, 3.0])
    let bill = g.settle(q, 1.0)
    assert_eq(bill.units, [1, 0, 0])
    assert_false(bill.status.stable)
    assert_eq(g.dividends(), delta)
  }
}

///|
test "one weight basis across overlapping interactions preserves cancellation" {
  // a+b = 2c exactly. A's 4a/(a+b) and -6a/(a+b+c) cancel.
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 4.0, 2.0, 2.0, 8.0, 6.0])
  for k in [1.0, 2.0] {
    let w = [1.000000000251 * k, 2.0 * k, 1.5000000001255 * k]
    let x = g.weighted_split(w)
    assert_eq(g.settle(x, 1.0).units, [0, 3, 3])
    assert_eq(x[0], 0.0)
    assert_true(g.weighted_split([w[0], w[1], next_above(w[2])])[0] > 0.0)
  }
}

///|
test "rescaling overlapping weights keeps the billing stability verdict" {
  let g = game(Cost, 4, [
    0.0, 1.0, 0.0, 5.0, 1.0, 2.0, 1.0, 0.0, 1.0, 0.0, 1.0, 4.0, 4.0, 3.0, 4.0, 1.0,
  ])
  for k in [1.0, 2.0] {
    let a = 1.000000000251 * k
    let w = [a, 2.0 * k, 1.5000000001255 * k, a]
    let x = g.weighted_split(w)
    let s = g.settle(x, 1.0)
    assert_eq(s.units, [0, 0, 0, 1])
    assert_false(s.status.stable)
    assert_eq(x[0], 0.0)
    assert_eq(x[1], 0.0)
  }
}

///|
test "a hub and separate spokes have no three-way connection fee on export" {
  let x = 1300.0 / 14.0
  let g = network(4, [
    { a: 4, b: 0, cost: 500.0, },
    { a: 4, b: 1, cost: 500.0, },
    { a: 4, b: 2, cost: 500.0, },
    { a: 4, b: 3, cost: 40.0, },
    { a: 3, b: 0, cost: x, },
    { a: 3, b: 1, cost: 45.0, },
    { a: 3, b: 2, cost: 100.0 - x, },
  ]).connection_cost()
  let discount = Array::make(16, 0.0)
  discount[15] = -30.0
  let h = g.combine(game(Cost, 4, discount))
  // Each edge changes only its own member's private price when the
  // hub joins. The sole multi-spoke interaction is the grand discount.
  for source in [g, h] {
    let d = source.dividends()
    for mask in [11, 13, 14] {
      assert_eq(d[mask], 0.0)
    }
  }
  let exported = from_dividends(Cost, 4, h.dividends())
  for source in [h, exported] {
    let (_, fixed) = source.conditional(8)
    let s = fixed.savings()
    assert_eq(s.settle(s.region().unwrap().mean, 0.01).units, [1000, 1000, 1000])
  }
}

///|
test "duplicating zero weighted shares cannot create a transfer" {
  let p = 1.0001708984375
  let g = game(Benefit, 2, [0.0, p, 2.0 * p, 0.0])
  for h in [g, g.combine(g), g.combine(g).combine(g)] {
    // In each copy, A has (2p - 2p)/3 and B gets the remainder.
    let x = h.weighted_split([1.0, 2.0])
    assert_eq(h.settle(x, 1.0).units, [0, 0])
    assert_eq(x, [0.0, 0.0])
  }
}

///|
test "an exactly offsetting invoice must not open an extra stable bill" {
  let p = 1.0001708984375
  let v = [0.0, p, 2.0 * p, 0.0]
  let a = game(Cost, 3, v + v)
  let b = game(Cost, 3, [0.0, 2.0, 1.0, 0.0, 2.0, -1.0, 1.0, 1.0])
  for g in [a.combine(b), b.combine(a)] {
    let x = g.weighted_split([1.0, 2.0, 1.0])
    let s = g.settle(x, 1.0)
    assert_eq(s.units, [0, 0, 1])
    assert_false(s.status.stable)
    assert_eq(x, [0.0, 2.0 / 3.0, 1.0 / 3.0])
  }
}

///|
test "cancelling a mixed invoice preserves the direction of a real transfer" {
  let p = 1.0000244140625
  let g = game(Benefit, 2, [0.0, p, 2.0 * p, 0.0])
  for e in [-1.0e-18, 1.0e-18] {
    let delta = game(Benefit, 2, [0.0, e, -e, 0.0])
    // The p terms cancel in (2 * (p + e) - (2p - e)) / 3.
    for h in [g.combine(delta), g.combine(g).combine(delta)] {
      let x = h.weighted_split([1.0, 2.0])
      assert_eq(h.settle(x, 1.0).units, if e < 0.0 { [-1, 1] } else { [0, 0] })
      assert_eq(x, [e, -e])
    }
  }
}

///|
test "each member keeps a private cent after offsetting weighted prices" {
  let p = 1.0001708984375
  let g = game(Benefit, 2, [0.0, p, 2.0 * p, 0.0])
  let fee = game(Benefit, 2, [0.0, 0.01, 0.01, 0.02])
  for h in [g.combine(fee), fee.combine(g), g.combine(g).combine(fee)] {
    let x = h.weighted_split([1.0, 2.0])
    assert_eq(h.settle(x, 0.01).units, [1, 1])
    assert_eq(x, [0.01, 0.01])
  }
}

///|
test "a fixed private cent cannot be used to buy stability" {
  let p = 1.0101708984375
  let v = [0.0, p, 2.0 * p, 0.0]
  let g = game(Cost, 3, v + v)
    .combine(game(Cost, 3, [0.0, -1.0, -2.0, 0.0, 0.0, -1.0, -2.0, 0.0]))
    .combine(game(Cost, 3, [0.0, 0.02, 0.01, 0.0, 0.02, -0.01, 0.01, 0.01]))
    .combine(game(Cost, 3, [0.0, 0.01, 0.0, 0.01, 0.0, 0.01, 0.0, 0.01]))
  let x = g.weighted_split([1.0, 2.0, 1.0])
  let s = g.settle(x, 0.01)
  assert_eq(s.units, [1, 0, 1])
  assert_false(s.status.stable)
  assert_eq(x[0], 0.01)
}

///|
test "a zero weighted contribution leaves multiple cents aligned" {
  let p = 1.0001708984375
  let zero = game(Benefit, 2, [0.0, p, 2.0 * p, 0.0])
  let base = game(Benefit, 2, [0.0, 0.01, 0.01, 0.08])
  // A's share in cents is (2 * 1 - 1 + 8) / 3 = 3. The other
  // contribution cancels in full, including before the conversion.
  for g in [zero.combine(base), base.combine(zero)] {
    let x = g.weighted_split([1.0, 2.0])
    assert_eq(g.settle(x, 0.01).units, [3, 5])
    assert_eq(x, [0.03, 0.05])
  }
}

///|
test "two private cent invoices cannot unlock an extra stable bill" {
  let p = 1.0101708984375
  let v = [0.0, p, 2.0 * p, 0.0]
  let g = game(Cost, 3, v + v)
    .combine(game(Cost, 3, [0.0, -1.0, -2.0, 0.0, 0.0, -1.0, -2.0, 0.0]))
    .combine(game(Cost, 3, [0.0, 0.02, 0.01, 0.0, 0.02, -0.01, 0.01, 0.01]))
    .combine(game(Cost, 3, [0.0, 0.01, 0.0, 0.01, 0.0, 0.01, 0.0, 0.01]))
    .combine(game(Cost, 3, [0.0, 0.02, 0.0, 0.02, 0.0, 0.02, 0.0, 0.02]))
  let x = g.weighted_split([1.0, 2.0, 1.0])
  let s = g.settle(x, 0.01)
  assert_eq(s.units, [3, 0, 1])
  assert_false(s.status.stable)
  assert_eq(x[0], 0.03)
}

///|
test "a pair paid in sevenths cannot move an unrelated cent" {
  let x = 5.0 / 7.0
  let pair = game(Benefit, 3, [0.0, x, 1.0 - x, 1.0, 0.0, x, 1.0 - x, 1.0])
  let base = game(Benefit, 3, [0.0, 0.32, 0.63, 0.95, 0.56, 0.58, 0.59, 0.61])
  // C's base share is 56 - 30*7/10 - 60*7/12 = 0 cents.
  // Removing C does not change a single quote on the other invoice.
  for g in [base.combine(pair), pair.combine(base)] {
    let y = g.weighted_split([3.0, 5.0, 7.0])
    assert_eq(g.settle(y, 0.01).units, [94, 67, 0])
    assert_eq(y[2], 0.0)
  }
}

///|
test "packing proportional quotes on separate invoices preserves both cents" {
  let p = 1.0000009765625
  let a = game(Benefit, 2, [0.0, p, 0.01, 0.0])
  let b = game(Benefit, 2, [0.0, 0.01, 2.0 * p, 0.08])
  let together = game(Benefit, 2, [0.0, p, 2.0 * p, 0.0]).combine(
    game(Benefit, 2, [0.0, 0.01, 0.01, 0.08]),
  )
  for g in [a.combine(b), b.combine(a), together] {
    assert_eq(g.values, together.values)
    let x = g.weighted_split([1.0, 2.0])
    assert_eq(g.settle(x, 0.01).units, [3, 5])
    assert_eq(x, [0.03, 0.05])
  }
}

///|
test "separate proportional charges cannot make an unstable payment stable" {
  let p = 1.0100009765625
  let a = [0.0, p, 0.0, 0.0]
  let b = [0.0, 0.0, 2.0 * p, 0.0]
  let g = game(Cost, 3, a + a)
    .combine(game(Cost, 3, b + b))
    .combine(game(Cost, 3, [0.0, -1.0, -2.0, 0.0, 0.0, -1.0, -2.0, 0.0]))
    .combine(game(Cost, 3, [0.0, 0.02, 0.01, 0.0, 0.02, -0.01, 0.01, 0.01]))
    .combine(game(Cost, 3, [0.0, 0.01, 0.0, 0.01, 0.0, 0.01, 0.0, 0.01]))
    .combine(game(Cost, 3, [0.0, 0.02, 0.0, 0.02, 0.0, 0.02, 0.0, 0.02]))
  let x = g.weighted_split([1.0, 2.0, 1.0])
  let bill = g.settle(x, 0.01)
  assert_eq(bill.units, [3, 0, 1])
  assert_false(bill.status.stable)
  assert_eq(x[0], 0.03)
}

///|
test "an exact triple of a long quote need not share its binary subdivision" {
  let p = 1.000010108947754
  let a = game(Benefit, 2, [0.0, p, 0.01, 0.0])
  let b = game(Benefit, 2, [0.0, 0.01, 3.0 * p, 0.1])
  // Both the supplied values and their decimal spellings cancel:
  // (3 * (p + 0.01) - (3p + 0.01) + 0.10) / 4 = 0.03.
  assert_eq(wide_product(3.0, p).lo, 0.0)
  for g in [a.combine(b), b.combine(a)] {
    let shares = g.weighted_split([1.0, 3.0])
    assert_eq(g.settle(shares, 0.01).units, [3, 7])
    assert_eq(shares, [0.03, 0.07])
  }
}

///|
test "exact aligned shares reversed without combining any quotes" {
  let p = 4.0 / 3.0
  let g = game(Benefit, 2, [0.0, p + 0.125, 1.25, 0.375])
  let x = g.weighted_split([p, 1.0])
  let s = g.settle(x, 0.125)
  assert_eq(p + 0.125 - p, 0.125)
  assert_eq(g.settle([0.125, 0.25], 0.125).units, [1, 2])
  assert_eq(s.units, [1, 2])
}

///|
test "same exact quote and weight cannot create a payment" {
  let p = 1.0 / 3.0
  let g = game(Benefit, 2, [0.0, p, 0.25, 0.0])
  let x = g.weighted_split([p, 0.25])
  let s = g.settle(x, 0.01)
  assert_eq(g.settle([0.0, 0.0], 0.01).units, [0, 0])
  assert_eq(s.units, [0, 0])
}

///|
test "a zero contribution invoice cannot unlock six and twenty-six cents" {
  let p = 1.0000000000034
  let w = [1.0, 5.0]
  let z = game(Benefit, 2, [0.0, p, 5.0 * p, 0.0])
  let b = game(Benefit, 2, [0.0, 0.01, 0.01, 0.32])
  let g = z.combine(b)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  assert_eq(z.weighted_split(w), [0.0, 0.0])
  assert_eq(b.weighted_split(w), [0.06, 0.26])
  assert_eq(g.settle(b.weighted_split(w), 0.01).units, [6, 26])
  assert_eq(s.units, [6, 26])
}

///|
test "a zero weighted invoice changes the chosen bill and stability" {
  let p = 1.0080000000012
  let w = [1.0, 5.0, 1.0]
  let z = game(Cost, 3, [0.0, p, 5.0 * p, 0.0, 0.0, p, 5.0 * p, 0.0])
  let d = game(Cost, 3, [0.0, -1.0, -5.0, 0.0, 0.0, -1.0, -5.0, 0.0])
  let b = game(Cost, 3, [0.0, 0.01, 0.02, 0.0, 0.02, 0.0, -0.01, 0.01])
  let h1 = game(Cost, 3, [0.0, 0.01, 0.0, 0.01, 0.0, 0.01, 0.0, 0.01])
  let h2 = game(Cost, 3, [0.0, 0.02, 0.0, 0.02, 0.0, 0.02, 0.0, 0.02])
  let g = z.combine(d).combine(b).combine(h1).combine(h2)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  let t = g.settle(d.combine(b).combine(h1).combine(h2).weighted_split(w), 0.01)
  assert_eq(z.weighted_split(w), [0.0, 0.0, 0.0])
  assert_eq(t.units, [3, 0, 1])
  assert_false(t.status.stable)
  assert_eq(s.units, t.units)
  assert_false(s.status.stable)
}

///|
test "an exact proportional quote can exceed the single tick range" {
  // 2p and p are exact multiples on both the original and decimal
  // grids. The remaining table pays three cents and five cents.
  let p = 512.0000000000005
  let a = game(Benefit, 2, [0.0, p, 0.01, 0.0])
  let b = game(Benefit, 2, [0.0, 0.01, 2.0 * p, 0.08])
  for g in [a.combine(b), b.combine(a)] {
    let x = g.weighted_split([1.0, 2.0])
    assert_eq(g.settle(x, 0.01).units, [3, 5])
    assert_eq(x, [0.03, 0.05])
  }
}

///|
test "both proportional prices can need more than 53 bits in decimal ticks" {
  let p = 100.00000000000364
  let z = game(Benefit, 2, [0.0, p, 125.0 * p, 0.0])
  let base = game(Benefit, 2, [0.0, 0.01, 0.01, 2.54])
  let g = z.combine(base)
  let w = [1.0, 125.0]
  // (125*1 - 1 + 254) / 126 = 3 cents.
  assert_eq(g.settle(g.weighted_split(w), 0.01).units, [3, 251])
  for e in [-1.0e-18, 1.0e-18] {
    let h = z.combine(game(Benefit, 2, [0.0, e, -e, 0.0]))
    assert_eq(h.weighted_split(w), [e, -e])
  }
}

///|
test "a proportional pair preserves a separately quoted transfer" {
  let w = [0.1, 0.3]
  let z = game(Benefit, 2, [0.0, 0.1, 0.3, 0.0])
  let e = 1.0e-18
  let h = game(Benefit, 2, [0.0, -e, e, 0.0])
  let g = z.combine(h)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  assert_eq(z.weighted_split(w), [0.0, 0.0])
  assert_eq(h.weighted_split(w), [-e, e])
  assert_eq(g.settle([-e, e], 0.01).units, [-1, 1])
  assert_eq(s.units, [-1, 1])
  assert_eq(x, [-e, e])
}

///|
test "opposite invoices of ordinary size retain their strict difference" {
  let w = [0.1, 0.3]
  let z = game(Benefit, 2, [0.0, 0.1, 0.3, 0.0])
  let a = 0.03125
  let b = 0.03125000000000001
  let h = game(Benefit, 2, [0.0, a, -a, 0.0]).combine(
    game(Benefit, 2, [0.0, -b, b, 0.0]),
  )
  let g = z.combine(h)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  assert_true(b > a)
  assert_eq(h.weighted_split(w), [a - b, b - a])
  assert_eq(g.settle([a - b, b - a], 0.01).units, [-1, 1])
  assert_eq(s.units, [-1, 1])
}

///|
test "a zero weighted pair must not exclude the only stable bill" {
  let w = [0.1, 0.3, 0.1]
  let b = game(Cost, 3, [0.0, -1.0, 1.0, 6.0, 1.0, 3.0, 3.0, 1.0])
  let z = game(Cost, 3, [0.0, 0.1, 0.3, 0.0, 0.0, 0.1, 0.3, 0.0])
  let e = 1.0 / 576460752303423488.0
  let h = game(Cost, 3, [0.0, -e, e, 0.0, 0.0, -e, e, 0.0])
  let g = b.combine(z).combine(h)
  let x = g.weighted_split(w)
  let s = g.settle(x, 1.0)
  let t = g.settle([-e, 0.25, 0.75], 1.0)
  assert_eq(b.weighted_split(w), [0.0, 0.25, 0.75])
  assert_eq(z.weighted_split(w), [0.0, 0.0, 0.0])
  assert_eq(h.weighted_split(w), [-e, e, 0.0])
  assert_eq(t.units, [-1, 1, 1])
  assert_true(t.status.stable)
  assert_eq(s.units, t.units)
  assert_true(s.status.stable)
}

///|
test "exact aligned benefit must not move a cent" {
  let w = [0.1, 1.0001220703125]
  let z = game(Benefit, 2, [0.0, 0.2, 2.000244140625, 0.0])
  let p = game(Benefit, 2, [0.0, 0.01, 0.01, 0.02])
  let g = z.combine(p)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  assert_eq(z.weighted_split(w), [0.0, 0.0])
  assert_eq(p.weighted_split(w), [0.01, 0.01])
  assert_eq(g.settle([0.01, 0.01], 0.01).units, [1, 1])
  assert_eq(s.units, [1, 1])
}

///|
test "two zero splits should not create a transfer" {
  let w = [0.1, 0.1, 1.0001220703125]
  let p = game(Benefit, 3, [0.0, 0.1, 0.1, 0.0, 0.0, 0.1, 0.1, 0.0])
  let q = game(Benefit, 3, [
    0.0, 0.0, 0.8, 0.8, 8.0009765625, 8.0009765625, 0.0, 0.0,
  ])
  let g = p.combine(q)
  let x = g.weighted_split(w)
  let s = g.settle(x, 0.01)
  assert_eq(p.weighted_split(w), [0.0, 0.0, 0.0])
  assert_eq(q.weighted_split(w), [0.0, 0.0, 0.0])
  assert_eq(g.settle([0.0, 0.0, 0.0], 0.01).units, [0, 0, 0])
  assert_eq(s.units, [0, 0, 0])
}

///|
test "zero contribution cuts off the only stable adjacent bill" {
  let w = [0.1, 1.0001220703125, 4.0]
  let p = game(Cost, 3, [0.0, 0.015625, 4.0, 4.0, 14.5, 14.5, 1.0, 1.0])
  let h = game(Cost, 3, [
    0.0, -0.015625000000000003, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
  ])
  let z = game(Cost, 3, [
    0.0, -0.1, -2.000244140625, 0.1, 4.0, -0.2, 1.999755859375, 0.0,
  ])
  let base = p.combine(h)
  let g = base.combine(z)
  let control = base.weighted_split(w)
  let t = g.settle(control, 1.0)
  let x = g.weighted_split(w)
  let s = g.settle(x, 1.0)
  assert_eq(z.weighted_split(w), [0.0, 0.0, 0.0])
  assert_eq(t.units, [-1, 1, 1])
  assert_true(t.status.stable)
  assert_eq(s.units, t.units)
  assert_true(s.status.stable)
}
