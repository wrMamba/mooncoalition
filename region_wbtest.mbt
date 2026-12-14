///|
test "attainable bill limits have witnesses" {
  let g = game(Cost, 2, [0.0, 6.0, 7.0, 10.0])
  guard g.region() is Some(r) else { fail("empty") }
  assert_true(r.ranges[0].minimum == 3.0 && r.ranges[0].maximum == 6.0)
  assert_true(g.audit(r.mean).stable && g.audit(r.ranges[1].at_max).stable)
  assert_true(g.with_share(0, 5.0) == Some([5.0, 5.0]))
  assert_true(g.with_share(0, 7.0) is None)
}

///|
test "fixed coordinates avoid zero denominator" {
  let g = game(Benefit, 2, [0.0, 1.0, 3.0, 4.0])
  assert_true(g.with_share(1, 3.0) == Some([1.0, 3.0]))
}
