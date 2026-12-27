///|
test "a repeating target cannot move a unique cent-valued split off its grid" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for loose in [18.01, 20.0 / 3.0 + 15.0] {
      let g = game(
        kind,
        3,
        [0.0, 0.01, 8.0, 8.01, 10.0, 10.01, loose, 18.01].map(x => s * x),
      )
      let target = [0.0, 8.0 + 0.01 / 3.0, 10.0 + 0.02 / 3.0].map(x => s * x)
      let x = [0.01 * s, 8.0 * s, 10.0 * s]
      assert_true(g.core_vertices() == [x])
      guard g.nearest(target) is Some(p) else {
        fail("missing unique projection")
      }
      assert_true(p.allocation == x && g.audit(p.allocation).stable)
      assert_true((p.squared_distance - 0.0001 * 14.0 / 9.0).abs() < 1.0e-15)
    }
  }
}

///|
test "least relaxation can be reused for projection and range witnesses" {
  for k in [1.0, 10000.0] {
    let caps = [1.0, 8.0, 100.0]
    // The three singleton caps require 3 * epsilon >= k.
    let g = game(Cost, 3, [
      0.0,
      1.0,
      8.0,
      9.0 + k,
      100.0,
      101.0 + k,
      108.0 + k,
      109.0 + k,
    ])
    let l = g.least_core()
    assert_true((l.epsilon - k / 3.0).abs() < 1.0e-11)
    assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
    let x = caps.map(v => v + k / 3.0)
    guard g.region(epsilon=l.epsilon) is Some(r) else { fail("optimizer lost") }
    assert_true(
      r.vertices.length() == 1 && near_point(x, r.mean, tolerance=1.0e-11),
    )
    for shift in [0.0, -800000.0, 750000.0] {
      let t = [1.0 + shift, 8.0 + k / 2.0 + shift, 100.0 + k / 2.0 + shift]
      guard g.nearest(t, epsilon=l.epsilon) is Some(p) else {
        fail("missing projection")
      }
      assert_true(near_point(p.allocation, x, tolerance=1.0e-11))
    }
  }
}

///|
test "the two free coordinates of a box give exactly four corners" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for a in [1.0 / 3.0, 1.0 / 7.0, 0.1 + 0.2] {
      let b = 1.0 - a
      let g = game(
        kind,
        3,
        [0.0, 1.0, a, 1.0, b, 1.0, 1.0, 1.0].map(v => s * v),
      )
      for order in [[0, 1, 2], [2, 0, 1], [1, 2, 0]] {
        let h = g.restrict(order)
        guard h.region() is Some(r) else { fail("missing box") }
        assert_true(r.vertices.length() == 4)
        for y in [0.0, a] {
          for z in [0.0, b] {
            let x = order.map(i => s * [1.0 - y - z, y, z][i])
            assert_true(
              r.vertices.any(v => near_point(x, v, tolerance=1.0e-15)),
            )
          }
        }
        for i, j in order {
          assert_true((r.mean[i] - s * [1.0, a, b][j] / 2.0).abs() < 1.0e-15)
        }
      }
    }
  }
}

///|
test "a fixed large third party cannot pay a small missing balance" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for t in [-1.0e-12, 0.0, 1.0e-12] {
      let g = game(
        kind,
        3,
        [0.0, t, 100000.0, 200000.0, 10000.0, 10000.0, 200000.0, 110000.0].map(x => {
          s * x
        }),
      )
      let v = g.core_vertices()
      assert_true(
        v.length() == (if t < 0.0 { 0 } else if t > 0.0 { 2 } else { 1 }),
      )
      assert_true(
        (g.nearest([0.0, 100000.0 * s, 10000.0 * s]) is None) == (t < 0.0),
      )
      assert_true(g.with_share(0, -s * 1.0e-12) is None)
      if t > 0.0 {
        assert_true(v.any(x => x[0] == 0.0) && v.any(x => x[0] == s * t))
        guard g.with_share(0, s * t / 2.0) is Some(x) else {
          fail("missing midpoint")
        }
        assert_true(x[0] == s * t / 2.0 && g.audit(x).stable)
      }
    }
  }
}

///|
test "a pinned coordinate has no contribution from the target" {
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[1] = 0.0
  v[14] = 11.11
  v[15] = 11.11
  let g = game(Cost, 4, v)
  for f in [11.0, 46.0, 146.0] {
    let target = [1.0 / (f + 0.1), -900000.0 / f, 1.0e-12 * f, 1.0 / (f + 0.2)]
    guard g.nearest(target) is Some(p) else { fail("lost zero") }
    let shift = (11.11 - target[1] - target[2] - target[3]) / 3.0
    assert_true(p.allocation[0] == 0.0)
    for i in 1..<4 {
      assert_true((p.allocation[i] - target[i] - shift).abs() < 1.0e-10)
    }
  }
}

///|
test "free members of a pinned subtotal receive the same correction" {
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[15] = 99.95
  v[7] = 0.25
  v[8] = 99.70
  let g = game(Cost, 4, v)
  for f in [22.0, 46.0, 146.0] {
    let target = [1.0 / (f + 0.1), -200000.0 / f, 1.0e-12 * f, 1.0 / (f + 0.2)]
    guard g.nearest(target) is Some(p) else { fail("lost subtotal") }
    let shift = (0.25 - target[0] - target[1] - target[2]) / 3.0
    assert_true(p.allocation[3] == 99.70)
    for i in 0..<3 {
      assert_true((p.allocation[i] - target[i] - shift).abs() < 1.0e-11)
    }
  }
}

///|
test "unrelated quote cannot buy negative balance" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for loose in [200000.0, 200000.0 + 1.0 / 3.0] {
      let g = game(
        kind,
        3,
        [0.0, 1.0, 100000.0, 200000.0, 10000.0, 10000.0, loose, 110000.0].map(x => {
          s * x
        }),
      )
      assert_true(g.with_share(0, 0.0) is Some(_))
      assert_true(g.with_share(0, -s * 1.0e-12) is None)
    }
  }
}

///|
test "different determinants recover the same mixed-scale vertex" {
  for a in [700000.000001, 700000.000006] {
    let v = Array::makei(32, i => if (i & 1) == 1 { a } else { 0.0 })
    v[2] = 1.0e-12
    let g = game(Cost, 5, v)
    let xs = g.core_vertices()
    // A loose cap controls the decimal scale, not the unique allocation.
    let p = g.nearest([a, 0.0, 0.0, 0.0, 0.0]).unwrap()
    assert_true(
      p.allocation == [a, 0.0, 0.0, 0.0, 0.0] && p.squared_distance == 0.0,
    )
    assert_true(xs == [[a, 0.0, 0.0, 0.0, 0.0]])
  }
}

