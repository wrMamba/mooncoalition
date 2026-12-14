///|
test "balanced but blocked by pair" {
  let g = game(Cost, 3, [0.0, 8.0, 8.0, 7.0, 9.0, 15.0, 15.0, 15.0])
  let a = g.audit([5.0, 5.0, 5.0])
  assert_true(
    !a.stable && a.blockers == [3] && a.maximum == 3.0 && a.residual == 0.0,
  )
}

///|
test "benefit direction and budget are independent" {
  let g = game(Benefit, 2, [0.0, 3.0, 4.0, 9.0])
  assert_true(g.audit([3.0, 6.0]).tight == [1])
  let a = g.audit([8.0, 8.0])
  assert_true(a.blockers.is_empty() && !a.stable && a.residual == 7.0)
}
