///|
test "paying a smaller share and respecting both caps" {
  let g = game(Cost, 2, [0.0, 6.0, 7.0, 10.0])
  guard g.transfer([8.0, 2.0], 0, 1) is Some(t) else { fail("interval") }
  assert_true(t.low == 2.0 && t.high == 5.0 && t.lower_group == 1)
}

///|
test "unchanged blocker makes bilateral repair impossible" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 9.0, 0.0, 0.0, 0.0, 9.0])
  assert_true(g.transfer([3.0, 3.0, 3.0], 0, 1) is None)
}

///|
test "a sub-tick deficit survives even when both transfer limits round alike" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for t in [-1.0e-12, 0.0, 1.0e-12] {
      let g = game(
        kind,
        3,
        [0.0, t, 100000.0, 200000.0, 20000.0, 10000.0, 110000.0, 110000.0].map(x => {
          s * x
        }),
      )
      for x in [0.0, 20.0, 10000.0] {
        let bill = [s * x, s * 100000.0, s * (10000.0 - x)]
        for donor in [0, 2] {
          let transfer = g.transfer(bill, donor, 2 - donor)
          assert_true((transfer is None) == (t < 0.0))
          if transfer is Some(range) {
            let sign = if donor == 0 { s } else { -s }
            assert_true(range.low <= sign * x && range.high >= sign * x)
          }
        }
      }
    }
  }
}

///|
test "a fixed strict deficit blocks transfers even within audit tolerance" {
  for kind in [Cost, Benefit] {
    let sign = if kind == Cost { 1.0 } else { -1.0 }
    for t in [0.0, 1.0e-12, 5.0e-8] {
      let g = game(
        kind,
        3,
        [0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0 + t].map(x => sign * x),
      )
      let x = [0.5 * sign, 0.5 * sign, sign * t]
      assert_true(g.audit(x).stable)
      assert_true((g.region() is None) == (t > 0.0))
      for i in 0..<3 {
        for j in 0..<3 {
          if i != j {
            assert_true((g.transfer(x, i, j) is None) == (t > 0.0))
          }
        }
      }
    }
  }
}

///|
test "a loose third quote cannot open a transfer across a one-tick hole" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for c in [900719.0, 900720.0, 1000000.0, 100.0 / 3.0] {
      for a in [199999.9999999999, 200000.0, 200000.0000000001] {
        let g = game(
          kind,
          3,
          [0.0, a, 200000.0, 400000.0, c, 500000.0, 500000.0, 400000.0].map(x => {
            s * x
          }),
        )
        for i in 0..<2 {
          let t = g.transfer([200000.0 * s, 200000.0 * s, 0.0], i, 1 - i)
          assert_true((t is None) == (a < 200000.0))
        }
      }
    }
  }
}

///|
test "the two binding caps can fit even when the full transfer table cannot" {
  for x in [300000.0, 525000.0, 800000.0] {
    for c in [900719.0, 900720.0, 1000000.0, 100.0 / 3.0] {
      let g = game(Cost, 3, [
        0.0,
        x - 1.0e-10,
        10000.0,
        x + 10000.0,
        c,
        900000.0,
        900000.0,
        x + 10000.0,
      ])
      let bill = [x, 10000.0, 0.0]
      assert_true(
        g.transfer(bill, 0, 1) is None && g.transfer(bill, 1, 0) is None,
      )
    }
  }
}
