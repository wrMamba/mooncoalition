"""Generate exact dual optima from balanced probability distributions.

No MoonBit solution or third-party data enters the expected values. Cramer's
rule over integer incidence matrices is independent of the primal optimizer.
"""
from fractions import Fraction
from itertools import combinations
from pathlib import Path
from random import Random


def det(a):
    if not a:
        return 1
    return sum((-1)**j*x*det([r[:j]+r[j+1:] for r in a[1:]])
               for j, x in enumerate(a[0]) if x)


def dual(n):
    for masks in combinations(range(1, 2**n-1), n):
        columns = [[((m >> i) & 1) - (m & 1) for i in range(1, n)] + [1]
                   for m in masks]
        denominator = det(columns)
        if not denominator:
            continue
        unit = [0]*(n-1)+[1]
        weights = [Fraction(det(columns[:j]+[unit]+columns[j+1:]), denominator)
                   for j in range(n)]
        if min(weights) >= 0:
            yield list(zip(masks, weights))


def optimum(bases, v, sign):
    return max(sum(w*sign*(v[m]-(m & 1)*v[-1]) for m, w in basis)
               for basis in bases)


def generate():
    rng = Random(714)
    for n in [2, 3, 4]:
        bases = list(dual(n))
        for i in range(24):
            values = [0]+[rng.randrange(-18, 30) for _ in range(2**n-1)]
            kind, sign = ('Cost', -1) if i % 2 else ('Benefit', 1)
            answer = optimum(bases, values, sign)
            yield f'''test "dual {n} players {kind} case {i}" {{
  let g = game({kind}, {n}, {[float(x) for x in values]})
  let l = g.least_core()
  assert_true((l.epsilon - ({float(answer)})).abs() < 1.0e-8)
  assert_true(g.verify(l.allocation, l.epsilon, g.certificate(l)))
  assert_true(g.core_vertices().is_empty() == {str(answer > 0).lower()})
}}
'''


if __name__ == '__main__':
    path = Path(__file__).resolve().parents[1] / 'oracle_wbtest.mbt'
    path.write_text('\n'.join(generate()), encoding='utf-8')
