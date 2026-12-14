///|
test "reconstruct signed interactions" {
  let g = game(Cost, 3, [0.0, 2.0, 4.0, 5.0, 3.0, 4.0, 5.0, 6.0])
  let d = g.dividends()
  assert_true(d[3] == -1.0 && from_dividends(Cost, 3, d).values == g.values)
}

///|
test "allocate joint interactions only to their participants" {
  let g = from_dividends(Benefit, 3, [0.0, 1.0, 0.0, 8.0, 2.0, 0.0, 0.0, 0.0])
  assert_true(g.weighted_split([3.0, 1.0, 1.0]) == [7.0, 2.0, 2.0])
}
