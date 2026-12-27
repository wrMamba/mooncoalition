///|
test "individually feasible sheets can disagree" {
  let a = game(Cost, 2, [0.0, 4.0, 7.0, 10.0])
  let b = game(Cost, 2, [0.0, 8.0, 3.0, 10.0])
  assert_true(a.robust([b]).region() is None)
  let (changes, status) = a.shocks(b, [4.0, 6.0])
  assert_true(changes.length() == 1 && changes[0].group == 2 && !status.stable)
}

///|
test "revenue scenarios require the maximum outside option" {
  let a = game(Benefit, 2, [0.0, 2.0, 4.0, 10.0])
  let b = game(Benefit, 2, [0.0, 5.0, 1.0, 10.0])
  assert_true(a.robust([b]).values == [0.0, 5.0, 4.0, 10.0])
}

///|
test "a redundant quote sheet cannot redistribute a grand-only coupon" {
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3])
  for fees in [[0.1 + 0.2, 0.2, 1.0], [1.0 / 3.0, 2.0 / 3.0, 1.0]] {
    let direct = shared_cost(
      3,
      Array::makei(3, i => { users: 1 << i, fee: fees[i], }),
    )
    let g = direct.combine(coupon)
    let loose = game(Cost, 3, [0.0, 2.0, 2.0, 2.0, 2.0, 2.0, 2.0, g.total()])
    let literal = game(Cost, 3, g.values)
    for
      h in [
        g.robust([]),
        g.robust([g]),
        g.robust([loose]),
        loose.robust([literal, g]),
        direct.robust([direct]).combine(coupon),
      ] {
      assert_true(h.values == g.values)
      let s = h.savings()
      assert_true(s.values == [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3])
      let r = s.region().unwrap()
      assert_eq(r.vertices.length(), 3)
      assert_true(s.settle(r.mean, 0.01).units == [10, 10, 10])
    }
  }
}

///|
test "a winning network quote retains discounts below one invoice ulp" {
  let lower = -next_above(-100000.0)
  let g = network(2, [
    { a: 2, b: 0, cost: 100000.0, },
    { a: 2, b: 1, cost: 100000.0, },
    { a: 0, b: 1, cost: lower, },
  ]).connection_cost()
  let loose = game(Cost, 2, [0.0, 110000.0, 120000.0, 200000.0])
  for h in [g.robust([loose]), loose.robust([g])] {
    assert_eq(h.savings().total(), 100000.0 - lower)
  }
}

///|
test "disjoint resource contracts keep their tie through repeated scenarios" {
  let g = shared_cost(4, [
    { users: 3, fee: 1000.0 / 3.0, },
    { users: 12, fee: 1000.0, },
  ])
  for h in [g, g.savings()] {
    let p = h.robust([h]).best_partition()
    assert_true(p.groups == [15] && p.improvement == 0.0)
  }
}

///|
test "only the revised coalition is repriced in a mixed quote sheet" {
  let g = shared_cost(3, [
    { users: 1, fee: 0.1 + 0.2, },
    { users: 2, fee: 0.2, },
    { users: 4, fee: 1.0, },
  ])
  let alt = game(Cost, 3, [0.0, 2.0, 2.0, 2.0, 2.0, 2.0, 1.1, g.total()])
  for h in [g.robust([alt]), alt.robust([g])] {
    let s = h.savings()
    assert_eq(s.amount(3), 0.0)
    assert_eq(s.amount(6), 0.1)
    assert_eq(s.total(), 0.0)
    let p = h.best_partition()
    assert_true(p.groups == [1, 6] && p.improvement == 0.1)
  }
}

///|
test "a matching sheet cannot bypass validation of later scenarios" {
  let g = shared_cost(2, [{ users: 3, fee: 1.0, }])
  let a = Ok(g.robust([g, peak_cost([1.0, 1.0, 1.0])])) catch { e => Err(e) }
  guard a is Err(WrongLength(3, 2)) else { fail("different sizes") }
  let b = Ok(g.robust([g, g.savings()])) catch { e => Err(e) }
  guard b is Err(MixedKinds) else { fail("different directions") }
  let c = Ok(g.robust([g, peak_cost([2.0, 2.0])])) catch { e => Err(e) }
  guard c is Err(Unbalanced) else { fail("different budgets") }
}

