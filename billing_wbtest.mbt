///|
test "identical integer-unit violation, choose the closer bill" {
  let q = 1000.0 / 3.0
  let g = game(Cost, 2, [0.0, 2.0 * q, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [3, 1])
}

///|
test "amount-scaling control in pure integer units" {
  let g = game(Cost, 2, [0.0, 2.0, 1.0, 4.0])
  let s = g.settle([2.875, 1.125], 1.0)
  assert_true(s.units == [3, 1])
}

///|
test "ordinary rate calculated from two fees" {
  let q = 0.05 + 0.01
  let g = game(Cost, 2, [0.0, 2.0 * q, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [3, 1])
}

///|
test "price gap below or equal to 1e-7" {
  let g = game(Cost, 2, [0.0, 0.1, 4.0, 4.1000001])
  let u = g.audit([0.1000001, 4.0])
  assert_true(u.maximum == 1.0e-7 && u.stable)
  if g.convexity_witness() is Some(_) {
    fail("false violation at inclusive threshold")
  }
}

///|
test "positive and negative controls" {
  let g = game(Cost, 2, [0.0, 0.1, 4.0, 4.10000009])
  let h = game(Cost, 2, [0.0, 0.1, 4.0, 4.10000011])
  assert_true(g.convexity_witness() is None && h.convexity_witness() is Some(_))
}

///|
test "benefit and reversed members" {
  let q = 1000.0 / 3.0
  let g = game(Benefit, 2, [0.0, -q, -2.0 * q, -4.0 * q])
  let s = g.settle([-1.125 * q, -2.875 * q], q)
  assert_true(s.units == [-1, -3])
}

///|
test "real first-score advantage has precedence over distance" {
  let q = 1000.0 / 3.0
  let g = game(Cost, 2, [0.0, 2.0 * q - 0.00000001, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [2, 2])
}

///|
test "negated benefit mirror" {
  let g = game(Benefit, 2, [0.0, -0.1, -4.0, -4.1000001])
  assert_true(g.convexity_witness() is None)
}

///|
test "binary gap strictly inside tolerance at higher rates" {
  let g = game(Cost, 2, [0.0, 207657.5, 189232.6, 396890.1000001])
  if g.convexity_witness() is Some(_) {
    fail("gap within threshold")
  }
}

///|
test "stable shared subscription and identical member-only surcharge" {
  let q = 10.0 / 3.0
  let g = shared_cost(3, [
    { users: 7, fee: 16.0 * q, },
    { users: 2, fee: 16.0 * q, },
  ])
  let target = [4.875 * q, 16.125 * q, 11.0 * q]
  let first = g.audit([5.0 * q, 16.0 * q, 11.0 * q])
  let second = g.audit([4.0 * q, 17.0 * q, 11.0 * q])
  assert_true(g.audit(target).stable && first.stable && second.stable)
  let s = g.settle(target, q)
  assert_true(s.units == [5, 16, 11])
}

///|
test "stable identical inputs expressed as unit counts" {
  let g = shared_cost(3, [{ users: 7, fee: 16.0, }, { users: 2, fee: 16.0, }])
  assert_true(g.settle([4.875, 16.125, 11.0], 1.0).units == [5, 16, 11])
}

///|
test "inclusive decimal budget alignment" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.0000001])
  assert_true(g.settle([0.50000005, 0.50000005], 1.0).status.stable)
}

///|
test "inclusive decimal target balance" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.0])
  assert_true(g.settle([0.50000005, 0.50000005], 1.0).status.stable)
}

///|
test "reject budget and balance discrepancies above the audit threshold" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.000000101])
  let a = Ok(g.settle([0.5, 0.500000101], 1.0)) catch { e => Err(e) }
  guard a is Err(InvalidQuantum) else { fail("budget") }
  let b = Ok(g.settle([0.5, 0.5], 1.0)) catch { e => Err(e) }
  guard b is Err(Unbalanced) else { fail("target") }
}

///|
test "a proper coalition's units need more than 32 bits" {
  let g = game(Cost, 6, Array::make(64, 0.0))
  let s = g.settle(
    [999999.99975, 1000000.0, 1000000.0, -999999.99975, -1000000.0, -1000000.0],
    0.001,
  )
  assert_true(s.units[0] == 999999999 && s.units[3] == -999999999)
}

///|
test "certificate verifies the same inclusive primal threshold as audit" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 3.0])
  let proof = g.certificate(g.least_core())
  let x = [1.0000001, 1.9999999]
  assert_true(g.audit(x).stable && g.verify(x, 0.0, proof))
  assert_false(g.verify([1.000000101, 1.999999899], 0.0, proof))
}

