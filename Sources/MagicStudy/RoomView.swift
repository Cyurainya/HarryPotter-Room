import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension Color {
    static let gold = Color(red: 0.83, green: 0.67, blue: 0.40)
    static let cream = Color(red: 0.96, green: 0.89, blue: 0.74)
    static let ink = Color(red: 0.25, green: 0.14, blue: 0.07)
    static let wood = Color(red: 0.12, green: 0.085, blue: 0.06)
}
enum RoomSection: String, CaseIterable, Identifiable, Hashable {
    case files = "我的书架", tasks = "羊皮纸待办", focus = "沙漏专注", records = "专注手记", settings = "书房设置"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .files: return "books.vertical"; case .tasks: return "checklist"; case .focus: return "hourglass"; case .records: return "book.closed"; case .settings: return "slider.horizontal.3" }
    }
}
@MainActor final class RoomActions: ObservableObject {
    @Published var section = RoomSection.files
    @Published var taskID: UUID?
    @Published var fileID: UUID?
    @Published var editingDesktop = false
    var showWorkspace: (() -> Void)?
    var enterRoom: (() -> Void)?
    var leaveRoom: (() -> Void)?
    var chooseFiles: (() -> Void)?
    var exportRecords: (() -> Void)?
    func open(_ section: RoomSection, task: UUID? = nil, file: UUID? = nil) {
        self.section = section; taskID = task; fileID = file; showWorkspace?()
    }
}
struct ShelfSlot {
    let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, shelf: Int
    static let all: [ShelfSlot] = {
        let spans: [(CGFloat,CGFloat,CGFloat,CGFloat,Int,CGFloat,Int)] = [
            (13.5,10.5,12.0,7.0,10,0.08,0),(31.8,13.0,6.7,7.4,6,0.07,0),
            (13.5,23.0,16.8,7.2,14,0.035,1),(34.8,24.0,3.8,7.3,3,0.025,1),
            (13.5,34.7,5.2,7.3,4,0.01,2),(23.8,34.9,4.9,7.3,4,0,2),(34.5,35.1,4.0,7.2,3,0,2),
            (13.5,45.2,18.6,8.2,16,-0.02,3),(35.2,45.0,3.3,8.1,3,0,3),
            (13.5,57.0,9.9,8.0,8,-0.02,4),(26.0,56.7,6.0,7.5,5,-0.02,4)]
        return spans.flatMap { x,y,w,h,n,slope,shelf in
            (0..<n).map { i in ShelfSlot(x: (x+CGFloat(i)*w/CGFloat(n))/100, y: (y+CGFloat(i)*w/CGFloat(n)*slope)/100, w: (w/CGFloat(n)-0.08)/100, h: h/100, shelf: shelf) }
        }
    }()
}

