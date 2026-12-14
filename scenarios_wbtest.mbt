///|
test "subgroup reindexing and fixed member marginal costs" {
  let g = peak_cost([2.0, 3.0, 5.0])
  let (ids, h) = g.conditional(2)
  assert_true(ids == [0, 2] && h.values == [0.0, 0.0, 2.0, 2.0])
  assert_true(g.restrict([2, 0]).values == [0.0, 5.0, 2.0, 5.0])
}

///|
test "merged teams preserve total" {
  let g = peak_cost([2.0, 3.0, 5.0])
  assert_true(g.quotient([5, 2]).values == [0.0, 5.0, 3.0, 5.0])
}
