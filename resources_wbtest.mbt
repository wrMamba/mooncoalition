///|
test "overlapping resources, duplicated user group" {
  let g = shared_cost(3, [
    { users: 3, fee: 2.0, },
    { users: 3, fee: 1.0, },
    { users: 6, fee: 5.0, },
  ])
  assert_true(g.values == [0.0, 3.0, 8.0, 8.0, 5.0, 8.0, 8.0, 8.0])
}

///|
test "peak does not sum coincident levels" {
  let g = peak_cost([1.0, 4.0, 4.0])
  assert_true(g.amount(6) == 4.0 && g.amount(1) == 1.0)
}