///|
test "least relaxation is reusable when decimal deficits hide below one ulp" {
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    for
      v in [
        [0.0, 0.999999999999, 1.0, 1000000.0],
        [0.0, 1000000.0, 1000000.0, 0.0000000001],
        [0.0, 10000.0, 10000.0, 0.000000000001],
      ] {
      let g = game(kind, 2, v.map(x => sign * x))
      let l = g.least_core()
      let e = l.epsilon
      assert_true(g.verify(l.allocation, e, g.certificate(l)))
      let low = if v[1] < 1.0 { 499999.0 } else { -v[1] }
      assert_true(g.core_vertices(epsilon=low).is_empty())
      assert_true(!g.core_vertices(epsilon=e).is_empty())
      assert_true(e > low && e - low <= 1.2e-10)
      assert_true(g.region(epsilon=e) is Some(_))
      assert_true(g.nearest([0.0, 0.0], epsilon=e) is Some(_))
    }
  }
}

///|
test "a different balanced pair can raise an apparently tied relaxation" {
  // Caps 3 and 4 imply 2e >= 1000000 + 1.0e-12, tighter than 1 and 6.
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(
      kind,
      3,
      [0.0, -1000000.0, 0.0, -1000000.0, -1.0e-12, 0.01, 0.0, 0.0].map(x => {
        sign * x
      }),
    )
    for order in [[0, 1, 2], [2, 0, 1], [1, 2, 0]] {
      let a = g.restrict(order)
      let l = a.least_core()
      assert_true(a.region(epsilon=500000.0) is None)
      assert_true(l.epsilon > 500000.0 && l.epsilon <= 500000.00000000006)
      assert_true(a.region(epsilon=l.epsilon) is Some(_))
      assert_true(a.nearest([0.0, 0.0, 0.0], epsilon=l.epsilon) is Some(_))
      assert_true(a.verify(l.allocation, l.epsilon, a.certificate(l)))
    }
  }
}

///|
test "the tightest dual bound survives a nearly balanced allocation" {
  let g = game(Benefit, 3, [
    0.0, 0.0, 1.0e-12, 0.0, 0.0, 100000.0, 100000.0, 100000.0,
  ])
  let l = g.least_core()
  assert_true(l.epsilon == 5.0e-13)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.region(epsilon=l.epsilon) is Some(_))
  assert_true(g.nearest(l.allocation, epsilon=l.epsilon) is Some(_))
}

///|
test "least-core segment has two equally weighted ends in every member order" {
  // The partition {0}, {1}, {2,3} forces epsilon >= 1/3. At equality
  // x0 and x1 are fixed, and x2 runs from 100 - 20 to 300 + 1/3.
  let v = Array::make(16, 500000.0)
  v[0] = 0.0
  v[1] = 1.0
  v[2] = 1000.0
  v[4] = 300.0
  v[8] = 20.0
  v[12] = 100.0
  v[15] = 1102.0
  let mid = [4.0 / 3.0, 3001.0 / 3.0, 1141.0 / 6.0, -539.0 / 6.0]
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 4, v.map(x => s * x))
    let l = g.least_core()
    assert_true((l.epsilon - 1.0 / 3.0).abs() < 1.0e-12)
    for a in 0..<4 {
      for b in 0..<4 {
        if b == a {
          continue
        }
        for c in 0..<4 {
          if c == a || c == b {
            continue
          }
          let order = [a, b, c, 6 - a - b - c]
          let h = g.restrict(order)
          guard h.region(epsilon=l.epsilon) is Some(r) else {
            fail("missing segment")
          }
          assert_true(r.vertices.length() == 2)
          assert_true(
            near_point(r.mean, order.map(i => s * mid[i]), tolerance=1.0e-10),
          )
        }
      }
    }
  }
}

///|
test "projection onto a singleton with recurring complementary caps never disappears" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(
      kind,
      3,
      [0.0, 2.0 / 3.0, 1.0 / 3.0, 2.0, 0.0, 2.0, 2.0, 1.0].map(x => s * x),
    )
    for order in [[0, 1, 2], [1, 2, 0], [2, 0, 1]] {
      let h = g.restrict(order)
      let v = h.core_vertices()
      assert_true(v.length() == 1)
      for
        t in [[1.0, 1.0, -1.0], [2.0 / 3.0, 1.0 / 3.0, 0.0], [-8.0, 21.0, 1.0]] {
        guard h.nearest(order.map(i => s * t[i])) is Some(p) else {
          fail("missing projection")
        }
        assert_true(
          near_point(p.allocation, v[0], tolerance=1.0e-15) &&
          h.audit(p.allocation).stable,
        )
      }
    }
  }
}

///|
test "a zero complementary floor also constrains a nearly coincident projection" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(
      kind,
      3,
      [0.0, 2.0, 0.9, 0.9, 2.0, 1.0 - 0.9, 1.0, 1.0].map(x => s * x),
    )
    for
      order in [
        [0, 1, 2],
        [1, 2, 0],
        [2, 0, 1],
        [2, 1, 0],
        [1, 0, 2],
        [0, 2, 1],
      ] {
      let h = g.restrict(order)
      let expected = order.map(i => s * [0.0, 0.9, 0.1][i])
      assert_true(h.core_vertices().length() == 1)
      guard h.nearest(order.map(i => s * [0.5, 0.0, 0.5][i])) is Some(p) else {
        fail("missing projection")
      }
      assert_true(
        near_point(p.allocation, expected, tolerance=1.0e-15) &&
        h.audit(p.allocation).stable,
      )
    }
  }
}

///|
test "a close extra cap must not duplicate a least-core endpoint" {
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[1] = 1000.0
  v[2] = 1.0
  v[4] = 100.0
  v[8] = 2.0
  v[10] = 3.333333333333
  v[12] = 2.0
  v[15] = 1004.0
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 4, v.map(x => s * x))
    for a in 0..<4 {
      for b in 0..<4 {
        if a == b {
          continue
        }
        for c in 0..<4 {
          if c == a || c == b {
            continue
          }
          let order = [a, b, c, 6 - a - b - c]
          let h = g.restrict(order)
          let l = h.least_core()
          let r = h.region(epsilon=l.epsilon).unwrap()
          assert_true(r.vertices.length() == 2)
          for i, j in order {
            if j == 2 {
              assert_true((r.mean[i] - s * 301.0 / 6.0).abs() < 1.0e-11)
            }
          }
          assert_true(h.verify(l.allocation, l.epsilon, h.certificate(l)))
        }
      }
    }
  }
}

///|
test "a binary cap gap stays visible next to an exact large budget" {
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[1] = 524288.0
  v[2] = 1.0
  v[4] = 64.0
  v[8] = 64.0
  v[10] = 65.0 - 1.0 / 4294967296.0
  v[12] = 64.0
  v[15] = 524353.0
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    let g = game(kind, 4, v.map(x => s.to_double() * x))
    // The disjoint caps 1, 2 and 12 sum to the budget. This fixes
    // x0 and x1, leaving x2 in [2^-32,64], with just two endpoints.
    for a in 0..<4 {
      for b in 0..<4 {
        if b == a {
          continue
        }
        for c in 0..<4 {
          if c == a || c == b {
            continue
          }
          let order = [a, b, c, 6 - a - b - c]
          let h = g.restrict(order)
          let r = h.region().unwrap()
          assert_true(r.vertices.length() == 2)
          let bill = h.settle(r.mean, 0.01)
          for i, j in order {
            if j == 2 {
              assert_true(bill.units[i] == s * 3200 && bill.status.stable)
              assert_true(
                r.mean[i] * s.to_double() - 32.0 == 1.0 / 8589934592.0,
              )
            }
          }
        }
      }
    }
  }
}

