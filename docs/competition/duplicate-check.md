# 选题与能力交叉检查 · 2026-12-14

使用已安装的 [osc2026-guide](https://github.com/Milky2018/osc2026-guide) Project Research Guide。依据来自公开软件与可检查的任务，用户分组是应用推断，未做访谈。

|方向与需求依据|下游输入、处理、输出及验收基线|广度/用户/复用/低重合风险/深度/可验证/可交付/维护（各 1–5）|
|---|---|---|
|共享成本与收益 [CoopGame](https://cran.r-project.org/package=CoopGame)|采购系统用子集报价找出可另组采购的成员和价差，平台用开通费和峰值表求可行账单区间，合作方用收益表求最小最大不满及分配。完整表与成员掩码、预算约束、全子集核查、小规模交点枚举。用独立有理数和已知空核反例验收。无需业务端自行反转成本不等式。|4/5/5/4/5/5/4/4 = 36，选用|
|统计过程控制 [NIST](https://www.itl.nist.gov/div898/handbook/pmc/section3/pmc3.htm)|工厂测量转控制限，检测计数转异常点，运维流转漂移信号。依据控制图公式逐点验算。|5/4/5/1/4/5/4/4 = 32，直接重复|
|车间调度 [Job Shop](https://developers.google.com/optimization/scheduling/job_shop)|计划人员用工序表生成排程，维护方输入停机窗口重排，分析工具对比完工期。验证机器互斥、前序与小实例最优值。OR-Tools 页面此次读取超时，实际判重依据为下列包源码。|5/4/5/1/5/4/3/3 = 30，直接重复|

## 多源检索与反向查找

`moon search <词> --limit 100`，每词只取首批，部分宽词触顶。150 请求被拒，已按 100 重查。组合与接口词如下。

- mooncoalition, coalition, coalitional, cooperative game, game theory, shapley, shapley_value, banzhaf, voting, cost allocation, cost sharing, nucleolus, power index, marginal_contribution, in_core, least_core, core_vertices, blocking coalition, core_bounds, epsilon_core, stability_margin, CoopGame, 合作博弈、核仁、成本分摊。
- SPC, control chart, Shewhart, qcc, process capability, xbar, CUSUM, EWMA, 控制图。jobshop, job shop, makespan, scheduling, flowshop, ortools, schedule_job, 排程。
- [GitHub 公开仓库](https://github.com/search?type=repositories&q=language%3AMoonBit+shapley) 每组最多 100 项。language:MoonBit 下 least core/coalitional/cooperative game、shapley/banzhaf/nucleolus、mooncoalition/core_vertices/least_core 三组分别 0 项，SPC/Shewhart/CUSUM 2 项，jobshop/job shop 1 项。moonbit hackathon 2026 返回 19 项，检查 [赛事树](https://github.com/moonbitlang/Hackathon2026) 和 [官方清单](https://github.com/moonbitlang/awesome-moonbit) README。仓库元数据不等于全站代码检索，赛事网站也不是报名全集。
- 全量本地注册表按任务、算法和术语过滤，包括保留、完结、拒绝、外部记录。MoonBallot 的排序选票计票边界、MoonChoice 的多指标排序、矩阵博弈、SPC 和车间排程均不作为新题。未将换名视作差异。

## 包证据与决策

取 MoonCakes 文档、manifest 和对应版本源码归档，下载数为查询时快照，不能据此判断活跃维护。版本日期按 UTC。下面列出核查过的入口和测试。

|包、版本与时间|模型、接口、结果与区别|
|---|---|
|[moon-certified](https://mooncakes.io/docs/Juwan-Hwang/moon-certified) 0.1.1，8/27，109|`game_theory/shapley_value/shapley_value.mbt` 及内嵌均分测试。精确和抽样边际贡献输出单点。高度相邻。可把输出传给本库，稳定集、预算诊断与最小松弛需要独立的约束模型，不扩展其单算法包。|
|[nash-mbt](https://mooncakes.io/docs/ushironoko/nash-mbt) 0.1.1，5/8，395|`solver.mbt`、`matrix_game_test.mbt` 检查双方策略矩阵、鞍点与期望收益。博弈领域相同，输入输出和解概念不同。|
|[moontown](https://mooncakes.io/docs/vectie/moontown) 0.1.6，8/3，80|`src/emergence/emergence_wbtest.mbt` 涉及提案晋级和异议，公民互动图与金额稳定性无实质重合。|
|[moonbitSPC](https://mooncakes.io/docs/mwqcodex/moonbitSPC) 0.2.0，8/19，57|`capability.mbt`、`capability_extended_test.mbt` 检查良率和状态，现有多类控制图、在线监测覆盖候选任务。优先扩展原包。|
|[moonbitJobShop](https://mooncakes.io/docs/ljs448/moonbitJobShop) 0.2.0，8/24，49|`src/dispatch_lookahead.mbt`、`src/schedule_test.mbt` 已有工序排序、机器容量、换型、重排和搜索。优先复用原包。|

本次范围内未识别出稳定分摊全流程的成熟直接替代。仅支持有限完全信息的可转移效用模型，约束枚举限定小规模，不交付通用优化器、选举计票或撮合系统。

发布前用 `mooncoalition`、`least_core`、`core_vertices`、`minimal_blockers`、`balanced coalition`、`coopgame` 复查 MoonCakes 首批，分别返回 0、55、5、2、9、0 个模块。核对同一注册表及 GitHub MoonBit 仓库的项目名、稳定集顶点和最小核心词组，未见改变选择的新证据。
