# cocos-app 能力缺口与完善路线图 (2026-12-16)

> 基线：mbt-typegpu `403b08d`、cocos-app `b9ea3dc`（其后仅文档提交）。
> 配套审计：[CAPABILITY.md](CAPABILITY.md)（能力×后端矩阵的快照）。
> 本文梳理五个方向上还缺什么、为什么缺、下一步做什么；判断均来自实测而非设想。

## 现状速览（已验证）

- **平台**：macOS standalone / embedded、iOS 模拟器嵌入、Web 均已实跑；四种 mx 打包全绿。
- **引擎形态**：cocos2d.mbt 以组件方式嵌入我们的 UI 宿主（菜单页 → Start → canvas 挂载），引擎只管
  Director/RenderPlan，宿主管窗口/时钟/生命周期；`GpuCore` 一份提交代码驱动原生与浏览器。
- **TypeGPU/WebGPU 路线**：已相当完整——schema（布局/打包/f16/矩阵/对齐装饰）、189 条 std 注册表、
  vertex/fragment/compute 入口（location/builtin/interpolate 属性）、生成器（标记/箭头函数/对象字面量/点分
  externals）、WGSL 降级（经 naga 全量校验）、declare 声明层、pipeline 推理层、CPU simulate。
  12 格 Shader Gallery（含 compute Game of Life）实时运行中。

## 1. 平台适配

判断：**问题不大**。`opraying/caps-native` 已有全平台能力驱动（CapsAndroid / CapsWindows /
CapsLinux / CapsIos / CapsMacos / CapsWeb…），`opraying/ui-native` 已有 UiAndroid / UiWinUI3 /
UiGtk / UiUIKit 等宿主。缺的不是平台支持，而是 **cocos-app 自己的游戏 host 桥接层**（照 UiCore 模式逐平台补）：

| 项 | 现状 | 下一步 | 量级 |
|---|---|---|---|
| Android 游戏 host | 未建（caps-native 的 Android 驱动与 ui-native 的 UiAndroid 都在） | 新建 UiGameHostAndroid：surface 挂载、生命周期、输入转发 | 中 |
| Windows host | 未建（UiWinUI3 在） | 同上模式 | 中 |
| Linux host | 未建（UiGtk 在） | 同上模式 | 中 |
| iOS 真机 | 仅模拟器；签名、安全区、性能未验 | 真机跑通签名安装 + 安全区/方向验证 | 小–中 |
| Web | 已通（mx web + Chrome 61fps） | — | — |
| 表面 resize | 已修（`gpu_surface_size` 读真实 drawableSize，960 设计首帧 resize 不再毒化提交） | 执行器 staged 路径的可疑行为仍在 mbt-webgpu 侧登记 | — |

## 2. 引擎交互（引擎作为组件的协调问题）

现状：UiCore 的 attach/rebind、displaylink 驱动 `frame_with` 固定步进、`AudioDriver` trait 先例、
macOS 键盘靠 host 级事件 monitor 兜底。缺口集中在"协调"而非"功能"：

- **时钟调度**：三套时钟并存（displaylink 帧钟、Director fixed-step 累加器、音频 pump），没有
  统一时钟源；occlusion 时 displaylink 暂停导致游戏时间冻结（行为是否符合预期需要产品定义，
  目前是副作用不是设计）；dt 上限 clamp 0.25s 防螺旋死亡的边界在大卡顿帧下的表现未测；
  前后台切换（app 挂起/恢复）时 director 的 pause/resume 没有宿主信号串联。
- **能力传递**：仅 `AudioDriver` 走 trait 注入；caps 的 GameServices / Gamepad / Haptics / Db /
  Updater 等还没有进入引擎的束。需要一个 GameCaps 束（照 AudioDriver 模式：trait + 宿主实现 +
  attach 注入/detach 收回），会话重绑时能力句柄要保留（已有 rebind 先例）。
- **输入路由**：键盘靠 monitor hack（画布不保持 first-responder 是已知问题），焦点模型不完整；
  手柄（caps Gamepad）未接；多点触摸/手势未系统验证；IME 输入（改名/聊天类玩法）无路径。
- **生命周期**：窗口 resize/方向变化已走 `sync_size`，但没有测试锁定行为；内存压力、系统中断
  （来电）等宿主信号未串到引擎；安全区 iOS 已垫，Android 手势条/挖孔未验。

## 3. 内容管线

两边都还差不少，但 TypeGPU/WebGPU 这条线已经做了大头（生成→降级→注册→分发）。其余缺口：

- **编辑器**：完全没有（见第 4 节的形态裁决）。序列化格式是前置条件——现在所有场景都是代码手搭。
- **资产打包**：无图集打包器、无纹理压缩（ASTC/ETC2）、无音频 bank/流式播放、无 asset bundle
  与分发（Updater cap 已有契约但未接）。
