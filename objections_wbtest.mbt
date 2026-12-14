///|
test "propagate contained blocker through nonblocking intermediates" {
  let v = Array::make(16, 0.0)
  v[1] = 1.0
  v[7] = 5.0
  v[10] = 2.0
  let g = game(Benefit, 4, v)
  assert_true(g.minimal_blockers([0.0, 0.0, 0.0, 0.0]) == [1, 10])
}

///|
test "ordered objections exclude the other party" {
  let g = game(Benefit, 3, [0.0, 1.0, 1.0, 8.0, 0.0, 5.0, 2.0, 0.0])
  let o = g.objections([0.0, 0.0, 0.0])
  assert_true(o.length() == 6 && o[0].group == 5 && o[1].group == 3)
}
