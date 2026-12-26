import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct WorkspaceView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    var body: some View {
        NavigationSplitView {
            List(RoomSection.allCases, selection: $actions.section) { section in
                Label(section.rawValue, systemImage: section.symbol).tag(section).padding(.vertical, 5)
            }.listStyle(.sidebar).navigationSplitViewColumnWidth(min: 165, ideal: 180, max: 220)
                .safeAreaInset(edge: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("保存在这台 Mac", systemImage: "internaldrive").font(.caption)
                        Text("一件一件，慢慢完成。").font(.system(.caption, design: .serif)).foregroundStyle(.secondary)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                }
        } detail: {
            Group {
                switch actions.section {
                case .files: LibraryView(store: store, actions: actions)
                case .tasks: TodoListView(store: store, actions: actions)
                case .focus: FocusView(store: store, actions: actions)
                case .records: HistoryView(store: store, actions: actions)
                case .settings: RoomSettingsView(store: store, actions: actions)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).navigationTitle(actions.section.rawValue)
        }.tint(Color.gold).preferredColorScheme(.dark).frame(minWidth: 800, minHeight: 560)
    }
}
struct Heading: View {
    let title: String, subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 27, design: .serif))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
struct LibraryView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    @State private var search = ""
    @State private var targeted = false
    @State private var removing: LibraryFile?
    private var files: [LibraryFile] { store.data.files.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                Heading(title: "我的书架", subtitle: "\(store.data.files.count) 本藏书 · 文件也有自己的位置。")
                Spacer()
                Button("文件入架", systemImage: "plus") { actions.chooseFiles?() }.buttonStyle(.borderedProminent).disabled(store.importing)
            }
            TextField("查找书名…", text: $search).textFieldStyle(.roundedBorder).accessibilityLabel("搜索书架文件")
            if store.importing { ProgressView("正在保存文件副本…").progressViewStyle(.linear) }
            if files.isEmpty {
                ContentUnavailableView(search.isEmpty ? "书架等着你的第一本书" : "没有找到这本书", systemImage: "books.vertical", description: Text(search.isEmpty ? "拖入文件，或点击「文件入架」。" : "试试其他文件名。"))
            } else {
                List(files) { file in
                    HStack(spacing: 13) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: store.url(for: file).path)).resizable().frame(width: 32, height: 32)
                        Button { store.open(file) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(file.name).font(.system(size: 13)).lineLimit(1)
                                Text("\(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)) · 第 \(file.shelf+1) 层 · \(file.addedAt.formatted(.dateTime.month().day()))").font(.system(size: 10)).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).help("用默认应用打开书架副本")
                        Menu {
                            Button("打开文件") { store.open(file) }
                            Button("在 Finder 中显示") { store.reveal(file) }
                            Button("为这本书写待办") { actions.open(.tasks, file: file.id) }
                            Menu("移动到书架") { ForEach(0..<5) { i in Button("第 \(i+1) 层") { store.move(file, shelf: i) } } }
                            Divider()
                            Button("从书架移除…", role: .destructive) { removing = file }
                        } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).frame(width: 24).help("文件操作")
                    }.padding(.vertical, 7)
                }.listStyle(.inset).scrollContentBackground(.hidden)
            }
            Text("入架会保存独立副本，原文件保持不变。每层空位有限，更多藏书始终可在此列表中查找，也可移动到其他层。")
                .font(.system(size: 11)).foregroundStyle(.secondary).lineSpacing(4)
        }.padding(28)
        .overlay { if targeted { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.gold, style: StrokeStyle(lineWidth: 2, dash: [7])).padding(12).allowsHitTesting(false) } }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted) { providers in
            Task { let urls = await DropFiles.urls(providers); await store.importFiles(urls) }; return true
        }
        .confirmationDialog("从书架移除「\(removing?.name ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("将书架副本移到废纸篓", role: .destructive) { if let file = removing { store.remove(file) }; removing = nil }
            Button("取消", role: .cancel) { removing = nil }
        } message: { Text("原文件不受影响，关联的待办仍会保留。") }
    }
}
struct TodoListView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    @State private var title = ""
    @State private var editing: Todo?
    @State private var editedTitle = ""
    @State private var removing: Todo?
    @State private var showCompleted = true
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Heading(title: "羊皮纸待办", subtitle: "把想做的事写下来，再给它一段专注的时间。")
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField("写下一件想完成的事…", text: $title).textFieldStyle(.roundedBorder).onSubmit(add).accessibilityLabel("新待办")
                    Button("写入羊皮纸", action: add).buttonStyle(.borderedProminent).disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let id = actions.fileID, let file = store.data.files.first(where: { $0.id == id }) {
                    HStack { Label(file.name, systemImage: "paperclip").lineLimit(1); Button { actions.fileID = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).help("取消关联") }.font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("\(store.data.tasks.filter { !$0.isDone }.count) 件待办 · \(store.data.tasks.filter(\.isDone).count) 件已完成").font(.caption).foregroundStyle(.secondary)
                Spacer(); Toggle("显示已完成", isOn: $showCompleted).toggleStyle(.checkbox).font(.caption)
            }
            if store.data.tasks.isEmpty {
                ContentUnavailableView("羊皮纸还是空白的", systemImage: "square.and.pencil", description: Text("从一件小事开始，就很好。"))
            } else {
                List(store.orderedTasks.filter { showCompleted || !$0.isDone }) { task in
                    HStack(spacing: 12) {
                        Button { store.toggleTask(task.id) } label: { Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle").font(.system(size: 18)).foregroundStyle(task.isDone ? Color.gold : .secondary) }
                            .buttonStyle(.plain).accessibilityLabel((task.isDone ? "恢复待办 " : "完成待办 ")+task.title)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(task.title).strikethrough(task.isDone).foregroundStyle(task.isDone ? .secondary : .primary).font(.system(size: 14)).textSelection(.enabled)
                            if let id = task.fileID, let file = store.data.files.first(where: { $0.id == id }) {
                                Button { store.open(file) } label: { Label(file.name, systemImage: "paperclip").lineLimit(1) }.buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        if !task.isDone { Button("专注", systemImage: "hourglass") { actions.open(.focus, task: task.id) }.controlSize(.small) }
                        Menu {
                            Button("修改内容…") { editedTitle = task.title; editing = task }
                            Button(task.isDone ? "标为未完成" : "标为已完成") { store.toggleTask(task.id) }
                            Divider(); Button("删除待办…", role: .destructive) { removing = task }
                        } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 24)
                    }.padding(.vertical, 9)
                }.listStyle(.inset).scrollContentBackground(.hidden)
            }
            Spacer(minLength: 0)
        }.padding(28)
        .sheet(item: $editing) { task in
            VStack(alignment: .leading, spacing: 20) {
                Text("修改待办").font(.title2)
                TextField("待办内容", text: $editedTitle).textFieldStyle(.roundedBorder).frame(width: 380)
                HStack {
                    Spacer(); Button("取消") { editing = nil }.keyboardShortcut(.cancelAction)
                    Button("保存") { store.editTask(task, title: editedTitle); editing = nil }.keyboardShortcut(.defaultAction).disabled(editedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.padding(28)
        }
        .confirmationDialog("删除「\(removing?.title ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("删除待办", role: .destructive) { if let task = removing { store.deleteTask(task.id) }; removing = nil }
            Button("取消", role: .cancel) { removing = nil }
        } message: { Text("过去的专注记录仍会保留。") }
    }
    private func add() { if store.addTask(title, fileID: actions.fileID) { title = ""; actions.fileID = nil } }
}
struct FocusView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    @State private var minutes = 25
    @State private var confirmEnd = false
    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            Heading(title: "翻转沙漏", subtitle: "接下来的时间，只做眼前这一件事。")
            if let session = store.data.session {
                VStack(alignment: .leading, spacing: 20) {
                    Text(session.isPaused ? "沙漏已暂停" : "专注中").font(.system(size: 12)).foregroundStyle(Color.gold)
                    Text(session.remaining(at: store.now).timerText).font(.system(size: 64, weight: .light, design: .serif)).monospacedDigit()
                    Text(session.title).font(.system(size: 19, design: .serif)).textSelection(.enabled)
                    ProgressView(value: min(1,max(0,1-session.remaining(at: store.now)/session.planned))).tint(Color.gold)
                    HStack(spacing: 14) {
                        Button(session.isPaused ? "继续专注" : "暂停一下") { store.pause() }.buttonStyle(.borderedProminent)
                        Button("提前结束…") { confirmEnd = true }; Spacer(); Button("回到书房") { actions.enterRoom?() }
                    }
                }.padding(.top, 15)
                Text("切换应用、锁屏或睡眠期间，仍按实际时间计算。暂停后，时间会停在这里。").font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(5)
            } else {
                Form {
                    Picker("专注于", selection: $actions.taskID) {
                        Text("自由专注").tag(nil as UUID?)
                        ForEach(store.data.tasks.filter { !$0.isDone }) { task in Text(task.title).tag(task.id as UUID?) }
                    }
                    Picker("时长", selection: $minutes) { Text("25 分钟").tag(25); Text("45 分钟").tag(45); Text("60 分钟").tag(60) }.pickerStyle(.segmented)
                    HStack { Text("自定义时长"); Spacer(); TextField("分钟", value: $minutes, format: .number).frame(width: 60).textFieldStyle(.roundedBorder).accessibilityLabel("专注分钟数"); Text("分钟"); Stepper("", value: $minutes, in: 1...120).labelsHidden() }
                }.formStyle(.grouped).frame(height: 205)
                Button("开始专注", systemImage: "hourglass") { if store.start(minutes: minutes, taskID: actions.taskID) { actions.enterRoom?() } }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                Text("结束后自动写入手记，待办由你亲自勾选。退出应用后再次打开，会按原定结束时间补记。应用未运行时无法发出提醒。").font(.system(size: 12)).foregroundStyle(.secondary).lineSpacing(5)
            }
            Spacer()
        }.padding(30)
        .confirmationDialog("结束本次专注？", isPresented: $confirmEnd) {
            Button("结束并留下记录") { _ = store.finish(early: true); actions.section = .records }
            Button("继续专注", role: .cancel) { }
        } message: { Text("已投入的时间会保存到手记，待办保持原状态。") }
    }
}
struct HistoryView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                Heading(title: "专注手记", subtitle: "每一段认真投入的时间，都值得留下。")
                Spacer(); Button("导出…", systemImage: "square.and.arrow.up") { actions.exportRecords?() }.disabled(store.data.records.isEmpty)
            }
            HStack(spacing: 30) {
                Label("今天 \(Int(store.todayRecords.reduce(0) { $0+$1.elapsed }/60)) 分钟", systemImage: "clock")
                Label("完成 \(store.todayRecords.filter(\.completed).count) 次", systemImage: "checkmark.seal")
            }.font(.system(size: 13)).foregroundStyle(Color.gold).padding(.vertical, 8)
            if let record = store.completion, let id = record.taskID, store.data.tasks.contains(where: { $0.id == id && !$0.isDone }) {
                HStack {
                    Label("刚刚完成「\(record.title)」", systemImage: "checkmark.circle").lineLimit(1)
                    Spacer(); Button("同时完成待办") { store.toggleTask(id); store.completion = nil }.controlSize(.small)
                }.font(.caption).padding(12).background(Color.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            }
            if store.data.records.isEmpty {
                ContentUnavailableView("手记的第一页，留给下一次专注", systemImage: "book.closed", description: Text("轻点书房的沙漏，开始一段安静时光。"))
            } else {
                List(store.data.records) { record in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: record.completed ? "checkmark.seal" : "clock").font(.system(size: 20, weight: .light)).foregroundStyle(Color.gold).frame(width: 26)
                        VStack(alignment: .leading, spacing: 7) {
                            Text(record.title).font(.system(size: 14)).textSelection(.enabled)
                            Text(record.endedAt.formatted(.dateTime.year().month().day().hour().minute())).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 7) {
                            Text(record.elapsed.durationText).font(.system(size: 13)).foregroundStyle(Color.gold)
                            Text(record.completed ? "已完成" : "提前结束").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 9)
                }.listStyle(.inset).scrollContentBackground(.hidden)
            }
            Spacer(minLength: 0)
        }.padding(28)
    }
}
struct RoomSettingsView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Heading(title: "书房设置", subtitle: "让这里成为你习惯的样子。")
            Form {
                Section("房间") {
                    Toggle("魔法棒鼠标", isOn: Binding(get: { store.data.settings.wand }, set: { value in store.settings { $0.wand = value } }))
                    Text("仅在书房区域使用魔法棒，输入文字时保留系统光标。").font(.caption).foregroundStyle(.secondary)
                    Toggle("显示互动位置", isOn: Binding(get: { store.data.settings.hints }, set: { value in store.settings { $0.hints = value } }))
                    Toggle("专注完成时播放系统提示音", isOn: Binding(get: { store.data.settings.sound }, set: { value in store.settings { $0.sound = value } }))
                }
                Section("本机数据") {
                    Button("在 Finder 中显示数据目录") { NSWorkspace.shared.open(store.directory) }
                    Text("文件以独立副本保存。待办、计时状态与记录写入本机 JSON 文件，不上传。请保留原文件并备份重要记录。").font(.caption).foregroundStyle(.secondary)
                    Button("导出待办与专注记录…") { actions.exportRecords?() }
                }
                Section("桌面使用") {
                    Text("主显示器的桌面层显示房间，其他应用照常在上方显示。点击菜单栏星光图标的「进入书房」可以将房间暂时带到前面，编辑后点击「回到桌面」。").font(.system(size: 12)).foregroundStyle(.secondary)
                    Text("未设置开机自启，不修改系统壁纸。退出应用即恢复原有桌面。").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped)
        }.padding(28)
    }
}
