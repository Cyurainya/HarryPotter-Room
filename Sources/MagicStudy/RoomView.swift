import SwiftUI
import ImageIO
import AppKit
import UniformTypeIdentifiers

extension Color {
    static let gold = Color(red: 0.83, green: 0.67, blue: 0.40)
    static let cream = Color(red: 0.96, green: 0.89, blue: 0.74)
    static let ink = Color(red: 0.25, green: 0.14, blue: 0.07)
    static let wood = Color(red: 0.12, green: 0.085, blue: 0.06)
}
enum RoomSection: String, CaseIterable, Identifiable, Hashable {
    case files = "我的书架", tasks = "羊皮纸待办", records = "专注手记", settings = "书房设置"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .files: return "books.vertical"; case .tasks: return "checklist"; case .records: return "book.closed"; case .settings: return "slider.horizontal.3" }
    }
}
@MainActor final class RoomActions: ObservableObject {
    @Published var section = RoomSection.files
    @Published var fileID: UUID?
    @Published var editingDesktop = false
    @Published var fireFiles: [HearthFile] = []
    @Published var overFire = false
    @Published var targetShelf: Int?
    var pasteFiles: (([URL]) -> Void)?
    weak var wand: WandCursorView?
    var showWorkspace: (() -> Void)?
    var enterRoom: (() -> Void)?
    var leaveRoom: (() -> Void)?
    var exportRecords: (() -> Void)?
    func open(_ section: RoomSection, file: UUID? = nil) {
        self.section = section; fileID = file; showWorkspace?()
    }
}
struct RoomView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    var desktop = true
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 12
    @State private var inscription: SpellInscription?
    @GestureState private var draggedBook: (id: UUID, position: CGPoint, delta: CGSize)?
    @State private var burnedAt: Date?
    @State private var circleCount = 0
    @State private var page: RoomPage? = {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("--snapshot") else { return nil }
        if args.contains("manual") { return .manual }
        if args.contains("telescope") { return .telescope }
        return nil
    }()
    @State private var thunder: Date?
    @State private var levitation: Date?
    @State private var shower: Date?
    @AppStorage("room.nightSky") private var sky = NightSky.clear
    @State private var showMessage = false
    @State private var showTodoBook = ProcessInfo.processInfo.arguments.contains("--snapshot") && ProcessInfo.processInfo.arguments.contains("parchment")
    @State private var shelfPages: [Int: Int] = [:]
    @StateObject private var music = WizardMusic()
    @StateObject private var desktopFiles = DesktopFiles()
    private static let todoBoard = NSImage(contentsOf: RoomAssets.bundle.url(forResource: "todo-board", withExtension: "png", subdirectory: "Resources")!)!
    private let image = RoomBackdrop.illustration
    var body: some View {
        GeometryReader { geometry in
            // Cover the whole window so a display with a different aspect ratio
            // never exposes the wood-colored fallback at either side.
            let scale = max(geometry.size.width / 2528, geometry.size.height / 1680)
            let w = 2528 * scale
            let h = 1680 * scale
            ZStack {
                Color.wood
                artwork(width: w, height: h, onTodoBook: { actions.enterRoom?(); withAnimation(.easeOut(duration: 0.22)) { showTodoBook = true } })
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                    .allowsHitTesting(!showTodoBook)
                if desktop {
                    // Reserve the harp below the scroll view, even when the desktop is full.
                    let shelfHeight = max(108, geometry.size.height/2 - h*0.10 - topInset - 16)
                    DesktopFilesView(urls: desktopFiles.urls)
                        .frame(width: 108, height: shelfHeight)
                        .position(x: geometry.size.width - 58, y: topInset + 8 + shelfHeight/2)
                }
                if !showTodoBook, let record = store.completion {
                    owlPost(record, size: geometry.size, scale: scale).id(record.id)
                }
                if !showTodoBook, showMessage, let message = store.message {
                    Text(message).font(.system(size: 12)).padding(.horizontal, 20).padding(.vertical, 12)
                        .background(Color.wood.opacity(0.96), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.gold.opacity(0.45)))
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.90)
                }
                if let page {
                    RoomReader(page:page, close:{ self.page = nil }, records:{
                        self.page = nil
                        actions.open(.records)
                    }).zIndex(19)
                }
                if showTodoBook {
                    // Visible paper occupies x 339...1107, y 260...766 in the transparent PNG.
                    let paperScale = min(1, geometry.size.width * 0.92 / 769, geometry.size.height * 0.88 / 507)
                    Color.black.opacity(0.56).contentShape(Rectangle())
                        .onTapGesture { withAnimation { showTodoBook = false } }
                    TodoBookView(store: store) {
                        withAnimation(.easeInOut(duration: 0.25)) { showTodoBook = false }
                    }
                    .frame(width: 620 * paperScale, height: 390 * paperScale)
                    .frame(width: 769 * paperScale, height: 507 * paperScale)
                    .background {
                        Image(nsImage: Self.todoBoard).resizable().interpolation(.high)
                            .frame(width: 1444 * paperScale, height: 960 * paperScale)
                            .offset(x: -1.5 * paperScale, y: -33.5 * paperScale)
                            .shadow(color: .black.opacity(0.7), radius: 22, y: 10)
                            .allowsHitTesting(false)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(20)
                }
                if !actions.fireFiles.isEmpty {
                    Color.black.opacity(0.56).onTapGesture { actions.fireFiles = [] }.zIndex(40)
                    HearthConfirmation(files: actions.fireFiles, paper: Self.todoBoard,
                                       cancel: { actions.fireFiles = [] }, confirm: burn)
                        .zIndex(41)
                }
                if let inscription, !showTodoBook {
                    SpellLettering(spell: inscription)
                        .id(inscription.id)
                        .position(x: geometry.size.width/2, y: geometry.size.height*0.28)
                        .allowsHitTesting(false)
                        .task {
                            do { try await Task.sleep(for: .seconds(2.2)) } catch { return }
                            if self.inscription?.id == inscription.id { self.inscription = nil }
                        }
                }
            }.frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .overlay(alignment: .bottom) {
            InlineFileError(store: store)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if desktop {
                desktopFiles.start()
                actions.pasteFiles = { [weak desktopFiles, weak store] urls in
                    guard let desktopFiles, let store else { return }
                    desktopFiles.paste(urls, store: store)
                }
            }
        }
        .onChange(of: store.data.settings.wand, initial: true) { _, enabled in
            actions.wand?.enabled = enabled
        }
        .onChange(of: page != nil || showTodoBook || !actions.fireFiles.isEmpty, initial: true) { _, open in
            if open { inscription = nil }
            actions.wand?.castSpell = open ? nil : performSpell
        }
        .onChange(of: store.importing) { _, importing in
            if !importing, desktop { desktopFiles.refresh() }
        }
        .onChange(of: store.message) { _, value in
            guard value != nil else { return }
            showMessage = true
            Task { try? await Task.sleep(for: .seconds(5)); if store.message == value { showMessage = false; store.message = nil } }
        }
    }
    private func burn() {
        let files = actions.fireFiles
        actions.fireFiles = []
        let count = store.trashConfirmed(files)
        guard count > 0 else { return }
        desktopFiles.refresh()
        let start = Date()
        burnedAt = start
        announce("已移入废纸篓 · \(count) 件")
        Task {
            try? await Task.sleep(for: .seconds(1.7))
            if burnedAt == start { burnedAt = nil }
        }
    }

    private func announce(_ text: String) {
        inscription = SpellInscription(text: text)
    }

    private func performSpell(_ spell: WandSpell?) {
        switch spell {
        case nil: announce("未识别 · 点击桌上的魔法手册查看手势")
        case .lightning:
            thunder = Date()
            if store.data.settings.sound { SoundEffects.shared.playThunder() }
            announce("雷霆咒")
        case .infinity:
            let start = Date()
            levitation = start
            announce("悬浮咒")
            Task {
                try? await Task.sleep(for:.seconds(3))
                if levitation == start { levitation = nil }
            }
        case .triangle: sky = sky.next
        case .circle: circleCount += 1
        case .star:
            announce("召唤流星雨")
            let start = Date()
            shower = start
            Task {
                try? await Task.sleep(for: .seconds(4))
                if shower == start { shower = nil }
            }
        }
    }

    private func artwork(width w: CGFloat, height h: CGFloat, onTodoBook: @escaping () -> Void) -> some View {
        let size = CGSize(width:w,height:h)
        let aimed = draggedBook.map { ShelfLayout.isFire($0.position, artwork:size) } ?? false
        return ZStack(alignment: .topLeading) {
            RoomBackdrop(image:image).frame(width: w, height: h).accessibilityHidden(true)
                .contextMenu {
                    if desktop {
                        Button("粘贴到桌面", systemImage: "doc.on.clipboard") {
                            desktopFiles.paste(DesktopPaste.files(from: .general), store: store)
                        }
                    }
                }
            RoomObjects(image: image, hints: store.data.settings.hints, circleCount: circleCount, sky: $sky, shower: shower, announce: announce)
                .frame(width: 1264, height: 840)
                .scaleEffect(w / 1264)
                .position(x: w / 2, y: h / 2)
            if let thunder {
                ThunderLight().id(thunder).scaleEffect(w/1264).position(x:w/2,y:h/2)
                    .allowsHitTesting(false).zIndex(11)
                    .task {
                        try? await Task.sleep(for:.seconds(1.5))
                        if self.thunder == thunder { self.thunder = nil }
                    }
            }
            if aimed || actions.overFire || burnedAt != nil {
                HearthMagic(start: (aimed || actions.overFire) ? nil : burnedAt)
                    .frame(width:250,height:250).scaleEffect(w/1264)
                    .position(x:w*1080/1264,y:h*478/840).allowsHitTesting(false)
            }
            if let targetShelf = actions.targetShelf, let tier = ShelfLayout.roomTiers.first(where: { $0.index == targetShelf }) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.gold.opacity(0.10))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.gold.opacity(0.8), lineWidth: 1.5))
                    .frame(width: w * 720 / 2528, height: h * 168 / 1680)
                    .position(x: w * 720 / 2528, y: h * (tier.bottomY - 84) / 1680)
                    .allowsHitTesting(false)
            }
            if placedBooks.isEmpty {
                ForEach(0..<3) { i in
                    Image(systemName:"book.closed.fill").resizable().foregroundStyle(Color.gold)
                        .frame(width:w*0.03,height:h*0.066)
                        .modifier(Levitation(active:levitation != nil,distance:h*0.047))
                        .opacity(levitation == nil ? 0 : 0.88)
                        .animation(.easeInOut(duration:0.65),value:levitation != nil)
                        .position(x:w*(0.19+CGFloat(i)*0.09),y:h*(i == 1 ? 0.36 : 0.46))
                        .allowsHitTesting(false)
                }
            }
            ForEach(placedBooks, id: \.file.id) { item in
                ShelfBookCover(file: item.file,
                               size: CGSize(width: item.slot.width*w, height: item.slot.height*h),
                               rotation: item.rotation) {
                    store.open(item.file)
                }
                    .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)))
                    .modifier(Levitation(active:levitation != nil, distance:h*(0.036+0.017*item.slot.x*5)))
                    .contextMenu { fileMenu(item.file) }
                    .highPriorityGesture(bookDrag(item.file, size: size))
                    .offset(draggedBook?.id == item.file.id ? draggedBook?.delta ?? .zero : .zero)
                    .zIndex(draggedBook?.id == item.file.id ? 10 : 0)
                    .position(x: (item.slot.x+item.slot.width/2)*w,
                              y: (item.slot.y+item.slot.height/2)*h)
            }
            ForEach(ShelfLayout.roomTiers, id: \.index) { tier in
                let count = ShelfLayout.roomPageCount(files: store.data.files, shelf: tier.index)
                if count > 1 {
                    ShelfPageControl(page: (shelfPages[tier.index] ?? 0) % count,
                                     pageCount: count,
                                     scale: w / ShelfLayout.imageWidth,
                                     onPrevious: { shelfPages[tier.index] = max(0, (shelfPages[tier.index] ?? 0) - 1) },
                                     onNext: { shelfPages[tier.index] = ((shelfPages[tier.index] ?? 0) + 1) % count })
                        .position(x: w * (1048 / ShelfLayout.imageWidth),
                                  y: h * ((tier.bottomY - 25) / ShelfLayout.imageHeight))
                }
            }
            Group {
                PaperView(store: store, actions: actions, scale: w/1440, onOpenBook: onTodoBook)
                    .frame(width: w*0.129, height: h*0.139)
                    .rotationEffect(.degrees(-3)).position(x: w*1328/1536, y: h*255/1024)
            }
            if store.data.session == nil {
                RoomHotspot(title: "开始 25 分钟专注", subtitle: "右键选择时长或待办", hints: store.data.settings.hints) {
                    store.start(minutes: 25)
                }
                .frame(width: w*0.058, height: h*0.17)
                .contextMenu {
                    durations(task: nil)
                    ForEach(store.orderedTasks.filter { !$0.isDone }) { task in
                        Menu(task.title) { durations(task: task.id) }
                    }
                }
                .position(x: w*0.509, y: h*0.661)
            }
            RoomHotspot(title:"观星镜", subtitle:"查看星座", hints:store.data.settings.hints) {
                actions.enterRoom?()
                page = .telescope
            }
            .frame(width:w*0.091,height:h*0.112).position(x:w*0.287,y:h*0.652)
            RoomHotspot(title:"魔法手册", subtitle:"查看咒语与书房奇物", hints:store.data.settings.hints) {
                actions.enterRoom?()
                if store.data.settings.sound { SoundEffects.shared.playParchmentOpening() }
                page = .manual
            }
                .frame(width: w*0.220, height: h*0.090).position(x: w*0.650, y: h*0.741)
            RoomHotspot(title: music.isPlaying ? "暂停音乐" : "播放魔法纯音乐", subtitle: music.isPlaying ? "正在播放 · 再点一次暂停" : "点击竖琴开始播放", hints: store.data.settings.hints) { if !music.toggle() { store.message = "竖琴无法播放，请检查音频文件和输出设备。" } }
                .frame(width: w*0.062, height: h*0.385).position(x: w*0.969, y: h*0.619)
            if let session = store.data.session {
                HourglassGlass(session: session)
                    .frame(width: 224, height: 224)
                    .scaleEffect(w / 2528)
                    .position(x: w*782/1536, y: h*677/1024)
                    .allowsHitTesting(false)
                RoomHotspot(title: session.isPaused ? "继续专注" : "暂停专注", subtitle: session.title, hints: false) {
                    store.pause()
                }
                .frame(width: w*0.058, height: h*0.17)
                .position(x: w*0.509, y: h*0.661)
                RoomTimer(store: store, session: session).position(x: w*0.509, y: h*0.785)
            }
        }
        .frame(width: w, height: h)
        .coordinateSpace(name: "roomArtwork")
        .animation(.easeOut(duration: 0.35), value: store.data.files)
        .onChange(of: store.data.files) { previous, current in
            for file in current where !previous.contains(file) {
                let tier = ShelfLayout.visibleTier(forLegacyShelf: file.shelf)
                if let capacity = ShelfLayout.roomTiers.first(where: { $0.index == tier })?.slots.count,
                   let index = current.filter({ ShelfLayout.visibleTier(forLegacyShelf: $0.shelf) == tier }).firstIndex(where: { $0.id == file.id }) {
                    shelfPages[tier] = index / capacity
                }
            }
        }
    }
    private func bookDrag(_ file: LibraryFile, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("roomArtwork"))
            .updating($draggedBook) { value, state, _ in
                state = (file.id, value.location, value.translation)
            }
            .onEnded { value in
                guard !store.importing, actions.fireFiles.isEmpty else { return }
                let p = value.location
                if ShelfLayout.isFire(p, artwork: size) {
                    offerToFire(file)
                } else if let shelf = ShelfLayout.shelf(at: p.x / size.width, y: p.y / size.height),
                          shelf != file.shelf {
                    store.move(file, shelf: shelf)
                }
            }
    }

    private func offerToFire(_ file: LibraryFile) {
        do {
            let items = try store.hearthFiles([store.url(for: file)])
            guard items.first?.bookID == file.id else { throw CocoaError(.fileNoSuchFile) }
            actions.fireFiles = items
        } catch { store.error = "无法读取书架文件 · " + file.name }
    }

    @ViewBuilder private func durations(task: UUID?) -> some View {
        ForEach([25,45,60], id: \.self) { minutes in
            Button("\(minutes) 分钟") { store.start(minutes: minutes, taskID: task) }
        }
        Menu("自定义时长") {
            ForEach(0..<10, id: \.self) { group in
                let first = group*12+1
                Menu("\(first)–\(first+11) 分钟") {
                    ForEach(first..<(first+12), id: \.self) { minutes in
                        Button("\(minutes) 分钟") { store.start(minutes: minutes, taskID: task) }
                    }
                }
            }
        }
    }
    private var placedBooks: [ShelfBookPlacement] {
        ShelfLayout.roomPlacements(files: store.data.files, pages: shelfPages)
    }
    @ViewBuilder private func fileMenu(_ file: LibraryFile) -> some View {
        Button("打开文件") { store.open(file) }
        Button("在 Finder 中显示") { store.reveal(file) }
        Button("为这本书写待办") { actions.open(.tasks, file: file.id) }
        Menu("移动到书架") { ForEach(0..<4) { i in Button("第 \(i+1) 层") { store.move(file, shelf: i) } } }
        Divider()
        Button("移出书架并放回桌面", systemImage: "desktopcomputer") {
            Task { await store.returnToDesktop(file, desktop: desktopFiles.directory) }
        }.disabled(store.importing)
        Button("送入壁炉…", systemImage: "flame") { offerToFire(file) }
            .disabled(store.importing)
        Button("整理藏书…") { actions.open(.files) }
    }
    private func owlPost(_ record: FocusRecord, size: CGSize, scale: CGFloat) -> some View {
        var complete: (() -> Void)?
        if let id = record.taskID, store.data.tasks.contains(where: { $0.id == id && !$0.isDone }) {
            complete = {
                store.toggleTask(id)
                store.completion = nil
            }
        }
        return OwlPost(record: record,
                       origin: CGPoint(x:size.width/2+8*scale, y:size.height/2-102*scale),
                       destination: CGPoint(x:size.width/2,y:min(size.height*0.73,size.height-bottomInset-135)),
                       paper: Self.todoBoard, complete: complete,
                       records: { actions.open(.records); store.completion = nil },
                       dismiss: { store.completion = nil })
    }
}
struct RoomHotspot: View {
    let title: String, subtitle: String, hints: Bool
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            Rectangle()
                .fill(EllipticalGradient(colors: [Color.gold, .clear], center: .center,
                                         startRadiusFraction: 0, endRadiusFraction: 0.5))
                .opacity(hovered ? 0.22 : (hints ? 0.12 : 0.001))
                .animation(.easeOut(duration: 0.18), value: hovered)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}