///|
test "a rounded tie between different network offers is independent of order" {
  let links : Array[Link] = Array::makei(3, i => { a: 3, b: i, cost: 1.0, })
  let lower = -next_above(-1.0)
  let coupon = game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3])
  let a = network(3, links).connection_cost().combine(coupon)
  let b = network(3, links + [{ a: 0, b: 1, cost: lower, }])
    .connection_cost()
    .combine(coupon)
  let c = network(3, links + [{ a: 0, b: 2, cost: lower, }])
    .connection_cost()
    .combine(coupon)
  assert_true(a.values == b.values && a.values == c.values)
  for h in [a.robust([b]), b.robust([a])] {
    assert_true(h.savings().values == b.savings().values)
  }
  for h in [a.robust([b, c]), c.robust([b, a]), b.robust([c]).robust([a])] {
    let s = h.savings()
    assert_eq(s.amount(3), 1.0 - lower)
    assert_eq(s.amount(5), 1.0 - lower)
    assert_eq(s.amount(6), 0.0)
    assert_eq(s.total(), b.savings().total())
  }
}

///|
test "revising only AB cannot reprice AC or BC after fixing C" {
  let g = shared_cost(3, [
    { users: 5, fee: 1.0 / 3.0, },
    { users: 1, fee: 0.695, },
    { users: 2, fee: 0.695, },
  ])
  let q = game(Cost, 3, [0.0, 5.0, 5.0, 1.0, 5.0, 5.0, 5.0, g.total()])
  let r = g.robust([q])
  for i in 4..<=7 {
    assert_eq(g.amount(i), r.amount(i))
  }
  assert_eq(r.amount(5), r.amount(6))
  let (_, control) = g.conditional(4)
  let (_, h) = r.conditional(4)
  assert_eq(h.values, control.values)
  assert_eq(control.settle([0.691, 0.699], 0.01).units, [69, 70])
  assert_eq(h.settle([0.691, 0.699], 0.01).units, [69, 70])
}

///|
test "a revised standalone invalidates the net basis but not the joint bill" {
  let models = [5, 6].map(users => {
    shared_cost(3, [
      { users, fee: 1.0 / 3.0, },
      { users: 1, fee: 0.695, },
      { users: 2, fee: 0.695, },
    ])
  })
  let a = models[0]
  let b = models[1]
  let q = game(Cost, 3, [0.0, 0.5, 5.0, 1.0, 5.0, 5.0, 5.0, a.total()])
  for
    r in [
      a.robust([q]),
      q.robust([b, a]),
      a.robust([q, b]),
      b.robust([a]).robust([q]),
    ] {
    assert_eq(r.amount(1), 0.5)
    assert_eq(r.amount(3), 1.0)
    let (_, h) = r.conditional(4)
    let (_, swapped) = r.restrict([2, 1, 0]).conditional(1)
    for t in [h, swapped] {
      assert_eq(t.values, [0.0, 0.695, 0.695, 1.39])
      assert_eq(t.settle([0.691, 0.699], 0.01).units, [69, 70])
    }
  }
}

///|
test "a surviving shared fee stays separate from large fixed charges" {
  let g = shared_cost(4, [
    { users: 5, fee: 100000.0 / 3.0, },
    { users: 10, fee: 2.0 / 3.0, },
    { users: 3, fee: 1.0e-12, },
    { users: 1, fee: 0.695, },
    { users: 2, fee: 0.695, },
  ])
  let v = g.values.copy()
  v[3] = 0.5
  let q = game(Cost, 4, v)
  let changes = Array::make(16, 0.0)
  changes[11] = -0.125
  let alt = g.combine(game(Cost, 4, changes))
  for r in [g.robust([q]), alt.robust([g, q]), q.robust([g, alt])] {
    let (_, h) = r.conditional(12)
    assert_eq(h.values, [0.0, 0.695000000001, 0.695000000001, 1.390000000001])
    assert_eq(h.savings().total(), 1.0e-12)
  }
}

///|
test "equal posted prices and equal nets can hide distinct private charges" {
  let d = 1.0 / 1099511627776.0
  let models = [d, 2.0 * d].map(fee => {
    shared_cost(3, [
      { users: 5, fee: 65536.0, },
      { users: 1, fee, },
      { users: 2, fee: 0.125, },
    ])
  })
  let a = models[0]
  let b = models[1]
  assert_eq(a.values, b.values)
  let v = a.values.copy()
  v[3] = 4.0
  let q = game(Cost, 3, v)
  for r in [a.robust([b]), b.robust([a]), a.robust([q, b]), q.robust([b, a])] {
    let (_, h) = r.conditional(4)
    assert_eq(h.amount(1), d)
    assert_eq(h.total(), 0.125 + d)
  }
}

