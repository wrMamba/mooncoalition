///|
fn main {
  let g = @mc.game(Cost, 3, [0.0, 8.0, 8.0, 7.0, 9.0, 15.0, 15.0, 15.0]) catch {
    _ => abort("quotes")
  }
  let x = [5.0, 5.0, 5.0]
  let a = g.audit(x) catch { _ => abort("split") }
  println("blocking mask=\{a.worst} saving=\{a.maximum}")
  guard (g.nearest(x) catch { _ => abort("solver") }) is Some(p) else {
    abort("empty core")
  }
  let repaired = g.audit(p.allocation) catch { _ => abort("repair") }
  println("stable=\{repaired.stable}")
  if !repaired.stable ||
    a.worst != 3 ||
    a.maximum != 3.0 ||
    p.allocation != [3.5, 3.5, 8.0] {
    abort("unexpected result")
  }
}
