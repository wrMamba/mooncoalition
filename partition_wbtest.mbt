///|
test "prefer two cheaper tenders" {
  let g = game(Cost, 3, [0.0, 4.0, 5.0, 6.0, 4.0, 9.0, 9.0, 15.0])
  let p = g.best_partition()
  assert_true(p.groups == [3, 4] && p.improvement == 5.0)
}

///|
test "benefit maximization prefers fewer groups at equal value" {
  let g = game(Benefit, 2, [0.0, 4.0, 5.0, 9.0])
  assert_true(g.best_partition().groups == [3])
}