///|
test "mixed binary active prices cannot buy an extra endpoint" {
  for
    (offset, den) in [
      (524288.0, 4294967296.0),
      (262144.0, 8589934592.0),
      (8192.0, 8388608.0),
    ] {
    let v = Array::make(16, 1000000.0)
    v[0] = 0.0
    v[1] = offset + 1.0 / den
    v[2] = 1.0 - 1.0 / den
    v[4] = 64.0
    v[8] = 64.0
    v[10] = 65.0 - 2.0 / den
    v[12] = 64.0
    v[15] = offset + 65.0
    for kind in [Cost, Benefit] {
      let s = if kind == Cost { 1 } else { -1 }
      let g = game(kind, 4, v.map(x => s.to_double() * x))
      // The disjoint caps 1, 2 and 12 sum to the budget. This fixes
      // x0 and x1, leaving x2 in [1/den,64], with just two endpoints.
      for a in 0..<4 {
        for b in 0..<4 {
          if b == a {
            continue
          }
          for c in 0..<4 {
            if c == a || c == b {
              continue
            }
            let order = [a, b, c, 6 - a - b - c]
            let h = g.restrict(order)
            let r = h.region().unwrap()
            assert_true(r.vertices.length() == 2)
            let bill = h.settle(r.mean, 0.01)
            for i, j in order {
              if j == 2 {
                assert_true(
                  bill.units[i] == s * 3200 &&
                  bill.status.stable == (1.0 / den <= 1.0e-7),
                )
                assert_true(r.mean[i] * s.to_double() - 32.0 == 0.5 / den)
              }
            }
          }
        }
      }
    }
  }
}

///|
test "large offset in the target cannot hide a violated binary face" {
  let d = 1.0 / 4294967296.0
  let a = 524288.5
  let b = -524287.5
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1 } else { -1 }
    let g = game(
      kind,
      3,
      [0.0, a, b, 1.0 - d, 1.0, 524289.0, -524286.0, 1.0].map(x => {
        s.to_double() * x
      }),
    )
    let q = g.nearest([a, b, 0.0].map(x => s.to_double() * x)).unwrap()
    assert_true(
      q.allocation == [a - d / 2.0, b - d / 2.0, d].map(x => s.to_double() * x),
    )
    let bill = g.settle(q.allocation, 1.0)
    assert_true(
      bill.units == [s * 524288, -s * 524288, s] && bill.status.stable,
    )
  }
}

///|
test "a computed total of signed caps can fix either member" {
  for pair in [[-0.009979, 0.01], [0.170021, -0.17]] {
    let a = pair[0]
    let b = pair[1]
    for kind in [Cost, Benefit] {
      let g = game(kind, 2, [0.0, a, b, a + b])
      for i, x in pair {
        let split = g.with_share(i, x).unwrap()
        assert_true(split[i] == x && g.audit(split).stable)
      }
    }
  }
}

///|
test "a computed complementary price does not split a box corner" {
  for a in [0.95, 0.96, 0.975] {
    let g = game(Cost, 3, [0.0, 1.0, a, 1.0, 1.0 - a, 1.0, 1.0, 1.0])
    let r = g.region().unwrap()
    assert_true(r.vertices.length() == 4 && (r.mean[0] - 0.5).abs() < 1.0e-14)
  }
}

///|
test "interpolated amounts retain a settlement tie after currency rescaling" {
  for scale in [1.0, 100.0] {
    for kind in [Cost, Benefit] {
      let s = if kind == Cost { 1 } else { -1 }
      let k = scale * s.to_double()
      let g = game(
        kind,
        3,
        [0.0, 27.0, 6.0, 36.0, 23.0, 40.0, 40.0, 40.0].map(x => x / k),
      )
      let split = g.with_share(0, 24.0 / k).unwrap()
      assert_true(split == [24.0 / k, 6.0 / k, 10.0 / k])
      let bill = g.settle(split, 10.0 / scale)
      assert_true(bill.units == [3 * s, 0, s] && !bill.status.stable)
    }
  }
}

///|
test "a vertex mean is rounded only after summing all eight payments" {
  for scale in [1.0, 100.0] {
    for kind in [Cost, Benefit] {
      let s = if kind == Cost { 1 } else { -1 }
      let k = scale * s.to_double()
      let g = game(
        kind,
        4,
        [
          0.0, 21.0, 14.0, 31.0, 17.0, 31.0, 37.0, 40.0, 19.0, 31.0, 37.0, 40.0,
          37.0, 40.0, 50.0, 50.0,
        ].map(x => x / k),
      )
      let r = g.region().unwrap()
      assert_true(
        r.vertices.length() == 8 &&
        r.mean == [10.0 / k, 12.0 / k, 13.5 / k, 14.5 / k],
      )
      let bill = g.settle(r.mean, 10.0 / scale)
      assert_true(bill.units == [s, s, s, 2 * s] && !bill.status.stable)
    }
  }
}

///|
test "an exact decimal share takes priority over an ambiguous rational" {
  let g = game(Cost, 3, [
    0.0, -999893.0, 1.0, -999893.0, 999894.0, 0.0, 999894.0, 0.0,
  ])
  let x = -999893.97891
  let q = 0.97891
  let split = g.with_share(0, x).unwrap()
  assert_true(split == [x, q, 999893.0])
  let bill = g.settle(split, q)
  assert_true(bill.units[1] == 1 && !bill.status.stable)
}

///|
test "translation by a large quote preserves the two ends of a clipped corner" {
  let d = 1.0 / 4294967296.0
  for b in [0.0, 524288.0, 524288.1] {
    let t = b + 1.0
    let g = game(Cost, 3, [0.0, 0.5, b + 0.5 + d, t, 1.0, 1.0, t, t])
    let r = g.region().unwrap()
    assert_true(r.vertices.length() == 5)
    assert_true(g.settle(r.mean, 0.1).units == [3, (10.0 * b).to_int() + 3, 4])
  }
}

///|
test "no tolerated projection onto an empty binary core" {
  let d = 1.0 / 4294967296.0
  let a = 524288.0
  let g = game(Cost, 2, [0.0, a, 1.0 - d, a + 1.0])
  assert_true(g.least_core().epsilon == d / 2.0)
  assert_true(g.core_vertices().is_empty())
  assert_true(g.nearest([a, 1.0]) is None)
}

