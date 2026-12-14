///|
test "three pairs cannot simultaneously claim all revenue" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 3.0, 0.0, 3.0, 3.0, 3.0])
  let l = g.least_core()
  assert_true(l.epsilon == 1.0 && l.binding == [3, 5, 6])
  assert_true(near_point(l.allocation, [1.0, 1.0, 1.0]))
}

///|
test "negative optimum records slack" {
  let g = game(Cost, 2, [0.0, 7.0, 5.0, 8.0])
  assert_true(g.least_core().epsilon == -2.0)
}