///|
test "a literal cut by one ulp still changes the conditional charge" {
  let g = shared_cost(3, [
    { users: 5, fee: 0.5, },
    { users: 1, fee: 0.5, },
    { users: 2, fee: 0.5, },
  ])
  let v = g.values.copy()
  v[5] = -next_above(-1.0)
  let q = game(Cost, 3, v)
  for r in [g.robust([q]), q.robust([g])] {
    let (_, h) = r.conditional(4)
    assert_eq(h.amount(1), v[5] - 0.5)
    assert_eq(r.savings().amount(5), 0.5 + (1.0 - v[5]))
  }
}

///|
test "a cheaper standalone cannot erase a private increment below one invoice ulp" {
  let fee = next_above(0.5)
  let g = shared_cost(3, [
    { users: 4, fee: 65536.0, },
    { users: 1, fee, },
    { users: 2, fee: 0.5, },
  ])
  let v = g.values.copy()
  v[1] = 0.5
  let r = g.robust([game(Cost, 3, v)])
  let (_, h) = r.conditional(4)
  assert_eq(r.amount(1), 0.5)
  assert_eq(h.amount(1), fee)
  assert_eq(r.savings().amount(5), 0.5 - fee)
}

///|
test "a losing offer cannot erase the shared basis of the winning rows" {
  for tiny in [1.0e-13, 1.0e-12] {
    let g = shared_cost(4, [
      { users: 13, fee: 12345.0 / 7.0, },
      { users: 10, fee: 2.0 / 3.0, },
      { users: 3, fee: tiny, },
      { users: 1, fee: 0.695, },
      { users: 2, fee: 0.695, },
    ])
    let v = g.values.copy()
    v[3] = 0.5
    let q = game(Cost, 4, v)
    let loose = shared_cost(4, [{ users: 15, fee: g.total(), }])
    let extra = game(Cost, 2, [0.0, 0.0, 0.0, tiny])
    for r in [g.robust([q]), g.robust([loose, q]), loose.robust([q, g])] {
      let (_, h) = r.conditional(12)
      // Only AB's shared fee survives. Charging it back makes the two
      // contracts exactly additive, so a single purchase must win the tie.
      assert_eq(h.combine(extra).best_partition().groups, [3])
      assert_eq(h.savings().total(), tiny)
    }
  }
}

///|
test "a common budget alone cannot make a losing sheet move a cent" {
  let a = 513.0 / 8192.0
  let b = 511.0 / 8192.0
  let r = shared_cost(3, [
    { users: 5, fee: a, },
    { users: 4, fee: 0.25 - a, },
    { users: 1, fee: 0.02, },
    { users: 2, fee: 0.02, },
  ])
  let g = r.combine(
    game(Cost, 3, [0.0, b, 0.125, b + 0.125, 0.0, 0.125, 0.125, 0.25]),
  )
  let q = peak_cost([0.54, 0.10, 0.54])
  let flat = shared_cost(3, [{ users: 7, fee: 0.54, }])
  let keep = q.robust([g])
  for m in 1..<keep.grand {
    assert_true(keep.amount(m) < flat.amount(m))
  }
  assert_eq(keep.total(), flat.total())
  assert_eq(keep.amount(4), 0.25)
  assert_eq(keep.amount(5), 0.395)
  assert_eq(keep.amount(6), 0.395)
  let (_, control) = keep.conditional(4)
  assert_eq(control.values, [0.0, 0.145, 0.145, 0.29])
  for
    sheet in [
      keep,
      q.robust([g, flat]),
      q.robust([flat, g]),
      g.robust([q, flat]),
      g.robust([flat, q]),
      flat.robust([g, q]),
      flat.robust([q, g]),
      q.robust([flat]).robust([g]),
      g.robust([flat.robust([q])]),
      keep.robust([flat]),
    ] {
    assert_eq(sheet.values, keep.values)
    let (_, h) = sheet.conditional(4)
    assert_eq(h.settle([0.141, 0.149], 0.01).units, [14, 15])
    assert_eq(h.values, control.values)
  }
}

