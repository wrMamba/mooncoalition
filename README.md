# MoonCoalition

三家企业合购总价 15，每家付 5，账面刚好平衡。但前两家单独采购只需 7，两家合计就能少付 3。MoonCoalition 可以从报价表找出这类组合，并给出保持总价、尽量接近原账单的稳定分配。

这是一个纯 MoonBit 库。采购系统可以检查小组另行签约的动机，共享平台可以计算资源分摊，收益合作方可以量化各自需要让步的程度。所有计算都在内存中进行，无外部服务或第三方运行依赖。

## 安装和运行

本版 `wrMamba/mooncoalition@0.1.4`（修复详情见 [变更记录](CHANGELOG.md)），验证工具链为 `moonc 1.0.0-rc3+59b6157b9`、`moon` 与 `moonrun 0.1.20261218`。目标为 wasm-gc、wasm、js 和 native。JS 需要 Node.js，Native 需要对应的 C 工具链，Windows 上此版运行时要求 MSVC。

在已有 MoonBit 模块中运行 `moon add wrMamba/mooncoalition@0.1.4`。在可执行包的 `moon.pkg` 中声明依赖。

```moonbit
import {
  "wrMamba/mooncoalition" @mc,
}
pkgtype(kind: "executable")
```

将下列代码放入该包的 `main.mbt`，从包目录执行 `moon run .`，输出 `3`，即成员 0 和 1 组成的掩码。

```moonbit
fn main {
  let g = @mc.game(Cost, 3, [0.0, 8.0, 8.0, 7.0, 9.0, 15.0, 15.0, 15.0]) catch { _ => abort("quotes") }
  let a = g.audit([5.0, 5.0, 5.0]) catch { _ => abort("split") }
  println(a.worst)
}
```

在仓库根目录运行下列示例。每个示例均校验关键结果。

```sh
moon run examples/procurement  # 两家另购节省 3，投影调整后稳定
moon run examples/platform     # 成员 0 可付 0 至 8，整数分账为 4、5、5
moon run examples/partners     # 最小松弛量 1，三个约束取等，证据校验成功
```

## 如何读结果

`game(kind, n, values)` 接受长度为 2^n 的表，成员 i 对应 `1 << i`。第 0 项必须为零，最后一项是全体总价或总收益。`from_quotes` 接受乱序非空组，每组须恰好一条。使用统一单位和固定成员顺序。`Game` 复制输入，结果数组可供调用方修改。

|任务|主要入口|结果含义|
|---|---|---|
|建立费用模型|`shared_cost`、`peak_cost`、`network`、`combine`|共享资源只收费一次，容量取最高档，接入网络取含公共源的诱导子图最小生成树|
|评估方案|`audit`、`minimal_blockers`、`objections`|正差额表示该组有退出动机。预算差额始终为已分配额减总额，先检查 `stable` 再解释 `worst`|
|变更参与范围|`restrict`、`conditional`、`quotient`、`best_partition`|重排成员、扣除固定组成本、合并团队或求最优分组合同|
|比较备选报价|`robust`、`shocks`|同预算下取最严格的约束，或列出哪些组合刚刚产生退出动机|
|生成初始方案|`serial`、`weighted_split`、`claims`|按顺序边际量、交互贡献权重、索取额上限分配，生成后可再次核查|
|修正账单|`transfer`、`nearest`、`with_share`、`settle`|两方调整区间、欧氏距离最近点、指定一方份额或按计费单位取整|
|解释空核|`core_vertices`、`region`、`least_core`、`certificate`、`verify`|稳定集顶点、可达范围、最小最大差额及独立复核所需的平衡权重|

## 算法、边界与输入安全

对任一非空真子集 S，收益差额为 `v(S) - x(S)`，成本差额取相反数。总额相等且所有真子集差额非正时称为稳定，也称分配在核心内。空核表示没有同时满足全部要求的分配。最小核心让所有真子集共用同一松弛量，包括单人组。负最优值表示有余量。权重证据使每人被覆盖的总权重相同，因此加权差额只取决于预算和报价，是最大差额的下界。`verify` 同时核查该下界和方案可行性。

