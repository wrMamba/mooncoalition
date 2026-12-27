///|
test "submodular peak costs admit stable serial allocations" {
  let g = peak_cost([2.0, 5.0, 4.0])
  assert_true(g.convexity_witness() is None)
  assert_true(g.audit(g.serial([2, 0, 1])).stable)
  let m = g.marginal_range(2)
  assert_true(m.minimum == 0.0 && m.maximum == 4.0)
}

///|
test "increasing joint cost has a square witness" {
  let g = game(Cost, 2, [0.0, 1.0, 1.0, 4.0])
  guard g.convexity_witness() is Some(w) else { fail("expected square") }
  assert_true(w.gap == 2.0 && w.base == 0)
}

///|
test "the same decimal excess has the same inclusive audit and square boundary" {
  for kind in [Cost, Benefit] {
    let s = if kind == Cost { 1.0 } else { -1.0 }
    for
      pair in [
        [
          120000.0000000001, 120000.0000001000, 120000.0000001001, 120000.0000001002,
        ],
        [
          300000.0000000001, 300000.0000001000, 300000.0000001001, 300000.0000001002,
        ],
      ] {
      for i, gap in [9.99e-8, 1.0e-7, 1.001e-7] {
        let total = s * pair[i + 1]
        let g = game(kind, 2, [0.0, s * pair[0], 0.0, total])
        let a = g.audit([total, 0.0])
        assert_true(a.maximum == gap && a.stable == (gap <= 1.0e-7))
        if gap <= 1.0e-7 {
          assert_true(g.convexity_witness() is None)
        } else {
          guard g.convexity_witness() is Some(t) else {
            fail("missing strict gap")
          }
          assert_true(t.gap == gap)
        }
      }
    }
  }
}

///|
test "no convexity violation above threshold" {
  let x = 32767.500000004
  let w = 32768.500000004
  let y = 0.999999900001
  let g = game(Cost, 3, [0.0, x, y, w, 100.0 / 3.0, x + 20.0, y + 20.0, w + 5.0])

  assert_true(g.convexity_witness() is None)
}

///|
test "a difference of high and low precision prices can be a real violation" {
  let a = 500001.1000000001
  let b = 1.000000099903
  let c = 500002.1
  let g = game(Benefit, 2, [0.0, a, b, c])
  assert_true(a - c + b > 1.0e-7 && g.convexity_witness() is Some(_))
}

///|
test "a recoverable serial increment stays aligned to a whole cent" {
  let a = 460000.1234567891
  let b = 470000.1334567891
  let g = game(Cost, 3, [
    0.0, a, 10000.0, b, 50000.0, 510000.0, 50000.0, 500000.0,
  ])
  let s = g.serial([0, 1, 2])
  assert_true(s == [a, 10000.01, 29999.8665432109])
  assert_eq(g.marginal_range(1).maximum, 10000.01)
  assert_true(g.settle(s, 0.01).paid == [460000.12, 10000.01, 29999.87])
}