struct RoomView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    var desktop = true
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 12
    @State private var targeted = false
    @State private var showMessage = false
    @State private var showTodoBook = false
    @StateObject private var music = WizardMusic()
    private let image = NSImage(contentsOf: RoomAssets.bundle.url(forResource: "room-final", withExtension: "png")!)!
    var body: some View {
        GeometryReader { geometry in
            // Cover the whole window so a display with a different aspect ratio
            // never exposes the wood-colored fallback at either side.
            let scale = max(geometry.size.width / 2528, geometry.size.height / 1680)
            let w = 2528 * scale
            let h = 1680 * scale
            ZStack {
                Color.wood
                artwork(width: w, height: h, onTodoBook: { withAnimation(.easeInOut(duration: 0.3)) { showTodoBook = true } })
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                if let record = store.completion {
                    completionBanner(record)
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.82)
                }
                if showMessage, let message = store.message {
                    Text(message).font(.system(size: 12)).padding(.horizontal, 20).padding(.vertical, 12)
                        .background(Color.wood.opacity(0.96), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.gold.opacity(0.45)))
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.90)
                }
                if showTodoBook {
                    TodoBookView(store: store) {
                        withAnimation(.easeInOut(duration: 0.25)) { showTodoBook = false }
                    }
                    .frame(width: min(980, geometry.size.width * 0.82), height: min(690, geometry.size.height * 0.78))
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                    .zIndex(20)
                }
                CursorArea(enabled: store.data.settings.wand)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .allowsHitTesting(false)
                    .zIndex(30)
            }.frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .preferredColorScheme(.dark)
        .onAppear { music.start() }
        .onChange(of: store.message) { _, value in
            guard value != nil else { return }
            showMessage = true
            Task { try? await Task.sleep(for: .seconds(5)); if store.message == value { showMessage = false; store.message = nil } }
        }
    }
    private func artwork(width w: CGFloat, height h: CGFloat, onTodoBook: @escaping () -> Void) -> some View {
        ZStack(alignment: .topLeading) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: w, height: h).accessibilityHidden(true)
            RoomHotspot(title: "我的书架", subtitle: "点击选择文件，也可以拖入书架", hints: store.data.settings.hints) {
                actions.open(.files)
                actions.chooseFiles?()
            }
                .frame(width: w*0.263, height: h*0.57).position(x: w*0.265, y: h*0.385)
            ForEach(placedBooks, id: \.file.id) { item in
                BookSpine(file: item.file, size: CGSize(width: item.slot.w*w, height: item.slot.h*h)) { store.open(item.file) }
                    .contextMenu { fileMenu(item.file) }
                    .onDrag { NSItemProvider(contentsOf: store.url(for: item.file)) ?? NSItemProvider() }
                    .position(x: (item.slot.x+item.slot.w/2)*w, y: (item.slot.y+item.slot.h/2)*h)
            }
            PaperView(store: store, actions: actions, scale: w/1440, onOpenBook: onTodoBook)
                .frame(width: w*0.160, height: h*0.151).rotationEffect(.degrees(-3)).position(x: w*0.801, y: h*0.237)
            RoomHotspot(title: "翻转沙漏", subtitle: "给眼前的事，一段专注的时间", hints: store.data.settings.hints) { actions.open(.focus) }
                .frame(width: w*0.072, height: h*0.214).position(x: w*0.352, y: h*0.661)
            RoomHotspot(title: "专注手记", subtitle: "每一段投入，都有迹可循", hints: store.data.settings.hints) { actions.open(.records) }
                .frame(width: w*0.23, height: h*0.067).position(x: w*0.510, y: h*0.752)
            RoomHotspot(title: "播放魔法纯音乐", subtitle: music.isPlaying ? "正在播放 · 再点一次暂停" : "点击竖琴开始播放", hints: store.data.settings.hints) { music.toggle() }
                .frame(width: w*0.13, height: h*0.32).position(x: w*0.905, y: h*0.62)
            if music.isPlaying {
                Label("魔法纯音乐", systemImage: "music.note")
                    .font(.system(size: max(11, 13*w/1440), design: .serif))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .foregroundStyle(Color.cream)
                    .background(Color.wood.opacity(0.88), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.gold.opacity(0.45)))
                    .position(x: w*0.86, y: h*0.40)
                    .allowsHitTesting(false)
            }
            if let session = store.data.session {
                RoomTimer(store: store, session: session).frame(width: 205).position(x: w*0.477, y: h*0.61)
            }
            if targeted {
                Hint(title: "松手，让它成为一本书", subtitle: "保存副本，原文件保持原样")
                    .position(x: w*0.28, y: h*0.32).allowsHitTesting(false)
            }
        }
        .frame(width: w, height: h)
        .onDrop(of: [UTType.fileURL.identifier, UTType.url.identifier, UTType.item.identifier], isTargeted: $targeted) { providers, location in
            let y = location.y/h
            let shelf: Int
            if location.x >= w*0.10 && location.x <= w*0.43 {
                shelf = y < 0.21 ? 0 : y < 0.32 ? 1 : y < 0.44 ? 2 : y < 0.55 ? 3 : 4
            } else {
                shelf = 1
                store.message = "文件已收到，会放在书架第二层。"
            }
            Task { let urls = await DropFiles.urls(providers); await store.importFiles(urls, shelf: shelf) }
            return true
        }
    }
    private var placedBooks: [(file: LibraryFile, slot: ShelfSlot)] {
        var used: [Int:Int] = [:], result: [(LibraryFile,ShelfSlot)] = []
        for file in store.data.files {
            let slots = ShelfSlot.all.filter { $0.shelf == file.shelf }, index = used[file.shelf, default: 0]
            if index < slots.count { result.append((file, slots[index])) }
            used[file.shelf] = index+1
        }
        return result
    }
    @ViewBuilder private func fileMenu(_ file: LibraryFile) -> some View {
        Button("打开文件") { store.open(file) }
        Button("在 Finder 中显示") { store.reveal(file) }
        Button("为这本书写待办") { actions.open(.tasks, file: file.id) }
        Menu("移动到书架") { ForEach(0..<5) { i in Button("第 \(i+1) 层") { store.move(file, shelf: i) } } }
        Divider()
        Button("整理藏书…") { actions.open(.files) }
    }
    private func completionBanner(_ record: FocusRecord) -> some View {
        HStack(spacing: 15) {
            Image(systemName: "checkmark.seal").font(.system(size: 28, weight: .light)).foregroundStyle(Color.gold)
            VStack(alignment: .leading, spacing: 6) {
                Text("这一段专注，完成了。 \(record.elapsed.durationText)").font(.system(size: 14, design: .serif))
                Text(record.title).font(.system(size: 11)).lineLimit(1).opacity(0.8)
            }
            if let id = record.taskID, store.data.tasks.contains(where: { $0.id == id && !$0.isDone }) {
                Button("同时完成待办") { store.toggleTask(id); store.completion = nil }.buttonStyle(.bordered)
            }
            Button("查看手记") { actions.open(.records); store.completion = nil }.buttonStyle(.plain)
            Button { store.completion = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).help("关闭提醒")
        }
        .padding(18).background(Color.wood.opacity(0.97), in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.gold.opacity(0.45))).frame(maxWidth: 680)
    }
}
struct Hint: View {
    let title: String, subtitle: String
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 14, design: .serif))
            Text(subtitle).font(.system(size: 10)).foregroundStyle(Color.cream.opacity(0.8))
        }.foregroundStyle(Color.cream).padding(.horizontal, 15).padding(.vertical, 12)
            .background(Color.wood.opacity(0.96), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.gold.opacity(0.4)))
            .fixedSize().allowsHitTesting(false)
    }
}
struct RoomHotspot: View {
    let title: String, subtitle: String, hints: Bool
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 10).fill(Color.gold.opacity(hovered ? 0.07 : 0.001))
                .overlay { if hovered || hints { Hint(title: title, subtitle: subtitle) } }
        }.buttonStyle(.plain).onHover { hovered = $0 }.accessibilityLabel(title).help(title)
    }
}
struct PaperView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    let scale: CGFloat
    var onOpenBook: () -> Void
    @State private var title = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(action: onOpenBook) { Text("今日待办").font(.system(size: max(13, 17*scale), weight: .semibold, design: .serif)).tracking(2) }.buttonStyle(.plain)
                Spacer()
                Text("\(store.data.tasks.filter(\.isDone).count) / \(store.data.tasks.count)").font(.system(size: 10)).monospacedDigit()
            }
            Rectangle().fill(Color.ink.opacity(0.25)).frame(height: 0.5)
            if store.data.tasks.isEmpty {
                Text("今天，想从哪件小事开始？").font(.system(size: max(10, 12*scale), design: .serif)).padding(.top, 6)
            } else {
                ForEach(Array(store.orderedTasks.prefix(3))) { task in
                    HStack(spacing: 6) {
                        Button { store.toggleTask(task.id) } label: { Image(systemName: task.isDone ? "checkmark.square" : "square") }
                            .buttonStyle(.plain).accessibilityLabel((task.isDone ? "恢复待办 " : "完成待办 ")+task.title)
                        Text(task.title).strikethrough(task.isDone).lineLimit(1).opacity(task.isDone ? 0.65 : 1).help(task.title)
                        Spacer(minLength: 0)
                        if !task.isDone { Button { actions.open(.focus, task: task.id) } label: { Image(systemName: "hourglass") }.buttonStyle(.plain).help("专注于「\(task.title)」") }
                    }.font(.system(size: max(10, 12*scale), design: .serif)).frame(minHeight: 18*scale)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                TextField("写下一件想完成的事…", text: $title).textFieldStyle(.plain).onSubmit(add).accessibilityLabel("新待办事项")
                Button(action: add) { Image(systemName: "plus") }.buttonStyle(.plain).help("添加待办").disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.font(.system(size: max(10, 11*scale), design: .serif))
            Rectangle().fill(Color.ink.opacity(0.3)).frame(height: 0.5)
            HStack { Text("一件一件，慢慢完成。"); Spacer(minLength: 0); Button("打开羊皮纸 ↗", action: onOpenBook).buttonStyle(.plain) }.font(.system(size: max(9, 9*scale), design: .serif))
        }
        .padding(.horizontal, max(7, 10*scale)).padding(.vertical, max(8, 10*scale))
        .foregroundStyle(Color.ink).tint(Color.ink).environment(\.colorScheme, .light)
        .background(Color.clear.contentShape(Rectangle()).onTapGesture(perform: onOpenBook))
    }
    private func add() { if store.addTask(title) { title = "" } }
}

