///|
test "simplex vertices and degenerate point" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.0])
  let v = g.core_vertices()
  assert_true(v.length() == 3)
  for x in v {
    assert_true(g.audit(x).stable)
  }
  assert_true(g.core_vertices(epsilon=-1.0) == [[1.0, 1.0, 1.0]])
}

///|
test "relaxation recovers empty cost core" {
  let g = game(Cost, 2, [0.0, 1.0, 1.0, 4.0])
  assert_true(g.core_vertices().is_empty())
  assert_true(g.core_vertices(epsilon=1.0) == [[2.0, 2.0]])
}