///|
test "a losing sheet cannot undercut the common budget by a hidden private fee" {
  let d = 1.0 / 1099511627776.0
  let g = shared_cost(3, [
    { users: 5, fee: 65536.0, },
    { users: 1, fee: 0.25, },
    { users: 1, fee: d, },
    { users: 2, fee: 0.5, },
    { users: 4, fee: 0.125, },
  ])
  let q = peak_cost([g.total(), 0.375, g.total()])
  let flat = shared_cost(3, [{ users: 7, fee: g.total(), }])
  let keep = g.robust([q])
  for m in 1..<keep.grand {
    assert_true(keep.amount(m) < flat.amount(m))
  }
  for sheet in [keep, g.robust([q, flat]), flat.robust([q, g])] {
    let (_, h) = sheet.conditional(4)
    assert_eq(h.values, [0.0, 0.25 + d, 0.5, 0.75 + d])
    assert_eq(h.savings().total(), 0.0)
    assert_eq(h.best_partition().groups, [3])
  }
}

///|
test "crossed sub-ulp private fees must rebase joint bills on the winning singles" {
  let d = 1.0 / 1099511627776.0
  for shared in [0.0, d / 2.0, d, 2.0 * d] {
    let offers = [1, 2].map(i => {
      shared_cost(3, [
        { users: 7, fee: 65536.0, },
        { users: i, fee: d, },
        { users: 3, fee: shared, },
      ])
    })
    let a = offers[0]
    let b = offers[1]
    assert_eq(a.values, b.values)
    let (_, x) = a.conditional(4)
    let (_, y) = b.conditional(4)
    let control = x.robust([y])
    assert_eq(control.values, [0.0, shared, shared, shared + d])
    assert_eq(control.savings().total(), shared - d)
    for r in [a.robust([b]), b.robust([a])] {
      let (_, h) = r.conditional(4)
      let (_, swapped) = r.restrict([2, 1, 0]).conditional(1)
      for g in [h, swapped] {
        assert_eq(g.values, control.values)
        let p = g.best_partition()
        assert_eq(p.groups, if shared < d { [1, 2] } else { [3] })
        assert_eq(p.value, (2.0 * shared).min(shared + d))
        assert_eq(p.improvement, (d - shared).max(0.0))
        assert_eq(g.savings().total(), shared - d)
      }
      if shared == 0.0 {
        let mut k = h
        for _ in 0..<40 {
          k = k.combine(k)
        }
        assert_eq(k.values, [0.0, 0.0, 0.0, 1.0])
        let p = k.best_partition()
        assert_eq(p.groups, [1, 2])
        assert_eq(p.value, 0.0)
        assert_eq(p.improvement, 1.0)
        assert_eq(k.savings().total(), -1.0)
      }
    }
  }
}

///|
test "compare sub-ulp discounts on the same private fee basis" {
  let d = 1.0 / 1099511627776.0
  let separate = shared_cost(3, [
    { users: 7, fee: 65536.0, },
    { users: 1, fee: d, },
    { users: 2, fee: d, },
  ])
  for joint in [1.5 * d, 2.0 * d, 2.5 * d] {
    let together = shared_cost(3, [
      { users: 7, fee: 65536.0, },
      { users: 3, fee: joint, },
    ])
    assert_eq(separate.values, together.values)
    for sheet in [separate.robust([together]), together.robust([separate])] {
      let (_, h) = sheet.conditional(4)
      let paid = joint.min(2.0 * d)
      assert_eq(h.values, [0.0, d, d, paid])
      assert_eq(h.savings().total(), 2.0 * d - paid)
      assert_eq(h.best_partition().groups, [3])
    }
  }
}

///|
test "a literal one-ulp cut and a hidden private fee are both real" {
  let fixed = 1024.0
  let d = (next_above(fixed) - fixed) / 16.0
  let g = shared_cost(3, [{ users: 7, fee: fixed, }, { users: 1, fee: d, }])
  let v = g.values.copy()
  v[5] = -next_above(-fixed)
  let q = game(Cost, 3, v)
  let cut = fixed - v[5]
  for r in [q.robust([g]), g.robust([q])] {
    let (_, h) = r.conditional(4)
    assert_eq(h.values, [0.0, -cut, 0.0, d])
    assert_eq(h.savings().total(), -cut - d)
    assert_eq(h.best_partition().improvement, cut + d)
  }
}

