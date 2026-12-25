///|
test "empty near-parallel caps stay empty for any target" {
  let g = game(Cost, 2, [0.0, 1.0, 1.0, 2.00000002])
  assert_true(g.region() is None)
  assert_true(g.nearest([1.0, 1.0]) is None)
  assert_true(g.nearest([1000000.0, 1000000.0]) is None)
}

///|
test "large common shift cannot change which face is nearest" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 2.00000004])
  guard g.nearest([1000000.0, 1000000.0]) is Some(q) else { fail("missing") }
  assert_true((q.allocation[0] - 1.0).abs() < 1.0e-9)
}

///|
test "normalization of equal thirds preserves dual boundary" {
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 2.0, 1.0, 2.0, 2.0, 3.0])
  let d = 1.0 / 3.0
  let proof : Certificate = { groups: [1, 2, 4], weights: [d, d, d], }
  assert_true(g.verify([1.0, 1.0, 1.0], 0.0, proof))
  assert_true(g.verify([1.0, 1.0, 1.0], -0.0000001, proof))
  assert_true(g.verify([1.0, 1.0, 1.0], 0.0000001, proof))
}

///|
test "exact budget complement and tiny disjoint cap" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, 1000000.0, -s * 1.0e-12, 1000000.0])
    assert_true(g.transfer([1000000.0, 0.0], 0, 1) is None)
    assert_true(g.region() is None)
    assert_true(g.nearest([1000000.0, 0.0]) is None)
  }
}

///|
test "tiny interval against large constant budget" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, 1000000.0, s * 1.0e-12, 1000000.0])
    guard g.region() is Some(r) else { fail("missing range") }
    assert_true(r.vertices.length() == 2)
    guard g.nearest([1000000.0, s * 1.0e-10]) is Some(point) else {
      fail("missing projection")
    }
    assert_true((point.allocation[1] - s * 1.0e-12).abs() < 1.0e-20)
  }
}

///|
test "real eight-digit deficit in the presence of large payments" {
  let g = game(Cost, 2, [0.0, 500000.0, 499999.99999998, 1000000.0])
  assert_true(g.nearest([500000.0, 500000.0]) is None)
  assert_true(g.region() is None)
}

///|
test "real eight-digit width in the presence of large payments" {
  let g = game(Cost, 2, [0.0, 500000.0, 500000.00000001, 1000000.0])
  guard g.region() is Some(r) else { fail("missing range") }
  assert_true(r.vertices.length() == 2)
  guard g.nearest([500000.00000001, 499999.99999999]) is Some(point) else {
    fail("missing projection")
  }
  assert_true(point.allocation[0] == 500000.0)
}

///|
test "slack complementary quote cannot relax a small direct cap" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, s * 0.01, s * 1000000.0, s * 999999.0])
    guard g.nearest([s * 0.0100000001, s * 999998.99]) is Some(pt) else {
      fail("projection")
    }
    assert_true((pt.allocation[0] - s * 0.01).abs() < 1.0e-15)
  }
}

///|
test "compound zero complement with exactly zero small subgroup sum" {
  let g = game(Cost, 3, [
    0.0, 1000000.0, 10.0, 1000000.0, 10.0, 1000000.0, -1.0e-12, 1000000.0,
  ])
  assert_true(g.region() is None)
  assert_true(g.nearest([1000000.0, 0.0, 0.0]) is None)
}

///|
test "zero floor is independent of a loose opposite cap" {
  let g = game(Cost, 2, [0.0, 1000000.0, 1000000.0, 1000000.0])
  guard g.nearest([1000000.0, -1.0e-10]) is Some(q) else { fail("nearest") }
  assert_true(q.allocation[1] == 0.0)
}

///|
test "positive and negative derived payments preserve a closed interval" {
  let g = game(Benefit, 4, [
    0.0, 0.01, -0.01, 0.0, 149999.99, 150000.0, 149999.97999999998, 149999.99, 0.010000000009313226,
    0.020000000009313228, 9.313225537987968e-12, 0.010000000009313226, 150000.0,
    150000.01, 149999.99, 150000.0,
  ])
  let y = [0.010001, -0.010001, 149999.99, 0.010000000009313226]
  guard g.nearest(y) is Some(q) else { fail("nearest") }
  assert_true(g.audit(q.allocation).stable)
  assert_true(g.with_share(0, 0.01) is Some(_))
}

///|
test "two intersecting active faces survive a common offset" {
  // x = [0, 1, 2]. The two positive normals are for {0,1} and {1,2}.
  let g = game(Cost, 3, [0.0, 5.0, 5.0, 1.0, 5.0, 5.0, 3.0, 3.0])
  for shift in [0.0, -999990.0, 999990.0] {
    guard g.nearest([shift + 2.0, shift + 6.0, shift + 5.0]) is Some(q) else {
      fail("no projection")
    }
    assert_true(q.allocation == [0.0, 1.0, 2.0] && g.audit(q.allocation).stable)
  }
}

///|
test "nonuniform balance weights and both sides of the inclusive limit" {
  // Player 0 appears twice as often as any one pair of the other three.
  let v = Array::make(16, -10.0)
  v[0] = 0.0
  v[1] = 1.0
  for m in [6, 10, 12] {
    v[m] = 2.0
  }
  v[15] = 4.0
  let g = game(Benefit, 4, v)
  let proof = g.certificate(g.least_core())
  let x = [1.0, 1.0, 1.0, 1.0]
  for sign in [-1.0, 1.0] {
    assert_true(g.verify(x, sign * 1.0e-7, proof))
    assert_false(g.verify(x, sign * 1.01e-7, proof))
  }
}

///|
test "a valid thirds witness cannot excuse a forged or excessive bound" {
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 2.0, 1.0, 2.0, 2.0, 3.0])
  let d = 1.0 / 3.0
  let x = [1.0, 1.0, 1.0]
  let p : Certificate = { groups: [3, 5, 6], weights: [d, d, d], }
  assert_true(g.verify(x, 1.0e-7, p))
  assert_false(g.verify(x, 1.01e-7, p))
  p.weights[1] = d + 1.0e-10
  assert_false(g.verify(x, 0.0, p))
}
