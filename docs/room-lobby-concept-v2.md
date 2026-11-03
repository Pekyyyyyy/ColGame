# ColGame 备战大厅概念方案

评审稿 · PC 横屏 · 离线与局域网房间

打开离线房间，玩家第一眼能认出自己和三个 AI。想给哪一位换动物，就点场上的角色或头顶名牌。大厅始终显示同场成员，对局采用个人对抗规则。

## 参考画面与取舍

| 实机画面观察 | ColGame 的设计选择 |
| --- | --- |
| 烽火地带三人组队时，一名干员靠前，两名在侧后方。头顶名牌对应各自的身体，三人共享场景和地面。 [三人大厅实机画面](https://p3-pc-sign.douyinpic.com/obj/tos-cn-p-0015/oc7BQePxOAf7GywgH2nIArCEfBOLgcngT98m6Z?from=876277922&lk3s=343af0a2&x-expires=2090062800&x-signature=snO0704PYLYHXO27IN%2FptDmsCDY%3D) | 将构图扩成四席。首屏让本人靠前，另外三只分布在两侧，错开脚底位置和名牌高度。保留工程里的动物轮廓和朝向。 |
| PC 早期版本的备战主页使用顶部导航，准备入口在右下角。Garena 的烽火地带指南也把准备操作与后续选择步骤分开。 [PC 实机流程](https://www.shacknews.com/article/140917/how-to-play-tactical-turmoil-delta-force-hawk-ops) · [Garena 模式指南](https://deltaforce.garena.com/en/news/system/RMDWVM) | 把准备或开局固定在右下角。把动物选择放进点选席位后才展开的侧面板，让中央区域留给成员。四人站位、右侧配置和 AI 权限均为本项目设计。 |

## 图 1 · 离线四人大厅

![四只动物共享一个场景。野猪是房主，狗、兔子和猴子分别是三个 AI。](media/lobby-concept-v2/01-lobby.png)

按房间顺序分配默认动物。01 号房主使用野猪，02 号 AI 1 使用狗，03 号 AI 2 使用兔子，04 号 AI 3 使用猴子。编号表示席位顺序，画面位置按构图排列。名牌显示身份与准备状态，脚环标出当前焦点。「04 / 08」表示房间容量，「已就绪 4 / 4」按当前实际成员计算。「峡谷前哨」是本稿的大厅布景名。

## 图 2 · 给 AI 1 换角色

![配置 AI 1 时保留四个站位。02 号席位正在预览兔子，右侧标出原先分配的狗。](media/lobby-concept-v2/02-edit-ai.png)

1. 房主点击狗或「02 · AI 1」名牌。四个站位向左收拢，右侧显示「配置 AI 1」和当前角色「狗」。
2. 点「兔子」后，只有 02 号席位变成兔子。03 号席位继续使用自己的兔子。动物可以重复，名牌和脚环用于区分成员。「待机」和「走动」在这个站位预览，两侧动物保持面向场内。
3. 点「应用到 AI 1」，收到房间确认后收起面板，回到四人大厅。点「取消」、关闭面板或按 Esc，则恢复成狗。重新进入大厅时，键盘焦点回到刚编辑的名牌。

## 图 3 · UI 结构树

![备战大厅由同屏场景、常驻界面、侧面板、反馈与确认四层组成。](media/lobby-concept-v2/03-ui-tree.png)

以下是拟建的 Godot 节点层级。主体和名牌共用一个席位组件，右侧面板可以改变舞台可用宽度。

```text
RoomLobby (Control)
├─ RallyStage (Control)
│  ├─ Backdrop (TextureRect)                    全屏营地背景
│  └─ MemberSlots (Control)                     当前页最多显示四名成员
│     └─ MemberSlot ×4 (Control，可复用场景)
│        ├─ FootRing (Control)                  选中或键盘聚焦
│        ├─ ActorArt (AnimatedSprite2D)          动物、基础动作、水平朝向
│        ├─ HitTarget (Button)                  动物点击区
│        └─ Nameplate (Button)                  与动物点击区共用激活事件
│           └─ Labels (VBoxContainer)           席位号、名字、身份、准备状态
├─ LobbyHUD (Control)
│  ├─ TopBar (HBoxContainer)                    大厅、成员管理、房间规则、人数
│  ├─ RoomContext (VBoxContainer)               场景名、模式与胜利条件
│  ├─ MemberPager (HBoxContainer)               1–4 / 5–8，按需显示
│  └─ CommandBar (HBoxContainer)
│     ├─ RoomActions (HBoxContainer)            退出房间、添加 AI
│     └─ ReadyActions (VBoxContainer)           全房就绪人数、准备或进入对局
├─ OverlayHost (Control)                        同时只打开一个侧面板
│  ├─ CharacterDrawer (PanelContainer)
│  │  └─ Content (VBoxContainer)
│  │     ├─ MemberHeader (HBoxContainer)        目标成员、当前角色、关闭
│  │     ├─ AnimalChoices (GridContainer)       两列动物，区分已分配和预览中
│  │     ├─ MotionPreview (HBoxContainer)       待机、走动
│  │     ├─ ChangeSummary (Label)               例如「狗 → 兔子」
│  │     └─ EditActions (HBoxContainer)         取消、应用到目标成员
│  ├─ MembersDrawer (PanelContainer)            全部成员、增减 AI、定位席位
│  └─ RulesDrawer (PanelContainer)              查看规则，房主可修改
└─ FeedbackLayer (Control)
   ├─ Notice (Label)                            全房等待或成员变化提示
   └─ ConfirmLeave (ConfirmationDialog)         确认退出房间
```

## 交互约定

| 情况 | 大厅反馈 |
| --- | --- |
| 离线房主或局域网房主 | 可以给自己和 AI 选动物。成员管理里可以增减 AI，房间最多 8 席，离线至少保留 1 个 AI。 |
| 普通玩家 | 只可更换自己的动物。确认换角后回到未准备，右下角可重新准备。其他成员的名牌仅显示状态。 |
| 超过 4 名成员 | 显示席位翻页。成员管理列出全房成员，点击某一行定位到其所在页。就绪总数覆盖两页，另页有人未准备也会阻止开局。 |
| 点击候选动物 | 本地保留目标成员 ID 和候选动物，仅更新目标的舞台表现。点「应用」才向房间提交。面板打开期间，开局按钮暂停接收输入。 |
| 编辑过程中成员变化 | 按成员 ID 跟踪目标，列表重排后仍编辑同一人。目标离开则清掉预览并关闭面板；切换面板也丢弃尚未应用的候选。 |
| 开局 | 房主看到「进入对局」，普通玩家看到「准备」或「取消准备」。等待成员时显示未就绪者，开始条件沿用房间权威状态。 |

第一阶段用离线四人房验收。从四只动物同屏开始，走完「点 AI 1 → 预览兔子的待机或走动 → 取消恢复狗 → 再次选择并应用 → 进入对局」。侧面板复用房间已有的角色编号，正式对局读取同一份已确认分配。成员管理和规则的完整展开样式留待下一阶段细化。

工程对照：[房间会话与权限](../scripts/network/session.gd) · [现有房间面板](../scripts/ui/room_board.gd) · [正式对局与预览共用的动物资源](../resources/animal_lineup.tres)。
