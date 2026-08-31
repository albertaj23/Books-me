import AppKit
import SwiftUI

struct CoverImageView: View {
    let fileURL: URL?
    let remoteURL: URL?
    var cornerRadius: CGFloat = 16
    var placeholderSymbolSize: CGFloat = 40

    var body: some View {
        Group {
            if let fileImage {
                Image(nsImage: fileImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .overlay(
                        // Subtle inner shadow for depth on loaded covers
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .stroke(Color.black.opacity(0.15), lineWidth: 1)
                            .blur(radius: 1)
                            .offset(y: 1)
                    )
            } else if let remoteURL {
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius)
                                    .stroke(Color.black.opacity(0.15), lineWidth: 1)
                                    .blur(radius: 1)
                                    .offset(y: 1)
                            )
                    case .failure:
                        placeholder
                    case .empty:
                        loadingPlaceholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private var fileImage: NSImage? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return NSImage(data: data)
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(DS.coverPlaceholderGradient)
            .overlay {
                Image(systemName: "book.closed")
                    .font(.system(size: placeholderSymbolSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
    }

    private var loadingPlaceholder: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.gray.opacity(0.15),
                                Color.gray.opacity(0.08),
                                Color.gray.opacity(0.15),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shimmer()
            }
            .overlay {
                Image(systemName: "photo")
                    .font(.system(size: placeholderSymbolSize * 0.6, weight: .light))
                    .foregroundStyle(.quaternary)
            }
    }
}