///|
test "relaxation by one third of a binary deficit preserves both endpoints" {
  for
    (b, den) in [
      (524288.0, 4294967296.0),
      (262144.0, 8589934592.0),
      (524288.0, 17179869184.0),
    ] {
    let d = 1.0 / den
    let v = Array::make(16, 1000000.0)
    v[0] = 0.0
    v[1] = b - d
    v[2] = 1.0
    v[4] = 64.0
    v[8] = 64.0
    v[10] = 65.0
    v[12] = 64.0
    v[15] = b + 65.0
    for kind in [Cost, Benefit] {
      let s = if kind == Cost { 1 } else { -1 }
      let g = game(kind, 4, v.map(x => x * s.to_double()))
      let p = g.least_core()
      assert_true(
        p.epsilon == d / 3.0 &&
        g.verify(p.allocation, p.epsilon, g.certificate(p)),
      )
      for order in [[0, 1, 2, 3], [0, 2, 3, 1], [3, 1, 0, 2], [1, 2, 3, 0]] {
        let h = g.restrict(order)
        let r = h.region(epsilon=p.epsilon).unwrap()
        assert_true(r.vertices.length() == 2)
        let u = h.settle(r.mean, 0.01)
        for i, j in order {
          if j == 2 {
            assert_true(u.units[i] == s * 3200)
          }
        }
      }
    }
  }
}

///|
test "fractional caps computed from decimal budgets keep one shared corner" {
  for k in [0.01, 0.000003] {
    for (m, j) in [(10, 3), (11, 1), (19, 2), (12, 5), (48, 11)] {
      let a = k * j.to_double() / m.to_double()
      let b = k * (m - j).to_double() / m.to_double()
      for kind in [Cost, Benefit] {
        let s = if kind == Cost { 1.0 } else { -1.0 }
        let g = game(kind, 3, [0.0, k, a, k, b, k, k, k].map(x => s * x))
        let r = g.region().unwrap()
        assert_true(r.vertices.length() == 4)
        assert_true((r.mean[0] - s * k / 2.0).abs() < 1.0e-14 * k)
      }
    }
  }
}

///|
test "computed additive prices preserve a feasible singleton and every fixed share" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let x = [0.9, 0.030000000000000027, 0.31499999999999995].map(a => a * s)
    let g = game(
      kind,
      3,
      [
        0.0, 0.9, 0.030000000000000027, 0.93, 0.31499999999999995, 1.2149999999999999,
        0.345, 1.245,
      ].map(a => a * s),
    )
    assert_true(g.core_vertices().length() == 1)
    for j, a in x {
      let y = g.with_share(j, a).unwrap()
      assert_true(y[j] == a && g.audit(y).stable)
    }
  }
}

///|
test "translating constraints into the relaxation preserves clipped vertices" {
  for b in [0.0, 524288.0] {
    let d = 1.0 / 4294967296.0
    let g = game(Cost, 3, [
      0.0,
      0.5 - b,
      0.5 - b,
      1.0 - b,
      2.0 - b,
      1.0 - b,
      1.0 - b,
      1.0,
    ])
    let r = g.region(epsilon=b + d).unwrap()
    assert_true(
      r.vertices.length() == 5 && g.settle(r.mean, 0.1).units == [3, 3, 4],
    )
  }
}

///|
test "epsilon one step below optimum gives neither vertices nor projection" {
  for s in [1.0, -1.0] {
    let b = 262144.0
    let g = game(if s > 0.0 { Cost } else { Benefit }, 2, [
      0.0,
      0.0,
      0.0,
      s * 2.0 * b,
    ])
    assert_true(g.least_core().epsilon == b)
    let target = [s * b, s * b]
    let below = -next_above(-b)
    for e in [below, b - 1.0 / 8589934592.0] {
      assert_true(g.core_vertices(epsilon=e).is_empty())
      assert_true(g.nearest(target, epsilon=e) is None)
    }
    assert_true(g.core_vertices(epsilon=b) == [target])
    assert_true(g.core_vertices(epsilon=next_above(b)).length() == 2)
  }
}

///|
test "a recurring sub-tick margin survives cancellation of large strict caps" {
  for
    v in [
      [0.0, -10000.0, 1000000.0, -1.0e-12, 1.0e-12, -10000.0, 10000.0, -1.0e-12],
      [
        0.0, 1.0e-7, 0.3333333333333333, 1.0e-12, 1000000.0, 999999.99, 999999.99,
        999999.99,
      ],
      [
        0.0, 0.0, 999999.99, 999999.99, -999999.99, -1.0e-7, 0.3333333333333333,
        -1.0e-12,
      ],
      [0.0, 10000.0, 0.0, 10000.0, -10000.0, 1.0e-7, 1.0e-7, -1.0e-12],
      [0.0, 999999.99, -999999.99, 0.0, 0.0, 1000000.0, -1.0e-12, -1.0e-12],
    ] {
    for s in [1.0, -1.0] {
      let g = game(if s > 0.0 { Cost } else { Benefit }, 3, v.map(x => s * x))
      for order in [[0, 1, 2], [1, 2, 0], [2, 0, 1]] {
        let h = g.restrict(order)
        let l = h.least_core()
        assert_true(l.epsilon == -1.0 / 3000000000000.0)
        let r = h.region(epsilon=l.epsilon).unwrap()
        assert_true(r.vertices.length() == 1)
        let p = h.nearest([0.0, 0.0, 0.0], epsilon=l.epsilon).unwrap()
        assert_true(h.verify(p.allocation, l.epsilon, h.certificate(l)))
      }
    }
  }
}

///|
test "projection fixes an interior point on one decimal grid before billing" {
  for s in [1.0, -1.0] {
    let g = game(
      if s > 0.0 {
        Cost
      } else {
        Benefit
      },
      3,
      [0.0, 2.0, 100000.75, 150000.0, 99999.75, 150000.0, 200002.0, 200000.0].map(x => {
          s * x
        },
      ),
    )
    let x = [0.0, 100000.50000001, 99999.49999999].map(a => s * a)
    let p = g.nearest(x).unwrap()
    assert_true(
      g.audit(x).stable && p.allocation == x && p.squared_distance == 0.0,
    )
    let b = g.settle(p.allocation, 1.0)
    assert_true(
      b.units == [0, s.to_int() * 100001, s.to_int() * 99999] &&
      !b.status.stable,
    )
  }
}

///|
test "a recurring complement rounding to fifteen digits cannot erase a budget face" {
  for k in [3, 6, 9, 20, 23, 26] {
    let x = 100000.0 * k.to_double() / 29.0
    let y = 100000.0 * (29 - k).to_double() / 29.0
    for s in [-1.0, 1.0] {
      let g = game(
        if s > 0.0 {
          Cost
        } else {
          Benefit
        },
        3,
        [0.0, x, y, 300000.0, 0.0, 300000.0, 300000.0, 100000.0].map(t => s * t),
      )
      let v = g.core_vertices()
      assert_true(
        v.length() == 1 &&
        (v[0][0] - s * x).abs() < 1.0e-9 &&
        v[0][2].abs() < 1.0e-9,
      )
      let p = g.nearest([-100000.0 * s, 300000.0 * s, -400000.0 * s]).unwrap()
      assert_true(
        (p.allocation[0] - s * x).abs() < 1.0e-9 &&
        (p.allocation[1] - s * y).abs() < 1.0e-9 &&
        p.allocation[2].abs() < 1.0e-9,
      )
    }
  }
}

