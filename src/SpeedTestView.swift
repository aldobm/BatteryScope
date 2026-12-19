import SwiftUI

public struct SpeedTestView: View {
    @ObservedObject var service = SpeedTestService.shared
    @ObservedObject var batteryService = BatteryService.shared
    @ObservedObject var locMgr = LocalizationManager.shared
    
    @State private var pulse = false
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // 1. Header Banner + Start/Cancel Button
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.liquidCyan.opacity(0.16))
                        .frame(width: 52, height: 52)
                    Circle()
                        .strokeBorder(Color.liquidCyan.opacity(0.55), lineWidth: 1.5)
                        .frame(width: 52, height: 52)
                    Image(systemName: "speedometer")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Color.liquidCyan)
                }
                
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(loc("speed_hero_title"))
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        
                        phaseBadge
                    }
                    Text(loc("speed_hero_sub"))
                        .font(.system(size: 11.5))
                        .foregroundColor(Color.textSecondary)
                }
                
                Spacer()
                
                Button(action: {
                    if service.isRunning {
                        service.cancelTest()
                    } else {
                        service.startSpeedTest()
                    }
                }) {
                    HStack(spacing: 7) {
                        Image(systemName: service.isRunning ? "xmark.circle.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(service.isRunning ? loc("speed_cancel_btn") : loc("speed_start_btn"))
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(
                        LinearGradient(
                            colors: service.isRunning ? [Color.liquidAmber, Color.liquidPink] : [Color.liquidCyan, Color(hex: "3A86FF")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Capsule())
                    .shadow(color: (service.isRunning ? Color.liquidPink : Color.liquidCyan).opacity(0.45), radius: 8)
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 18)
            
            // 2. Dual Speedometer Gauges (Download & Upload)
            HStack(spacing: 24) {
                SpeedometerGaugeCard(
                    title: loc("speed_download"),
                    mbps: service.downloadMbps,
                    transferredMB: service.dlTransferredMB,
                    icon: "arrow.down.circle.fill",
                    colors: [Color.liquidCyan, Color(hex: "3A86FF"), Color.liquidCyan],
                    primaryColor: Color.liquidCyan,
                    isActive: service.phase == .download,
                    pulse: pulse
                )
                
                SpeedometerGaugeCard(
                    title: loc("speed_upload"),
                    mbps: service.uploadMbps,
                    transferredMB: service.ulTransferredMB,
                    icon: "arrow.up.circle.fill",
                    colors: [Color.liquidPink, Color.liquidPurple, Color.liquidPink],
                    primaryColor: Color.liquidPink,
                    isActive: service.phase == .upload,
                    pulse: pulse
                )
            }
            
            // 3. 4 Telemetry Detail Cards
            HStack(spacing: 14) {
                telemetryCard(
                    icon: "waveform.path.ecg",
                    color: Color.liquidEmerald,
                    title: loc("speed_ping"),
                    value: service.pingMs > 0 ? String(format: "%.0f ms", service.pingMs) : "-- ms",
                    subtitle: loc("speed_ping_sub")
                )
                
                telemetryCard(
                    icon: "bolt.horizontal.circle.fill",
                    color: Color.liquidAmber,
                    title: loc("speed_responsiveness"),
                    value: service.responsivenessRPM > 0 ? "\(service.responsivenessRPM) RPM" : (service.phase == .completed ? loc("speed_good") : "--"),
                    subtitle: loc("speed_resp_sub")
                )
                
                telemetryCard(
                    icon: "wifi",
                    color: Color(hex: "3A86FF"),
                    title: loc("speed_interface"),
                    value: service.interfaceName,
                    subtitle: service.serverHost
                )
                
                let powerVal = service.testPowerWatts > 0 ? service.testPowerWatts : batteryService.snapshot.systemPower
                telemetryCard(
                    icon: "thermometer.medium",
                    color: Color.liquidPink,
                    title: loc("speed_power_temp"),
                    value: String(format: "%.1f W", powerVal),
                    subtitle: "\(loc("temperature")): \(formatTemp(batteryService.snapshot.temperature))"
                )
            }
            
            // 4. Recent Speed Tests History
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundColor(Color.liquidCyan)
                    Text(loc("speed_history_title"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(service.history.count) \(loc("speed_records_count"))")
                        .font(.system(size: 11))
                        .foregroundColor(Color.textMuted)
                }
                
                if service.history.isEmpty {
                    Text(loc("speed_history_empty"))
                        .font(.system(size: 12))
                        .foregroundColor(Color.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .center)
                } else {
                    VStack(spacing: 8) {
                        ForEach(service.history.prefix(6)) { item in
                            HStack(spacing: 14) {
                                Text(item.shortTime)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Color.textSecondary)
                                    .frame(width: 110, alignment: .leading)
                                
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold)).foregroundColor(Color.liquidCyan)
                                    Text(String(format: "%.1f Mbps", item.downloadMbps))
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(Color.liquidCyan)
                                }
                                .frame(width: 105, alignment: .leading)
                                
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold)).foregroundColor(Color.liquidPink)
                                    Text(String(format: "%.1f Mbps", item.uploadMbps))
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(Color.liquidPink)
                                }
                                .frame(width: 105, alignment: .leading)
                                
                                Text(String(format: "%.0f ms", item.pingMs))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Color.liquidEmerald)
                                    .frame(width: 65, alignment: .leading)
                                
                                Spacer()
                                
                                Text("\(item.interfaceName) • \(String(format: "%.1f W", item.powerWatts))")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(Color.textMuted)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(hex: "0A0414").opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 18)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
    
    @ViewBuilder
    private var phaseBadge: some View {
        switch service.phase {
        case .idle:
            badgePill(text: loc("speed_status_ready"), color: Color.textMuted)
        case .download:
            badgePill(text: loc("speed_status_dl"), color: Color.liquidCyan)
        case .upload:
            badgePill(text: loc("speed_status_ul"), color: Color.liquidPink)
        case .completed:
            badgePill(text: loc("speed_status_done"), color: Color.liquidEmerald)
        case .failed(let msg):
            badgePill(text: msg, color: Color.liquidAmber)
        }
    }
    
    private func badgePill(text: String, color: Color) -> some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .black, design: .monospaced))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.16))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.45), lineWidth: 0.8))
    }
    
    private func telemetryCard(icon: String, color: Color, title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(color)
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundColor(color)
                .lineLimit(1)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(Color.textSecondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 16)
    }
}

