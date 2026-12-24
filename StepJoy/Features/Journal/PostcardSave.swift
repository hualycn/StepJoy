import Photos
import SwiftUI

enum PostcardSaveResult: String, Identifiable {
    case success = "明信片已保存到相册"
    case denied = "没有添加照片的权限"
    case failed = "未能保存，请稍后再试"
    var id: String { rawValue }
}

struct PostcardSaveButton: View {
    let art: TravelArtwork
    @Binding var busy: Bool
    @Binding var result: PostcardSaveResult?
    @Environment(ArtworkQueue.self) private var queue

    var body: some View {
        VStack(spacing: 8) {
            Button {
                guard !busy else { return }
                busy = true
                Task {
                    defer { busy = false }
                    result = await save()
                }
            } label: {
                Label(busy ? "正在保存…" : "保存到相册", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }.buttonStyle(.borderedProminent).disabled(busy).accessibilityIdentifier("postcard.save")
            Text("仅保存含地点与日期的卡面，不含步数、里程和达标信息。")
                .font(.themeFootnote).foregroundStyle(.secondary)
        }
    }

    private func save() async -> PostcardSaveResult {
        guard art.kind == .postcard else { return .failed }
        let permission = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard permission == .authorized || permission == .limited else { return .denied }
        guard let jpeg = await queue.postcardData(art) else { return .failed }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpeg, options: nil)
            }
            return .success
        } catch { return .failed }
    }
}
