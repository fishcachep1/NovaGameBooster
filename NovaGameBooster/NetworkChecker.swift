import Foundation
import Combine

@MainActor
final class NetworkChecker: ObservableObject {
    @Published private(set) var result = "Chưa kiểm tra"
    @Published private(set) var detail = "Đo thời gian phản hồi HTTPS tới Apple."
    @Published private(set) var isChecking = false

    func check() {
        guard !isChecking else { return }
        isChecking = true
        result = "Đang kiểm tra…"
        detail = "Đang kết nối máy chủ kiểm tra."
        let started = Date()
        var request = URLRequest(url: URL(string: "https://www.apple.com/library/test/success.html")!)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData

        URLSession.shared.dataTask(with: request) { [weak self] _, response, error in
            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            Task { @MainActor in
                guard let self else { return }
                self.isChecking = false
                if let error {
                    self.result = "Không kết nối"
                    self.detail = error.localizedDescription
                } else if let response = response as? HTTPURLResponse, (200...399).contains(response.statusCode) {
                    self.result = "\(elapsed) ms"
                    self.detail = "Thời gian hoàn tất yêu cầu HTTPS; không phải ping ICMP và có thể thay đổi theo máy chủ."
                } else {
                    self.result = "Không đo được"
                    self.detail = "Máy chủ trả về phản hồi không hợp lệ."
                }
            }
        }.resume()
    }
}
