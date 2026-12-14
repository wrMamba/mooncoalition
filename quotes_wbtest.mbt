///|
test "unordered quotes and standalone savings" {
  let g = from_quotes(Cost, 2, [
    { group: [1, 0], value: 8.0, },
    { group: [1], value: 6.0, },
    { group: [0], value: 5.0, },
  ])
  assert_true(g.savings().total() == 3.0 && g.combine(g).amount(2) == 12.0)
}

///|
test "missing is distinct from zero" {
  let r = Ok(from_quotes(Benefit, 2, [{ group: [1], value: 0.0, }])) catch {
    e => Err(e)
  }
  guard r is Err(MissingQuote(1)) else { fail("missing") }
}
