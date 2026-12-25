///|
test "identical integer-unit violation, choose the closer bill" {
  let q = 1000.0 / 3.0
  let g = game(Cost, 2, [0.0, 2.0 * q, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [3, 1])
}

///|
test "amount-scaling control in pure integer units" {
  let g = game(Cost, 2, [0.0, 2.0, 1.0, 4.0])
  let s = g.settle([2.875, 1.125], 1.0)
  assert_true(s.units == [3, 1])
}

///|
test "ordinary rate calculated from two fees" {
  let q = 0.05 + 0.01
  let g = game(Cost, 2, [0.0, 2.0 * q, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [3, 1])
}

///|
test "price gap below or equal to 1e-7" {
  let g = game(Cost, 2, [0.0, 0.1, 4.0, 4.1000001])
  let u = g.audit([0.1000001, 4.0])
  assert_true(u.maximum == 1.0e-7 && u.stable)
  if g.convexity_witness() is Some(_) {
    fail("false violation at inclusive threshold")
  }
}

///|
test "positive and negative controls" {
  let g = game(Cost, 2, [0.0, 0.1, 4.0, 4.10000009])
  let h = game(Cost, 2, [0.0, 0.1, 4.0, 4.10000011])
  assert_true(g.convexity_witness() is None && h.convexity_witness() is Some(_))
}

///|
test "benefit and reversed members" {
  let q = 1000.0 / 3.0
  let g = game(Benefit, 2, [0.0, -q, -2.0 * q, -4.0 * q])
  let s = g.settle([-1.125 * q, -2.875 * q], q)
  assert_true(s.units == [-1, -3])
}

///|
test "real first-score advantage has precedence over distance" {
  let q = 1000.0 / 3.0
  let g = game(Cost, 2, [0.0, 2.0 * q - 0.00000001, q, 4.0 * q])
  let s = g.settle([2.875 * q, 1.125 * q], q)
  assert_true(s.units == [2, 2])
}

///|
test "negated benefit mirror" {
  let g = game(Benefit, 2, [0.0, -0.1, -4.0, -4.1000001])
  assert_true(g.convexity_witness() is None)
}

///|
test "binary gap strictly inside tolerance at higher rates" {
  let g = game(Cost, 2, [0.0, 207657.5, 189232.6, 396890.1000001])
  if g.convexity_witness() is Some(_) {
    fail("gap within threshold")
  }
}

///|
test "stable shared subscription and identical member-only surcharge" {
  let q = 10.0 / 3.0
  let g = shared_cost(3, [
    { users: 7, fee: 16.0 * q, },
    { users: 2, fee: 16.0 * q, },
  ])
  let target = [4.875 * q, 16.125 * q, 11.0 * q]
  let first = g.audit([5.0 * q, 16.0 * q, 11.0 * q])
  let second = g.audit([4.0 * q, 17.0 * q, 11.0 * q])
  assert_true(g.audit(target).stable && first.stable && second.stable)
  let s = g.settle(target, q)
  assert_true(s.units == [5, 16, 11])
}

///|
test "stable identical inputs expressed as unit counts" {
  let g = shared_cost(3, [{ users: 7, fee: 16.0, }, { users: 2, fee: 16.0, }])
  assert_true(g.settle([4.875, 16.125, 11.0], 1.0).units == [5, 16, 11])
}

///|
test "inclusive decimal budget alignment" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.0000001])
  assert_true(g.settle([0.50000005, 0.50000005], 1.0).status.stable)
}

///|
test "inclusive decimal target balance" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.0])
  assert_true(g.settle([0.50000005, 0.50000005], 1.0).status.stable)
}

///|
test "reject budget and balance discrepancies above the audit threshold" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 1.000000101])
  let a = Ok(g.settle([0.5, 0.500000101], 1.0)) catch { e => Err(e) }
  guard a is Err(InvalidQuantum) else { fail("budget") }
  let b = Ok(g.settle([0.5, 0.5], 1.0)) catch { e => Err(e) }
  guard b is Err(Unbalanced) else { fail("target") }
}

///|
test "a proper coalition's units need more than 32 bits" {
  let g = game(Cost, 6, Array::make(64, 0.0))
  let s = g.settle(
    [999999.99975, 1000000.0, 1000000.0, -999999.99975, -1000000.0, -1000000.0],
    0.001,
  )
  assert_true(s.units[0] == 999999999 && s.units[3] == -999999999)
}

///|
test "certificate verifies the same inclusive primal threshold as audit" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 3.0])
  let proof = g.certificate(g.least_core())
  let x = [1.0000001, 1.9999999]
  assert_true(g.audit(x).stable && g.verify(x, 0.0, proof))
  assert_false(g.verify([1.000000101, 1.999999899], 0.0, proof))
}

///|
test "certificate dual bound uses the inclusive threshold" {
  let g = game(Cost, 2, [0.0, 1.0, 2.0, 5.0])
  let proof = g.certificate(g.least_core())
  assert_true(g.verify([2.0, 3.0], 1.0000001, proof))
  assert_false(g.verify([2.0, 3.0], 1.000000101, proof))
}

///|
test "active constraint at the decimal threshold is included" {
  let g = game(Cost, 3, [0.0, 1.0, 1.0, 4.0000001, 1.0, 5.0, 5.0, 9.0])
  let z = g.least_core()
  assert_true(z.epsilon == 2.0 && z.binding.contains(3))
  assert_true(g.verify(z.allocation, z.epsilon, g.certificate(z)))
}

///|
test "fractional benefit quotes use a shared scale in the lower bound" {
  let g = game(Benefit, 2, [0.0, 654.85, 424.61, 1091.92])
  let proof = g.certificate(g.least_core())
  assert_true(g.verify([661.08, 430.84], -6.2299999, proof))
  assert_false(g.verify([661.08, 430.84], -6.229999899, proof))
}

///|
test "decimal elimination preserves boundary binding groups" {
  let g = game(Benefit, 3, [
    0.0, -127.39, -59.22, -298.6100001, -109.86, -466.25, -398.08, -632.47,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(l.binding.contains(3))
}

///|
test "unrelated repeating quotes leave a decimal basis intact" {
  let g = game(Benefit, 3, [
    0.0, -175.38, -124.24, -412.1700001, -29.49, -350.75333333333333, -299.61333333333334,
    -666.76,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(g.audit(l.allocation).maximum == l.epsilon)
  assert_true(l.binding.contains(3))
}

///|
test "infeasible basis must not displace a balanced optimum" {
  let g = game(Cost, 4, [
    0.0, 93.97, 127.67, 317.2400001, 36.43, 259.3333333333333, 293.03333333333336,
    482.60333333333335, 29.59, 252.49333333333334, 286.1933333333333, 475.7633333333333,
    194.95333333333335, 384.5233333333333, 418.22333333333336, 670.06,
  ])
  let l = g.least_core()
  let proof = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, proof))
  assert_true(g.audit(l.allocation).maximum == l.epsilon)
  assert_true(l.binding.contains(3) && l.epsilon == 95.6)
}
