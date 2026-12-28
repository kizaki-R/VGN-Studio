import SwiftUI

struct HintText {
    let title: String
    let body: String
    var advice: String? = nil
    var variants: [AppLanguage: HintText] = [:]

    func localized(_ lang: AppLanguage) -> HintText {
        if let v = variants[lang] { return v }
        return HintText(title: title, body: body, advice: advice)
    }
}

private func makeHint(_ zhHant: (String, String, String), _ zhHans: (String, String, String), _ en: (String, String, String)) -> HintText {
    HintText(
        title: zhHant.0,
        body: zhHant.1,
        advice: zhHant.2.isEmpty ? nil : zhHant.2,
        variants: [
            .zhHant: HintText(title: zhHant.0, body: zhHant.1, advice: zhHant.2.isEmpty ? nil : zhHant.2),
            .zhHans: HintText(title: zhHans.0, body: zhHans.1, advice: zhHans.2.isEmpty ? nil : zhHans.2),
            .en: HintText(title: en.0, body: en.1, advice: en.2.isEmpty ? nil : en.2),
        ]
    )
}

enum Hints {
    static let motionSync = makeHint(
        ("Motion Sync 是什麼？", "讓滑鼠感應器「抓畫面的節奏」跟「傳資料給電腦的節奏」對齊。就像兩個人跳舞踩同一拍，滑起來比較跟手、不會有細微的頓點感。", "一般建議：開著"),
        ("Motion Sync 是什么？", "让鼠标传感器「抓画面的节奏」跟「传数据给电脑的节奏」对齐。就像两个人跳舞踩同一拍，滑起来比较跟手、不会有细微的顿点感。", "一般建议：开着"),
        ("What is Motion Sync?", "Aligns the sensor's update clock with the wireless transmission timing, like two dancers on the same beat. Makes tracking smoother with less micro-stutter.", "Recommendation: ON")
    )
    static let angleCorrection = makeHint(
        ("直線修正（Angle Correction）", "系統覺得你想畫直線時，會偷偷幫你把稍微畫歪的軌跡拉直。聽起來很貼心，但打 FPS 甩槍或微調準心時，它會改掉你的原生手感。", "玩 FPS 建議關掉；畫圖要畫直線可以開"),
        ("直线修正（Angle Correction）", "系统觉得你想画直线时，会偷偷帮你把稍微画歪的轨迹拉直。听起来很贴心，但打 FPS 甩枪或微调准心时，它会改掉你的原生手感。", "玩 FPS 建议关掉；画图要画直线可以开"),
        ("Angle Correction (Angle Snapping)", "The mouse firmware guesses you want a straight line and quietly straightens slightly curved movements. Helpful for drawing, but it alters your raw aim in FPS games.", "FPS games: OFF. Drawing straight lines: ON")
    )
    static let ripple = makeHint(
        ("波紋抑制（Ripple Control）", "把感應器讀到的極細微震動濾掉，讓慢速瞄準時準心不會一直微微發抖。代價是開了之後，小幅移動可能會覺得游標變「鈍」或移不太動。", "一般建議：關著（除非覺得慢瞄手抖很明顯）"),
        ("波纹抑制（Ripple Control）", "把传感器读到的极细微震动滤掉，让慢速瞄准时准心不会一直微微发抖。代价是开了之后，小幅移动可能会觉得游标变「钝」或移不太动。", "一般建议：关着（除非觉得慢瞄手抖很明显）"),
        ("Ripple Control", "Filters out tiny high-frequency jitter so the cursor doesn't micro-shake when moving slowly. The tradeoff is slower movements can feel 'damped' or sticky.", "Recommendation: OFF unless slow aim feels shaky")
    )
    static let fps20k = makeHint(
        ("FPS 20K（高幀率感測模式）", "讓感應器用更高的幀率更新位置，快速甩滑鼠時抓到的路徑更密、更細膩。好處是極限甩槍更準，代價是電池掉電會比較快。", "打競技遊戲、不太在意續航時可以開"),
        ("FPS 20K（高帧率传感模式）", "让传感器用更高的帧率更新位置，快速甩鼠标时抓到的路径更密、更细腻。好处是极限甩枪更准，代价是电池掉电会比较快。", "打竞技游戏、不太在意续航时可以开"),
        ("FPS 20K (High Frame Rate Mode)", "Runs the sensor at a higher internal frame rate, capturing denser motion data during very fast swipes. Helps extreme flicks, but drains battery faster.", "Good for competitive play on USB / short sessions")
    )
    static let angleTuneValue = makeHint(
        ("Angle Tune 角度微調", "有些人握滑鼠本來就會往內斜一點，手往右推時游標其實斜著走。這個數值就是幫你「補正角度」：正數負數代表往左或往右轉幾度。", "先用預設 0；覺得直走會斜再一格一格微調"),
        ("Angle Tune 角度微调", "有些人握鼠标本来就会往内斜一点，手往右推时游标其实斜着走。这个数值就是帮你「补正角度」：正数负数代表往左或往右转几度。", "先用预设 0；觉得直走会斜再一格一格微调"),
        ("Angle Tune (Tilt Adjustment)", "If you naturally hold the mouse slightly rotated, pushing right may move diagonally. This rotates the sensor's coordinate axes to compensate.", "Leave at 0 unless you notice sideways drift")
    )
    static let angleTuneState = makeHint(
        ("要不要套用角度微調？", "這是上面「角度微調」的總開關。關掉的話就回到原廠方向，上面設定的數值會先保留，不會不見。", "設好角度後再開起來用"),
        ("要不要套用角度微调？", "这是上面「角度微调」的总开关。关掉的话就回到原厂方向，上面设定的数值会先保留，不会不见。", "设好角度后再开起来用"),
        ("Enable Angle Tune?", "Master switch for the angle adjustment above. Turning it off restores factory orientation but keeps your angle value saved.", "Turn on after you find your preferred angle")
    )
    static let reportRate = makeHint(
        ("回報率（Polling Rate）", "滑鼠每秒向電腦回報幾次「我現在在哪裡」。1K 就是一秒報 1000 次。數字越高游標越跟手、延遲越低，但也越耗電、越吃電腦 CPU。", "日常／打遊戲選 1K 最均衡；想試極低延遲再上 2K～8K"),
        ("回报率（Polling Rate）", "鼠标每秒向电脑汇报几次「我在哪里」。1K 就是一秒报 1000 次。数字越高游标越跟手、延迟越低，但也越耗电、越吃电脑 CPU。", "日常／打游戏选 1K 最均衡；想试极低延迟再上 2K～8K"),
        ("Polling Rate", "How many times per second the mouse reports its position to the Mac. 1K = 1,000 times/sec. Higher is more responsive and lower-latency, but uses more battery and CPU.", "1K is the sweet spot for most people; try 2K–8K for esports")
    )
    static let lod = makeHint(
        ("LOD（抬升靜默高度）", "滑鼠離桌面多高就停止感應。轉身時常需要把滑鼠抬起來重放的人，設低一點就不怕放下時游標亂飄；設太高則可能輕碰一下還在轉。", "通常 1 mm 最好用；桌面材質特殊再試 2 mm"),
        ("LOD（抬升静默高度）", "鼠标离桌面多高就停止感应。转身时常需要把鼠标抬起来重放的人，设低一点就不怕放下时游标乱飘；设太高则可能轻碰一下还在转。", "通常 1 mm 最好用；桌面材质特殊再试 2 mm"),
        ("LOD (Lift-off Distance)", "The height above the desk where the sensor stops tracking. Lower LOD prevents the cursor from drifting while you reposition the mouse.", "1 mm is usually ideal; try 2 mm on textured pads")
    )
    static let sleep = makeHint(
        ("休眠時間", "滑鼠放著多久都沒碰就進入省電睡眠。睡醒後的第一下會稍微慢半拍才開始動。", "若覺得每次拿起來第一下都卡，就設短一點（30 秒～1 分鐘）"),
        ("休眠时间", "鼠标放着多久都没碰就进入省电睡眠。睡醒后的第一下会稍微慢半拍才开始动。", "若觉得每次拿起来第一下都卡，就设短一点（30 秒～1 分钟）"),
        ("Sleep Timer", "How long the mouse stays idle before entering power-saving sleep. Waking up can cause a tiny delay on the very first movement.", "If the first movement feels laggy, set a shorter timer")
    )
    static let dpiValue = makeHint(
        ("DPI 與段位是什麼？", "DPI 就是滑鼠靈敏度：數字越大，手動一點點游標就跑越遠。這裡設定的每一段會存在滑鼠裡，按滑鼠上的 DPI 鍵就會在這些段位間輪流切換。", "常見配置：800 / 1200 / 1600，再配一段高 DPI 桌面用"),
        ("DPI 与段位是什么？", "DPI 就是鼠标灵敏度：数字越大，手动一点点游标就跑越远。这里设定的每一段会存在鼠标里，按鼠标上的 DPI 键就会在这些段位间轮流切换。", "常见配置：800 / 1200 / 1600，再配一段高 DPI 桌面用"),
        ("DPI & Stages", "DPI is sensitivity: higher numbers move the cursor further for the same hand motion. Each stage is stored on the mouse, and the physical DPI button cycles through enabled stages.", "Typical setup: 800 / 1200 / 1600 plus one high-DPI desktop stage")
    )
    static let dpiStages = makeHint(
        ("啟用段數", "決定你有幾個 DPI 段位可以輪流切換。最多可加到 8 段（原廠常見預設是 6 段）。例如設 3 段，按滑鼠上的 DPI 鍵就只會在這 3 個數字間轉。", "常用 2～3 段就夠；需要更多就按「＋ 新增一組」"),
        ("启用段数", "决定你有几个 DPI 段位可以轮流切换。最多可加到 8 段（原厂常见预设是 6 段）。例如设 3 段，按鼠标上的 DPI 键就只会在这些数字间转。", "常用 2～3 段就够；需要更多就按「＋ 新增一组」"),
        ("Enabled Stages", "How many DPI stages cycle when pressing the DPI button. Hardware supports up to 8 stages (factory setups often use 6). Use Add to grow up to 8.", "2–3 stages for quick switching, up to 8 if you want more")
    )
    static let addStage = makeHint(
        ("新增一組 DPI", "按一下就會新增一組（第 7、第 8 組都可以加），並幫新組帶入合理的 DPI 值跟顏色（不是直接拿空值 36000 頂替），最高到 8 組。", "新增後可以按鉛筆改成你想要的數字"),
        ("新增一组 DPI", "按一下就会新增一组（第 7、第 8 组都可以加），并帮新组带入合理的 DPI 值跟颜色（不是直接拿空值 36000 顶替），最高到 8 组。", "新增后可以按铅笔改成你想要的数字"),
        ("Add a DPI Stage", "Adds a new enabled stage (up to the hardware maximum of 8) and initializes it with a sensible DPI and color instead of leaving unused values like 36000.", "Edit the new stage's exact DPI after adding")
    )
    static let debounce = makeHint(
        ("按鍵去抖（Debounce）", "按一下實體開關時，金屬片會產生幾毫秒的反彈雜訊。去抖就是系統等待雜訊過去的時間。數值太低容易變成一次變兩下連點，太高點擊會覺得慢半拍。", "這個版本唯讀顯示，原廠預設已經很穩"),
        ("按键去抖（Debounce）", "按一下实体开关时，金属片会产生几毫秒的反跳杂讯。去抖就是系统等待杂讯过去的时间。数值太低容易变成一次变两下连点，太高点击会觉得慢半拍。", "这个版本唯读显示，原厂预设已经很稳"),
        ("Click Debounce", "Mechanical switches bounce briefly after contact. Debounce filters that noise. Too low risks double-clicks; too high adds click latency.", "Read-only here; factory setting is already tuned")
    )
    static let hudPin = makeHint(
        ("釘住懸浮窗", "開啟後懸浮提示窗會一直停在螢幕上、不會消失；關掉就恢復跟 HP Professor 一樣「彈出後自動淡出」。", "一般建議關著，讓它自動消失"),
        ("钉住悬浮窗", "开启后悬浮提示窗会一直停在屏幕上、不会消失；关掉就恢复跟 HP Professor 一样「弹出后自动淡出」。", "一般建议关着，让它自动消失"),
        ("Pin HUD Open", "When on, the floating popup stays on screen instead of fading out. Turn off for HP-style auto-fade.", "Leave OFF for normal auto-hiding behavior")
    )
    static let hudAuto = makeHint(
        ("切換 DPI 時自動浮出", "跟 HP Professor 1 的浮動提示完全同款：按滑鼠上的 DPI 鍵時，在游標所在螢幕上方浮出一個黑底圓角小窗，停留 1.5 秒後花 0.4 秒淡出消失。", "預設開啟，推薦開著"),
        ("切换 DPI 时自动浮出", "跟 HP Professor 1 的浮动提示完全同款：按鼠标上的 DPI 键时，在游标所在屏幕上方浮出一个黑底圆角小窗，停留 1.5 秒后花 0.4 秒淡出消失。", "预设开启，推荐开着"),
        ("Auto Popup on DPI Change", "Exact same style as HP Professor 1's floating HUD: pressing the mouse's DPI button shows a dark rounded card near the top of the screen, holds 1.5s, then fades out over 0.4s.", "Recommended ON")
    )
    static let hudPreviewHint = HintText(title: "預覽懸浮窗", body: "馬上用跟 HP Professor 一樣的外觀跟消失時長彈出一次目前 DPI。")

