///|
test "two equal claimants must split even a very small estate" {
  let c = claims(1.0e-12, [1000000.0, 1000000.0])
  assert_true(c.equal_losses() == [5.0e-13, 5.0e-13])
}

///|
test "only the largest claim receives the small estate" {
  let c = claims(1.0e-12, [0.0, 999999.0, 1000000.0])
  assert_true(c.equal_losses() == [0.0, 0.0, 1.0e-12])
}

///|
test "carry through the budget subtraction before testing a blocker" {
  let g = peak_cost([1000000.0, 1000000.0, 1000000.0])
  let x = [1000000.0, 1.0001e-7, 0.0]
  let a = g.audit(x)
  assert_false(a.stable)
  assert_true(a.residual == 1.0001e-7 && a.blockers == [3])
  let bad = Ok(g.settle(x, 0.01)) catch { e => Err(e) }
  guard bad is Err(Unbalanced) else { fail("budget") }
}

///|
test "a balanced bill can still have a small blocking group" {
  let g = peak_cost([1000000.0, 1000000.0, 1000000.0])
  let x = [1000000.0, 1.0001e-7, -1.0001e-7]
  let a = g.audit(x)
  assert_false(a.stable)
  assert_true(a.residual == 0.0 && g.minimal_blockers(x) == [3])
  let h = game(Cost, 3, [
    0.0, 1000000.0, 1000000.0, 1000000.0, 0.0, 1000000.0, 1000000.0, 1000000.0,
  ])
  let cert : Certificate = { groups: [3, 4], weights: [0.5, 0.5], }
  assert_true(h.verify([1000000.0, 1.0e-7, -1.0e-7], 0.0, cert))
  assert_false(h.verify(x, 0.0, cert))
}

///|
test "aggregate savings can be far smaller than the gross charge" {
  let g = game(Cost, 2, [0.0, 1000000.0, 1.0e-12, 1000000.0])
  assert_true(g.savings().total() == 1.0e-12)
}

///|
test "a small incremental cost can decide the contract despite the gross amount" {
  let g = game(Cost, 2, [0.0, 1000000.0, -1.0e-12, 1000000.0])
  let r = g.best_partition()
  assert_true(r.groups == [1, 2] && r.improvement == 1.0e-12)
  assert_true(g.excesses([1.0e6, -1.0e-12])[3] == -1.0e-12)
}

///|
test "compensation survives an intermediate large partition subtotal" {
  let g = game(Benefit, 3, [
    0.0, -1000000.0, 1000000.0, -1000000.0, 1.0e-12, -1000000.0, -1000000.0, 0.0,
  ])
  let r = g.best_partition()
  assert_true(
    r.groups == [1, 2, 4] && r.value == 1.0e-12 && r.improvement == 1.0e-12,
  )
}

///|
test "an exactly rebalanced fractional transfer leaves zero rounded residual" {
  let g = game(Cost, 2, [0.0, 100.0, 1.0, 101.0])
  let t = 2.0 / 3.0
  let x = [100.0 + t, 1.0 - t]
  assert_true(g.audit(x).residual == 0.0 && g.excesses(x)[3] == 0.0)
}
