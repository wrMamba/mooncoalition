///|
test "extreme signed optimum can be passed to the relaxed region" {
  let g = game(Cost, 2, [0.0, -1000000.0, -1000000.0, 1000000.0])
  let l = g.least_core()
  assert_true(l.epsilon == 1500000.0)
  assert_true(g.core_vertices(epsilon=l.epsilon) == [[500000.0, 500000.0]])
}

///|
test "five players with shared cost admit a verifiable optimum" {
  let g = peak_cost([1.0, 2.0, 3.0, 4.0, 5.0])
  let l = g.least_core()
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.audit(l.allocation).stable)
}

///|
test "mask and resource limits are explicit" {
  let g = peak_cost(Array::make(16, 1.0))
  assert_true(g.grand == 65535 && g.mask([15]) == 32768)
  let r = Ok(g.least_core()) catch { e => Err(e) }
  guard r is Err(InvalidSize(16)) else { fail("size") }
  let repeated = Ok(g.mask([4, 4])) catch { e => Err(e) }
  guard repeated is Err(DuplicateMember(4)) else { fail("duplicate") }
}

///|
test "reject nonfinite and oversized values" {
  for x in [0.0 / 0.0, 1.0 / 0.0, -1000001.0] {
    let r = Ok(game(Cost, 2, [0.0, x, 1.0, 2.0])) catch { e => Err(e) }
    guard r is Err(InvalidAmount(1)) else { fail("amount") }
  }
}
