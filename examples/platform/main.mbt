///|
fn main {
  let fixed = @mc.shared_cost(3, [
    { users: 3, fee: 6.0, },
    { users: 6, fee: 3.0, },
  ]) catch {
    _ => abort("fees")
  }
  let peak = @mc.peak_cost([2.0, 4.0, 5.0]) catch { _ => abort("levels") }
  let g = fixed.combine(peak) catch { _ => abort("components") }
  guard (g.region() catch { _ => abort("region") }) is Some(r) else {
    abort("empty core")
  }
  let first = r.ranges[0]
  let bill = g.settle(r.mean, 1.0) catch { _ => abort("settlement") }
  println(
    "first=\{first.minimum}..\{first.maximum} bill=\{bill.units[0]},\{bill.units[1]},\{bill.units[2]} stable=\{bill.status.stable}",
  )
  if !bill.status.stable ||
    first.minimum != 0.0 ||
    first.maximum != 8.0 ||
    bill.units != [4, 5, 5] {
    abort("rounding")
  }
}
