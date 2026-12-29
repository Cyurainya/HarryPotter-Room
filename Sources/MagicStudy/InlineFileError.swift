import SwiftUI

/// File errors stay in the room without presenting a sheet or activating it.
struct InlineFileError: View {
    @ObservedObject var store: StudyStore

    var body: some View {
        if let error = store.error {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.circle")
                ScrollView {
                    Text(error).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }.frame(maxHeight: 70)
                Button { store.error = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("收起文件提示")
            }
            .font(.system(size: 12))
            .foregroundStyle(Color.cream)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.wood)
        }
    }
}
