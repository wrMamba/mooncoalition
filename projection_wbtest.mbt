///|
test "closest split can lie inside an edge" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 6.0])
  guard g.nearest([-2.0, 4.0, 4.0]) is Some(p) else { fail("edge") }
  assert_true(
    near_point(p.allocation, [0.0, 3.0, 3.0]) &&
    (p.squared_distance - 6.0).abs() < 1.0e-10,
  )
}

///|
test "nearest corrects only budget when feasible" {
  let g = game(Cost, 2, [0.0, 7.0, 7.0, 10.0])
  guard g.nearest([4.0, 4.0]) is Some(p) else { fail("projection") }
  assert_true(p.allocation == [5.0, 5.0] && p.active.is_empty())
  assert_true(g.nearest([2.0, 4.0], epsilon=-4.0) is None)
}
