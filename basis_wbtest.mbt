///|
test "pivot swap and singular basis" {
  let x = solve([[0.0, 1.0, 4.0], [1.0, 1.0, 6.0]])
  assert_true(x == Some([2.0, 4.0]))
  assert_true(solve([[1.0, 1.0, 2.0], [1.0, 1.0, 3.0]]) is None)
}

///|
test "combinations unique and ordered" {
  let all = []
  combinations(4, 2, fn(row) { all.push(row.copy()) })
  assert_true(all == [[1, 2], [1, 3], [1, 4], [2, 3], [2, 4], [3, 4]])
}