///|
test "certificate dual bound uses the inclusive threshold" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 5.0])
  let proof = g.certificate(g.least_core())
  assert_true(g.verify([2.0, 3.0], 1.0000001, proof))
  assert_false(g.verify([2.0, 3.0], 1.000000101, proof))
}

///|
test "active constraint at the decimal threshold is included" {
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 4.0000001, 1.0, 5.0, 5.0, 9.0])
  let z = g.least_core()
  assert_true(z.epsilon == 2.0 && z.binding.contains(3))
  assert_true(g.verify(z.allocation, z.epsilon, g.certificate(z)))
}

///|
test "fractional benefit quotes use a shared scale in the lower bound" {
  let g = game(Benefit, 2, [0.0, 654.85, 424.61, 1091.92])
  let proof = g.certificate(g.least_core())
  assert_true(g.verify([661.08, 430.84], -6.2299999, proof))
  assert_false(g.verify([661.08, 430.84], -6.229999899, proof))
}

///|
test "decimal elimination preserves boundary binding groups" {
  let g = game(Benefit, 3, [
    0.0, -127.39, -59.22, -298.6100001, -109.86, -466.25, -398.08, -632.47,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(l.binding.contains(3))
}

///|
test "unrelated repeating quotes leave a decimal basis intact" {
  let g = game(Benefit, 3, [
    0.0, -175.38, -124.24, -412.1700001, -29.49, -350.75333333333333, -299.61333333333334,
    -666.76,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(g.audit(l.allocation).maximum == l.epsilon)
  assert_true(l.binding.contains(3))
}

///|
test "infeasible basis must not displace a balanced optimum" {
  let g = game(Cost, 4, [
    0.0, 93.97, 127.67, 317.2400001, 36.43, 259.3333333333333, 293.03333333333336,
    482.60333333333335, 29.59, 252.49333333333334, 286.1933333333333, 475.7633333333333,
    194.95333333333335, 384.5233333333333, 418.22333333333336, 670.06,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(g.audit(l.allocation).maximum == l.epsilon)
  assert_true(l.binding.contains(3) && l.epsilon == 95.6)
}

///|
test "equal unit caps keep the nearer stable bill at a computed rate" {
  for q in [0.06, 0.05 + 0.01] {
    let g = game(Cost, 2, [0.0, 0.54, q, 0.54])
    let s = g.settle([0.5325, 0.0075], q)
    assert_true(s.units == [9, 0] && s.paid == [0.54, 0.0])
    assert_true(s.status.stable && s.squared_distance < 0.000113)
  }
}

///|
test "equal unit gaps including zero survive scaling, reflection and reordering" {
  for q in [1.0, 1.0 / 3.0, 1000.0 / 3.0, 0.05 + 0.01] {
    for kind in [Cost, Benefit] {
      let sign = if kind == Cost { 1 } else { -1 }
      let rate = sign.to_double() * q
      for pair in [[5.0, 2.0, 6.0], [4.0, 3.0, 8.0]] {
        let g = game(kind, 2, [
          0.0,
          pair[0] * rate,
          pair[1] * rate,
          pair[2] * rate,
        ])
        let t = [4.875 * rate, (pair[2] - 4.875) * rate]
        let expected = [5 * sign, (pair[2].to_int() - 5) * sign]
        for order in [[0, 1], [1, 0]] {
          let bill = g.restrict(order).settle(order.map(i => t[i]), q)
          assert_true(bill.units == order.map(i => expected[i]))
        }
      }
    }
  }
}

///|
test "one representable step below a cap is still a real violation" {
  let q = 1.0 / 3.0
  let cap = ((5.0 * q).reinterpret_as_uint64() - 1UL).reinterpret_as_double()
  let g = game(Cost, 2, [0.0, cap, 2.0 * q, 6.0 * q])
  assert_true(g.settle([4.875 * q, 1.125 * q], q).units == [4, 2])
}

///|
test "nonintegral quotes separated by an exact number of recurring units tie" {
  let q = 1.0 / 3.0
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    let sign = s.to_double()
    for order in [[0, 1], [1, 0]] {
      let g = game(kind, 2, [0.0, 1.75, 0.75, 8.0 * q].map(x => x * sign)).restrict(
        order,
      )
      let bill = g.settle(order.map(i => [1.75, 11.0 / 12.0][i] * sign), q)
      assert_true(bill.units == order.map(i => [5, 3][i] * s))
      assert_true(bill.status.maximum == 0.25 && bill.squared_distance < 0.014)
    }
  }
}

///|
test "recurring unit gaps cancel across distinct exact cent offsets" {
  let q = 1.0 / 3.0
  for j in 1..<100 {
    let a = (100 + j).to_double() / 100.0
    let b = j.to_double() / 100.0
    let g = game(Cost, 2, [0.0, a, b, 8.0 * q])
    let s = g.settle([1.75, 11.0 / 12.0], q)
    assert_true(s.units == [5, 3] && s.squared_distance < 0.014)
    let lower = game(Cost, 2, [0.0, a, b - 0.00000001, 8.0 * q])
    assert_true(lower.settle([1.75, 11.0 / 12.0], q).units == [6, 2])
  }
}

///|
test "decimal billing units cancel the common fractional surcharge" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    for order in [[0, 1], [1, 0]] {
      let g = game(
        kind,
        2,
        [0.0, 1.8333333333333333, 1.3333333333333333, 3.2].map(v => {
          v * s.to_double()
        }),
      ).restrict(order)
      let b = g.settle(order.map(i => [1.89, 1.31][i] * s.to_double()), 0.1)
      assert_true(b.units == order.map(i => [19, 13][i] * s))
      assert_true(b.squared_distance < 0.000201)
    }
  }
}

///|
test "recurring rate and decimal caps agree with rescaled integer units" {
  for s in [1, -1] {
    for order in [[0, 1], [1, 0]] {
      for k in [1.0, 3.0] {
        let scale = k * s.to_double()
        // Scale exact cents, not the rounded binary 533.33.
        let cents = [0.0, 53333.0, 3333.0, 60000.0]
        let g = game(
          if s > 0 {
            Cost
          } else {
            Benefit
          },
          2,
          cents.map(x => scale * x / 100.0),
        ).restrict(order)
        let bill = g.settle(
          order.map(i => [535.0, 65.0][i] * scale),
          100.0 * k / 3.0,
        )
        assert_true(bill.units == order.map(i => [16, 2][i] * s))
        assert_true(bill.squared_distance <= 5.556 * k * k)
      }
    }
  }
  // A real difference, even below audit tolerance, outranks distance.
  let raised = game(Cost, 2, [0.0, 1599.9900000000002, 99.99, 1800.0])
  assert_true(raised.settle([1605.0, 195.0], 100.0).units == [17, 1])
  let h = game(Cost, 2, [0.0, 533.33, 33.329999999, 600.0])
  assert_true(h.settle([535.0, 65.0], 100.0 / 3.0).units == [17, 1])
}

///|
test "large integer rate products retain the tie before distance comparison" {
  for i in 1..<=12 {
    let q = (50000000 + i).to_double() / 1.0e10
    let x = 500000.0 + i.to_double() / 100.0
    let g = game(Cost, 2, [0.0, x - 1.0, -1.0, x + q])
    for f in [0.25, 0.75] {
      let r = g.settle([x + q * f, q * (1.0 - f)], q)
      let expected = if f < 0.5 { [100000000, 1] } else { [100000001, 0] }
      assert_true(r.units == expected)
      assert_true(r.squared_distance < 0.000003126)
    }
  }
}

///|
test "a short recurring rate can also round-trip through a long decimal" {
  for pair in [[9808, 7], [10000, 9], [35130, 17]] {
    let amount = pair[0].to_double()
    let d = pair[1]
    let rate = amount / d.to_double()
    for k in [1, 2, 5, 11] {
      let base = 1 + d * k
      let cap = (amount * k.to_double() * 100.0 - 15.0) / 100.0
      let g = game(Cost, 2, [0.0, cap, -0.15, (base + 2).to_double() * rate])
      for f in [0.125, 0.875] {
        let s = g.settle(
          [(base.to_double() + f) * rate, (2.0 - f) * rate],
          rate,
        )
        let expected = if f < 0.5 { [base, 2] } else { [base + 1, 1] }
        assert_true(s.units == expected)
      }
    }
  }
}

///|
test "binary distance ties compare the supplied rate with the supplied targets" {
  let q = 1000.0 / 3.0
  let x = [-3541.6666666666665, 458.3333333333333, 4083.333333333333]
  // In the supplied Doubles, x[1] - x[0] exceeds 12*q by exactly 2^-44.
  // Replacing only q by its ideal rational reverses the distance order.
  let g = game(Cost, 3, [
    0.0, 10000.0, 10000.0, 10000.0, 10000.0, 10000.0, 10000.0, 1000.0,
  ])
  for order in [[0, 1, 2], [2, 1, 0], [1, 0, 2]] {
    let u = g.restrict(order).settle(order.map(i => x[i]), q).units
    assert_true(u == order.map(i => [-11, 2, 12][i]))
  }
}
