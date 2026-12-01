import SwiftUI
import UIKit

struct DashboardView: View {
    @StateObject private var monitor = SystemMonitor()
    @StateObject private var network = NetworkChecker()
    @StateObject private var sessions = GamingSessionTracker()
    @State private var checkedItems: Set<Int> = []

    private let checklist = [
        "Tháo ốp lưng nếu máy đang nóng",
        "Rút sạc trong lúc chơi game nặng",
        "Đóng tải xuống và cập nhật đang chạy",
        "Giảm độ sáng vừa đủ nhìn",
        "Dùng Wi-Fi ổn định, đứng gần router",
        "Đặt iPhone ở nơi thoáng mát"
    ]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.035, green: 0.045, blue: 0.10), Color(red: 0.08, green: 0.055, blue: 0.17)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    sessionCard
                    thermalCard
                    batteryGrid
                    networkCard
                    sessionHistoryCard
                    checklistCard
                    tipsCard
                    Text("NOVA không đo FPS/CPU/GPU/RAM nội bộ Free Fire và không can thiệp game. Network Radar đo endpoint HTTPS riêng, không đại diện ping game.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.45)).padding(.horizontal, 4).padding(.bottom, 24)
                }.padding(18)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { monitor.refresh() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("NOVA").font(.system(size: 34, weight: .black, design: .rounded))
                Text("GAMING CONTROL CENTER").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.cyan)
                Text("iPhone · Battery · Thermal · Network").font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Image(systemName: "gamecontroller.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(.cyan).frame(width: 66, height: 66).background(.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.25), lineWidth: 1))
        }.padding(.top, 8)
    }

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("GAMING SESSION", systemImage: "gamecontroller").font(.caption.weight(.bold)).foregroundStyle(.cyan)
                Spacer()
                Circle().fill(sessions.isActive ? .green : .gray).frame(width: 8, height: 8)
                Text(sessions.isActive ? "ĐANG GHI" : "SẴN SÀNG").font(.caption2.weight(.bold)).foregroundStyle(sessions.isActive ? .green : .white.opacity(0.5))
            }
            HStack(alignment: .firstTextBaseline) {
                Text(sessions.elapsedText).font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit()
                Spacer()
                Text(sessions.isActive ? "Pin lúc bắt đầu: \(sessions.startBatteryText)" : "Ghi phiên chơi thủ công").font(.caption).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.trailing)
            }
            HStack(spacing: 10) {
                Button { sessions.toggle(currentBattery: monitor.batteryLevel) } label: {
                    Label(sessions.isActive ? "Kết thúc phiên" : "Bắt đầu phiên", systemImage: sessions.isActive ? "stop.fill" : "play.fill")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 13).foregroundStyle(sessions.isActive ? .white : .black).background(sessions.isActive ? Color.red.opacity(0.8) : Color.cyan, in: RoundedRectangle(cornerRadius: 12))
                }
                Button { sessions.clearHistory() } label: { Image(systemName: "trash").frame(width: 48, height: 48).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)) }.disabled(sessions.isActive)
            }
            if sessions.isActive { Text("Pin hiện tại: \(monitor.batteryText) · \(monitor.batteryStateText)").font(.caption).foregroundStyle(.white.opacity(0.6)) }
        }.padding(18).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.18), lineWidth: 1))
    }

    private var thermalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Label("THERMAL GUARD", systemImage: "thermometer.medium").font(.caption.bold()).foregroundStyle(.white.opacity(0.65)); Spacer(); Circle().fill(thermalColor).frame(width: 9, height: 9) }
            Text(monitor.thermalTitle).font(.system(size: 28, weight: .bold, design: .rounded))
            Text(monitor.thermalAdvice).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            Button { monitor.refresh() } label: { Label("Cập nhật trạng thái", systemImage: "arrow.clockwise").font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 12).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain)
        }.padding(18).background(LinearGradient(colors: [.cyan.opacity(0.16), .blue.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.2), lineWidth: 1))
    }

    private var thermalColor: Color {
        switch monitor.thermalState { case .nominal: return .green; case .fair: return .yellow; case .serious: return .orange; case .critical: return .red; @unknown default: return .gray }
    }

    private var batteryGrid: some View {
        HStack(spacing: 12) {
            metricCard(title: "PIN", value: monitor.batteryText, caption: monitor.batteryStateText, icon: "battery.100")
            metricCard(title: "LOW POWER", value: monitor.lowPowerMode ? "Bật" : "Tắt", caption: "Trạng thái iOS", icon: "leaf")
        }
    }

    private func metricCard(title: String, value: String, caption: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon).font(.caption2.bold()).foregroundStyle(.white.opacity(0.55))
            Text(value).font(.system(size: 24, weight: .bold, design: .rounded))
            Text(caption).font(.caption).foregroundStyle(.white.opacity(0.5))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.07), lineWidth: 1))
    }

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Label("NETWORK RADAR", systemImage: "wifi").font(.caption.bold()).foregroundStyle(.cyan); Spacer(); Text(network.pathStatus).font(.caption.bold()).foregroundStyle(network.pathStatus == "Có kết nối" ? .green : .orange) }
            HStack(spacing: 10) {
                radarMetric("HTTPS", network.result)
                radarMetric("JITTER", network.jitter)
                radarMetric("FAIL", network.loss)
            }
            HStack { Label(network.interfaceName, systemImage: "network").font(.caption).foregroundStyle(.white.opacity(0.65)); Spacer(); Button { network.check() } label: { Label(network.isChecking ? "Đang đo" : "Đo 5 lần", systemImage: network.isChecking ? "hourglass" : "arrow.clockwise").font(.subheadline.bold()).padding(.horizontal, 15).padding(.vertical, 11).foregroundStyle(.black).background(Color.cyan, in: RoundedRectangle(cornerRadius: 12)) }.disabled(network.isChecking) }
            Text(network.detail).font(.caption).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
        }.padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.cyan.opacity(0.12), lineWidth: 1))
    }

    private func radarMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(title).font(.caption2.bold()).foregroundStyle(.white.opacity(0.45)); Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private var sessionHistoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Label("LỊCH SỬ PHIÊN", systemImage: "chart.bar.fill").font(.caption.bold()).foregroundStyle(.cyan); Spacer(); Text("\(sessions.records.count) phiên").font(.caption).foregroundStyle(.white.opacity(0.5)) }
            if sessions.records.isEmpty {
                Text("Bắt đầu và kết thúc một phiên để lưu thời gian cùng mức pin. Lịch sử được lưu trên thiết bị.").font(.subheadline).foregroundStyle(.white.opacity(0.55))
            } else {
                ForEach(sessions.records.prefix(8)) { record in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(record.dateText).font(.caption.bold()); Spacer(); Text(record.durationText).font(.caption.monospacedDigit()).foregroundStyle(.cyan) }
                        HStack { Text("Pin \(record.startBattery)% → \(record.endBattery)%"); Spacer(); Text("Δ \(record.batteryDelta) điểm") }.font(.caption2).foregroundStyle(.white.opacity(0.5))
                    }.padding(.vertical, 4)
                    if record.id != sessions.records.prefix(8).last?.id { Divider().overlay(.white.opacity(0.08)) }
                }
            }
        }.padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
    }

    private var checklistCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack { Text("CHUẨN BỊ TRƯỚC KHI CHƠI").font(.caption.bold()).foregroundStyle(.white.opacity(0.6)); Spacer(); Text("\(checkedItems.count)/\(checklist.count)").font(.caption.monospacedDigit()).foregroundStyle(.cyan) }
            ForEach(checklist.indices, id: \.self) { index in
                Button { if checkedItems.contains(index) { checkedItems.remove(index) } else { checkedItems.insert(index) } } label: {
                    HStack(spacing: 11) { Image(systemName: checkedItems.contains(index) ? "checkmark.circle.fill" : "circle").foregroundStyle(checkedItems.contains(index) ? .cyan : .white.opacity(0.35)); Text(checklist[index]).font(.subheadline).foregroundStyle(.white.opacity(0.88)); Spacer() }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("MẸO DUY TRÌ IPHONE XS", systemImage: "lightbulb").font(.caption.bold()).foregroundStyle(.cyan)
            tip("Hạn chế vừa sạc vừa chơi game nặng để giảm nhiệt tích tụ.")
            tip("Máy nóng rõ rệt thì nghỉ, tháo ốp và để nguội tự nhiên; không làm lạnh đột ngột.")
            tip("Giữ iOS và game ở phiên bản ổn định; khởi động lại máy khi có hiện tượng bất thường kéo dài.")
            tip("Low Power Mode giảm một số hoạt động nền nhưng có thể ảnh hưởng hiệu năng; cân nhắc theo nhu cầu.")
        }.padding(18).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
    }
    private func tip(_ text: String) -> some View { HStack(alignment: .top, spacing: 9) { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.cyan).padding(.top, 3); Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true) } }
}

