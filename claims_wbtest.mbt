///|
test "claim caps and nonnegative net awards" {
  let c = claims(7.0, [1.0, 4.0, 8.0])
  assert_true(c.equal_awards() == [1.0, 3.0, 3.0])
  assert_true(c.equal_losses() == [0.0, 1.5, 5.5])
  let g = c.guarantees()
  assert_true(
    g.amount(4) == 2.0 &&
    g.audit(c.equal_losses()).stable &&
    g.audit(c.equal_awards()).stable,
  )
}

///|
test "zero estate and full payment" {
  assert_true(claims(0.0, [1.0, 2.0]).equal_losses() == [0.0, 0.0])
  assert_true(claims(3.0, [1.0, 2.0]).equal_awards() == [1.0, 2.0])
}