public struct SpeedometerGaugeCard: View {
    let title: String
    let mbps: Double
    let transferredMB: Double
    let icon: String
    let colors: [Color]
    let primaryColor: Color
    let isActive: Bool
    let pulse: Bool
    
    // Map 0..300 Mbps smoothly onto arc 0.04..1.0
    private var progress: CGFloat {
        if mbps <= 0 { return isActive ? (pulse ? 0.45 : 0.20) : 0.04 }
        return CGFloat(min(1.0, max(0.08, mbps / 250.0)))
    }
    
    public var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [primaryColor.opacity(isActive ? 0.24 : 0.14), Color.clear],
                            center: .center,
                            startRadius: 20,
                            endRadius: 105
                        )
                    )
                    .frame(width: 200, height: 200)
                
                Circle()
                    .fill(Color(hex: "0D061A").opacity(0.45))
                    .frame(width: 164, height: 164)
                    .overlay(
                        Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
                    )
                
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 11)
                    .frame(width: 146, height: 146)
                
                Circle()
                    .trim(from: 0.0, to: progress)
                    .stroke(
                        AngularGradient(gradient: Gradient(colors: colors), center: .center),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .frame(width: 146, height: 146)
                    .rotationEffect(.degrees(-90))
                    .shadow(color: primaryColor.opacity(0.6), radius: 8)
                    .animation(.easeInOut(duration: 0.5), value: progress)
                
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(primaryColor)
                        Text(title.uppercased())
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundColor(primaryColor)
                    }
                    
                    Text(mbps > 0 ? String(format: "%.1f", mbps) : (isActive ? "..." : "0.0"))
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text("Mbps")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.textSecondary)
                }
            }
            
            if transferredMB > 0 {
                Text(String(format: "%.1f MB", transferredMB))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(Color.textMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .liquidGlassCard(cornerRadius: 20, glowColor: primaryColor.opacity(isActive ? 0.35 : 0.18))
    }
}
