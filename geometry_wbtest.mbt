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
