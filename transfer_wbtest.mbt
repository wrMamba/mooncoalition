///|
test "paying a smaller share and respecting both caps" {
  let g = game(Cost, 2, [0.0, 6.0, 7.0, 10.0])
  guard g.transfer([8.0, 2.0], 0, 1) is Some(t) else { fail("interval") }
  assert_true(t.low == 2.0 && t.high == 5.0 && t.lower_group == 1)
}

///|
test "unchanged blocker makes bilateral repair impossible" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 9.0, 0.0, 0.0, 0.0, 9.0])
  assert_true(g.transfer([3.0, 3.0, 3.0], 0, 1) is None)
}
