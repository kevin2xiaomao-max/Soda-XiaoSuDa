# 备份 v6：今天/经营改便当格（两列并排）之前的可跑版本

回滚要点：把 TodayView 的 body 换回 `List + Section + cardRow`，把 BusinessView 的
`LazyVStack` 里那一串 `xxxBlock` 换回「一列到底」的旧顺序（内容块本身都还在，
只是排法不同）。下面记下改之前的排法与关键修饰符。

## 今天页（TodayView.swift，改前）

```
NavigationStack {
  List {
    Section { VStack { WeekStrip; WeekBars }.cardRow() }
    switch phase {
    case .loading:  Section { ProgressView("正在核对这天的账…").cardRow() }
    case .failed:   Section { EmptyStateView(...).cardRow() }
    case .ready:
      if hasAnything { heroSection; morningSection; deliverySection; agendaSection; receivablesSection; detailSection }
      else { emptyTodaySection; receivablesSection }
    }
  }
  .listStyle(.inset)
  .listSectionSpacing(Radius.gap)
  .paperBackground()
  .contentMargins(.bottom, 12, for: .scrollContent)
  .undoInset($undo)
  .safeAreaInset(edge: .top) { PageHeader(title: "今天") { … } }
}
```

- 分区标题：`Text(...).pinnedHeader()`（不透明标题带，按壁纸坐标取色）。
- 行：`xxx.cardRow(top:bottom:strong:)`，卡由 `listRowBackground` 画玻璃。
- 左滑删除：待办（`deleteTodo`）、明细（`deleteEntry`）、配送（`markDelivered` / `deleteDelivery`）。
- 待收：`showAllReceivables` 前 4 笔 + 「还有 N 笔 · 全部展开」。
- 待办：`agenda.prefix(5)` + 「还有 N 件未完成」→ 切到待办页。

## 经营页（BusinessView.swift，改前）

```
ScrollView { LazyVStack(alignment: .leading, spacing: Radius.gap) {
  if isBlank { emptyBlock; budgetBlock; recurringBlock }
  else { monthBlock; summaryBlock; profitBlock; resultBlock; scopeBlock; budgetBlock;
         reconciliationBlock; recurringBlock }
  customerBlock
  if !isBlank { detailBlock }
}
.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32) }
.scrollIndicators(.hidden)
.background(WallpaperBackground())
.undoInset($undo)
.scrollEdgeEffectStyle(.hard, for: .top)
.scrollEdgeEffectHidden(true, for: .bottom)
.safeAreaInset(edge: .top) { PageHeader(title: "经营") { … } }
```

内容块（都还在，改便当格后只是重新组合）：
- `monthBlock`（翻月 + 本月按钮 + 周期补记脚注）
- `summaryBlock`（本月收入大数字 + 支出行，强玻璃）
- `profitBlock`（毛利 + 收入−成本一行，强玻璃）
- `resultBlock`（经营净额 / 经营费用，轻玻璃）
- `scopeBlock`（启用 / 改回整月 + 口径说明可展开 + `profitFooter`）
- `budgetBlock`（未设：一颗按钮；已设：已用/预算、橙胶囊、节奏线、paceLine、调整预算）
- `reconciliationBlock`（三渠道 + 未核逐笔可点 + `reconciliationFooter`）
- `recurringBlock`（规则行，长按菜单删除 + 加一条）
- `customerBlock`（客户簿 › 一行）
- `detailBlock`（本月明细，前 8 笔 + 全部展开 + 长按删除）

## 改便当格后新增的东西

- `Bento.swift`：`BentoRow`（两列等高，`BentoRowLayout`）+ `BentoStatCard`（小卡：标签 + 一个数字 + 一句话）+ `BentoPanel`（整行卡：抬头 + `CardLine` 行）。
- 今天页：收款大卡整行；晨报/待收两列；配送整行；待办/明细两列；待收、待办、明细点开后在下面展开整行明细面板（`openCard`）。
- 经营页：收入大卡整行；毛利/预算两列；经营结果整行；周期/对账两列（点开展开面板）；明细整行。
- 两列只在 `.xSmall … .xLarge` 用；`.xxLarge` 起自动落成上下两整行（`BentoRow` 里判断）。
