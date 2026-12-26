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
