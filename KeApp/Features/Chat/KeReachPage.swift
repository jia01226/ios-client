import SwiftUI

// 12-12 她：「我想自己能改柯主动找我的时间」「我是有班表的」——
// 柯怎么找我（三种）、她划的时段、一天最多几次、她的班几点到几点、上班时柯怎么办。
// 都存在 /api/ke/settings；服务器 proactive.her_reach_gate 照着拦。

struct KeReachPage: View {
    @ObservedObject var store: KeWindowStore

    /// 服务器默认的班（proactive.SHIFT_SPANS），她没改过就显示这些
    static let defaultShifts: [(String, [String])] = [
        ("早班", ["08:30-14:45"]),
        ("副班", ["14:45-21:00"]),
        ("正常班", ["08:30-12:00", "14:00-17:30"]),
        ("开会", ["08:30-12:00"]),
    ]

    static let modes: [(String, String)] = [
        ("mixed", "我划范围，柯在里面看情况"),
        ("ke", "柯自己决定"),
        ("slots", "只在我挑的时段"),
    ]

    static let atWorkChoices: [(String, String)] = [
        ("quiet", "不找我"), ("soft", "轻轻说一句"), ("normal", "照常"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let settings = store.settings {
                form(settings)
            } else if let error = store.settingsError {
                KeDrawerHint(error)
                Button("再试一次") { Task { await store.loadSettings() } }
                    .buttonStyle(KeDrawerButtonStyle())
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读…")
                }
                .font(KeFont.body(12))
                .foregroundStyle(KeColor.inkSoft)
            }
        }
        .task { await store.loadSettings() }
    }

    @ViewBuilder
    private func form(_ settings: KeProactiveSettings) -> some View {
        ForEach(Self.modes, id: \.0) { mode in
            let on = settings.reachMode == mode.0
            Button {
                store.change(\.reachMode, to: mode.0, key: "reach_mode", wire: mode.0)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: on ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(on ? KeColor.accent : KeColor.line)
                    Text(mode.1)
                        .font(KeFont.body(15, on ? .semibold : .regular))
                        .foregroundStyle(KeColor.ink)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }

        if settings.reachMode != "ke" {
            label("可以找我的时段")
            ForEach(Array(settings.slots.enumerated()), id: \.offset) { index, slot in
                slotRow(index, slot)
            }
            Button {
                var next = settings.slots
                next.append(KeReachSlot(name: "时段", span: "19:00-22:30", on: true))
                saveSlots(next)
            } label: {
                Text("＋ 加一个时段")
                    .font(KeFont.body(15))
                    .foregroundStyle(KeColor.accentText)
                    .frame(minHeight: 40)
            }
            .buttonStyle(.plain)
        }

        label("一天最多")
        HStack(spacing: 8) {
            ForEach([0, 3, 5, 8], id: \.self) { n in
                chip(n == 0 ? "不限" : "\(n) 次", on: settings.dailyMax == n) {
                    store.change(\.dailyMax, to: n, key: "daily_max", wire: n)
                }
            }
        }

        label("我的班")
        ForEach(Self.defaultShifts, id: \.0) { shift in
            shiftRow(shift.0, spans: settings.shiftHours[shift.0] ?? shift.1, settings: settings)
        }

        label("上班的时候柯")
        HStack(spacing: 8) {
            ForEach(Self.atWorkChoices, id: \.0) { choice in
                chip(choice.1, on: settings.atWork == choice.0) {
                    store.change(\.atWork, to: choice.0, key: "at_work", wire: choice.0)
                }
            }
        }

        if store.isSavingSettings {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("正在存…")
            }
            .font(KeFont.body(12))
            .foregroundStyle(KeColor.inkSoft)
            .padding(.top, 16)
        } else if let error = store.settingsError {
            Text("没存上：\(error)")
                .font(KeFont.body(12))
                .foregroundStyle(Ink.negative)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(KeFont.body(12))
            .tracking(1)
            .foregroundStyle(KeColor.inkSoft)
            .padding(.top, 24).padding(.bottom, 4)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(KeFont.body(13, on ? .semibold : .regular))
                .foregroundStyle(on ? KeColor.buttonText : KeColor.accentText)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(on ? KeColor.accent : KeColor.accentSoft))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: 时段

    private func slotRow(_ index: Int, _ slot: KeReachSlot) -> some View {
        HStack(spacing: 8) {
            spanPickers(slot.span) { span in
                updateSlot(index) { $0.span = span }
            }
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(
                get: { slot.on },
                set: { on in updateSlot(index) { $0.on = on } }
            ))
            .labelsHidden()
            .tint(KeColor.accent)
        }
        .frame(minHeight: 44)
        .contextMenu {
            Button("删掉这个时段", role: .destructive) {
                guard var next = store.settings?.slots, next.indices.contains(index) else { return }
                next.remove(at: index)
                saveSlots(next)
            }
        }
    }

    private func updateSlot(_ index: Int, _ edit: (inout KeReachSlot) -> Void) {
        guard var next = store.settings?.slots, next.indices.contains(index) else { return }
        edit(&next[index])
        saveSlots(next)
    }

    private func saveSlots(_ slots: [KeReachSlot]) {
        store.change(\.slots, to: slots, key: "slots", wire: slots.map(\.wire))
    }

    // MARK: 班

    private func shiftRow(_ name: String, spans: [String], settings: KeProactiveSettings) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(name)
                .font(KeFont.body(15))
                .foregroundStyle(KeColor.ink)
                .frame(width: 56, alignment: .leading)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(spans.enumerated()), id: \.offset) { i, span in
                    spanPickers(span) { newSpan in
                        var hours = store.settings?.shiftHours ?? settings.shiftHours
                        var list = hours[name] ?? spans
                        guard list.indices.contains(i) else { return }
                        list[i] = newSpan
                        hours[name] = list
                        store.change(\.shiftHours, to: hours, key: "shift_hours", wire: hours)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: 「08:30-10:00」⇄ 两个时间选择

    private func spanPickers(_ span: String, onChange: @escaping (String) -> Void) -> some View {
        let range = KeQuietRange(span) ?? KeQuietRange(startMinutes: 8 * 60 + 30, endMinutes: 10 * 60)
        return HStack(spacing: 4) {
            DatePicker("开始", selection: clock(range, start: true, onChange: onChange), displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text("–").font(KeFont.body(13)).foregroundStyle(KeColor.inkSoft)
            DatePicker("结束", selection: clock(range, start: false, onChange: onChange), displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .tint(KeColor.accent)
    }

    private func clock(_ range: KeQuietRange, start: Bool, onChange: @escaping (String) -> Void) -> Binding<Date> {
        Binding(
            get: {
                let minutes = start ? range.startMinutes : range.endMinutes
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                var next = range
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                if start { next.startMinutes = minutes } else { next.endMinutes = minutes }
                onChange(next.text)
            }
        )
    }
}
