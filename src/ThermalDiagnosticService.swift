import Foundation
import SwiftUI
import Combine

public enum ThermalSeverity: String {
    case optimal
    case moderate
    case high
    case critical
    
    public var color: Color {
        switch self {
        case .optimal: return Color.liquidCyan
        case .moderate: return Color(hex: "3A86FF")
        case .high: return Color.liquidAmber
        case .critical: return Color.liquidPink
        }
    }
    
    public var badgeLabel: String {
        switch self {
        case .optimal: return loc("thermal_sev_optimal")
        case .moderate: return loc("thermal_sev_moderate")
        case .high: return loc("thermal_sev_high")
        case .critical: return loc("thermal_sev_critical")
        }
    }
}

public enum ThermalCardShape: String {
    case circle
    case roundedSquare
    case diamond
    case hexagon
    case capsule
    case shield
}

public struct ThermalCauseCard: Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let metricValue: String
    public let detailText: String
    public let recommendation: String
    public let icon: String
    public let colorHex: String
    public let shape: ThermalCardShape
    public let severity: ThermalSeverity
}

public struct ThermalHistorySample: Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let tempC: Double
    public let batteryTempC: Double
    public let cpuNormalizedPercent: Double
    public let powerWatts: Double
    public let topProcessName: String
    public let isCharging: Bool
    public let severityRaw: String
    
    public var severity: ThermalSeverity {
        ThermalSeverity(rawValue: severityRaw) ?? .optimal
    }
    
    public var shortTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: timestamp)
    }
}

public struct ThermalProcessItem: Identifiable {
    public let id: Int32
    public let name: String
    public let cpuPercent: Double
    public let memPercent: Double
    public let category: String
    public let colorHex: String
    public let icon: String
}

public class ThermalDiagnosticService: ObservableObject {
    public static let shared = ThermalDiagnosticService()
    
    @Published public var isScanning: Bool = false
    @Published public var lastUpdated: Date = Date()
    @Published public var overallSeverity: ThermalSeverity = .optimal
    @Published public var overallHeadline: String = ""
    @Published public var overallSummary: String = ""
    @Published public var batteryTempC: Double = 0.0
    @Published public var virtualTempC: Double = 0.0
    @Published public var thermalStateLabel: String = "Nominal"
    @Published public var totalCpuUsage: Double = 0.0
    @Published public var swapUsedMB: Double = 0.0
    @Published public var uptimeDays: Int = 0
    @Published public var uptimeHours: Int = 0
    @Published public var systemPowerInW: Double = 0.0
    @Published public var cards: [ThermalCauseCard] = []
    @Published public var topProcesses: [ThermalProcessItem] = []
    @Published public var tempHistory: [ThermalHistorySample] = []
    
    private let queue = DispatchQueue(label: "com.batteryscope.thermal", qos: .userInitiated)
    private var timer: Timer?
    private var blocksCancellable: AnyCancellable?
    private var settingsCancellable: AnyCancellable?
    private var historyFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("BatteryScope", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("thermal_history.json")
    }
    