private struct GamingSessionRecord: Identifiable, Codable {
    var id: UUID
    var date: Date
    var duration: TimeInterval
    var startBattery: Int
    var endBattery: Int
    var dateText: String { date.formatted(date: .abbreviated, time: .shortened) }
    var durationText: String { Self.format(duration) }
    var batteryDelta: Int { endBattery - startBattery }
    static func format(_ seconds: TimeInterval) -> String { let total = max(0, Int(seconds)); return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60) }
}

@MainActor
private final class GamingSessionTracker: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var records: [GamingSessionRecord] = []
    @Published private(set) var startBattery = -1
    private var startedAt: Date?
    private var timer: Timer?
    private let key = "nova.session.records.v1"
    init() { load(); resumeIfNeeded() }
    var elapsedText: String { GamingSessionRecord.format(elapsed) }
    var startBatteryText: String { startBattery < 0 ? "—" : "\(startBattery)%" }
    func toggle(currentBattery: Float) { if isActive { finish(currentBattery: currentBattery) } else { begin(currentBattery: currentBattery) } }
    private func begin(currentBattery: Float) {
        startedAt = Date(); startBattery = batteryInt(currentBattery); elapsed = 0; isActive = true
        UserDefaults.standard.set(startedAt, forKey: "nova.session.activeDate.v1"); UserDefaults.standard.set(startBattery, forKey: "nova.session.startBattery.v1")
        scheduleTimer()
    }
    private func finish(currentBattery: Float) {
        guard let start = startedAt else { resetActive(); return }
        let record = GamingSessionRecord(id: UUID(), date: start, duration: Date().timeIntervalSince(start), startBattery: startBattery, endBattery: batteryInt(currentBattery))
        records.insert(record, at: 0); records = Array(records.prefix(30)); save()
        resetActive()
    }
    func clearHistory() { records.removeAll(); save() }
    private func scheduleTimer() { timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in guard let self, let start = self.startedAt else { return }; self.elapsed = Date().timeIntervalSince(start) } } }
    private func resumeIfNeeded() { if let date = UserDefaults.standard.object(forKey: "nova.session.activeDate.v1") as? Date { startedAt = date; startBattery = UserDefaults.standard.integer(forKey: "nova.session.startBattery.v1"); isActive = true; elapsed = Date().timeIntervalSince(date); scheduleTimer() } }
    private func resetActive() { timer?.invalidate(); timer = nil; startedAt = nil; elapsed = 0; startBattery = -1; isActive = false; UserDefaults.standard.removeObject(forKey: "nova.session.activeDate.v1"); UserDefaults.standard.removeObject(forKey: "nova.session.startBattery.v1") }
    private func batteryInt(_ level: Float) -> Int { level < 0 ? -1 : Int((level * 100).rounded()) }
    private func save() { if let data = try? JSONEncoder().encode(records) { UserDefaults.standard.set(data, forKey: key) } }
    private func load() { guard let data = UserDefaults.standard.data(forKey: key), let decoded = try? JSONDecoder().decode([GamingSessionRecord].self, from: data) else { return }; records = decoded }
}