struct TodoBookView: View {
    @ObservedObject var store: StudyStore
    var onClose: () -> Void
    @State private var title = ""
    @State private var opened = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.40).ignoresSafeArea().onTapGesture(perform: onClose)
                parchmentScroll
                .padding(12)
                .frame(width: min(980, geometry.size.width * 0.82), height: min(690, geometry.size.height * 0.78))
                .scaleEffect(x: 1, y: opened ? 1 : 0.075, anchor: .top)
                .rotation3DEffect(.degrees(opened ? 0 : -5), axis: (x: 1, y: 0, z: 0), anchor: .top)
                .shadow(color: .black.opacity(0.55), radius: 26, y: 14)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear {
            SoundEffects.shared.playParchmentOpening()
            withAnimation(.spring(response: 0.68, dampingFraction: 0.84).delay(0.05)) { opened = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { inputFocused = true }
        }
    }

    private var parchmentScroll: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                parchmentContent
                parchmentRoll
            }
            parchmentRoll
                .offset(y: -11)
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.88, green: 0.76, blue: 0.53))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.gold.opacity(0.7), lineWidth: 1.2))
    }

    private var parchmentContent: some View {
        VStack(spacing: 0) {
            HStack {
                Label("羊皮纸待办", systemImage: "scroll.fill")
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                Spacer()
                Button("卷起羊皮纸", action: onClose).buttonStyle(.plain)
            }
            .padding(.horizontal, 26).padding(.vertical, 20)

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 13) {
                    Text("待办目录").font(.system(size: 21, weight: .semibold, design: .serif))
                    Text("把今天要完成的事写在羊皮纸上。")
                        .font(.system(size: 12, design: .serif)).opacity(0.72)
                    Divider().overlay(Color.ink.opacity(0.25))
                    if store.data.tasks.isEmpty {
                        Text("这一页还没有字迹。")
                            .font(.system(size: 14, design: .serif)).opacity(0.65).padding(.top, 22)
                    } else {
                        ForEach(store.orderedTasks) { task in
                            HStack(spacing: 10) {
                                Button { store.toggleTask(task.id) } label: {
                                    Image(systemName: task.isDone ? "checkmark.square.fill" : "square")
                                }.buttonStyle(.plain)
                                Text(task.title).strikethrough(task.isDone).lineLimit(2)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 14, design: .serif))
                            .foregroundStyle(task.isDone ? Color.ink.opacity(0.52) : Color.ink)
                        }
                    }
                    Spacer(minLength: 0)
                    Text("已完成 \(store.data.tasks.filter(\.isDone).count) / \(store.data.tasks.count)")
                        .font(.system(size: 11, design: .serif)).opacity(0.62)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Rectangle().fill(Color.ink.opacity(0.28)).frame(width: 1)

                VStack(alignment: .leading, spacing: 16) {
                    Text("写下新的任务").font(.system(size: 21, weight: .semibold, design: .serif))
                    Text("用一句话记下它，按回车或点击羽毛笔。")
                        .font(.system(size: 12, design: .serif)).opacity(0.72)
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(red: 0.96, green: 0.89, blue: 0.72).opacity(0.78))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.ink.opacity(0.28)))
                        TextField("在这里写下今天要完成的事…", text: $title, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 16, design: .serif))
                            .foregroundStyle(Color.ink)
                            .focused($inputFocused)
                            .onSubmit(add)
                            .padding(15)
                    }.frame(height: 118)
                    HStack {
                        Spacer()
                        Button(action: add) {
                            Label("写入羊皮纸", systemImage: "pencil.tip")
                                .font(.system(size: 13, weight: .semibold, design: .serif))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.34, green: 0.18, blue: 0.08))
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Spacer(minLength: 0)
                    Text("每一件小事，都会在这张羊皮纸上留下记录。")
                        .font(.system(size: 12, design: .serif)).italic().opacity(0.72)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(Color.ink)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.92, green: 0.82, blue: 0.62),
                    Color(red: 0.97, green: 0.89, blue: 0.72),
                    Color(red: 0.88, green: 0.75, blue: 0.51)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var parchmentRoll: some View {
        RoundedRectangle(cornerRadius: 11)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.30, green: 0.16, blue: 0.07),
                        Color(red: 0.69, green: 0.45, blue: 0.20),
                        Color(red: 0.39, green: 0.21, blue: 0.09)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(height: 25)
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.gold.opacity(0.72), lineWidth: 1))
            .padding(.horizontal, 14)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
    }

    private func add() {
        if store.addTask(title) {
            title = ""
            inputFocused = true
        }
    }
}