struct PaperView: View {
    @ObservedObject var store: StudyStore
    @ObservedObject var actions: RoomActions
    let scale: CGFloat
    var onOpenBook: () -> Void
    @State private var title = ""
    var body: some View {
        let today = store.tasks(on: store.today)
        let pending = today.filter { !$0.isDone }
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(action: onOpenBook) { Text("今日待办").font(.system(size: max(13, 17*scale), weight: .semibold, design: .serif)).tracking(2) }.buttonStyle(.plain)
                Spacer()
                Text("\(today.count - pending.count) / \(today.count)").font(.system(size: 10)).monospacedDigit()
            }
            Rectangle().fill(Color.ink.opacity(0.25)).frame(height: 0.5)
            if pending.isEmpty {
                Text(today.isEmpty ? "今天，想从哪件小事开始？" : "✦ 今日待办已全部完成").font(.system(size: max(10, 12*scale), design: .serif)).padding(.top, 6)
            } else {
                ForEach(Array(pending.prefix(3))) { task in
                    HStack(spacing: 6) {
                        Button { store.toggleTask(task.id) } label: { Image(systemName: task.isDone ? "checkmark.square" : "square") }
                            .buttonStyle(.plain).accessibilityLabel((task.isDone ? "恢复待办 " : "完成待办 ")+task.title)
                        Button(action: onOpenBook) { Text(task.title).strikethrough(task.isDone).lineLimit(1).opacity(task.isDone ? 0.65 : 1) }.buttonStyle(.plain).help(task.title)
                        Spacer(minLength: 0)
                        if !task.isDone && store.data.session == nil { Button { store.start(minutes: 25, taskID: task.id) } label: { Image(systemName: "hourglass") }.buttonStyle(.plain).help("专注于「\(task.title)」") }
                    }.font(.system(size: max(10, 12*scale), design: .serif)).frame(minHeight: 18*scale)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                TextField("写下一件想完成的事…", text: $title).textFieldStyle(.plain).onSubmit(add).accessibilityLabel("新待办事项")
                Button(action: add) { Image(systemName: "plus") }.buttonStyle(.plain).help("添加待办").disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.font(.system(size: max(10, 11*scale), design: .serif))
            Rectangle().fill(Color.ink.opacity(0.3)).frame(height: 0.5)
            HStack { Text(pending.count > 3 ? "另有 \(pending.count - 3) 件" : "一件一件，慢慢完成。"); Spacer(minLength: 0); Button("打开羊皮纸 ↗", action: onOpenBook).buttonStyle(.plain) }.font(.system(size: max(9, 9*scale), design: .serif))
        }
        .padding(.horizontal, max(7, 10*scale)).padding(.vertical, max(8, 10*scale))
        .foregroundStyle(Color.ink).tint(Color.ink).environment(\.colorScheme, .light)
        .background(Color.clear.contentShape(Rectangle()).onTapGesture(perform: onOpenBook))
    }
    private func add() { if store.addTask(title, on: store.today) { title = "" } }
}

