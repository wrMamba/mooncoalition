///|
test "balanced weights prove positive least excess" {
  let g = game(Benefit, 3, [0.0, 0.0, 0.0, 3.0, 0.0, 3.0, 3.0, 3.0])
  let l = g.least_core()
  let p = g.certificate(l)
  assert_true(g.verify(l.allocation, l.epsilon, p))
  p.weights[0] = 0.0
  assert_false(g.verify(l.allocation, l.epsilon, p))
}

///|
test "budget violation invalidates even a correct lower bound" {
  let g = peak_cost([1.0, 5.0])
  let l = g.least_core()
  let p = g.certificate(l)
  assert_false(g.verify([0.0, 0.0], l.epsilon, p))
  assert_false(
    g.verify(l.allocation, l.epsilon, { groups: [1, 1], weights: [0.5, 0.5], }),
  )
}