///|
test "a rectangular region with a rounded complementary cap keeps its four distinct corners" {
  for (d, n) in [(29.0, 7.0), (33.0, 13.0), (43.0, 15.0)] {
    let a = 9800.0 * n / d
    for b in [9800.0 - a, 9800.0 * (d - n) / d] {
      let h = game(Cost, 3, [0.0, 9800.0, a, 9800.0, b, 9800.0, 9800.0, 9800.0])
      let r = h.region().unwrap()
      assert_true(
        r.vertices.length() == 4 && (r.mean[0] - 4900.0).abs() < 1.0e-9,
      )
    }
  }
}

///|
/// A strictly feasible point with exactly the right budget is its own projection.
/// The target sums to 200001 as decimals and as exact binary64 numbers.
/// Raising the already loose mask 1 quote by 1/2048 cannot change the minimizer.
test "interior projection cannot reopen an aligned unit" {
  let t = [1.0, 100000.6250000002, 99999.3749999998]
  let v = [
    0.0, 2.0, 100001.5, 100001.75, 100000.25, 100000.5, 200001.0, 200001.0,
  ]
  let before = game(Cost, 3, v)
  assert_true(before.nearest(t).unwrap().allocation == t)
  v[1] = 2.00048828125
  let g = game(Cost, 3, v)
  let orig = g.audit(t)
  assert_true(orig.stable && orig.maximum < -0.12 && orig.residual == 0.0)
  let p = g.nearest(t).unwrap()
  let b = g.settle(p.allocation, 1.0)
  let c = g.settle(t, 1.0)
  assert_true(
    c.units == [1, 100001, 99999] &&
    c.status.maximum == 0.25 &&
    !c.status.stable,
  )
  assert_true(
    p.squared_distance == 0.0 && p.allocation == t && b.units == c.units,
  )
}

///|
/// The only binding floor is mask 2. The quote minus epsilon is 5001
/// exactly in both decimal and binary. Raising t[1] by one alone fixes the
/// budget and meets this bound, hence that is the unique nearest point.
test "an exact relaxed floor stays aligned through billing" {
  let e = 215000.0000000003
  let a = 220001.0000000003
  let v = [0.0, 240000.0, a, 245000.0, 5000.0, 245000.0, 221000.0, 250002.0]
  let g = game(Benefit, 3, v)
  let t = [240000.625, 5000.0, 5000.375]
  let y = [240000.625, 5001.0, 5000.375]
  assert_true(a - e == 5001.0 && g.audit(y).maximum == e)
  let p = g.nearest(t, epsilon=e).unwrap().allocation
  let b = g.settle(p, 1.0)
  let c = g.settle(y, 1.0)
  assert_true(c.units == [240001, 5001, 5000])
  assert_true(p == y && b.units == c.units)
}

///|
test "nearest on strict interior preserves aligned zero" {
  let g = game(Cost, 3, [
    0.0, 2.0, 100000.75, 500000.0, 99999.75, 150000.0, 200002.0, 200000.0,
  ])
  let x = [0.0, 100000.5000000004, 99999.4999999996]
  assert_true(x[1] + x[2] == g.total() && g.audit(x).maximum < -0.24)
  let y = g.nearest(x).unwrap().allocation
  let a = g.settle(x, 1.0)
  let b = g.settle(y, 1.0)
  assert_true(
    y == x && b.units == a.units && b.status.stable == a.status.stable,
  )
}

///|
/// The three singleton caps determine a third of a cent. The nearest
/// Double of that fraction can also be printed as a 16-digit decimal.
test "a large recurring optimum still admits its unique allocation" {
  for s in [1.0, -1.0] {
    let g = game(
      if s > 0.0 {
        Cost
      } else {
        Benefit
      },
      3,
      [
        0.0, -437459.91, -183559.69, 386641.80, -792941.97, 434088.35, 303576.35,
        -165423.96,
      ].map(x => s * x),
    )
    let e = 124853761.0 / 300.0
    let l = g.least_core()
    assert_true(l.epsilon == e)
    let v = g.core_vertices(epsilon=e)
    let p = g.nearest([100.5, 0.0, -59.1], epsilon=e).unwrap()
    assert_true(
      v.length() == 1 && near_point(v[0], l.allocation, tolerance=1.0e-9),
    )
    assert_true(
      near_point(p.allocation, l.allocation, tolerance=1.0e-9) &&
      g.verify(p.allocation, e, g.certificate(l)),
    )
  }
}

///|
test "interior point must project to itself" {
  let q = 1.000244140625
  let t = [q, 10501.125000001, 9983.874999999]
  let g = game(Cost, 3, [
    0.0, 2.0, 10502.0, 10502.3125, 9985.0, 9985.125, 20486.5, 20486.000244140625,
  ])
  let s = g.audit(t)
  let p = g.nearest(t).unwrap()
  let b = g.settle(t, q)
  let c = g.settle(p.allocation, q)

  assert_true(
    s.stable &&
    s.maximum < -0.18 &&
    p.allocation == t &&
    p.squared_distance == 0.0 &&
    b.units == [1, 10499, 9981] &&
    b.units == c.units &&
    b.status.stable == c.status.stable,
  )
}

///|
test "unique active face, only the excess on player 3 should move" {
  let g = game(Cost, 4, [
    0.0, 2.0, 10001.5, 10001.75, 10000.25, 10000.5, 20001.0, 20002.0, 1.0, 4.0, 10003.0,
    10004.0, 10002.0, 10003.0, 20003.0, 20002.0,
  ])
  let y = [1.0, 10000.625000001, 9999.374999999, 1.0]
  assert_true(g.audit(y).stable)

  let direct = g.settle(y, 1.0)
  for u in [2.0, 2.000244140625] {
    let p = g.nearest([y[0], y[1], y[2], u]).unwrap()
    let bill = g.settle(p.allocation, 1.0)

    assert_true(p.allocation == y && bill.units == direct.units)
  }
}

///|
test "no projection of strict interior" {
  let x = [0.0, 50000.50000004, 49999.5]
  for u in [2.0, 2.0001220703125] {
    let g = game(Cost, 3, [
      0.0, u, 50000.75, 75000.0, 49999.75, 75000.0, 100002.0, 100000.00000004,
    ])
    let a = g.audit(x)
    let z = g.nearest(x).unwrap().allocation
    let r = g.settle(z, 1.0)
    let p = g.settle(x, 1.0)
    assert_true(
      g.total() - x[1] == x[2] && a.maximum < -0.24 && a.residual == 0.0,
    )
    assert_true(z == x && p.units == r.units)
  }
}

///|
test "identity projection for divisible total" {
  let q = 1.0001220703125
  let x = [q, 100000.49999996, 96631.50000004]
  let g = game(Cost, 3, [
    0.0, 3.0001220703125, 100000.85, 150000.0, 96631.70, 150000.0, 196635.0, 196633.0001220703125,
  ])
  let a = g.audit(x)
  let z = g.nearest(x).unwrap().allocation
  let r = g.settle(z, q)
  let p = g.settle(x, q)
  assert_true(
    g.total() == 196609.0 * q &&
    196632.0 - x[1] == x[2] &&
    g.total() - q == 196632.0 &&
    a.maximum < -0.19,
  )
  assert_true(z == x && p.units == r.units)
}

