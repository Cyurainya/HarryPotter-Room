import SwiftUI

struct TodoBookView: View {
    @ObservedObject var store: StudyStore
    var onClose: () -> Void
    @State private var editing: UUID?
    @State private var editedTitle = ""
    @FocusState private var editFocus: UUID?
    @State private var offset = 0
    @State private var drafts: [Date: String] = [:]
    @State private var completedOpen = false
    @State private var yesterdayOpen = false
    @State private var olderOpen = false
    @State private var inking = Set<UUID>()
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var date: Date { store.day(offset) }
    private var title: String { drafts[date] ?? "" }
    private var entries: [Todo] { store.tasks(on: date) }
    private var completed: [Todo] { entries.filter { $0.isDone && !inking.contains($0.id) } }
    @FocusState private var inputFocused: Bool
    private let wine = Color(red: 0.43, green: 0.075, blue: 0.045)

    var body: some View {
        VStack(spacing: 6) {
            header
            ZStack {
                tasks.id(date)
                    .transition(reduced ? .opacity : .asymmetric(
                        insertion: .modifier(active: PageTurn(angle: forward ? 30 : -30), identity: PageTurn(angle: 0)),
                        removal: .modifier(active: PageTurn(angle: forward ? -30 : 30), identity: PageTurn(angle: 0))))
            }.clipped()
            if offset < 0 {
                Button("回到今天") { select(0) }.buttonStyle(.plain).frame(height: 52)
            } else {
                compose
            }
        }
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { inputFocused = false })
        .foregroundStyle(Color(red: 0.14, green: 0.055, blue: 0.015)).tint(wine)
        .environment(\.colorScheme, .light)
        .onAppear {
            if store.data.settings.sound { SoundEffects.shared.playParchmentOpening() }
            inputFocused = true
        }
        .onChange(of: store.today) { old, _ in
            if offset == 0, let draft = drafts.removeValue(forKey: old), !draft.isEmpty {
                drafts[store.today] = [draft, drafts[store.today] ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            }
            select(0)
        }
        .onExitCommand(perform: cancelOrClose)
    }

    private func cancelOrClose() {
        if editing != nil { editing = nil } else { onClose() }
    }

    private func select(_ next: Int) {
        editing = nil
        forward = next > offset
        completedOpen = false
        yesterdayOpen = false
        olderOpen = false
        withAnimation(.easeInOut(duration: reduced ? 0.1 : 0.32)) { offset = next }
        inputFocused = next >= 0
    }