    static let fwOnline = makeHint(
        ("官方線上韌體查詢", "會向 VGN 官方 HUB 的韌體 API 查詢此裝置的韌體包網址。若官方沒有上架線上包，會提示你改用 .bin 檔。", "查不到不代表壞，官方線上包本來就不全"),
        ("官方线上固件查询", "会向 VGN 官方 HUB 的固件 API 查询此设备的固件包网址。若官方没有上架线上包，会提示你改用 .bin 文件。", "查不到不代表坏，官方线上包本来就不全"),
        ("Official Online Firmware Lookup", "Queries VGN's official V HUB API for a firmware package URL. If VGN hasn't published an online package, use a .bin file instead.", "Empty results are normal for some models")
    )
}

final class HintState: ObservableObject {
    @Published var expanded = false
}

struct HintCircle: View {
    enum Style { case popover, inline }

    let hint: HintText
    var lang: AppLanguage = .zhHant
    var style: Style = .popover

    @StateObject private var state = HintState()

    private var resolved: HintText { hint.localized(lang) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                state.expanded.toggle()
            } label: {
                ZStack {
                    Circle()
                        .fill(state.expanded ? Theme.accent.opacity(0.3) : Color.white.opacity(0.07))
                    Circle()
                        .strokeBorder(state.expanded ? Theme.accent : Color.white.opacity(0.26), lineWidth: 1)
                    Text("?")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(state.expanded ? Theme.accent : Theme.textSecondary)
                }
                .frame(width: 16, height: 16)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(resolved.title)

            if case .inline = style, state.expanded {
                inlineCard
            }
        }
        .popover(isPresented: popoverBinding, arrowEdge: .bottom) {
            popoverContent
        }
    }

    private var popoverBinding: Binding<Bool> {
        Binding(
            get: { if case .popover = style { return state.expanded } else { return false } },
            set: { if case .popover = style { state.expanded = $0 } }
        )
    }

    private var popoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(resolved.title)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(resolved.body)
                .font(.system(size: 12.5))
                .lineSpacing(4)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let advice = resolved.advice {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.amber)
                    Text(advice)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.amber.opacity(0.1)))
            }
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .background(Theme.backgroundTop)
        .preferredColorScheme(.dark)
    }

    private var inlineCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(resolved.body)
                .font(.system(size: 11))
                .lineSpacing(3)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let advice = resolved.advice {
                Text("💡 \(advice)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(width: 276, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.accent.opacity(0.2), lineWidth: 1))
    }
}

struct ToggleWithHint: View {
    let title: String
    var subtitle: String? = nil
    let hint: HintText
    @Binding var isOn: Bool
    var lang: AppLanguage = .zhHant
    var compact = false
    var hintStyle: HintCircle.Style = .popover

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Text(title)
                    .font(.system(size: compact ? 12 : 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                HintCircle(hint: hint, lang: lang, style: hintStyle)
                Spacer(minLength: 8)
                Toggle("", isOn: $isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(compact ? .small : .regular)
                    .tint(Theme.mint)
            }
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: compact ? 10 : 11))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