struct ShelfBookCover: View {
    let file: LibraryFile, size: CGSize
    let rotation: Double
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottom) {
                if let cover = coverImage {
                    Image(nsImage: cover)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: size.width, height: size.height)
                        .offset(y: size.height * coverInset)
                } else {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [color.opacity(0.88), color, color.opacity(0.78)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: size.width, height: size.height)
                }
                VStack(spacing: size.height * 0.04) {
                    Text(file.fileExtension.uppercased())
                        .font(.system(size: size.width * 0.095, weight: .medium, design: .serif))
                        .tracking(size.width * 0.012)
                        .lineLimit(1)
                    Rectangle().frame(width: size.width * 0.22, height: 0.6)
                    Text(title)
                        .font(.system(size: size.width * 0.125, weight: .semibold, design: .serif))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .truncationMode(.tail)
                }
                .foregroundStyle(Color(red: 0.96, green: 0.80, blue: 0.52))
                .shadow(color: .black, radius: 0.6, y: 0.6)
                .frame(width: size.width * 0.60, height: size.height)
                .offset(x: size.width * 0.052)
            }
            .frame(width: size.width, height: size.height)
            .compositingGroup()
            .saturation(0.68)
            .brightness(hovered ? 0.04 : -0.055)
            .shadow(color: .black.opacity(0.85), radius: size.width * 0.04, x: 2, y: 1)
            .background(alignment: .bottom) {
                Ellipse().fill(.black.opacity(0.85))
                    .frame(width: size.width, height: size.height * 0.045)
                    .blur(radius: 1)
            }
            .scaleEffect(hovered ? 1.045 : 1, anchor: .bottom)
            .rotationEffect(.degrees(rotation), anchor: .bottom)
            .animation(.easeOut(duration: 0.15), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("打开 \(file.name)")
        .accessibilityLabel("打开文件 \(file.name)")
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
    private var coverName: String { file.shelfCoverName }
    // Only five cover styles exist. Decode each once, at shelf resolution.
    private static var covers: [String: NSImage] = [:]
    private var coverImage: NSImage? {
        if let cached = Self.covers[coverName] { return cached }
        guard let url = RoomAssets.bundle.url(forResource: coverName, withExtension: "png", subdirectory: "Resources/BookCovers"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let cover = NSImage(cgImage: bitmap, size: .zero)
        Self.covers[coverName] = cover
        return cover
    }
    // Transparent margins differ between the source illustrations.
    private var coverInset: CGFloat {
        switch coverName {
        case "red": return 0.015
        case "crimson-cutout": return 0.085
        default: return 0.045
        }
    }
    private var title: String {
        let stem = (file.name as NSString).deletingPathExtension
        if stem.count > 12 && stem.allSatisfy({ $0.isHexDigit }) {
            return String(stem.prefix(3)) + "…" + String(stem.suffix(3))
        }
        let words = stem.replacingOccurrences(of: #"^[^ ]+\.(com|org|net)_"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
        return words.map { word in
            word.count > 8 && word.allSatisfy({ $0.isASCII }) ? String(word.prefix(6)) + "…" : String(word)
        }.joined(separator: " ")
    }
}

struct ShelfPageControl: View {
    let page: Int
    let pageCount: Int
    let scale: CGFloat
    var onPrevious: () -> Void
    var onNext: () -> Void
    var body: some View {
        HStack(spacing: 1) {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .font(.system(size: max(8, 11 * scale), weight: .semibold))
                    .frame(width: max(18, 22 * scale), height: max(20, 23 * scale))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("上一页书架藏书")
            Text("\(page + 1) / \(pageCount)")
                .font(.system(size: max(8, 10 * scale), weight: .medium, design: .serif).monospacedDigit())
                .foregroundStyle(Color.cream)
                .fixedSize()
            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .font(.system(size: max(8, 11 * scale), weight: .semibold))
                    .frame(width: max(18, 22 * scale), height: max(20, 23 * scale))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下一页书架藏书")
        }
        .padding(.horizontal, 4 * scale)
        .background(Color.wood.opacity(0.92), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.gold.opacity(0.7), lineWidth: 0.7))
        .foregroundStyle(Color.gold)
        .shadow(color: .black.opacity(0.35), radius: 3, x: 1, y: 2)
    }
}
struct RoomTimer: View {
    @ObservedObject var store: StudyStore
    let session: FocusSession
    @State private var confirmEnd = false
    @State private var hovered = false
    var body: some View {
        let controls = hovered || session.isPaused
        HStack(spacing: 6) {
            Button { store.pause() } label: {
                Image(systemName: session.isPaused ? "play.fill" : "pause.fill").frame(width: 24,height: 28)
            }.accessibilityLabel(session.isPaused ? "继续" : "暂停").opacity(controls ? 1 : 0)
            Text(min(session.planned, session.remaining(at: store.now)).timerText)
                .font(.system(size: 21, weight: .semibold, design: .serif)).monospacedDigit()
                .tracking(1.4)
                .shadow(color: .orange.opacity(session.isPaused ? 0.25 : 0.9), radius: 4)
                .shadow(color: .black, radius: 2, y: 1)
                .foregroundStyle(Color.cream).accessibilityLabel(session.title + min(session.planned, session.remaining(at: store.now)).timerText)
            Button { confirmEnd = true } label: {
                Image(systemName: "stop.fill").frame(width: 24, height: 28)
            }.accessibilityLabel("提前结束").opacity(controls ? 1 : 0)
        }
        .font(.system(size: 11)).buttonStyle(.plain).foregroundStyle(Color.gold)
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(Rectangle().fill(EllipticalGradient(colors: [.black.opacity(0.68), .clear], center: .center, startRadiusFraction: 0.13, endRadiusFraction: 0.5)).frame(height: 51).allowsHitTesting(false))
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(.easeOut(duration: 0.16)) { hovered = inside } }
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
            for type in [UTType.fileURL.identifier] where provider.hasItemConformingToTypeIdentifier(type) {
                let item: NSSecureCoding? = await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: type, options: nil) { value, _ in
                        continuation.resume(returning: value)
                    }
                }
                if let url = fileURL(from: item), FileManager.default.fileExists(atPath: url.path) {
                    result.append(url)
                    break
                }
            }
        }
        return result
    }

    private static func fileURL(from item: NSSecureCoding?) -> URL? {
        if let url = item as? URL, url.isFileURL { return url }
        if let url = item as? NSURL, url.isFileURL { return url as URL }
        if let data = item as? Data {
            if let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL { return url }
            if let path = String(data: data, encoding: .utf8) { return fileURL(from: path as NSString) }
        }
        if let value = item as? NSString {
            let string = value as String
            if let url = URL(string: string), url.isFileURL { return url }
            if string.hasPrefix("/") { return URL(fileURLWithPath: string) }
        }
        return nil
    }
}

// SwiftPM resources live in Contents/Resources in a distributable macOS app.
enum RoomAssets {
    static var bundle: Bundle {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("MagicStudy_MagicStudy.bundle"),let bundle = Bundle(url: url) { return bundle }
        return Bundle.module
    }
}
