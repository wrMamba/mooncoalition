///|
test "individually feasible sheets can disagree" {
  let a = game(Cost, 2, [0.0, 4.0, 7.0, 10.0])
  let b = game(Cost, 2, [0.0, 8.0, 3.0, 10.0])
  assert_true(a.robust([b]).region() is None)
  let (changes, status) = a.shocks(b, [4.0, 6.0])
  assert_true(changes.length() == 1 && changes[0].group == 2 && !status.stable)
}

///|
test "revenue scenarios require the maximum outside option" {
  let a = game(Benefit, 2, [0.0, 2.0, 4.0, 10.0])
  let b = game(Benefit, 2, [0.0, 5.0, 1.0, 10.0])
  assert_true(a.robust([b]).values == [0.0, 5.0, 4.0, 10.0])
}
