///|
test "snapshot and mask membership" {
  let v = [0.0, 1.0, 2.0, 2.5]
  let g = game(Cost, 2, v)
  v[2] = 5.0
  assert_true(g.amount(2) == 2.0 && g.mask([1, 0]) == 3 && g.members(1) == [0])
}

///|
test "size checked before shift" {
  let r = Ok(game(Cost, 33, [])) catch { e => Err(e) }
  guard r is Err(InvalidSize(33)) else { fail("size") }
}