///|
test "a posted sum of recurring standalone orders is not a new group discount" {
  let x = 3.0 / 7.0
  let g = shared_cost(3, [
    { users: 1, fee: x, },
    { users: 2, fee: 2.0 * x, },
    { users: 4, fee: 100.0, },
  ]).combine(game(Cost, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -0.3]))
  // Only the all-member contract earns the coupon. No offer raises
  // more than one pair price, so the intersection restores every row.
  let u = g.combine(game(Cost, 3, [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0]))
  let offers = [5, 6].map(m => {
    let v = g.values.copy()
    v[m] += 1.0
    game(Cost, 3, v)
  })
  let a = offers[0]
  let b = offers[1]
  for
    h in [
      u.robust([a, b]),
      a.robust([u, b]),
      u.robust([a]).robust([b]),
      u.robust([a.robust([b])]),
    ] {
    assert_eq(h.values, g.values)
    let saved = h.savings()
    let region = saved.region().unwrap()
    assert_eq(saved.settle(region.mean, 0.01).units, [10, 10, 10])
    assert_eq(saved.values, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3])
    assert_eq(region.vertices.length(), 3)
  }
}

///|
test "a lower joint bill can come from a more expensive standalone offer" {
  let f = { users: 15, fee: 65536.0, }
  let a = shared_cost(4, [
    f,
    { users: 1, fee: 0.999999900002, },
    { users: 6, fee: 1.0, },
    { users: 4, fee: 0.000000099998, },
  ])
  let b = shared_cost(4, [
    f,
    { users: 1, fee: 0.999999899996, },
    { users: 7, fee: 1.0, },
    { users: 4, fee: 0.000000100004, },
  ])
  let (_, x) = a.conditional(8)
  let (_, y) = b.conditional(8)
  let control = x.robust([y])
  assert_eq(control.amount(3), 1.999999899996)
  assert_true(!y.audit([1.0, 1.0, 0.0]).stable)
  for r in [a.robust([b]), b.robust([a])] {
    let (_, h) = r.conditional(8)
    let z = h.settle([0.9, 0.9, 0.2], 1.0)
    assert_eq(z.units, [1, 0, 1])
    assert_true(
      z.status.stable && x.audit(z.paid).stable && y.audit(z.paid).stable,
    )
    assert_eq(h.values, control.values)
  }
}

///|
test "an invoice tie cannot hide the cheapest joint purchase after fixing a fee" {
  let d = 1.0 / 1099511627776.0
  let f = { users: 15, fee: 65536.0, }
  let a = shared_cost(4, [
    f,
    { users: 1, fee: 6.0 * d, },
    { users: 2, fee: 6.0 * d, },
  ])
  let b = shared_cost(4, [
    f,
    { users: 3, fee: 10.0 * d, },
    { users: 4, fee: 2.0 * d, },
  ])
  for r in [a.robust([b]), b.robust([a])] {
    let (_, h) = r.conditional(8)
    let p = h.best_partition()
    assert_eq(p.groups, [3, 4])
    assert_eq(p.value, 10.0 * d)
    assert_eq(p.improvement, 2.0 * d)
    assert_eq(h.savings().amount(3), 2.0 * d)
    assert_eq(h.values, [
      0.0,
      6.0 * d,
      6.0 * d,
      10.0 * d,
      0.0,
      6.0 * d,
      6.0 * d,
      12.0 * d,
    ])
  }
}

///|
test "matching the budget on a proper group is not a cheaper offer" {
  for tiny in [0.0, 1.0e-12, 1.0e-20] {
    let g = shared_cost(4, [
      { users: 5, fee: 1.0 / 3.0, },
      { users: 10, fee: 2.0 / 3.0, },
      { users: 3, fee: tiny, },
      { users: 1, fee: 0.695, },
      { users: 2, fee: 0.695, },
    ])
    let flat = shared_cost(4, [{ users: 15, fee: g.total(), }])
    assert_eq(g.amount(7), flat.amount(7))
    let v = g.values.copy()
    v[3] = 0.5
    let a = game(Cost, 4, v)
    let w = g.values.copy()
    w[11] = 0.75
    let b = game(Cost, 4, w)
    let (_, control) = g.conditional(12)
    for
      r in [
        g.robust([a, b, flat]),
        flat.robust([a, g, b]),
        a.robust([b, g]).robust([flat]),
      ] {
      let (_, h) = r.conditional(12)
      let (_, k) = r.quotient([12, 1, 2]).conditional(1)
      for s in [h, k] {
        assert_eq(s.values, control.values)
        assert_eq(s.savings().total(), tiny)
        assert_eq(
          s.combine(game(Cost, 2, [0.0, 0.0, 0.0, tiny])).savings().total(),
          0.0,
        )
      }
    }
  }
}

