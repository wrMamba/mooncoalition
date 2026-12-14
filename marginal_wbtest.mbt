///|
test "submodular peak costs admit stable serial allocations" {
  let g = peak_cost([2.0, 5.0, 4.0])
  assert_true(g.convexity_witness() is None)
  assert_true(g.audit(g.serial([2, 0, 1])).stable)
  let m = g.marginal_range(2)
  assert_true(m.minimum == 0.0 && m.maximum == 4.0)
}

///|
test "increasing joint cost has a square witness" {
  let g = game(Cost, 2, [0.0, 1.0, 1.0, 4.0])
  guard g.convexity_witness() is Some(w) else { fail("expected square") }
  assert_true(w.gap == 2.0 && w.base == 0)
}
