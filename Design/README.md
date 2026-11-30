# 柯 App · 给设计师的截图包

> 写给帮佳佳做 UI 视觉优化的 Claude。截图全是 App 自带的**示范假数据**（预览模式），不是真实聊天和记录。
> 页面的布局、颜色、字体、卡片、按钮跟真机上一模一样，只是里面的字是编的。
> 截图机型：iPhone 14 Pro Max 模拟器（430×932 pt，截图缩成 1600 高的 jpg）。2026-11-30 截。

## 先读这两份

1. **`KE-DESIGN.md`**（仓库根目录）：佳佳 11-28 定的设计规范。11 个颜色、3 种字体、4 的倍数间距；不要框套框，不要多余的线，不要说明书式的小字。**跟这份冲突的设计不要出。**
2. **`KeApp/Theme/Theme.swift`**：颜色（`KeColor`）、字体（`KeFont`）、标签色（`KeTag`）都在这里。页面里不许直接写颜色值，改颜色只改这个文件。

## 每张截图对应的代码

| 截图 | 是什么 | 主要代码 |
|---|---|---|
| `01-聊天` | 和柯聊天的主界面（顶栏、气泡、Thinking 小心思、输入框、底部三个标签） | `KeApp/Features/Chat/ChatView.swift`、`ChatMessageViews.swift` |
| `02-我们-纪念日弹窗` | 「我们」页的纪念日列表弹窗 | `KeApp/Features/Us/UsPondView.swift` |
| `03-我们-排班月历` | 「我们」页上半：在一起的天数、月历（排班、生理期粉色带、纪念日） | `KeApp/Features/Us/UsPondView.swift`、`UsCalendarFaces.swift` |
| `04-我们-接下来和概览` | 「我们」页下半：接下来的日程卡、本月概览 | `UsPondView.swift` |
| `05-我们-体重月历` `06-我们-体重卡片` | 体重本：月历写斤数；下面是月卡片、折线、记一笔、最近几笔 | `KeApp/Features/Us/WeightBook.swift` |
| `07-我们-出恭` | 出恭本 | `KeApp/Features/Us/PoopBook.swift` |
| `08-柯的-菜单` | 「柯的」页：山茶花转盘菜单 | `KeApp/Features/Play/KeCamelliaView.swift` |
| `09`–`12` 日记 | 日记本四个标签：日记 / 夜里 / 抽屉 / 收藏 | `KeApp/Features/Play/KeDiaryListView.swift`、`DiaryBook.swift`、`KeNightDiary.swift`、`KeDrawerPage.swift` |
| `13-梦` | 柯记的梦 | `KeCamelliaView.swift` 里的梦页 |
| `14-朋友圈` | 朋友圈 | `KeApp/Features/Play/MomentsView.swift` |
| `15-记忆-星河` `16-记忆-星星卡片` | 记忆星河（GPU 画的星空，点星星读一条记忆） | `KeApp/Features/Memories/MemoryNebulaView.swift`、`GalaxyUniverse.swift` |
| `17-记忆-语录` | 语录（收藏柯说的整句话） | `KeApp/Features/Memories/AppQuotesView.swift` |
| `18-记忆-胶片` | 胶片（收藏柯小心思里的一句，夜色胶片卡） | `KeApp/Features/Memories/ThoughtQuotes.swift` |
| `19-塔罗` | 塔罗 | `KeApp/Features/Play/TarotView.swift` |
| `20-转盘` | 转盘 | `KeApp/Features/Play/WheelView.swift` |
| `21-设置` | 设置抽屉（额度卡、模型、主动消息、聊天窗口） | `KeApp/Features/Chat/KeSettingsDrawer.swift`、`KeSettingsPages.swift` |

**药盒没有截图**：它在预览模式下没有示范数据，只会显示"没接上"。代码在 `KeApp/Features/Us/NotebookPages.swift`（`MedsPage`）：顶上一个大按钮「这一格吃了」，下面早上、中午、下班、晚上、睡前竖着排的格子，不显示具体时间。

## 已经定下来、不要改回去的

- **主色是藕粉 `#CBA2AE`**，用在今天、选中、主按钮、爱心上；**奶油粉 `#EDB8C7` 只给提醒和日程卡**。不要绿色、霓虹、深梅色，也不要大面积渐变。
- **「我们」页**：月历不加外框；没有图例；"接下来"用卡片，不用时间线；卡片上写"明天 · 周二"这种相对日子。
- **设置页**：行前面不放图标；顶上是粉色的头像卡，里面两个进度条（本期额度、聊天窗口）。
- **药盒**：不写具体几点几分。
- **记忆星河**：中间是月亮；星星按分类淡淡地着色；新记的记忆用金色流星送进来。
- **夜色只给本来就是夜里的地方**：记忆星河、夜里日记、胶片。

## 怎么交活（重要）

- 现在的开发分支是 **`claude/us-fixes-1125`**。从它新开一个分支再改，比如 `design/药盒-樱花`。**不要直接推 `claude/us-fixes-1125`，也不要推 `claude/tf-trigger`**：推 `claude/tf-trigger` 会触发 TestFlight 打包。
- **不要打 `app-v` 开头的 tag**。
- 你那边没有 Xcode 和模拟器，编译不了。改完推上你的分支就行。佳佳 Mac 上的 Claude 会拉下来编译、在模拟器里截图给她看，没问题再合并、打包。
- 只出设计不写代码也可以：给效果图或色卡，再写清楚改哪一页、哪个地方、用 `KeColor` 里的哪个颜色。
- 这个仓库是**公开**的。不要往里放佳佳的真实聊天、照片、体重、药单这些私人内容。