///|
test "a refunded component cannot weaken the binding offer after conditioning" {
  let d = 1.0 / 1099511627776.0
  let p = 109950.0 * d
  let q = 109952.0 * d
  let c = 2.0 - 8.0 * d
  let f = { users: 15, fee: 65533.0, }
  let a = shared_cost(4, [
    f,
    { users: 1, fee: 1.0 - p, },
    { users: 6, fee: 1.0, },
    { users: 4, fee: p, },
  ])
  let b = shared_cost(4, [
    f,
    { users: 1, fee: 1.0 - q, },
    { users: 7, fee: 1.0, },
    { users: 4, fee: q, },
    { users: 3, fee: c, },
    { users: 4, fee: 4.0 - c, },
  ]).combine(
    game(Cost, 4, [
      0.0,
      -c,
      -c,
      -c,
      c - 4.0,
      -4.0,
      -4.0,
      -4.0,
      0.0,
      -c,
      -c,
      -c,
      c - 4.0,
      -4.0,
      -4.0,
      -4.0,
    ]),
  )
  assert_eq(a.amount(8), b.amount(8))
  assert_eq(a.amount(15), b.amount(15))
  let (_, x) = a.conditional(8)
  let (_, y) = b.conditional(8)
  let (_, ab) = a.robust([b]).conditional(8)
  let (_, ba) = b.robust([a]).conditional(8)
  for g in [ab, ba, x.robust([y])] {
    let s = g.settle([0.9, 0.9, 0.2], 1.0)
    assert_eq(s.units, [1, 0, 1])
    assert_true(
      s.status.stable && x.audit(s.paid).stable && y.audit(s.paid).stable,
    )
    assert_eq(g.amount(3), 2.0 - q)
  }
}

///|
test "a refunded shared charge cannot reverse tied standalone limits" {
  let d = 1.0 / 1099511627776.0
  let f = { users: 7, fee: 65535.0, }
  let a = shared_cost(3, [
    f,
    { users: 1, fee: 10.0 * d, },
    { users: 2, fee: 6.0 * d, },
  ])
  let b = shared_cost(3, [
    f,
    { users: 1, fee: 9.0 * d, },
    { users: 2, fee: 7.0 * d, },
    { users: 3, fee: 2.0, },
  ]).combine(game(Cost, 3, [0.0, -2.0, -2.0, -2.0, 0.0, -2.0, -2.0, -2.0]))
  assert_eq(a.amount(4), b.amount(4))
  assert_eq(a.amount(7), b.amount(7))
  let (_, x) = a.conditional(4)
  let (_, y) = b.conditional(4)
  let (_, ab) = a.robust([b]).conditional(4)
  let (_, ba) = b.robust([a]).conditional(4)
  for g in [ab, ba, x.robust([y])] {
    assert_eq(g.best_partition().groups, [1, 2])
    assert_eq(g.values, [0.0, 9.0 * d, 6.0 * d, 16.0 * d])
  }
}

///|
test "an exact literal offer and an unrounded model both constrain conditional prices" {
  let d = 1.0 / 274877906944.0
  let f = 65536.0
  let a = shared_cost(3, [
    { users: 1, fee: 1.0 + d, },
    { users: 2, fee: 1.0 - d, },
    { users: 4, fee: f, },
  ])
  let b = game(Cost, 3, [0.0, 1.0, 1.0, 2.0, f, f + 1.0, f + 1.0, f + 2.0])
  for g in [a.robust([b]), b.robust([a])] {
    let (_, h) = g.conditional(4)
    assert_eq(h.best_partition().groups, [1, 2])
    assert_eq(h.values, [0.0, 1.0, 1.0 - d, 2.0])
    let mut scaled = h.combine(game(Cost, 2, [0.0, -1.0, -1.0, -2.0]))
    for _ in 0..<38 {
      scaled = scaled.combine(scaled)
    }
    assert_eq(scaled.least_core().epsilon, 0.5)
    assert_true(scaled.nearest([1.0, -1.0]) is None)
  }
}