    private init() {
        loadHistory()
        blocksCancellable = BatteryService.shared.$todayHalfHourBlocks
            .receive(on: DispatchQueue.main)
            .sink { [weak self] blocks in
                guard let self = self, !blocks.isEmpty else { return }
                self.seedFromBatteryBlocksIfNeeded(blocks: blocks)
            }
        settingsCancellable = Publishers.CombineLatest(
            LocalizationManager.shared.$temperatureUnit,
            LocalizationManager.shared.$currentLanguage
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _ in
            self?.runDiagnostic()
        }
        runDiagnostic()
        timer = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: true) { [weak self] _ in
            self?.runDiagnostic()
        }
    }
    
    private func loadHistory() {
        if let data = try? Data(contentsOf: historyFileURL),
           let decoded = try? JSONDecoder().decode([ThermalHistorySample].self, from: data) {
            let cutoff = Date().addingTimeInterval(-12 * 3600)
            self.tempHistory = Array(decoded.filter { $0.timestamp >= cutoff }.suffix(36))
        }
        seedFromBatteryBlocksIfNeeded(blocks: BatteryService.shared.todayHalfHourBlocks)
    }
    
    private func seedFromBatteryBlocksIfNeeded(blocks: [TodayHalfHourBlock]) {
        guard self.tempHistory.count < 8, !blocks.isEmpty else { return }
        let earliestExisting = self.tempHistory.first?.timestamp ?? Date()
        let relevantBlocks = blocks.filter { $0.startTime < earliestExisting.addingTimeInterval(-60) }.suffix(14)
        guard !relevantBlocks.isEmpty else { return }
        
        let baseBatt = max(28.0, BatteryService.shared.snapshot.temperature)
        var seeded: [ThermalHistorySample] = []
        for block in relevantBlocks {
            let estCpu = block.isSleeping ? 3.0 : min(65.0, max(8.0, block.batteryDrainPercent * 4.5 + (block.isCharging ? 10.0 : 0.0)))
            let estTemp = block.isSleeping ? (baseBatt - 1.5) : (baseBatt + 2.2 + (estCpu / 25.0))
            let sev: ThermalSeverity = estTemp >= 42.0 ? .critical : (estTemp >= 38.0 ? .high : (estTemp >= 34.5 ? .moderate : .optimal))
            let topName = block.topApps.first?.appName ?? (block.isSleeping ? "Standby" : "macOS")
            seeded.append(ThermalHistorySample(
                id: UUID(),
                timestamp: block.startTime,
                tempC: estTemp,
                batteryTempC: block.isSleeping ? baseBatt - 1.5 : baseBatt,
                cpuNormalizedPercent: estCpu,
                powerWatts: block.totalMWh / 100.0,
                topProcessName: topName,
                isCharging: block.isCharging,
                severityRaw: sev.rawValue
            ))
        }
        if !seeded.isEmpty {
            let merged = Array((seeded + self.tempHistory).suffix(36))
            self.tempHistory = merged
            self.queue.async {
                self.saveHistory(merged)
            }
        }
    }
    
    private func saveHistory(_ samples: [ThermalHistorySample]) {
        if let data = try? JSONEncoder().encode(samples) {
            try? data.write(to: historyFileURL, options: .atomic)
        }
    }
    
    public func runDiagnostic() {
        guard !isScanning else { return }
        DispatchQueue.main.async {
            self.isScanning = true
        }
        
        queue.async { [weak self] in
            guard let self = self else { return }
            
            let processes = self.fetchTopProcesses()
            let (battTemp, virtTemp, sysPowerIn, isCharging, adapterWatts) = self.fetchThermalHardware()
            let (swapMB, totalRamGB, compressedMB) = self.fetchMemoryAndSwap()
            let uptimeSec = ProcessInfo.processInfo.systemUptime
            let upDays = Int(uptimeSec / 86400)
            let upHours = Int((uptimeSec.truncatingRemainder(dividingBy: 86400)) / 3600)
            let osThermal = ProcessInfo.processInfo.thermalState
            
            let builtCards = self.buildDiagnosticCards(
                processes: processes,
                battTemp: battTemp,
                virtTemp: virtTemp,
                sysPowerIn: sysPowerIn,
                isCharging: isCharging,
                adapterWatts: adapterWatts,
                swapMB: swapMB,
                totalRamGB: totalRamGB,
                compressedMB: compressedMB,
                upDays: upDays,
                upHours: upHours,
                osThermal: osThermal
            )
            
            let coreCount = Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
            let rawCpuSum = processes.reduce(0.0) { $0 + $1.cpuPercent }
            let normalizedCpu = min(100.0, rawCpuSum / coreCount)
            let effectiveTemp = virtTemp > 0 ? virtTemp : battTemp
            
            let overallSev: ThermalSeverity
            if osThermal == .critical || effectiveTemp >= 45.0 {
                overallSev = .critical
            } else if osThermal == .serious || effectiveTemp >= 39.0 || normalizedCpu >= 55.0 {
                overallSev = .high
            } else if osThermal == .fair || effectiveTemp >= 34.5 || normalizedCpu >= 20.0 {
                overallSev = .moderate
            } else {
                overallSev = .optimal
            }
            
            let thermalStr: String
            switch osThermal {
            case .nominal: thermalStr = loc("thermal_state_nominal")
            case .fair: thermalStr = loc("thermal_state_fair")
            case .serious: thermalStr = loc("thermal_state_serious")
            case .critical: thermalStr = loc("thermal_state_critical")
            @unknown default: thermalStr = loc("thermal_state_nominal")
            }
            
            let headline: String
            let summary: String
            switch overallSev {
            case .critical:
                headline = loc("thermal_head_critical")
                summary = loc("thermal_sum_critical")
            case .high:
                headline = loc("thermal_head_high")
                summary = loc("thermal_sum_high")
            case .moderate:
                headline = loc("thermal_head_moderate")
                summary = loc("thermal_sum_moderate")
            case .optimal:
                headline = loc("thermal_head_optimal")
                summary = loc("thermal_sum_optimal")
            }
            
            let now = Date()
            let topProc = processes.first?.name ?? "macOS"
            let activeWatts = sysPowerIn > 0 ? sysPowerIn : BatteryService.shared.snapshot.systemPower
            let newSample = ThermalHistorySample(
                id: UUID(),
                timestamp: now,
                tempC: effectiveTemp,
                batteryTempC: battTemp,
                cpuNormalizedPercent: normalizedCpu,
                powerWatts: activeWatts,
                topProcessName: topProc,
                isCharging: isCharging,
                severityRaw: overallSev.rawValue
            )
            
            DispatchQueue.main.async {
                self.topProcesses = Array(processes.prefix(10))
                self.batteryTempC = battTemp
                self.virtualTempC = virtTemp
                self.systemPowerInW = sysPowerIn
                self.swapUsedMB = swapMB
                self.uptimeDays = upDays
                self.uptimeHours = upHours
                self.totalCpuUsage = normalizedCpu
                self.thermalStateLabel = thermalStr
                self.overallSeverity = overallSev
                self.overallHeadline = headline
                self.overallSummary = summary
                self.cards = builtCards
                self.lastUpdated = now
                self.isScanning = false
                
                var updatedHist = self.tempHistory
                if let last = updatedHist.last {
                    if now.timeIntervalSince(last.timestamp) >= 20.0 {
                        updatedHist.append(newSample)
                    } else {
                        updatedHist[updatedHist.count - 1] = newSample
                    }
                } else {
                    updatedHist.append(newSample)
                }
                if updatedHist.count > 36 {
                    updatedHist = Array(updatedHist.suffix(36))
                }
                self.tempHistory = updatedHist
                self.queue.async {
                    self.saveHistory(updatedHist)
                }
            }
        }
    }
    
    private func severityRank(_ s: ThermalSeverity) -> Int {
        switch s {
        case .optimal: return 0
        case .moderate: return 1
        case .high: return 2
        case .critical: return 3
        }
    }
    
    private func fetchTopProcesses() -> [ThermalProcessItem] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-Ao", "pid=,pcpu=,pmem=,comm="]
        let pipe = Pipe()
        task.standardOutput = pipe
        
        var items: [ThermalProcessItem] = []
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            guard let out = String(data: data, encoding: .utf8) else { return [] }
            
            for line in out.components(separatedBy: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty { continue }
                let parts = trimmed.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
                guard parts.count == 4,
                      let pid = Int32(parts[0]),
                      let cpu = Double(parts[1]),
                      let mem = Double(parts[2]) else { continue }
                
                let fullPath = String(parts[3])
                let procName = URL(fileURLWithPath: fullPath).lastPathComponent
                if procName == "ps" || procName == "BatteryScope" { continue }
                if cpu < 0.5 && mem < 1.5 { continue }
                
                let (cat, hex, icon) = classifyProcess(procName)
                items.append(ThermalProcessItem(
                    id: pid,
                    name: procName,
                    cpuPercent: cpu,
                    memPercent: mem,
                    category: cat,
                    colorHex: hex,
                    icon: icon
                ))
            }
        } catch {}
        
        return items.sorted { $0.cpuPercent > $1.cpuPercent }
    }
    
    private func classifyProcess(_ name: String) -> (String, String, String) {
        let lower = name.lowercased()
        if lower.contains("avconferenced") || lower.contains("vtdecoder") || lower.contains("screen sharing") || lower.contains("windowserver") || lower.contains("teamviewer") || lower.contains("anydesk") || lower.contains("zoom") {
            return (loc("thermal_cat_video"), "FF3B80", "video.fill")
        }
        if lower.contains("searchpartyd") || lower.contains("mds") || lower.contains("cloudd") || lower.contains("fileproviderd") || lower.contains("backupd") || lower.contains("photolibraryd") || lower.contains("mobileassetd") {
            return (loc("thermal_cat_daemon"), "FFB703", "gearshape.2.fill")
        }
        if lower.contains("firefox") || lower.contains("chrome") || lower.contains("safari") || lower.contains("webkit") || lower.contains("antigravity") || lower.contains("electron") || lower.contains("xcode") {
            return (loc("thermal_cat_app"), "3A86FF", "app.badge.fill")
        }
        return (loc("thermal_cat_system"), "00F5D4", "cpu")
    }
    
    private func fetchThermalHardware() -> (Double, Double, Double, Bool, Int) {
        var battTemp = BatteryService.shared.snapshot.temperature
        var virtTemp = battTemp
        var sysPowerIn = 0.0
        var isCharging = BatteryService.shared.snapshot.isCharging
        var adapterWatts = 0
        
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        task.arguments = ["-r", "-c", "AppleSmartBattery", "-a"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            if let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [[String: Any]],
               let dict = plist.first {
                if let t = dict["Temperature"] as? Int {
                    battTemp = Double(t) / 100.0
                }
                if let vt = dict["VirtualTemperature"] as? Int {
                    virtTemp = Double(vt) / 100.0
                }
                if let chg = dict["IsCharging"] as? Bool {
                    isCharging = chg
                }
                if let pwr = dict["PowerTelemetryData"] as? [String: Any],
                   let sysIn = pwr["SystemPowerIn"] as? Int {
                    sysPowerIn = Double(sysIn) / 1000.0
                }
                if let ad = dict["AdapterDetails"] as? [String: Any],
                   let w = ad["Watts"] as? Int {
                    adapterWatts = w
                }
            }
        } catch {}
        
        return (battTemp, virtTemp, sysPowerIn, isCharging, adapterWatts)
    }
    
    private func fetchMemoryAndSwap() -> (Double, Double, Double) {
        let totalRamGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        var swapUsedMB = 0.0
        var compressedMB = 0.0
        
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/sysctl")
        task.arguments = ["vm.swapusage"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            if let out = String(data: data, encoding: .utf8) {
                // Example: vm.swapusage: total = 2048.00M  used = 1124.50M  free = 923.50M
                if let range = out.range(of: #"used = ([0-9.]+)([MG])"#, options: .regularExpression) {
                    let sub = String(out[range])
                    let numStr = sub.replacingOccurrences(of: "used = ", with: "").dropLast()
                    if let val = Double(numStr) {
                        swapUsedMB = sub.hasSuffix("G") ? val * 1024.0 : val
                    }
                }
            }
        } catch {}
        
        let vmTask = Process()
        vmTask.executableURL = URL(fileURLWithPath: "/usr/bin/vm_stat")
        let vmPipe = Pipe()
        vmTask.standardOutput = vmPipe
        do {
            try vmTask.run()
            let data = vmPipe.fileHandleForReading.readDataToEndOfFile()
            vmTask.waitUntilExit()
            if let out = String(data: data, encoding: .utf8) {
                var pageSize = 16384.0
                if let psRange = out.range(of: #"page size of (\d+) bytes"#, options: .regularExpression) {
                    let s = String(out[psRange]).components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                    if let p = Double(s), p > 0 { pageSize = p }
                }
                for line in out.components(separatedBy: "\n") {
                    if line.contains("Pages occupied by compressor:") {
                        let digits = line.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                        if let pages = Double(digits) {
                            compressedMB = (pages * pageSize) / 1_048_576.0
                        }
                    }
                }
            }
        } catch {}
        
        return (swapUsedMB, totalRamGB, compressedMB)
    }
    
    private func buildDiagnosticCards(
        processes: [ThermalProcessItem],
        battTemp: Double,
        virtTemp: Double,
        sysPowerIn: Double,
        isCharging: Bool,
        adapterWatts: Int,
        swapMB: Double,
        totalRamGB: Double,
        compressedMB: Double,
        upDays: Int,
        upHours: Int,
        osThermal: ProcessInfo.ThermalState
    ) -> [ThermalCauseCard] {
        var result: [ThermalCauseCard] = []
        
        // 1. Sensor Térmico & Ventiladores (Circle, Red/Amber/Cyan)
        let sensorSev: ThermalSeverity = (osThermal == .critical || virtTemp >= 45.0) ? .critical :
            (osThermal == .serious || virtTemp >= 39.0) ? .high :
            (osThermal == .fair || virtTemp >= 34.0) ? .moderate : .optimal
        result.append(ThermalCauseCard(
            id: "thermal_sensor",
            title: loc("thermal_card_sensor_title"),
            subtitle: loc("thermal_card_sensor_sub"),
            metricValue: formatTemp(virtTemp > 0 ? virtTemp : battTemp),
            detailText: String(format: loc("thermal_card_sensor_detail"), formatTemp(battTemp), formatTemp(virtTemp)),
            recommendation: sensorSev == .optimal ? loc("thermal_card_sensor_rec_ok") : loc("thermal_card_sensor_rec_hot"),
            icon: "thermometer.sun.fill",
            colorHex: sensorSev == .critical ? "FF3B80" : (sensorSev == .high ? "FFB703" : "00F5D4"),
            shape: .circle,
            severity: sensorSev
        ))
        
        // 2. Sesiones Remotas & Video (RoundedSquare, Pink/Orange)
        let videoProcs = processes.filter {
            let l = $0.name.lowercased()
            return l.contains("avconferenced") || l.contains("vtdecoder") || l.contains("screen sharing") || l.contains("windowserver") || l.contains("teamviewer") || l.contains("anydesk") || l.contains("zoom")
        }
        let videoCpu = videoProcs.reduce(0.0) { $0 + $1.cpuPercent }
        let videoSev: ThermalSeverity = videoCpu >= 140.0 ? .critical : (videoCpu >= 80.0 ? .high : (videoCpu >= 30.0 ? .moderate : .optimal))
        let topVideoNames = videoProcs.prefix(3).map { $0.name }.joined(separator: ", ")
        result.append(ThermalCauseCard(
            id: "remote_video",
            title: loc("thermal_card_video_title"),
            subtitle: loc("thermal_card_video_sub"),
            metricValue: String(format: "%.0f%% CPU", videoCpu),
            detailText: topVideoNames.isEmpty ? loc("thermal_card_video_none") : String(format: loc("thermal_card_video_detail"), topVideoNames),
            recommendation: videoSev == .optimal || videoSev == .moderate ? loc("thermal_card_video_rec_ok") : loc("thermal_card_video_rec_hot"),
            icon: "video.badge.waveform.fill",
            colorHex: videoSev == .optimal ? "00E5C8" : "FF3B80",
            shape: .roundedSquare,
            severity: videoSev
        ))
        
        // 3. Daemons en Segundo Plano (Hexagon, Amber)
        let daemonProcs = processes.filter {
            let l = $0.name.lowercased()
            return l.contains("searchpartyd") || l.contains("mds") || l.contains("cloudd") || l.contains("fileproviderd") || l.contains("backupd") || l.contains("photolibraryd") || l.contains("mobileassetd")
        }
        let daemonCpu = daemonProcs.reduce(0.0) { $0 + $1.cpuPercent }
        let daemonSev: ThermalSeverity = daemonCpu >= 100.0 ? .critical : (daemonCpu >= 50.0 ? .high : (daemonCpu >= 15.0 ? .moderate : .optimal))
        let topDaemonNames = daemonProcs.prefix(3).map { "\($0.name) (\(Int($0.cpuPercent))%)" }.joined(separator: ", ")
        result.append(ThermalCauseCard(
            id: "background_daemons",
            title: loc("thermal_card_daemon_title"),
            subtitle: loc("thermal_card_daemon_sub"),
            metricValue: String(format: "%.0f%% CPU", daemonCpu),
            detailText: topDaemonNames.isEmpty ? loc("thermal_card_daemon_none") : topDaemonNames,
            recommendation: daemonSev == .optimal ? loc("thermal_card_daemon_rec_ok") : loc("thermal_card_daemon_rec_hot"),
            icon: "gearshape.2.fill",
            colorHex: daemonSev == .optimal ? "38EF7D" : "FFB703",
            shape: .hexagon,
            severity: daemonSev
        ))
        
        // 4. Calor por Carga Rápida USB-C (Diamond, Orange/Cyan)
        let chargeSev: ThermalSeverity = (isCharging && sysPowerIn >= 28.0) ? .high : (isCharging ? .moderate : .optimal)
        result.append(ThermalCauseCard(
            id: "charging_heat",
            title: loc("thermal_card_charge_title"),
            subtitle: loc("thermal_card_charge_sub"),
            metricValue: isCharging ? String(format: "%.1f W", sysPowerIn) : loc("thermal_on_battery"),
            detailText: isCharging ? String(format: loc("thermal_card_charge_detail"), adapterWatts > 0 ? adapterWatts : 60, sysPowerIn) : loc("thermal_card_charge_batt_detail"),
            recommendation: chargeSev == .high ? loc("thermal_card_charge_rec_hot") : loc("thermal_card_charge_rec_ok"),
            icon: "bolt.shield.fill",
            colorHex: chargeSev == .high ? "FB8500" : "00F5D4",
            shape: .diamond,
            severity: chargeSev
        ))
        
        // 5. Presión de RAM & Swap en SSD (Capsule, Purple/Blue)
        let ramSev: ThermalSeverity = swapMB >= 1500 ? .high : (swapMB >= 500 || compressedMB >= 1000 ? .moderate : .optimal)
        result.append(ThermalCauseCard(
            id: "memory_swap",
            title: loc("thermal_card_ram_title"),
            subtitle: loc("thermal_card_ram_sub"),
            metricValue: swapMB >= 1024 ? String(format: "%.1f GB Swap", swapMB / 1024.0) : String(format: "%.0f MB Swap", swapMB),
            detailText: String(format: loc("thermal_card_ram_detail"), totalRamGB, compressedMB),
            recommendation: ramSev == .optimal ? loc("thermal_card_ram_rec_ok") : loc("thermal_card_ram_rec_hot"),
            icon: "memorychip.fill",
            colorHex: ramSev == .high ? "9D4EDD" : "3A86FF",
            shape: .capsule,
            severity: ramSev
        ))
        
        // 6. Tiempo Encendido (Uptime) (Shield, Emerald/Amber)
        let uptimeSev: ThermalSeverity = upDays >= 14 ? .high : (upDays >= 7 ? .moderate : .optimal)
        result.append(ThermalCauseCard(
            id: "system_uptime",
            title: loc("thermal_card_uptime_title"),
            subtitle: loc("thermal_card_uptime_sub"),
            metricValue: upDays > 0 ? "\(upDays)d \(upHours)h" : "\(upHours)h",
            detailText: String(format: loc("thermal_card_uptime_detail"), upDays, upHours),
            recommendation: uptimeSev == .optimal ? loc("thermal_card_uptime_rec_ok") : loc("thermal_card_uptime_rec_hot"),
            icon: "clock.arrow.circlepath",
            colorHex: uptimeSev == .high ? "FFB703" : "00E5C8",
            shape: .shield,
            severity: uptimeSev
        ))
        
        return result
    }
}
