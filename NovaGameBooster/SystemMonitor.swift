import Foundation
import UIKit
import Combine

@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @Published private(set) var batteryLevel: Float = UIDevice.current.batteryLevel
    @Published private(set) var batteryState: UIDevice.BatteryState = UIDevice.current.batteryState
    @Published private(set) var lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refresh()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(refreshFromNotification), name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshFromNotification), name: UIDevice.batteryStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshFromNotification), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshFromNotification), name: .NSProcessInfoPowerStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(refreshFromNotification), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func refreshFromNotification() { refresh() }

    func refresh() {
        thermalState = ProcessInfo.processInfo.thermalState
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
        lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var thermalTitle: String {
        switch thermalState {
        case .nominal: return "Bình thường"
        case .fair: return "Hơi ấm"
        case .serious: return "Nóng"
        case .critical: return "Quá nóng"
        @unknown default: return "Không xác định"
        }
    }

    var thermalAdvice: String {
        switch thermalState {
        case .nominal: return "Nhiệt hệ thống bình thường. Tránh sạc trong khi chơi game nặng nếu muốn giảm nhiệt tích tụ."
        case .fair: return "Máy đang ấm. Hãy giảm độ sáng, tránh sạc và nghỉ giữa các phiên."
        case .serious: return "Nhiệt hệ thống cao. Nên tạm dừng game, tháo ốp và để máy nguội tự nhiên."
        case .critical: return "Nhiệt hệ thống ở mức nghiêm trọng. Dừng chơi, ngắt sạc và chờ máy nguội tự nhiên."
        @unknown default: return "iOS chưa cung cấp trạng thái nhiệt rõ ràng."
        }
    }

    var batteryText: String {
        batteryLevel < 0 ? "Không khả dụng" : "\(Int((batteryLevel * 100).rounded()))%"
    }

    var batteryStateText: String {
        switch batteryState {
        case .charging: return "Đang sạc"
        case .full: return "Đã đầy"
        case .unplugged: return "Không sạc"
        case .unknown: return "Không rõ"
        @unknown default: return "Không rõ"
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        UIDevice.current.isBatteryMonitoringEnabled = false
    }
}
