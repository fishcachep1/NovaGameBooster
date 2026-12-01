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
        NotificationCenter.default.addObserver(
            self, selector: #selector(refreshFromNotification),
            name: UIDevice.batteryLevelDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(refreshFromNotification),
            name: UIDevice.batteryStateDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(refreshFromNotification),
            name: ProcessInfo.thermalStateDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(refreshFromNotification),
            name: .NSProcessInfoPowerStateDidChange, object: nil
        )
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
        case .nominal: return "Nhiệt độ hệ thống đang ở mức bình thường."
        case .fair: return "Máy đang ấm. Hãy giảm độ sáng và nghỉ giữa các trận."
        case .serious: return "Nên tạm dừng game, tháo ốp và để máy nguội tự nhiên."
        case .critical: return "Hãy dừng chơi và ngắt sạc. Chờ máy nguội trước khi tiếp tục."
        @unknown default: return "iOS chưa cung cấp trạng thái nhiệt độ rõ ràng."
        }
    }

    var batteryText: String {
        batteryLevel < 0 ? "Không khả dụng" : "\(Int(batteryLevel * 100))%"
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
}
