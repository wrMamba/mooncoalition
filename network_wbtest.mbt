///|
test "cheaper common route uses only participants" {
  let n = network(2, [
    { a: 0, b: 2, cost: 7.0, },
    { a: 2, b: 1, cost: 5.0, },
    { a: 0, b: 1, cost: 3.0, },
    { a: 1, b: 0, cost: 1.0, },
  ])
  assert_true(n.connection_cost().values == [0.0, 7.0, 5.0, 6.0])
  guard n.tree(3) is Some(t) else { fail("tree") }
  assert_true(t.links.length() == 2 && t.price == 6.0)
}

///|
test "disconnected is not zero cost" {
  let n = network(2, [{ a: 0, b: 2, cost: 0.0, }])
  assert_true(n.tree(2) is None && n.tree(1) is Some(_))
  let r = Ok(n.connection_cost()) catch { e => Err(e) }
  guard r is Err(MissingQuote(2)) else { fail("missing") }
}
