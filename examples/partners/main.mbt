///|
fn main {
  let g = @mc.game(Benefit, 3, [0.0, 0.0, 0.0, 3.0, 0.0, 3.0, 3.0, 3.0]) catch {
    _ => abort("revenue")
  }
  let l = g.least_core() catch { _ => abort("solver") }
  let proof = g.certificate(l) catch { _ => abort("proof") }
  let valid = g.verify(l.allocation, l.epsilon, proof)
  println(
    "epsilon=\{l.epsilon} binding_count=\{l.binding.length()} verified=\{valid}",
  )
  if !valid || l.epsilon != 1.0 || l.binding != [3, 5, 6] {
    abort("unexpected optimum")
  }
}
