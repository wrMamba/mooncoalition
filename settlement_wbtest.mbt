///|
test "rounding to whole units takes exit incentives into account" {
  let g = game(Cost, 2, [0.0, 1.75, 3.0, 4.0])
  let s = g.settle([1.7, 2.3], 1.0)
  assert_true(s.units == [1, 3] && s.status.stable)
}

///|
test "rounding supports negative transfers and rejects uneven budgets" {
  let g = game(Benefit, 2, [0.0, -5.0, 0.0, 1.0])
  assert_true(g.settle([-0.7, 1.7], 1.0).units == [-1, 2])
  let r = Ok(g.settle([0.5, 0.5], 0.3)) catch { e => Err(e) }
  guard r is Err(InvalidQuantum) else { fail("quantum") }
}
