///|
test "attainable bill limits have witnesses" {
  let g = game(Cost, 2, [0.0, 6.0, 7.0, 10.0])
  guard g.region() is Some(r) else { fail("empty") }
  assert_true(r.ranges[0].minimum == 3.0 && r.ranges[0].maximum == 6.0)
  assert_true(g.audit(r.mean).stable && g.audit(r.ranges[1].at_max).stable)
  assert_true(g.with_share(0, 5.0) == Some([5.0, 5.0]))
  assert_true(g.with_share(0, 7.0) is None)
}

///|
test "fixed coordinates avoid zero denominator" {
  let g = game(Benefit, 2, [0.0, 1.0, 3.0, 4.0])
  assert_true(g.with_share(1, 3.0) == Some([1.0, 3.0]))
}

///|
test "the line through the same two vertices has exact share one" {
  let x = 100000.30000001
  let z = 99999.90000003
  let t = x - 100000.0
  // The endpoints are (2,99999,100000) and (2-4t,99999+3t,100000+t).
  // t is exact by subtraction, and the relation holds even in binary.
  assert_true(z - 99999.0 == 3.0 * t)
  let point = [1.0, 99999.75, 100000.25]
  for y in [200002.0, 700000.0 / 3.0] {
    assert_true(y > x + z)
    let g = game(Cost, 3, [0.0, 2.0, z, 100001.0, x, 100002.0, y, 200001.0])
    let r = g.region().unwrap().ranges[2]
    assert_true(
      r.at_min == [2.0, 99999.0, 100000.0] &&
      r.at_max[1] == z &&
      r.at_max[2] == x,
    )
    let s = g.with_share(2, 100000.25).unwrap()
    let b = g.settle(s, 1.0)
    let e = g.settle(point, 1.0)

    assert_true(s == point && b.units == e.units)
  }
}

///|
test "irrelevant contract must not change interpolated bills" {
  let x = 32768.300000003
  let z = 32767.900000009
  let t = x - 32768.0
  assert_true(z - 32767.0 == 3.0 * t)
  // Endpoints for member 2: [2,32767,32768], [2-4t,32767+3t,32768+t].
  // The requested amount puts us at fraction 0.25/t, hence first amount 1.
  for loose in [65538.0, 700000.0 / 3.0] {
    assert_true(loose > x + z)
    let g = game(Cost, 3, [0.0, 2.0, z, 32769.0, x, 32770.0, loose, 65537.0])
    let r = g.region().unwrap().ranges[2]
    assert_true(
      r.at_min == [2.0, 32767.0, 32768.0] &&
      r.at_max[1] == z &&
      r.at_max[2] == x,
    )
    let s = g.with_share(2, 32768.25).unwrap()
    assert_true(s == [1.0, 32767.75, 32768.25])
    let b = g.settle(s, 1.0)
    let e = g.settle([1.0, 32767.75, 32768.25], 1.0)

    assert_true(b.units == e.units && b.status.stable == e.status.stable)
  }
}

///|
test "interpolation keeps the unchanged coordinates and their complementary budget" {
  let c = 10001.875000003
  for u in [10001.75, c - 0.0001220703125] {
    let g = game(Cost, 3, [0.0, 2.0, 10000.25, 10000.5, u, c, 20001.0, 20001.0])
    let r = g.region().unwrap().ranges[1]
    let x = g.with_share(1, 9999.5).unwrap()
    let b = g.settle(x, 1.0)
    assert_true(r.at_min[2] == 10000.5 && r.at_max[2] == 10000.5)
    assert_true(x == [1.0, 9999.5, 10000.5])
    assert_true(b.units == [1, 9999, 10001] && !b.status.stable)
  }
}

///|
test "varying an inactive quote cannot change the interpolated unit" {
  let x = 225180.3000000001
  let z = 225179.9000000003
  let t = x - 225180.0
  assert_true(z - 225179.0 == 3.0 * t)
  for loose in [500000.0, 500000.0 + 1.0 / 8192.0] {
    assert_true(loose > x + z)
    let g = game(Cost, 3, [0.0, 2.0, z, 225181.0, x, 225182.0, loose, 450361.0])
    let r = g.region().unwrap().ranges[2]
    assert_true(
      r.at_min == [2.0, 225179.0, 225180.0] &&
      r.at_max[1] == z &&
      r.at_max[2] == x,
    )
    let s = g.with_share(2, 225180.25).unwrap()
    let b = g.settle(s, 1.0)
    assert_true(s == [1.0, 225179.75, 225180.25] && b.units[0] == 1)
  }
}

///|
test "mixed resolution endpoints retain a common binary interpolation ratio" {
  for
    pair in [
      [4096.300000000002, 4095.900000000006],
      [8192.300000000001, 8191.900000000003],
      [65537.30000000006, 65536.90000000018],
    ] {
    let x = pair[0]
    let a = x.floor()
    let z = pair[1]
    assert_true(z - (a - 1.0) == 3.0 * (x - a))
    for loose in [2.0 * a + 2.0, 2500000.0 / 3.0] {
      let g = game(Cost, 3, [
        0.0,
        2.0,
        z,
        a + 1.0,
        x,
        a + 2.0,
        loose,
        2.0 * a + 1.0,
      ])
      let s = g.with_share(2, a + 0.25).unwrap()
      assert_true(s == [1.0, a - 0.25, a + 0.25])
      assert_true(g.settle(s, 1.0).units[0] == 1)
    }
  }
}