///|
test "a literal limit tied on the large bill must pass the original audits" {
  let d = 1.0 / 1099511627776.0
  let f = 65536.0
  let q = 1.0 + 8.0 * d
  let t = 4.0 * q
  let c = 2.0 * q - 109952.0 * d
  let u = c + 4.0 * d
  let v = 3.0 * q - 109950.0 * d
  let a = shared_cost(3, [
    { users: 4, fee: f, },
    { users: 1, fee: t - v, },
    { users: 2, fee: t - u, },
    { users: 3, fee: u + v - t, },
  ])
  let b = game(Cost, 3, [0.0, c, t, t, f, f + c, f + t, f + t])
  for g in [a.robust([b]), b.robust([a])] {
    let (_, h) = g.conditional(4)
    let s = h.settle([1.75 * q, 2.25 * q], q)
    assert_eq(s.units, [1, 3])
    let p = [s.paid[0], s.paid[1], f]
    assert_true(
      s.status.stable &&
      g.audit(p).stable &&
      a.audit(p).stable &&
      b.audit(p).stable,
    )
  }
}

///|
test "literal revenue floors still bind after fixing the large recipient" {
  let d = 1.0 / 1099511627776.0
  let f = 65536.0
  for offset in [8.0, 24.0] {
    let q = 1.0 + offset * d
    let t = 4.0 * q
    let c = 2.0 * q + 109952.0 * d
    let u = c - 4.0 * d
    let v = q + 109950.0 * d
    let base = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, f, f, f, f])
    let a = shared_cost(3, [
        { users: 5, fee: u, },
        { users: 6, fee: v, },
        { users: 3, fee: t - u - v, },
      ])
      .savings()
      .combine(base)
    let b = game(Benefit, 3, [0.0, 0.0, 0.0, t - c, f, f + c, f, f + t])
    for g in [a.robust([b]), b.robust([a])] {
      let (_, h) = g.conditional(4)
      let s = h.settle([2.25 * q, 1.75 * q], q)
      assert_eq(s.units, [3, 1])
      let p = [s.paid[0], s.paid[1], f]
      assert_true(
        s.status.stable &&
        g.audit(p).stable &&
        a.audit(p).stable &&
        b.audit(p).stable,
      )
    }
  }
}

///|
test "strict revenue floors from different offers can make the core empty" {
  let d = 1.0 / 274877906944.0
  let f = 65536.0
  let (_, a) = shared_cost(4, [
      { users: 12, fee: f, },
      { users: 9, fee: 1.0 - d, },
      { users: 10, fee: 1.0 + d, },
    ])
    .savings()
    .conditional(8)
  let b = game(Benefit, 3, [0.0, 1.0, 1.0, 2.0, f, f + 1.0, f + 1.0, f + 2.0])
  for g in [a.robust([b]), b.robust([a])] {
    let (_, h) = g.conditional(4)
    assert_eq(h.best_partition().groups, [1, 2])
    assert_eq(h.values, [0.0, 1.0, 1.0 + d, 2.0])
    let mut scaled = h.combine(game(Benefit, 2, [0.0, -1.0, -1.0, -2.0]))
    for _ in 0..<38 {
      scaled = scaled.combine(scaled)
    }
    assert_eq(scaled.least_core().epsilon, 0.5)
    assert_true(scaled.nearest([-1.0, 1.0]) is None)
  }
}

///|
test "alternative batches retain the credits selected on each row" {
  let x = 1.0 / 3.0
  let fees = shared_cost(3, [
    { users: 1, fee: 200.0, },
    { users: 2, fee: 240.0, },
    { users: 4, fee: 280.0, },
    { users: 3, fee: 24.0, },
    { users: 5, fee: x, },
    { users: 5, fee: 0.25, },
  ])
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, -x, -x, -x, -x])
  let b = game(Cost, 3, [0.0, -0.25, 0.0, -0.25, -0.25, -0.25, -0.25, -120.25])
  let c = game(Cost, 3, [0.0, -0.25, 0.0, -18.25, -0.25, -0.25, 0.0, -120.25])
  let x1 = a.combine(b)
  let x2 = a.combine(c)
  for credit in [x1.robust([x2]), x2.robust([x1])] {
    let g = fees.combine(credit)
    assert_eq(g.values, [0.0, 224.0, 264.0, 446.0, 280.0, 504.0, 544.0, 624.0])
    let v = g.savings().region().unwrap()
    let pay = g.settle(Array::makei(3, i => g.values[1 << i] - v.mean[i]), 0.01)
    assert_eq(pay.units, [17750, 21750, 22900])
    assert_eq(v.vertices.length(), 4)
    assert_eq(v.mean, [46.5, 46.5, 51.0])
  }
}

