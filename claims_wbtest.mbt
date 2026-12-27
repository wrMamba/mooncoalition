///|
test "claim caps and nonnegative net awards" {
  let c = claims(7.0, [1.0, 4.0, 8.0])
  assert_true(c.equal_awards() == [1.0, 3.0, 3.0])
  assert_true(c.equal_losses() == [0.0, 1.5, 5.5])
  let g = c.guarantees()
  assert_true(
    g.amount(4) == 2.0 &&
    g.audit(c.equal_losses()).stable &&
    g.audit(c.equal_awards()).stable,
  )
}

///|
test "zero estate and full payment" {
  assert_true(claims(0.0, [1.0, 2.0]).equal_losses() == [0.0, 0.0])
  assert_true(claims(3.0, [1.0, 2.0]).equal_awards() == [1.0, 2.0])
}

///|
test "decimal water levels stay exactly aligned when the billing unit changes" {
  for k in [1.0, 100.0] {
    let c = claims(0.30 * k, [0.20, 0.20, 0.20, 0.01, 0.02].map(x => x * k))
    let awards = c.equal_awards()
    assert_true(awards == [0.09, 0.09, 0.09, 0.01, 0.02].map(x => x * k))
    let bill = c.guarantees().settle(awards, 0.03 * k)
    assert_true(bill.units == [3, 3, 3, 0, 1] && !bill.status.stable)
    let d = claims(0.27 * k, [0.20, 0.20, 0.20, 0.01, 0.02].map(x => x * k))
    assert_true(d.equal_losses() == [0.09 * k, 0.09 * k, 0.09 * k, 0.0, 0.0])
  }
}

///|
test "estate and claim precision remain consistent on opposite sides of a power of ten" {
  for pair in [[99999.50000003, 1.0], [1.0, 99999.50000003]] {
    let c = claims(100000.50000003, pair)
    let g = c.guarantees()
    assert_true(g.amount(1) == pair[0] && g.amount(2) == pair[1])
    assert_true(c.equal_losses() == pair && c.equal_awards() == pair)
  }
  let c = claims(1.0, [100000.50000003, 99999.50000003])
  assert_true(c.equal_losses() == [1.0, 0.0])
}

///|
test "uniform loss and budget projection agree before and after integer billing" {
  let target = [215003.62500003, 75004.00000003, 75003.37500003]
  let y = [145000.625, 5001.0, 5000.375]
  let v = [
    0.0, 145002.0, 5002.0, 150001.75, 5002.0, 150002.0, 10001.5, 155002.0,
  ]
  let split = claims(155002.0, target).equal_losses()
  let g = game(Cost, 3, v)
  let p = g.nearest(target).unwrap()
  assert_true(p.allocation == y && split == y)
  let b = g.settle(split, 1.0)
  assert_true(
    b.units == [145001, 5001, 5000] &&
    b.status.maximum == 0.25 &&
    !b.status.stable,
  )
  let face = [140000.0, 75004.00000003, 0.0]
  let h = claims(215004.00000003, face).guarantees()
  assert_true(
    h.amount(4) == 0.0 &&
    h.core_vertices() == [face] &&
    h.nearest(face) is Some(_),
  )
  v[1] = 145002.0 + 1.0 / 3.0
  assert_true(game(Cost, 3, v).nearest(target).unwrap().allocation == y)
}

///|
test "a small recurring claim does not perturb the loss on larger active claims" {
  let c = claims(155002.0, [
    215003.62500003,
    75004.00000003,
    75003.37500003,
    1.0 / 3.0,
  ])
  assert_true(c.equal_losses() == [145000.625, 5001.0, 5000.375, 0.0])
  let a = claims(215004.00000003, [140000.0, 75004.00000003, 1.0 / 3.0])
  assert_true(a.guarantees().amount(4) == 0.0)
}

///|
test "exact common loss cannot unfreeze an aligned unit" {
  let q = 1.0009765625
  let k = 2000.0000000000146
  let y = [3001.0 * q, 10000.0 * q + 0.5, 10001.0 * q - 0.5]
  let total = 23002.0 * q
  let face = y.map(x => x + k)
  for i, x in face {
    assert_true(x - y[i] == k && x - k == y[i])
  }
  let c = claims(total, face)
  let r = c.equal_losses()
  let g = game(Cost, 3, [
    0.0,
    y[0] + 1.5,
    y[1] + 0.2,
    30000.0,
    y[2] + 0.2,
    30000.0,
    30000.0,
    total,
  ])
  let p = g.settle(y, q)
  let a = g.settle(r, q)
  assert_true(r == y && a.units == p.units)
}

