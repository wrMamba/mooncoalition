///|
test "computed complements keep their unique bilateral adjustment" {
  for kind in [Cost, Benefit] {
    let unit = 10.0 - 9.99
    let g = game(kind, 2, [0.0, 9.99, unit, 10.0])
    for donor in 0..<2 {
      let other = 1 - donor
      let x = [10.0, 0.0]
      guard g.transfer(x, donor, other) is Some(t) else {
        fail("lost complementary quote")
      }
      for d in [t.low, t.high] {
        assert_true((d.abs() - unit).abs() < 1.0e-14)
        let y = x.copy()
        y[donor] -= d
        y[other] += d
        assert_true(g.audit(y).stable)
      }
    }
  }
}

///|
test "nonterminating adjustments and signed fees survive cancellation" {
  for kind in [Cost, Benefit] {
    let g = game(kind, 2, [0.0, 100.0, 1.0, 101.0])
    for d in [2.0 / 3.0, -1.0 / 3.0, 1.0 / 7.0, -5.0 / 7.0] {
      let x = [100.0 + d, 1.0 - d]
      guard g.transfer(x, 0, 1) is Some(t) else { fail("missing transfer") }
      assert_true((t.low - d).abs() < 1.0e-13 && (t.high - d).abs() < 1.0e-13)
      assert_true(g.audit([x[0] - t.low, x[1] + t.low]).stable)
    }
  }
}

///|
test "exact fixed share survives a change of player order" {
  for kind in [Cost, Benefit] {
    for a in [9.99, 10.01, 99.97, -99.97] {
      let total = if a.abs() < 20.0 { 10.0 } else { 100.0 }
      let b = total - a
      let g = game(kind, 2, [0.0, a, b, total])
      for i in 0..<2 {
        let h = if i == 1 { g } else { g.restrict([1, 0]) }
        guard h.with_share(i, b) is Some(x) else { fail("lost fixed share") }
        assert_true(x[i] == b && h.audit(x).stable)
      }
    }
  }
}

///|
test "real deficits and out-of-range shares are not roundoff" {
  for magnitude in [1.0e-8, 1.0, 100000.0] {
    let fee = magnitude / 100.0
    let total = magnitude + fee
    let gap = magnitude * 1.0e-14
    let g = game(Cost, 2, [0.0, magnitude, fee, total])
    assert_true(g.with_share(1, fee + gap) is None)
    assert_true(g.with_share(1, fee - gap) is None)
    let h = game(Cost, 2, [0.0, magnitude, fee - gap, total])
    assert_true(h.transfer([total, 0.0], 0, 1) is None)
  }
}

///|
test "a large unchanged account cannot hide a tiny direct violation" {
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    let g = game(kind, 2, [0.0, 1000000.0, 0.0, 1000000.0])
    assert_true(g.with_share(1, sign * 1.0e-12) is None)
    assert_true(g.with_share(1, -sign * 1.0e-12) is None)
  }
}

///|
test "an exact zero adjustment does not inherit an unrelated fee scale" {
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    let h = game(kind, 2, [0.0, 1000000.0, -sign * 1.0e-12, 1000000.0])
    assert_true(h.transfer([1000000.0, 0.0], 0, 1) is None)
  }
}
