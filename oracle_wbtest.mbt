///|
test "dual 2 players Benefit case 0" {
  let g = game(Benefit, 2, [0.0, -11.0, -14.0, 2.0])
  let l = g.least_core()
  assert_true((l.epsilon - -13.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 1" {
  let g = game(Cost, 2, [0.0, -11.0, 1.0, 8.0])
  let l = g.least_core()
  assert_true((l.epsilon - 9.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 2" {
  let g = game(Benefit, 2, [0.0, 28.0, -14.0, 17.0])
  let l = g.least_core()
  assert_true((l.epsilon - -1.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 3" {
  let g = game(Cost, 2, [0.0, -15.0, -4.0, -7.0])
  let l = g.least_core()
  assert_true((l.epsilon - 6.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 4" {
  let g = game(Benefit, 2, [0.0, 23.0, -9.0, 25.0])
  let l = g.least_core()
  assert_true((l.epsilon - -5.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 5" {
  let g = game(Cost, 2, [0.0, 17.0, 8.0, -5.0])
  let l = g.least_core()
  assert_true((l.epsilon - -15.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Benefit case 6" {
  let g = game(Benefit, 2, [0.0, 20.0, -7.0, -16.0])
  let l = g.least_core()
  assert_true((l.epsilon - 14.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Cost case 7" {
  let g = game(Cost, 2, [0.0, 26.0, 28.0, -12.0])
  let l = g.least_core()
  assert_true((l.epsilon - -33.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Benefit case 8" {
  let g = game(Benefit, 2, [0.0, -17.0, 2.0, -12.0])
  let l = g.least_core()
  assert_true((l.epsilon - -1.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 9" {
  let g = game(Cost, 2, [0.0, 7.0, 22.0, -12.0])
  let l = g.least_core()
  assert_true((l.epsilon - -20.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Benefit case 10" {
  let g = game(Benefit, 2, [0.0, -6.0, 28.0, -18.0])
  let l = g.least_core()
  assert_true((l.epsilon - 20.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Cost case 11" {
  let g = game(Cost, 2, [0.0, 16.0, -15.0, 27.0])
  let l = g.least_core()
  assert_true((l.epsilon - 13.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 12" {
  let g = game(Benefit, 2, [0.0, 12.0, -10.0, 16.0])
  let l = g.least_core()
  assert_true((l.epsilon - -7.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 13" {
  let g = game(Cost, 2, [0.0, -5.0, 14.0, -9.0])
  let l = g.least_core()
  assert_true((l.epsilon - -9.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Benefit case 14" {
  let g = game(Benefit, 2, [0.0, -6.0, -18.0, 29.0])
  let l = g.least_core()
  assert_true((l.epsilon - -26.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 15" {
  let g = game(Cost, 2, [0.0, -8.0, -7.0, 29.0])
  let l = g.least_core()
  assert_true((l.epsilon - 22.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 16" {
  let g = game(Benefit, 2, [0.0, -16.0, -12.0, 12.0])
  let l = g.least_core()
  assert_true((l.epsilon - -20.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 17" {
  let g = game(Cost, 2, [0.0, -15.0, -11.0, -11.0])
  let l = g.least_core()
  assert_true((l.epsilon - 7.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 18" {
  let g = game(Benefit, 2, [0.0, 17.0, 16.0, 10.0])
  let l = g.least_core()
  assert_true((l.epsilon - 11.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Cost case 19" {
  let g = game(Cost, 2, [0.0, 8.0, -7.0, 6.0])
  let l = g.least_core()
  assert_true((l.epsilon - 2.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 20" {
  let g = game(Benefit, 2, [0.0, -3.0, 7.0, 15.0])
  let l = g.least_core()
  assert_true((l.epsilon - -5.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 21" {
  let g = game(Cost, 2, [0.0, -14.0, -11.0, -14.0])
  let l = g.least_core()
  assert_true((l.epsilon - 5.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 2 players Benefit case 22" {
  let g = game(Benefit, 2, [0.0, 21.0, 3.0, 29.0])
  let l = g.least_core()
  assert_true((l.epsilon - -2.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 2 players Cost case 23" {
  let g = game(Cost, 2, [0.0, 11.0, 17.0, 11.0])
  let l = g.least_core()
  assert_true((l.epsilon - -8.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 3 players Benefit case 0" {
  let g = game(Benefit, 3, [0.0, -2.0, 1.0, -2.0, -16.0, 17.0, -4.0, -13.0])
  let l = g.least_core()
  assert_true((l.epsilon - 15.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 1" {
  let g = game(Cost, 3, [0.0, -6.0, 23.0, 23.0, -16.0, 9.0, -17.0, 21.0])
  let l = g.least_core()
  assert_true((l.epsilon - 22.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 2" {
  let g = game(Benefit, 3, [0.0, -10.0, -12.0, -18.0, 25.0, 20.0, 2.0, 17.0])
  let l = g.least_core()
  assert_true((l.epsilon - -4.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 3 players Cost case 3" {
  let g = game(Cost, 3, [0.0, -5.0, 22.0, -13.0, 15.0, -14.0, 19.0, 23.0])
  let l = g.least_core()
  assert_true((l.epsilon - 18.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 4" {
  let g = game(Benefit, 3, [0.0, -7.0, -8.0, 18.0, -16.0, 15.0, 17.0, 2.0])
  let l = g.least_core()
  assert_true((l.epsilon - 15.333333333333334).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 5" {
  let g = game(Cost, 3, [0.0, 10.0, -12.0, -16.0, -5.0, -9.0, -3.0, -13.0])
  let l = g.least_core()
  assert_true((l.epsilon - 4.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 6" {
  let g = game(Benefit, 3, [0.0, 9.0, 18.0, -3.0, 11.0, 21.0, 10.0, -3.0])
  let l = g.least_core()
  assert_true((l.epsilon - 21.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 7" {
  let g = game(Cost, 3, [0.0, 20.0, -6.0, 20.0, -2.0, 15.0, 5.0, 13.0])
  let l = g.least_core()
  assert_true((l.epsilon - 2.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 8" {
  let g = game(Benefit, 3, [0.0, 28.0, 18.0, 1.0, -15.0, -11.0, -2.0, 4.0])
  let l = g.least_core()
  assert_true((l.epsilon - 11.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 9" {
  let g = game(Cost, 3, [0.0, 26.0, 16.0, 14.0, -5.0, -9.0, 23.0, -6.0])
  let l = g.least_core()
  assert_true((l.epsilon - -6.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 3 players Benefit case 10" {
  let g = game(Benefit, 3, [0.0, 25.0, 12.0, 25.0, -1.0, 20.0, 1.0, 2.0])
  let l = g.least_core()
  assert_true((l.epsilon - 15.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 11" {
  let g = game(Cost, 3, [0.0, 15.0, 10.0, -3.0, 19.0, 12.0, 4.0, 3.0])
  let l = g.least_core()
  assert_true((l.epsilon - -2.3333333333333335).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 3 players Benefit case 12" {
  let g = game(Benefit, 3, [0.0, 20.0, 9.0, 12.0, 9.0, 12.0, 21.0, -2.0])
  let l = g.least_core()
  assert_true((l.epsilon - 21.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 13" {
  let g = game(Cost, 3, [0.0, -8.0, 12.0, -1.0, -11.0, 2.0, 28.0, -11.0])
  let l = g.least_core()
  assert_true((l.epsilon - 0.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 14" {
  let g = game(Benefit, 3, [0.0, 22.0, 24.0, -18.0, 2.0, 2.0, 11.0, -13.0])
  let l = g.least_core()
  assert_true((l.epsilon - 23.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 15" {
  let g = game(Cost, 3, [0.0, -15.0, -16.0, -12.0, 20.0, 9.0, 24.0, 25.0])
  let l = g.least_core()
  assert_true((l.epsilon - 16.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 16" {
  let g = game(Benefit, 3, [0.0, 2.0, 10.0, -3.0, 20.0, 28.0, 26.0, 10.0])
  let l = g.least_core()
  assert_true((l.epsilon - 14.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 17" {
  let g = game(Cost, 3, [0.0, 19.0, 27.0, 6.0, -17.0, 20.0, 11.0, 8.0])
  let l = g.least_core()
  assert_true((l.epsilon - 9.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 18" {
  let g = game(Benefit, 3, [0.0, -16.0, -3.0, 26.0, -9.0, -5.0, 22.0, 18.0])
  let l = g.least_core()
  assert_true((l.epsilon - 2.3333333333333335).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 19" {
  let g = game(Cost, 3, [0.0, -7.0, 14.0, -5.0, -12.0, -6.0, -12.0, 13.0])
  let l = g.least_core()
  assert_true((l.epsilon - 16.333333333333332).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 20" {
  let g = game(Benefit, 3, [0.0, -11.0, 15.0, 24.0, -13.0, 13.0, 22.0, 0.0])
  let l = g.least_core()
  assert_true((l.epsilon - 19.666666666666668).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 21" {
  let g = game(Cost, 3, [0.0, -5.0, 20.0, 1.0, 17.0, 13.0, 0.0, 7.0])
  let l = g.least_core()
  assert_true((l.epsilon - 6.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Benefit case 22" {
  let g = game(Benefit, 3, [0.0, -18.0, 15.0, 1.0, -18.0, -4.0, 9.0, 5.0])
  let l = g.least_core()
  assert_true((l.epsilon - 3.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 3 players Cost case 23" {
  let g = game(Cost, 3, [0.0, -6.0, 21.0, 28.0, -6.0, 24.0, 13.0, 16.0])
  let l = g.least_core()
  assert_true((l.epsilon - 4.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 0" {
  let g = game(Benefit, 4, [
    0.0, 25.0, 18.0, 25.0, 9.0, 25.0, -10.0, -14.0, 25.0, 2.0, 10.0, 19.0, 17.0,
    21.0, 1.0, -15.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 28.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 1" {
  let g = game(Cost, 4, [
    0.0, -7.0, 10.0, 16.0, -1.0, -1.0, -13.0, -14.0, -2.0, -8.0, -16.0, 16.0, 13.0,
    -12.0, 22.0, -17.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 3.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 2" {
  let g = game(Benefit, 4, [
    0.0, -9.0, 11.0, -9.0, -8.0, -1.0, -14.0, -2.0, -8.0, 23.0, -9.0, -7.0, 29.0,
    -8.0, -13.0, -2.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 16.25).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 3" {
  let g = game(Cost, 4, [
    0.0, -11.0, 0.0, 20.0, -7.0, -8.0, 18.0, 11.0, 29.0, -2.0, -13.0, 14.0, -4.0,
    -18.0, -16.0, 9.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 18.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 4" {
  let g = game(Benefit, 4, [
    0.0, -10.0, 3.0, -16.0, 4.0, 20.0, -8.0, -7.0, 17.0, 23.0, -8.0, 2.0, 9.0, 13.0,
    -2.0, 21.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 6.333333333333333).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 5" {
  let g = game(Cost, 4, [
    0.0, -4.0, 18.0, -13.0, -16.0, 9.0, -18.0, 28.0, 5.0, -2.0, 5.0, 19.0, 0.0, 24.0,
    6.0, -17.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 2.3333333333333335).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 6" {
  let g = game(Benefit, 4, [
    0.0, -4.0, 9.0, -7.0, -2.0, -6.0, -11.0, 29.0, 13.0, 25.0, 7.0, 12.0, 27.0, -8.0,
    17.0, 16.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 14.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 7" {
  let g = game(Cost, 4, [
    0.0, 25.0, -6.0, 8.0, 0.0, 12.0, 3.0, -12.0, 23.0, 4.0, -3.0, -2.0, 8.0, 16.0,
    25.0, -16.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - -4.666666666666667).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == false)
}

///|
test "dual 4 players Benefit case 8" {
  let g = game(Benefit, 4, [
    0.0, 25.0, 6.0, 15.0, -3.0, -1.0, 2.0, -11.0, -16.0, -9.0, -1.0, -4.0, 8.0, -18.0,
    -4.0, 26.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 4.333333333333333).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 9" {
  let g = game(Cost, 4, [
    0.0, 24.0, -11.0, 18.0, -14.0, 15.0, 18.0, 25.0, 10.0, 27.0, -14.0, 16.0, 9.0,
    -15.0, 25.0, -18.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 4.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 10" {
  let g = game(Benefit, 4, [
    0.0, -9.0, -13.0, -10.0, -9.0, 2.0, -13.0, 12.0, 19.0, -16.0, 25.0, -9.0, -7.0,
    18.0, 5.0, 29.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 1.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 11" {
  let g = game(Cost, 4, [
    0.0, -9.0, 28.0, 25.0, 2.0, 23.0, 18.0, -8.0, 3.0, -8.0, 18.0, -4.0, 7.0, -16.0,
    22.0, 20.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 16.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 12" {
  let g = game(Benefit, 4, [
    0.0, 20.0, 27.0, -5.0, 19.0, -16.0, -8.0, 7.0, 11.0, -18.0, 28.0, -10.0, 9.0,
    -11.0, -13.0, -7.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 24.666666666666668).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 13" {
  let g = game(Cost, 4, [
    0.0, 25.0, 8.0, 28.0, 27.0, -2.0, 14.0, 20.0, 29.0, 22.0, -13.0, 2.0, 22.0, -11.0,
    -4.0, -9.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 3.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 14" {
  let g = game(Benefit, 4, [
    0.0, 23.0, 0.0, -7.0, 12.0, 11.0, 22.0, 25.0, -14.0, 1.0, -13.0, -1.0, 4.0, 29.0,
    21.0, 13.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 15.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 15" {
  let g = game(Cost, 4, [
    0.0, 11.0, -9.0, 19.0, 8.0, -1.0, 0.0, -3.0, -6.0, 15.0, 1.0, 6.0, 5.0, -10.0,
    -17.0, 6.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 12.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 16" {
  let g = game(Benefit, 4, [
    0.0, 18.0, 5.0, 8.0, 21.0, 6.0, 6.0, 2.0, 9.0, -17.0, 27.0, -15.0, -16.0, -9.0,
    9.0, 9.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 19.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 17" {
  let g = game(Cost, 4, [
    0.0, -2.0, 29.0, 26.0, -16.0, -9.0, -3.0, 9.0, 6.0, -17.0, 16.0, 24.0, 16.0,
    6.0, -15.0, 9.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 14.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 18" {
  let g = game(Benefit, 4, [
    0.0, 23.0, -4.0, 29.0, 20.0, -16.0, -4.0, 18.0, 3.0, -7.0, 15.0, -7.0, 19.0,
    -8.0, -16.0, 15.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 16.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 19" {
  let g = game(Cost, 4, [
    0.0, -7.0, -9.0, -15.0, 19.0, 21.0, -11.0, 9.0, 0.0, 14.0, 19.0, 21.0, -1.0,
    -17.0, 27.0, -8.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 9.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 20" {
  let g = game(Benefit, 4, [
    0.0, -3.0, 25.0, 23.0, 9.0, 10.0, -9.0, 4.0, -14.0, -10.0, 2.0, 28.0, 4.0, 19.0,
    -7.0, 19.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 12.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 21" {
  let g = game(Cost, 4, [
    0.0, -18.0, 0.0, 18.0, -15.0, 5.0, -6.0, -16.0, -14.0, -8.0, 11.0, -4.0, 6.0,
    -18.0, 14.0, -6.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 12.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Benefit case 22" {
  let g = game(Benefit, 4, [
    0.0, 25.0, -5.0, 16.0, 22.0, -11.0, -4.0, 14.0, 6.0, -16.0, -15.0, 18.0, -12.0,
    23.0, -5.0, 23.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 8.5).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}

///|
test "dual 4 players Cost case 23" {
  let g = game(Cost, 4, [
    0.0, -14.0, 22.0, 20.0, 16.0, 11.0, 8.0, -5.0, -9.0, 28.0, -4.0, -16.0, 12.0,
    5.0, 7.0, -10.0,
  ])
  let l = g.least_core()
  assert_true((l.epsilon - 2.0).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == true)
}