///|
test "all positive, whole budget: projection must not open a fixed charge" {
  let x = [1.0, 20000.4, 30000.3000000003, 920000.2999999997]
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[2] = 20000.9
  v[4] = 30000.8
  v[8] = 920000.8
  v[15] = 970002.0
  let g = game(Cost, 4, v)
  assert_true(g.audit(x).stable)
  let p = g.nearest(x).unwrap()
  let b = g.settle(x, 1.0)
  let c = g.settle(p.allocation, 1.0)
  assert_true(p.allocation == x && b.units == c.units)
}

///|
test "an interior paid unit should stay fixed" {
  let x = [1.0, 400000.25, 540000.7500000001]
  let v = [
    0.0, 2.0, 400000.5, 950000.0, 540000.9, 950000.0, 950000.0, 940002.0000000001,
  ]
  let g = game(Cost, 3, v)
  assert_true(g.total() - x[2] == 400001.25 && g.total() - 400001.25 == x[2])
  assert_true(g.audit(x).stable)
  let p = g.nearest(x).unwrap()
  let b = g.settle(x, 1.0)
  let c = g.settle(p.allocation, 1.0)
  assert_true(p.allocation == x && b.units == c.units)
}

///|
test "an integer budget and fixed unit survive projection" {
  let x = [1.0, 400000.1, 540000.0000000001, -940000.1000000001]
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[3] = 400001.5
  v[5] = 540001.5
  v[9] = -939999.05
  v[15] = 1.0
  let g = game(Cost, 4, v)
  assert_true(x[1] + x[3] == -x[2] && x[2] + x[3] == -x[1])
  assert_true(g.audit(x).stable)
  let p = g.nearest(x).unwrap()
  let b = g.settle(x, 1.0)
  let c = g.settle(p.allocation, 1.0)
  assert_true(p.allocation == x && b.units == c.units)
}

///|
test "renaming cannot drop the opposite endpoint 64 away" {
  let d = 1.0 / 1099511627776.0
  let v = Array::make(16, 1000000.0)
  v[0] = 0.0
  v[1] = 8192.0 - d
  v[2] = 1.0
  v[4] = 64.0
  v[8] = 64.0
  v[10] = 65.0
  v[12] = 64.0
  v[15] = 8257.0
  let g = game(Cost, 4, v)
  let mut ok = true
  for order in [[0, 1, 2, 3], [2, 3, 1, 0]] {
    let h = g.restrict(order)
    let opt = h.least_core()
    let e = opt.epsilon
    let p = h.region(epsilon=e).unwrap()
    let k = if order[0] == 0 { 2 } else { 0 }
    let b = h.settle(p.mean, 0.01)
    if p.vertices.length() != 2 || b.units[k] != 3200 {
      ok = false
    }
  }
  assert_true(ok)
}

///|
test "strictly interior projection of three positive shares keeps a whole unit" {
  let g = game(Cost, 3, [
    0.0, 2.0, 9802.5, 9802.75, 16385.25, 16385.5, 26187.0, 26187.0,
  ])
  let t = [0.125, 9800.750000000002, 16383.499999999998]
  let x = [1.0, 9801.625000000002, 16384.375]
  let p = g.nearest(t).unwrap()
  let b = g.settle(x, 1.0)
  let y = g.settle(p.allocation, 1.0)

  assert_true(p.allocation[0] == 1.0 && b.units == y.units)
}

///|
test "adding half to every share is the unique projection" {
  let v = Array::make(32, 30000.0)
  v[0] = 0.0
  v[1] = 2.0
  v[2] = 9802.5
  v[3] = 9802.25
  v[4] = 12801.5
  v[5] = 12801.75
  v[7] = 22603.5
  v[8] = 1.5
  v[16] = 1.5
  v[24] = 1.5
  v[31] = 22604.0
  let g = game(Cost, 5, v)
  let t = [0.5, 9800.625000000002, 12800.124999999998, 0.1, 0.15]
  let x = [1.0, 9801.125000000002, 12800.624999999998, 0.6, 0.65]
  let p = g.nearest(t).unwrap()
  let b = g.settle(x, 1.0)
  let y = g.settle(p.allocation, 1.0)

  assert_true(p.allocation[0] == 1.0 && b.units == y.units)
}

///|
test "whole unit after budget change" {
  let g = game(Cost, 3, [
    0.0, 2.0, 19801.5, 19801.75, 22801.25, 22801.5, 42602.5, 42602.0,
  ])
  let t = [-9999.0, 9800.625000000002, 12800.374999999998]
  let x = [1.0, 19800.625, 22800.375]
  let p = g.nearest(t).unwrap()
  let b = g.settle(x, 1.0)
  let y = g.settle(p.allocation, 1.0)

  assert_true(p.allocation[0] == 1.0 && b.units == y.units)
}

///|
test "a feasible bill which exactly meets one price is its own projection" {
  let mut failures = 0
  for k in 1..<=30 {
    let a = (50000400000000.0 + k.to_double()) / 1.0e9
    let b = (49999600000000.0 - k.to_double()) / 1.0e9
    let x = [1.0, a, b]
    assert_true(100000.0 - a == b && 100000.0 - b == a && a + b == 100000.0)
    for loose in [66000.0, 200000.0 / 3.0] {
      let g = game(Cost, 3, [
        0.0, 3.0, a, loose, 49999.9, 70000.0, 100000.5, 100001.0,
      ])
      let audit = g.audit(x)
      assert_true(audit.maximum == 0.0 && audit.residual == 0.0 && audit.stable)
      let p = g.nearest(x).unwrap()
      let bill = g.settle(x, 1.0)
      let next = g.settle(p.allocation, 1.0)
      if bill.units != next.units || p.allocation != x {
        failures += 1
      }
    }
  }

  assert_true(failures == 0)
}

///|
test "a slack singleton cannot change the projection onto another member's cap" {
  let t = [0.5, 49999.875000001, 9.875, 50001.0]
  let x = [1.0, 50000.375000001, 10.375, 49999.249999999]
  for u in [2.0, 2.0001220703125] {
    let g = game(Cost, 4, [
      0.0, u, 50001.5, 50001.75, 11.5, 11.5, 50012.5, 50013.5, 49999.249999999, 50002.0,
      100002.0, 100003.0, 50012.0, 50013.0, 100012.0, 100011.0,
    ])
    let a = g.audit(x)
    let p = g.nearest(t).unwrap()
    let b = g.settle(x, 1.0)
    let y = g.settle(p.allocation, 1.0)
    assert_true(
      a.stable &&
      a.tight == [8] &&
      p.allocation == x &&
      b.units == y.units &&
      b.units == [1, 50001, 10, 49999] &&
      !y.status.stable,
    )
  }
}