    private var header: some View {
        VStack(spacing: 4) {
            HStack {
                ForEach(-1...1, id: \.self) { index in
                    Button { select(index) } label: {
                        Text(["昨天", "今天", "明天"][index+1])
                            .font(.custom("STKaiti", size: index == offset ? 25 : 18))
                            .foregroundStyle(index == offset ? wine : Color.ink)
                            .frame(width: 58, height: 34)
                            .overlay(alignment: .bottom) {
                                if index == offset { Capsule().fill(wine).frame(width: 42, height: 1.5) }
                            }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(index == offset ? .isSelected : [])
                }
                Spacer()
                Text(date, format: .dateTime.month().day().weekday())
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                Text("\(entries.filter(\.isDone).count) / \(entries.count)").monospacedDigit().padding(.leading, 6)
                Spacer()
                Button(action: cancelOrClose) {
                    Label(editing == nil ? "收起" : "取消编辑", systemImage: "xmark").padding(8).contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }.font(.system(size: 14, design: .serif))
            HStack { rule; Text("✦").foregroundStyle(wine); rule }
        }
    }

    private var rule: some View { Rectangle().fill(Color.ink.opacity(0.64)).frame(height: 0.7) }

    private var tasks: some View {
        let pending = entries.filter { !$0.isDone || inking.contains($0.id) }
        let yesterday = store.day(-1)
        let moved = offset < 0 ? store.data.tasks.filter { $0.previousDays?.contains(date) == true } : []
        return ScrollView {
            VStack(spacing: 0) {
                if pending.isEmpty && moved.isEmpty {
                    Text(entries.isEmpty ? ["昨天没有安排待办", "今天想完成什么？", "提前写下明天的计划"][offset+1] : "✦  全部完成")
                        .padding(.vertical, 16).foregroundStyle(Color.ink)
                }
                ForEach(pending) { task in
                    if offset < 0 { carryRow(task) } else { row(task) }
                }
                if offset < 0 {
                    ForEach(moved) { task in
                        HStack { Text(task.title); Spacer(); Text("已顺延").font(.caption) }
                            .foregroundStyle(Color.ink.opacity(0.72)).padding(.vertical, 9)
                    }
                }
                if offset == 0 {
                    carryGroup("昨日未完成", items: store.overdue.filter { $0.day == yesterday }, open: $yesterdayOpen)
                    carryGroup("往日未完成", items: store.overdue.filter { $0.day < yesterday }, open: $olderOpen)
                }
                if !completed.isEmpty {
                    disclosure("已完成 · \(completed.count) 件", open: $completedOpen)
                    if completedOpen {
                        ForEach(completed) { task in
                            if offset < 0 {
                                Text(task.title).strikethrough().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                            } else { row(task) }
                        }
                    }
                }
            }.font(.system(size: 17, weight: .medium, design: .serif))
                .padding(.horizontal, 5)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func disclosure(_ label: String, open: Binding<Bool>) -> some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { open.wrappedValue.toggle() } } label: {
            HStack {
                Image(systemName: open.wrappedValue ? "chevron.down" : "chevron.right").font(.caption)
                Text(label)
                Spacer()
            }.padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color.ink)
    }

    @ViewBuilder private func carryGroup(_ label: String, items: [Todo], open: Binding<Bool>) -> some View {
        if !items.isEmpty {
            HStack {
                disclosure("\(label) · \(items.count) 件", open: open)
                Button("全部移至今天") { store.carryToToday(items) }.buttonStyle(.plain).foregroundStyle(wine).font(.callout)
            }
            if open.wrappedValue { ForEach(items) { carryRow($0) } }
            rule.opacity(0.55)
        }
    }

    private func carryRow(_ task: Todo) -> some View {
        HStack {
            Text(task.title)
            Spacer()
            Button("移至今天") { store.carryToToday([task]) }
                .buttonStyle(.plain).foregroundStyle(wine).font(.callout).fixedSize()
        }.padding(.vertical, 9)
    }

    private func row(_ task: Todo) -> some View {
        VStack(spacing: 0) {
            if editing == task.id {
                HStack(spacing: 12) {
                    TextField("待办内容", text: $editedTitle)
                        .textFieldStyle(.plain).focused($editFocus, equals: task.id)
                        .onSubmit { saveEdit(task) }
                        .onAppear { editFocus = task.id }
                    Button("取消") { editing = nil }
                    Button("保存") { saveEdit(task) }
                        .foregroundStyle(wine)
                        .disabled(editedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.buttonStyle(.plain).padding(.vertical, 9)
            } else {
                HStack(spacing: 8) {
                    Button {
                        if !task.isDone && !reduced {
                            inking.insert(task.id)
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(530))
                                withAnimation(.easeOut(duration: 0.18)) { _ = inking.remove(task.id) }
                            }
                        }
                        store.toggleTask(task.id)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(wine).contentTransition(.symbolEffect(.replace))
                            Text(task.title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                .overlay {
                                    Capsule().fill(wine).frame(height: 1.4)
                                        .scaleEffect(x: task.isDone ? 1 : 0, anchor: .leading)
                                        .animation(reduced ? nil : .easeOut(duration: 0.38), value: task.isDone)
                                }.opacity(task.isDone ? 0.65 : 1)
                            Spacer(minLength: 0)
                        }.padding(.vertical, 9).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(inking.contains(task.id))
                        .accessibilityLabel((task.isDone ? "恢复待办 " : "完成待办 ")+task.title)
                    if offset == 0 {
                        Button {
                            editedTitle = task.title
                            editing = task.id
                        } label: {
                            Image(systemName: "pencil").foregroundStyle(wine)
                                .frame(width: 32, height: 32).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("编辑" + task.title)
                            .disabled(inking.contains(task.id))
                    }
                }
            }
            rule.opacity(0.55)
        }
    }

    private func saveEdit(_ task: Todo) {
        if store.editTask(task, title: editedTitle) { editing = nil }
    }

    private var compose: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                TextField("", text: Binding(get: { title }, set: { drafts[date] = $0 }))
                    .background(alignment: .leading) {
                        if title.isEmpty { Text("写下新待办，按回车添加").foregroundStyle(Color.black.opacity(0.76)).allowsHitTesting(false) }
                    }
                    .textFieldStyle(.plain).font(.system(size: 16, design: .serif))
                    .focused($inputFocused).onSubmit(add).frame(height: 36)
                    .accessibilityLabel("新待办")
                rule
            }.contentShape(Rectangle()).onTapGesture { inputFocused = true }
            Button(action: add) {
                Text("写入").font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(Color.cream)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(wine.gradient).shadow(color: .black.opacity(0.5), radius: 2, y: 3))
                    .overlay(Circle().stroke(Color.gold.opacity(0.8), lineWidth: 1).padding(6))
                    .overlay(Circle().stroke(.black.opacity(0.4), lineWidth: 2).padding(4))
                    .contentShape(Circle())
            }.buttonStyle(.plain).help("写入羊皮纸")
        }
    }

    private func add() {
        if store.addTask(title, on: date) { drafts[date] = "" }
        inputFocused = true
    }
}

private struct PageTurn: ViewModifier {
    let angle: Double
    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0),
                                 anchor: .center, perspective: 0.6)
            .offset(x: CGFloat(angle) * 2).opacity(angle == 0 ? 1 : 0)
    }
}