///|
test "exact binary shifts survive loss allocation and constrained projection" {
  for q in [1.0, 1.0001220703125, 1.000244140625, 1.0009765625] {
    let y = [3001.0 * q, 10000.0 * q + 0.5, 10001.0 * q - 0.5]
    let total = 23002.0 * q
    let g = game(Cost, 3, [
      0.0,
      y[0] + 1.5,
      y[1] + 0.2,
      30000.0,
      y[2] + 0.2,
      30000.0,
      30000.0,
      total,
    ])
    for i in 1..<=25 {
      let k = (2000.0.reinterpret_as_uint64() + 8UL * i.to_uint64()).reinterpret_as_double()
      let face = y.map(x => x + k)
      for j, x in face {
        assert_true(x - y[j] == k && x - k == y[j])
      }
      let p = g.nearest(face).unwrap()
      let c = claims(total, face).equal_losses()
      assert_true(p.allocation == y && c == y)
      assert_true(g.settle(p.allocation, q).units == g.settle(y, q).units)
    }
  }
}

///|
test "equal awards must keep the exact residual fixed for billing" {
  let q = 1.0009765625
  let a = 4999.999999999985
  let b = 11015.625000000015
  let x = 12001.0 * q
  let t = 60001.0 * q
  assert_true(
    16000.0 * q - a == b &&
    16000.0 * q - b == a &&
    t - 48000.0 * q == x &&
    b < x,
  )
  let c = claims(t, [20000.0, a, b, a, b, a, b])
  let y = c.equal_awards()
  let g = c.guarantees()
  let r = g.settle(y, q)
  let p = g.settle([x, a, b, a, b, a, b], q)

  assert_true(x == y[0] && g.amount(1) == x && r.units == p.units)
}

///|
test "a common decimal loss keeps already aligned awards out of rounding" {
  let c = claims(6465.06, [
    4703.810000002934, 879.820000002934, 881.730000002934,
  ])
  let x = c.equal_losses()
  let floor = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 5585.36, 0.0, 6465.06])
  let g = c.guarantees().robust([floor])
  assert_true(g.settle(x, 0.02).paid == [4703.72, 879.72, 881.62])
  assert_true(x == [4703.71, 879.72, 881.63])
  let inactive = claims(6465.06, [
    4703.810000002934,
    879.820000002934,
    881.730000002934,
    1.0 / 21.0,
  ])
  assert_true(inactive.equal_losses() == [4703.71, 879.72, 881.63, 0.0])
}

///|
test "full payment uses one decimal grid for all coalition guarantees" {
  let face = [500.00000000004, 499.99999999996, 46000.3]
  let c = claims(47000.3, face)
  let g = c.guarantees()
  assert_true(
    g.values ==
    [
      0.0,
      face[0],
      face[1],
      1000.0,
      46000.3,
      46500.30000000004,
      46500.29999999996,
      47000.3,
    ],
  )
  assert_true(
    g.best_partition().groups == [7] && g.transfer(face, 0, 1) is Some(_),
  )
  let (_, h) = g.conditional(4)
  let y = [face[0], face[1]]
  assert_true(h.region().unwrap().mean == y)
  assert_true(h.nearest(y).unwrap().allocation == y)
}

///|
test "reversing private advances leaves only the joint award in either order" {
  let x = 2.0 / 3.0
  let y = 1.0 - x
  let g = claims(3.0, [x, 2.0, y]).guarantees()
  let b = game(Benefit, 3, [0.0, 0.0, -2.0, -2.0, 0.0, 0.0, -2.0, 94.0])
  let ac = game(Benefit, 3, [0.0, -x, 0.0, -x, -y, -1.0, -y, -1.0])
  for
    h in [
      g.combine(b).combine(ac),
      g.combine(ac).combine(b),
      b.combine(ac).combine(g),
    ] {
    let r = h.region().unwrap()
    assert_eq(h.settle(r.mean, 0.01).units, [3200, 3200, 3200])
    assert_eq(r.vertices.length(), 3)
    for m in 0..<7 {
      assert_eq(h.amount(m), 0.0)
    }
  }
}

///|
test "repaying a shortfall before or after advances preserves the bonus" {
  let x = 200.0 / 3.0
  let y = 100.0 - x
  let g = claims(199.75, [x, 100.0, y]).guarantees()
  let credit = game(Benefit, 3, [0.0, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 24.25])
  let ac = game(Benefit, 3, [0.0, -x, 0.0, -x, -y, -100.0, -y, -100.0])
  let b = game(Benefit, 3, [0.0, 0.0, -100.0, -100.0, 0.0, 0.0, -100.0, -100.0])
  let paid = b.combine(ac)
  for s in [g.combine(paid).combine(credit), g.combine(credit).combine(paid)] {
    let r = s.region().unwrap()
    let p = s.settle(r.mean, 0.01)
    assert_eq(p.units, [800, 800, 800])
    assert_eq(r.vertices.length(), 3)
  }
}
