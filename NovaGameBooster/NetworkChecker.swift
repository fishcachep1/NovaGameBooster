import Foundation
import Combine
import Network

@MainActor
final class NetworkChecker: ObservableObject {
    @Published private(set) var result = "Chưa đo"
    @Published private(set) var detail = "Đo HTTPS độc lập; không đại diện ping Free Fire."
    @Published private(set) var jitter = "—"
    @Published private(set) var loss = "—"
    @Published private(set) var isChecking = false
    @Published private(set) var pathStatus = "Đang xác định"
    @Published private(set) var interfaceName = "—"

    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "nova.network.path")
    private var probeTask: Task<Void, Never>?

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let status = path.status == .satisfied ? "Có kết nối" : "Mất kết nối"
            let interface: String
            if path.usesInterfaceType(.wifi) { interface = "Wi-Fi" }
            else if path.usesInterfaceType(.cellular) { interface = "Di động" }
            else if path.usesInterfaceType(.wiredEthernet) { interface = "Ethernet" }
            else if path.usesInterfaceType(.loopback) { interface = "Loopback" }
            else { interface = path.status == .satisfied ? "Khác" : "Không khả dụng" }
            Task { @MainActor in
                self?.pathStatus = status
                self?.interfaceName = interface
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    func check() {
        guard !isChecking else { return }
        probeTask?.cancel()
        isChecking = true
        result = "Đang đo…"
        detail = "Đang thực hiện tối đa 5 phép đo HTTPS ngắn."
        probeTask = Task { [weak self] in
            guard let self else { return }
            var samples: [Double] = []
            var failures = 0
            for _ in 0..<5 {
                if Task.isCancelled { break }
                let start = Date()
                var request = URLRequest(url: URL(string: "https://www.apple.com/library/test/success.html")!)
                request.timeoutInterval = 4
                request.cachePolicy = .reloadIgnoringLocalCacheData
                request.httpMethod = "GET"
                do {
                    let (_, response) = try await URLSession.shared.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...399).contains(http.statusCode) else { failures += 1; continue }
                    samples.append(Date().timeIntervalSince(start) * 1000)
                } catch { failures += 1 }
            }
            guard !Task.isCancelled else { self.isChecking = false; return }
            self.isChecking = false
            self.loss = "\(failures * 20)%"
            if samples.isEmpty {
                self.result = "Không đo được"
                self.jitter = "—"
                self.detail = "Các phép đo HTTPS thất bại. Kiểm tra mạng rồi thử lại."
            } else {
                let average = samples.reduce(0, +) / Double(samples.count)
                let differences = zip(samples.dropFirst(), samples).map { abs($0 - $1) }
                let variation = differences.isEmpty ? 0 : differences.reduce(0, +) / Double(differences.count)
                self.result = String(format: "%.0f ms", average)
                self.jitter = String(format: "%.0f ms", variation)
                self.detail = "Trung bình hoàn tất HTTPS của %d/5 phép đo; không phải ping máy chủ game.".replacingOccurrences(of: "%d", with: "\(samples.count)")
            }
        }
    }

    deinit {
        probeTask?.cancel()
        pathMonitor.cancel()
    }
}