- **热重载**：shader/代码/数据全缺，迭代必须重启——这是日常开发最痛的点之一，建议与编辑器 MVP 一起做。
- **字体管线**：系统字体已通，但字体族选择未生效（family 参数被 rasterizer 忽略）、BMFont 导入
  路径未验、CJK/emoji 回退链未验。
- **本地化**：字符串表与多语言切换无机制（文本渲染本身具备，缺管线）。

## 4. 玩法层面

现状：actions/tweens/协程、CPU 粒子、序列帧动画、compute 已通。缺口：

- **物理（T0#1）**：仍是各 demo 手写碰撞。轻量 impulse 求解器（圆/AABB，冲量+摩擦+碰撞回调）
  数天量级，是"能做出像样的玩法循环"的最小门槛，建议优先于骨骼。
- **骨骼动画（T0#2）**：只有序列帧 + 程序动画；spine 类运行时移植是明确选项，但成本与收益要结合品类定。
- **GPU 粒子**：compute 通道已实证（GoL/波方程），粒子系统（发射器→积分→渲染）是顺手活，值得补。
- **寻路/AI**：网格 A* 自研量小；状态机/行为树无现成件。
- **手感系统**：镜头震动、hit-stop、慢动作等 juiciness 层无现成件（tween 可拼，但无统一策略）。
- **存档与平台服务**：存档走 caps Db、排行榜/成就走 GameServices（契约已有，差接线，见第 2 节）。

## 5. 复杂场景与规模

现状：全部验证场景都是小场景（12 格 gallery、fireworks、tile world、widgets）。

- **规模压测缺席**：万级 sprite、粒子风暴、长时运行的内存增长都没有数据。结构化批处理理论上占优，
  但纹理驻留、bind group/pipeline 缓存、arena 句柄都没有上限与回收策略的验证。
- **移动 GPU 未验**：桌面 GPU 的结论不能外推到手机 tile-based 架构；带宽敏感的写法（storage
  乒乓、stencil 变体数量、每帧 uniforms 上传）需要真机数据。
- **大地图**：tilemap 剔除已有（core），但流式加载/分块常驻策略、深层级场景图遍历成本未测。
- **长时稳定**：generational handle 的耗尽边界、缓存无界增长等长稳问题没有回归场。

## 方向裁决：引擎适合做什么游戏

结合已验能力（2D、确定性 fixed-step、强文本/UI、Tiled、compute shader、跨端发行）与生态现成件
（caps 的 Iap/Analytics/Share/GameServices）：

- **最适合**：小游戏/超休闲（短会话、触摸优先，与微信/抖音分发和 caps 变现链路直接对齐）、
  解谜/棋牌/卡牌/策略类（确定性利好回放与锁步，文本/UI 正中需求）、教育亲子互动应用
  （系统字体、嵌入式壳、触摸）。
- **补一块即成立**：2D 平台跳跃/跑酷（待轻量物理）、炮塔防守（待网格寻路；批处理是强项）。
- **不适合**：3D、重物理动作、开放世界、主机级大作——引擎维度不支持，也别用编辑器投入去硬撑。

编辑器据此定形态：**不做大而全的通用编辑器**，先做服务于上述品类的最小闭环——场景序列化 +
节点树 inspector + tilemap 绘制器（直接读写已通的 Tiled JSON）+ shader 预览（Gallery 即预览区）+
热重载。编辑器本身就是 caps 的消费者（Fs 存工程、Db 存设置、Hotkeys），与嵌入式游戏壳同形态。

## 优先级建议

1. **Android host**（平台闭环；caps-native 的 Android 驱动可顺带接入验证）
2. **轻量物理** + 一个可玩 demo（玩法可信度的最低门槛）
3. **GameCaps 束**（GameServices/Db/Gamepad/Haptics 接线，照 AudioDriver 模式）
4. **编辑器 MVP**（序列化先行，围绕 tilemap 与 UI 布局两个高频场景）
5. **真机性能验证**（iPhone + Android 各一台，压测场景与发热/功耗）
6. **骨骼动画评估**（spine 运行时移植成本 vs 序列帧上限）

## 风险登记

- 上游 cocos2d.mbt 单人维护（v0.0.1 高频提交）；我们在 vendor 上有增量补丁
  （`Material.shader`/`Image.shader` 等），同步上游需重打——建议建立补丁队列而非散落在文档里。
- mbt-webgpu 执行器的 staged-present 路径仍可疑（root cause 在其区域/blit 缓存），
  当前靠 host 尺寸真实化规避；若未来出现真正尺寸不匹配的宿主需复查。
- 字体族选择、真机音频听感、签名/公证实测仍是空白，多在发行前夜爆发。