///|
test "loose first cap cannot perturb a different active face and bill" {
  for loose in [2.0, 2.0001220703125, 100.0 / 3.0] {
    let v = Array::make(16, 100002.0)
    v[0] = 0.0
    v[1] = loose
    v[3] = 50001.875
    v[5] = 2.5
    v[8] = 49999.124999999
    let g = game(Cost, 4, v)
    let t = [0.1, 49999.875000001, 0.2, 50001.0]
    let p = g.nearest(t).unwrap()
    let b = g.settle(p.allocation, 1.0)
    assert_true(p.allocation[0] == 1.0)
    assert_true(b.units == [1, 50001, 1, 49999] && b.status.maximum == 0.125)
  }
}

///|
test "one exactly payable coordinate on a face with other nonexact payments" {
  for a in [4096.0, 8192.0, 65536.0, 262144.0] {
    let d = if a < 10000.0 {
      1.0e12
    } else if a < 100000.0 {
      1.0e11
    } else {
      1.0e10
    }
    let b = ((a - 0.875) * d - 1.0) / d
    let c = ((a - 0.125) * d + 1.0) / d
    assert_true(2.0 * a - 1.0 - b == c)
    let v = Array::make(16, 2.0 * a + 2.0)
    v[0] = 0.0
    v[1] = 2.0001220703125
    v[3] = a + 1.875
    v[5] = 2.5
    v[8] = b
    let g = game(Cost, 4, v)
    // On this face, the first coordinate is (2a+2 - b - c + 2*0.1 - 0.2) / 3.
    let p = g.nearest([0.1, c, 0.2, a + 1.0]).unwrap()
    assert_true(p.allocation[0] == 1.0)
    assert_true(
      g.settle(p.allocation, 1.0).units ==
      [1, a.to_int() + 1, 1, a.to_int() - 1],
    )
  }
}

///|
test "redundant prices must not reopen a projected whole charge" {
  for cap in [0.3, 0.1 + 0.2] {
    let g = game(Cost, 3, [0.0, cap, 0.15, 0.34, 0.15, 0.34, 0.3, 0.4])
    for t in [0.2, 1.0 / 3.0] {
      let p = g.nearest([0.0, t, t]).unwrap()
      let bill = g.settle(p.allocation, 0.1)
      assert_true(p.allocation == [0.1, 0.15, 0.15])
      assert_true(bill.units == [1, 2, 1] && !bill.status.stable)
    }
  }
}

///|
test "an off-grid target cannot alter an endpoint fixed by decimal caps" {
  let g = game(Cost, 2, [0.0, 1.0, 9.99, 10.0])
  let point = g.nearest([0.0, 31.0 / 3.0]).unwrap().allocation
  assert_true(point == [0.01, 9.99])
  assert_true(g.with_share(0, point[0]) is Some(_))
}

///|
test "equal off-grid targets cancel on the projected face" {
  let v = Array::make(16, 0.8)
  v[0] = 0.0
  v[4] = 0.25
  v[8] = 0.35
  for cap in [0.8, 0.6] {
    v[12] = cap
    let g = game(Cost, 4, v)
    let a = 0.15 - 0.1
    let p = g.nearest([a, a, 0.3, 0.4]).unwrap()
    let b = g.settle(p.allocation, 0.1)
    assert_true(p.allocation == [0.1, 0.1, 0.25, 0.35])
    assert_true(b.units == [1, 1, 3, 3] && !b.status.stable)
  }
}

///|
test "a common shift must cancel before projecting onto a decimal face" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  for t in [0.0, 1.0 / 8192.0, 1.0 / 2097152.0, 1.0 / 4294967296.0] {
    let p = g.nearest([t, 0.25 + t, 0.5 + t]).unwrap()
    assert_true(p.allocation == [0.1, 0.35, 0.35])
    let b = g.settle(p.allocation, 0.1)
    assert_true(b.units == [1, 4, 3] && !b.status.stable)
  }
}

///|
test "complementary fine caps must fix the same endpoint as a vertex" {
  for k in [13, 17, 21, 30] {
    let a = 0.53125 + 1.0 / (1UL << k).to_double()
    let b = 1.0 - a
    let g = game(Cost, 3, [0.0, 1.1, a, 1.1, b, 1.1, 1.1, 1.1])
    let p = g.nearest([0.0, 0.5, 0.5]).unwrap().allocation
    assert_true(p == [0.1, a, b] && g.region().unwrap().vertices.contains(p))
    let bill = g.settle(p, 0.1)
    assert_true(bill.units == [1, 5, 5] && !bill.status.stable)
  }
}

///|
test "a relaxed projection agrees with the endpoint of the same region" {
  for e in [1.0 / 8192.0, 1.0 / 16384.0, 1.0 / 2097152.0] {
    let g = game(Cost, 3, [
      0.0,
      1.1,
      0.53125,
      1.1,
      0.46875 - 2.0 * e,
      1.1,
      1.1,
      1.1,
    ])
    let p = g.nearest([0.0, 0.5, 0.5], epsilon=e).unwrap().allocation
    assert_true(
      p[0] == 0.1 && g.region(epsilon=e).unwrap().vertices.contains(p),
    )
    let b = g.settle(p, 0.1)
    assert_true(b.units == [1, 5, 5] && !b.status.stable)
  }
}

///|
test "a change of relaxation can cancel an equal target shift on an edge" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  for e in [1.0 / 8192.0, 1.0 / 16384.0, 1.0 / 2097152.0] {
    let p = g.nearest([0.0, 0.25 - e, 0.5], epsilon=e).unwrap().allocation
    let bill = g.settle(p, 0.1)
    assert_true(p[0] == 0.1 && bill.units == [1, 4, 3] && !bill.status.stable)
  }
}

///|
test "a fixed price cannot disturb the projected difference across a decimal power" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  let z = 9.875 + 1.0 / 4096.0
  for k in [11.0, 11.0 + 1.0 / 8192.0] {
    let p = g.nearest([z, z + 0.25, k]).unwrap()
    let b = g.settle(p.allocation, 0.1)
    assert_true(
      p.allocation == [0.1, 0.35, 0.35] &&
      b.units == [1, 4, 3] &&
      !b.status.stable,
    )
  }
}

///|
test "translating the target across a power of two preserves a decimal projection" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  for k in 20..<=39 {
    let z = 8191.875 + 1.0 / (1UL << k).to_double()
    let p = g.nearest([z, z + 0.25, z + 0.5]).unwrap()
    let b = g.settle(p.allocation, 0.1)
    assert_true(
      p.allocation == [0.1, 0.35, 0.35] &&
      b.units == [1, 4, 3] &&
      !b.status.stable,
    )
  }
}

///|
test "an off-grid fixed target keeps the projection invariant under translation" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  for k in 13..<=36 {
    let z = 8191.875 + 1.0 / 134217728.0
    let p = g
      .nearest([z, z + 0.25, z + 0.5 + 1.0 / (1UL << k).to_double()])
      .unwrap()
    let b = g.settle(p.allocation, 0.1)
    assert_true(
      p.allocation == [0.1, 0.35, 0.35] &&
      b.units == [1, 4, 3] &&
      !b.status.stable,
    )
  }
}

