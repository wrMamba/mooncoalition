///|
test "balanced weights prove positive least excess" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 3.0, 0.0, 3.0, 3.0, 3.0])
  let l = g.least_core()
  let p = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, p))
  p.weights[0] = 0.0
  assert_false(g.verify(l.allocation, l.epsilon, p))
}

///|
test "budget violation invalidates even a correct lower bound" {
  let g = peak_cost([1.0, 5.0])
  let l = g.least_core()
  let p = g.certificate(l)
  assert_false(g.verify([0.0, 0.0], l.epsilon, p))
  assert_false(
    g.verify(l.allocation, l.epsilon, { groups: [1, 1], weights: [0.5, 0.5], }),
  )
}

///|
test "nearly balanced masses cannot purchase extra verification tolerance" {
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    let x = [0.0, sign * 1000000.0]
    let g = game(kind, 2, [0.0, 0.0, x[1], x[1]])
    let p : Certificate = { groups: [1, 2], weights: [0.5, 0.5], }
    assert_true(g.verify(x, 1.0e-7, p))
    assert_false(g.verify(x, 1.09e-7, p))
    for d in [0.5000000000000049, 0.5000000000000001] {
      let fake : Certificate = { groups: [1, 2], weights: [d, 1.0 - d], }
      assert_false(g.verify(x, 1.0001e-7, fake))
      assert_false(g.verify(x, 1.09e-7, fake))
    }
  }
}

///|
test "zero masses cannot change the precision of a dual bound" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(
      kind,
      3,
      [0.0, 0.1, 1.0 / 3.0, 1.0, 1.0, 1.0, 0.2, 0.3].map(v => s * v),
    )
    let x = Array::make(3, 0.1 * s)
    for
      proof in [
        { groups: [1, 6], weights: [0.5, 0.5], },
        { groups: [1, 6, 2], weights: [0.5, 0.5, 0.0], },
        { groups: [2, 6, 1], weights: [0.0, 0.5, 0.5], },
      ] {
      assert_true(g.verify(x, 1.0e-7, proof))
      assert_false(g.verify(x, 1.00001e-7, proof))
    }
    assert_false(
      g.verify(x, 1.0e-7, { groups: [1, 6, 7], weights: [0.5, 0.5, 0.0], }),
    )
  }
}

///|
test "proof bound uses the same mixed-scale prices as primal feasibility" {
  for
    triple in [
      [999999.7, 0.123456789012, 0.176543210988],
      [999999.9, 0.012345678901, 0.087654321099],
    ] {
    for sign in [1.0, -1.0] {
      let m = 1000000.0
      let v = [0.0, triple[0], triple[1], m, triple[2], m, m, m]
      let g = game(
        if sign > 0.0 {
          Cost
        } else {
          Benefit
        },
        3,
        v.map(x => sign * x),
      )
      for h in [g, g.restrict([2, 0, 1]), g.restrict([1, 2, 0])] {
        let l = h.least_core()
        let p = h.certificate(l)
        assert_true(l.epsilon == 0.0)
        for s in [1.0, -1.0] {
          assert_true(h.verify(l.allocation, s * 0.9999e-7, p))
          assert_true(h.verify(l.allocation, s * 1.0e-7, p))
          assert_false(h.verify(l.allocation, s * 1.0001e-7, p))
        }
      }
    }
  }
}

///|
test "verification checks balanced incidence, not the size of a solver basis" {
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 2.0, 1.0, 2.0, 2.0, 3.0])
  let p : Certificate = {
    groups: [1, 2, 5, 6],
    weights: [0.25, 0.25, 0.25, 0.25],
  }
  assert_true(g.verify([1.0, 1.0, 1.0], 0.0, p))
  p.groups[3] = 4
  assert_false(g.verify([1.0, 1.0, 1.0], 0.0, p))
  let h = game(Benefit, 7, Array::make(128, 0.0))
  let dense : Certificate = {
    groups: Array::makei(126, i => i + 1),
    weights: Array::make(126, 1.0 / 126.0),
  }
  assert_true(h.verify(Array::make(7, 0.0), 0.0, dense))
  dense.weights[0] = 0.0
  assert_false(h.verify(Array::make(7, 0.0), 0.0, dense))
}

///|
test "dense certificates are invariant under zero padding and weight splitting" {
  let g = game(Cost, 6, Array::make(64, 0.0))
  let x = Array::make(6, 0.0)
  let groups = Array::makei(60, i => if i < 30 { i + 1 } else { i + 3 })
  let p : Certificate = { groups, weights: Array::make(60, 1.0 / 60.0), }
  assert_true(g.verify(x, 0.0, p))
  p.groups.push(31)
  p.weights.push(0.0)
  assert_true(g.verify(x, 0.0, p))
  p.groups[60] = 1
  p.weights[60] = 1.0 / 120.0
  p.weights[0] = 1.0 / 120.0
  assert_true(g.verify(x, 0.0, p))
  p.groups[60] = 2
  assert_false(g.verify(x, 0.0, p))
}

///|
test "primal verification subtracts the relaxation before rounding excess" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for amount in [1000000.0, -1000000.0, 300000.0] {
      let g = game(kind, 2, [0.0, -amount * s, -amount * s, 0.0])
      let l = g.least_core()
      let p = g.certificate(l)
      for d in [0.9996e-7, 1.0e-7, 1.0004e-7] {
        assert_true(g.verify([d, -d], amount, p) == (d <= 1.0e-7))
        assert_true(g.verify([-d, d], amount, p) == (d <= 1.0e-7))
      }
    }
  }
}

///|
test "dual verification must not convert only one term to decimal ticks" {
  let a = 50000.2000000004
  let b = 1.000000199601
  let c = 50001.2
  let g = game(Cost, 2, [0.0, a, b, c])
  let x = [a, 0.9999999996]
  let valid = g.verify(x, 0.0, { groups: [1, 2], weights: [0.5, 0.5], })
  assert_true((a - c + b) / 2.0 > 1.0e-7 && !valid)
}

///|
test "the dual gap is strict even when a one-unit difference crosses a binary exponent" {
  let x = 32767.500000005
  let w = 32768.500000005
  let y = 0.999999799999
  assert_true(w - x == 1.0 && (1.0 - y) / 2.0 > 0.0000001)
  let g = game(Benefit, 2, [0.0, x, y, w])
  assert_false(
    g.verify([x, 1.0], 0.0, { groups: [1, 2], weights: [0.5, 0.5], }),
  )
}
