import UIKit

/// 带认证头加载缩略图并做内存缓存
@MainActor
final class ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 300
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func image(for file: FileItem, client: APIClient) async -> UIImage? {
        guard file.hasThumbnail, !file.isEnc else { return nil }
        let key = file.fileID as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        do {
            let data = try await client.thumbnail(fileID: file.fileID)
            guard let image = UIImage(data: data) else { return nil }
            cache.setObject(image, forKey: key, cost: data.count)
            return image
        } catch {
            return nil
        }
    }
}