- 完整表支持 2–16 人。审核使用子集和，时间与空间均为 O(2^n)。分组采购限 13 人，时间 O(3^n)。网络不允许未参与者充当中继。缺单人连接时不能生成全表。
- 稳定区域、投影、最小核心和证据构造限 5 人。枚举活跃约束组合并通过主元消去求交。投影还检查各维的面。区间端点分别可达，不能随意组合。`region.mean` 是不同顶点的算术平均。
- 报价绝对值至多 10^6，审核份额至多 10^8，显式松弛量至多 3×10^6，`nearest` 和 `settle` 输入份额至多 10^6。派生新表仍须满足报价上限。核查采用 Double 和 10^-7 绝对容差（含等号）。`convexity_witness` 仅报告超过该值的四项差额；`least_core` 的 `binding` 包含与最优最大差额相差不超过该值的联盟。近退化的极小差异可能合并。请先换算到合适单位。
- 金额运算在可无损还原且中间结果安全时，先换算为十进制整数刻度，再还原为 `Double`。累计费用保留加法舍入补偿。高阶交互项可能远大于原价；超出可表示刻度、混用极端量级或输入无法无损换算的数值时，不保证浮点变换逐位可逆。求解器按问题尺度区分微小的顶点，投影核查活跃约束的乘子方向，不直接比较两个大平方和来决定最优点。
- 用差值计算小额报价时（如 `10.0 - 9.99`），两条约束给出的同一端点可能相差几个舍入单位。`transfer` 对轻微交错的端点按各自参与运算的金额估计误差，重建账单并复核；`with_share` 在边界附近恢复指定金额后复核互补份额。修正范围不超过相关金额的 8×10⁻¹⁶ 倍，并以 10⁻⁷ 为上限，不以审核容差直接合并区间。该近似不等价于精确有理数求解。
- `settle` 限 10 人，在每项上下相邻的计费单位间选择，优先减少最大正差额，再减小平方偏差。比较时先合计各联盟的整数单位数，避免逐人换算金额后产生的舍入尾差改变排序。计费单位为 0.001 至 10^6，总额与最近整倍数之差、目标合计与预算之差都不能超过 10⁻⁷。已对齐的份额不参与重新取整。除法结果在整数附近的二进制舍入误差按整数处理，不使用审核的绝对容差来抹去真实的零头。取整未必保持稳定，请检查 `status`。
- `weighted_split` 按正权重逐步移除成员，累计移除前后的边际量。每个交互项由其成员中最先被移除的人取得，概率与该成员的权重成正比。这样无需对可能远大于报价的交互项直接求和。分配后仍需单独核查稳定性。
- 错误通过 `Problem` 返回，如 `MissingQuote`、`InvalidSize`、`Unbalanced` 和 `NumericalFailure`。缺可行解的区间或投影返回 `None`。库不读写文件，不补缺失报价，不执行支付，不求一般线性规划或核仁。请在外部限制用户提交的数组长度与批量请求数。

## 复现验证

```sh
moon info
moon fmt --check
moon check --deny-warn
moon build --deny-warn
moon test --deny-warn
python tools/oracle.py
moon fmt
git diff --exit-code
```

使用 `--target js`、`--target wasm`、`--target wasm-gc` 或 `--target native` 分别运行检查、构建、测试与示例。Python 3 标准库生成 72 张带正负值的合成表，通过有理数行列式独立计算对偶最优值。测试还检查证据篡改、退化顶点、异常输入和规模边界。

## 来源和许可

项目采用 [MIT](LICENSE)。功能对照 [CoopGame](https://cran.r-project.org/package=CoopGame) 的可转移效用博弈概念，独立实现，未使用其代码或样本。参考范围、工具链许可与分发注意事项见 [NOTICE](NOTICE)。Codex 参与代码、测试和文档，详见 [AI 使用说明](AI-USE.md)。