struct BookSpine: View {
    let file: LibraryFile, size: CGSize
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [color.opacity(0.65),color,color.opacity(0.8)],startPoint: .leading,endPoint: .trailing))
                .frame(width: size.width,height: size.height)
                .overlay {
                    VStack { Rectangle().fill(Color.gold.opacity(0.55)).frame(height: 1); Spacer(); Rectangle().fill(Color.gold.opacity(0.55)).frame(height: 1) }.padding(.vertical,6)
                }
                .overlay {
                    Text(file.name).font(.system(size: min(11,size.width*0.65),weight: .medium,design: .serif)).foregroundStyle(Color.cream)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(width: max(16,size.height-19),height: max(10,size.width-2))
                        .rotationEffect(.degrees(-90))
                        .frame(width: size.width,height: size.height)
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.gold.opacity(0.4),lineWidth: 0.5))
                .shadow(color: .black.opacity(0.65),radius: 2,x: 3,y: 3).offset(y: hovered ? -7 : 0)
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(file.name).accessibilityLabel("打开文件 \(file.name)")
    }
    private var color: Color {
        switch file.fileExtension {
        case "pdf": return Color(red: 0.40, green: 0.20, blue: 0.15)
        case "png","jpg","jpeg","heic","webp": return Color(red: 0.20, green: 0.30, blue: 0.23)
        case "txt","md","docx","pages": return Color(red: 0.31, green: 0.22, blue: 0.33)
        case "csv","xlsx","numbers": return Color(red: 0.42, green: 0.31, blue: 0.17)
        default: return Color(red: 0.21, green: 0.26, blue: 0.31)
        }
    }
}
struct RoomTimer: View {
    @ObservedObject var store: StudyStore
    let session: FocusSession
    @State private var confirmEnd = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text(session.isPaused ? "沙漏已暂停" : "专注中").tracking(2); Spacer(); Image(systemName: session.isPaused ? "pause" : "hourglass") }.font(.system(size: 10)).foregroundStyle(Color.gold)
            Text(session.remaining(at: store.now).timerText).font(.system(size: 34, weight: .light, design: .serif)).monospacedDigit()
            Text(session.title).font(.system(size: 12)).lineLimit(1)
            ProgressView(value: min(1,max(0,1-session.remaining(at: store.now)/session.planned))).tint(Color.gold)
            HStack { Button(session.isPaused ? "继续" : "暂停") { store.pause() }; Spacer(); Button("提前结束") { confirmEnd = true } }.buttonStyle(.plain).font(.system(size: 11))
        }.padding(16).foregroundStyle(Color.cream)
            .background(Color.wood.opacity(0.96), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.gold.opacity(0.45)))
            .shadow(color: .black.opacity(0.4), radius: 12, x: 3, y: 6)
            .confirmationDialog("结束本次专注？", isPresented: $confirmEnd) {
                Button("结束并留下记录") { _ = store.finish(early: true) }
                Button("继续专注", role: .cancel) { }
            } message: { Text("已投入的时间会写入手记，待办保持原状态。") }
    }
}
enum DropFiles {
    static func urls(_ providers: [NSItemProvider]) async -> [URL] {
        var result: [URL] = []
        for provider in providers {
            for type in [UTType.fileURL.identifier, UTType.url.identifier] where provider.hasItemConformingToTypeIdentifier(type) {
                let item: NSSecureCoding? = await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: type, options: nil) { value, _ in
                        continuation.resume(returning: value as? NSSecureCoding)
                    }
                }
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let value = item as? URL {
                    url = value
                } else if let value = item as? NSURL {
                    url = value as URL
                } else if let value = item as? NSString {
                    url = URL(string: value as String)
                } else {
                    url = nil
                }
                if let url, url.isFileURL { result.append(url); break }
            }
        }
        return result
    }
}

// SwiftPM resources live in Contents/Resources in a distributable macOS app.
enum RoomAssets {
    static var bundle: Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("MagicStudy_MagicStudy.bundle"),let bundle = Bundle(url: url) { return bundle }
        return Bundle.module
    }
}
