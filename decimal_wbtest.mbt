///|
test "whole cents must not move" {
  let s = game(Cost, 2, [0.0, 0.28, 0.08, 0.36]).settle([0.29, 0.07], 0.01)
  debug_inspect(s.units, content="[29, 7]")
}

///|
test "singleton transfer interval" {
  let g = game(Benefit, 2, [0.0, 0.1, 0.2, 0.3])
  guard g.transfer([0.3, 0.0], 0, 1) is Some(t) else { fail("missing t=0.2") }
  assert_true(t.low <= t.high && (t.high - 0.2).abs() < 1.0e-15)
}

///|
test "attainable decimal endpoint" {
  let g = game(Cost, 2, [0.0, 0.1, 0.2, 0.3])
  guard g.with_share(1, 0.2) is Some(x) else { fail("missing endpoint 0.2") }
  assert_true(g.audit(x).stable)
}

///|
test "fully funded claims" {
  let c = claims(0.8, [0.7, 0.1])
  let g = c.guarantees()
  assert_true(
    g.audit(c.equal_losses()).stable && g.audit(c.equal_awards()).stable,
  )
}

///|
test "equal decimal budgets" {
  let a = peak_cost([0.3, 0.3])
  let b = game(Cost, 2, [0.0, 0.1, 0.2, 0.1 + 0.2])
  assert_true(a.robust([b]).audit([0.1, 0.2]).stable)
}

///|
test "decimal tie prefers a single agreement" {
  let g = game(Benefit, 2, [0.0, 0.1, 0.2, 0.3])
  debug_inspect(g.best_partition().groups, content="[3]")
}

///|
test "small independent resource survives" {
  let g = shared_cost(2, [
    { users: 1, fee: 1.0e-12, },
    { users: 2, fee: 1000000.0, },
  ])
  assert_true(g.amount(1) == 1.0e-12)
}

///|
test "balanced pair bound below audit tolerance" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 6.0e-8, 0.0, 6.0e-8, 6.0e-8, 0.0])
  let x = g.least_core()
  assert_true((x.epsilon - 6.0e-8).abs() < 1.0e-16)
  assert_true((g.audit(x.allocation).maximum - x.epsilon).abs() < 1.0e-16)
}

///|
test "weighted budget with alternating values" {
  let values = Array::make(65536, 1000000.0)
  for i in 1..<65536 {
    values[i] = -values[i & (i - 1)]
  }
  values[0] = 0.0
  let g = game(Benefit, 16, values)
  let s = g.weighted_split(Array::makei(16, i => (i + 1).to_double()))
  let residual = g.audit(s).residual
  assert_true(residual.abs() <= 1.0e-7)
}

///|
test "decimal snap is symmetric and leaves real fractions open" {
  let g = game(Benefit, 2, [0.0, -0.28, -0.08, -0.36])
  assert_true(g.settle([-0.29, -0.07], 0.01).units == [-29, -7])
  let c = game(Cost, 2, [0.0, 0.28, 0.08, 0.36])
  assert_true(c.settle([0.289999999, 0.070000001], 0.01).units == [28, 8])
}

///|
test "decimal comparisons still reject genuine gaps" {
  let g = game(Benefit, 2, [0.0, 0.1, 0.200001, 0.3])
  assert_true(g.transfer([0.3, 0.0], 0, 1) is None)
  assert_true(g.best_partition().groups == [1, 2])
  let other = game(Benefit, 2, [0.0, 0.1, 0.2, 0.300001])
  assert_true(other.with_share(1, 0.200002) is None)
  let r = Ok(g.robust([other])) catch { e => Err(e) }
  guard r is Err(Unbalanced) else { fail("different budgets") }
  let c = Ok(claims(0.800001, [0.7, 0.1])) catch { e => Err(e) }
  guard c is Err(Unbalanced) else { fail("excess estate") }
}