///|
test "a common decimal target offset cannot reopen a whole cent after projection" {
  let g = game(Cost, 3, [
    0.0, 20001.0, 20001.0, 40000.018, 20001.0, 40000.018, 40001.0, 60000.03,
  ])
  let t = [20000.000000013, 20000.014000013, 20000.016000013]
  for order in [[0, 1, 2], [1, 2, 0], [2, 0, 1]] {
    let h = g.restrict(order)
    let y = h.nearest(order.map(i => t[i])).unwrap().allocation
    assert_eq(y, order.map(i => [20000.0, 20000.014, 20000.016][i]))
    assert_eq(
      h.settle(y, 0.01).units,
      order.map(i => [2000000, 2000001, 2000002][i]),
    )
  }
}

///|
test "a common decimal shift across target magnitudes preserves the projected bill" {
  let g = game(Cost, 3, [
    0.0, 1001.0, 10001.0, 11000.018, 50001.0, 51000.018, 60001.0, 61000.03,
  ])
  let base = [1001.0, 10001.014, 50001.016]
  let shifted = [1001.00000000008, 10001.01400000008, 50001.01600000008]
  for order in [[0, 1, 2], [1, 2, 0], [2, 0, 1]] {
    let h = g.restrict(order)
    for t in [base, shifted] {
      let p = h.nearest(order.map(i => t[i])).unwrap().allocation
      let bill = h.settle(p, 0.01)
      assert_eq(p, order.map(i => [1000.0, 10000.014, 50000.016][i]))
      assert_eq(bill.units, order.map(i => [100000, 1000001, 5000002][i]))
      assert_false(bill.status.stable)
    }
  }
  // A tick on just one target is not a translation. The budget
  // correction increases by one third of that tick for every member.
  let changed = shifted.copy()
  changed[2] = 50001.01600000009
  let p = g.nearest(changed).unwrap()
  assert_eq(p.allocation[0], 1000.0 - 1.0e-11 / 3.0)
}

///|
test "a loose recurring cap cannot change a translated decimal projection" {
  let t = [5001.000000000006, 5002.014000000006, 5003.016000000006]
  for cap in [2.0, 7.0 / 3.0] {
    let g = game(Cost, 3, [0.0, cap, 3.0, 3.018, 4.0, 4.018, 6.0, 6.03])
    assert_eq(g.nearest(t).unwrap().allocation, [1.0, 2.014, 3.016])
  }
}

///|
test "moving the target of a capped buyer cannot reopen a whole billing unit" {
  let v = Array::make(16, 60300.0)
  v[0] = 0.0
  v[3] = 20180.0
  v[5] = 20180.0
  v[8] = 30000.0
  let g = game(Cost, 4, v)
  for
    prefix in [
      [40000.00000000001, 40140.01000000001, 40159.99000000001],
      [40000.02, 40140.03, 40160.01],
    ] {
    for z in [70000.0, 70000.01, 70000.0 + 1.0 / 3.0] {
      let p = g.nearest(prefix + [z]).unwrap()
      let b = g.settle(p.allocation, 100.0)
      assert_eq(b.units, [100, 101, 102, 300])
      assert_eq(p.allocation, [10000.0, 10140.01, 10159.99, 30000.0])
      assert_eq(b.status.blockers, [5])
    }
  }
}

///|
test "an oversized fixed target must not trigger binary recovery on a decimal face" {
  let v = Array::make(16, 6.13)
  v[0] = 0.0
  v[3] = 2.068
  v[5] = 2.068
  v[8] = 3.0
  let g = game(Cost, 4, v)
  for z in [7000.0, 700000.0] {
    let p = g
      .nearest([6001.00000000001, 6001.06400100001, 6001.06599900001, z])
      .unwrap()
    assert_eq(g.settle(p.allocation, 0.01).units, [100, 106, 107, 300])
    assert_eq(p.allocation, [1.0, 1.064001, 1.065999, 3.0])
  }
}

///|
test "increasing the budget on one face cannot lower a free share" {
  let t = [150010.000000001, 150010.140010001, 150010.159990001, 700000.0]
  for budget in [60.3, next_above(60.3)] {
    let v = Array::make(16, budget)
    v[0] = 0.0
    v[3] = 20.18
    v[5] = 20.18
    v[8] = 30.0
    let g = game(Cost, 4, v)
    let p = g.nearest(t).unwrap()
    assert_eq(p.active, [8])
    assert_true(p.allocation[0] >= 10.0)
    assert_eq(g.settle(p.allocation, 0.1).units, [100, 101, 102, 300])
  }
}

///|
test "a pinned buyer cannot obscure an exact quarter between the other targets" {
  let g = game(Cost, 3, [0.0, 0.8, 0.36, 0.8, 0.35, 0.8, 0.8, 0.8])
  for (base, k) in [(1023.875, 35), (4095.875, 22), (524287.875, 27)] {
    let z = base + 1.0 / (1UL << k).to_double()
    assert_eq(z + 0.25 - z, 0.25)
    for t in [z + 0.5, z + 0.5 + 1.0 / 3.0, 600000.0] {
      let p = g.nearest([z, z + 0.25, t]).unwrap()
      assert_eq(g.settle(p.allocation, 0.1).units, [1, 4, 3])
      assert_eq(p.allocation, [0.1, 0.35, 0.35])
    }
  }
}

///|
test "independent teams retain exact relative targets when a subtotal binds" {
  let v = Array::make(16, 0.8)
  v[0] = 0.0
  v[2] = 0.36
  v[8] = 0.36
  v[12] = 0.35
  let g = game(Cost, 4, v)
  let z = 1023.875 + 1.0 / 34359738368.0
  for y in [z + 0.5, 600000.0 + 1.0 / 3.0, 600000.01] {
    let p = g.nearest([z, z + 0.25, y, y + 0.25]).unwrap()
    assert_eq(p.active, [12])
    assert_eq(g.settle(p.allocation, 0.1).units, [1, 4, 0, 3])
    assert_eq(p.allocation, [0.1, 0.35, 0.05, 0.3])
  }
}

///|
test "a binary team cannot remove the decimal grid of another moving team" {
  let v = Array::make(32, 3.6)
  v[0] = 0.0
  v[3] = 2.09
  v[5] = 2.09
  v[7] = 3.15
  let g = game(Cost, 5, v)
  let z = 255.875 + 1.0 / 2097152.0
  let t = [20000.01, 20000.08, 20000.09, z, z + 0.25]
  for order in [[0, 1, 2, 3, 4], [4, 0, 3, 2, 1]] {
    let h = g.restrict(order)
    let p = h.nearest(order.map(i => t[i])).unwrap()
    assert_eq(
      h.settle(p.allocation, 0.05).units,
      order.map(i => [20, 21, 22, 2, 7][i]),
    )
    assert_eq(p.allocation, order.map(i => [1.0, 1.07, 1.08, 0.1, 0.35][i]))
  }
}