///|
test "reversing a common adjustment after awarding separate tenders" {
  let a = game(Cost, 3, [0.0, 224.0, 285.0, 446.0, 289.0, 504.0, 555.0, 624.0])
  let b = game(Cost, 3, [0.0, 255.0, 264.0, 455.0, 280.0, 530.0, 544.0, 624.0])
  let x = 4097.0 / 8192.0
  let y = 0.005
  let d = game(Cost, 3, [0.0, x, 0.0, x, -y, x - y, -y, x - y])
  let undo = game(Cost, 3, d.values.map(t => -t))
  let fees = shared_cost(3, [
    { users: 1, fee: 4.0, },
    { users: 2, fee: 6.0, },
    { users: 4, fee: 8.0, },
  ])
  let u = a.combine(d)
  let v = b.combine(d)
  for offer in [u.robust([v]).combine(fees), fees.combine(v.robust([u]))] {
    let g = offer.combine(undo)
    assert_eq(g.values, a.robust([b]).combine(fees).values)
    let savings = g.savings()
    let r = savings.region().unwrap()
    let pay = g.settle(Array::makei(3, i => g.values[1 << i] - r.mean[i]), 0.01)
    assert_eq(pay.units, [18150, 22350, 23700])
    assert_eq(savings.values, [0.0, 0.0, 0.0, 42.0, 0.0, 0.0, 0.0, 144.0])
    assert_eq(r.vertices.length(), 4)
  }
}

///|
test "a shared fee and its posted equivalent select the same batch rebates" {
  let x = 1.0 / 3.0
  let f = shared_cost(3, [
    { users: 1, fee: 150.0, },
    { users: 2, fee: 170.0, },
    { users: 4, fee: 210.0, },
    { users: 3, fee: 22.0, },
    { users: 5, fee: x, },
    { users: 5, fee: 0.25, },
  ])
  let a = game(Cost, 3, [0.0, -x, 0.0, -x, -x, -x, -x, -x])
  let b = game(Cost, 3, [0.0, -0.25, 0.0, -0.25, -0.25, -0.25, -0.25, -120.25])
  let r = a.combine(b)
  let fee = shared_cost(3, [{ users: 5, fee: 0.25, }])
  let d = game(Cost, 3, [0.0, 0.0, 0.0, -14.25, 0.0, 0.0, 0.0, -0.25])
  for extra in [fee, game(Cost, 3, fee.values)] {
    let alt = r.combine(extra).combine(d)
    for offer in [r.robust([alt]), alt.robust([r])] {
      let g = f.combine(offer)
      assert_eq(g.values, [0.0, 172.0, 192.0, 328.0, 210.0, 382.0, 402.0, 432.0])
      let v = g.savings().region().unwrap()
      let p = g.settle(Array::makei(3, i => g.values[1 << i] - v.mean[i]), 0.01)
      assert_eq(p.units, [12750, 14750, 15700])
      assert_eq(v.vertices.length(), 4)
      assert_eq(v.mean, [44.5, 44.5, 53.0])
    }
  }
}

///|
test "a competing private refund is irrelevant once a sponsor joins" {
  let x = 0.13
  let y = 3.0 / 7.0
  let raw = shared_cost(4, [
    { users: 1, fee: 20.0, },
    { users: 2, fee: 40.0, },
    { users: 4, fee: 50.0, },
    { users: 8, fee: 60.0, },
    { users: 1, fee: x, },
    { users: 3, fee: y, },
  ])
  let order = raw.combine(
    game(Cost, 4, Array::makei(16, m => if m == 15 { -30.0 } else { 0.0 })),
  )
  let a = game(
    Cost,
    4,
    Array::makei(16, m => if (m & 1) != 0 { -x } else { 0.0 }),
  )
  let b = game(
    Cost,
    4,
    Array::makei(16, m => if (m & 3) != 0 { -y } else { 0.0 }),
  )
  let r = a.combine(b)
  let delta = game(
    Cost,
    4,
    Array::makei(16, m => if m == 1 { -1.0 } else if m == 2 { 1.0 } else { 0.0 }),
  )
  let cap = r.robust([r.combine(delta)])
  // Neither competing standalone price applies to a group with the sponsor.
  for bill in [order.combine(cap), cap.combine(order), order.combine(r)] {
    let (_, h) = bill.conditional(8)
    assert_eq(h.values, [0.0, 20.0, 40.0, 60.0, 50.0, 70.0, 90.0, 80.0])
    let s = h.savings()
    let v = s.region().unwrap()
    assert_eq(s.settle(v.mean, 0.01).units, [1000, 1000, 1000])
    assert_eq(v.vertices.length(), 3)
    assert_eq(s.amount(3), 0.0)
  }
}
