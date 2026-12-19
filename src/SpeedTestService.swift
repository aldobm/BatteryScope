import Foundation
import SwiftUI

public enum SpeedTestPhase: Equatable {
    case idle
    case download
    case upload
    case completed
    case failed(String)
}

public struct SpeedTestRecord: Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let downloadMbps: Double
    public let uploadMbps: Double
    public let pingMs: Double
    public let responsivenessRPM: Int
    public let interfaceName: String
    public let serverHost: String
    public let powerWatts: Double
    
    public var shortTime: String {
        let f = DateFormatter()
        f.dateFormat = "dd MMM, HH:mm"
        return f.string(from: timestamp)
    }
}

public class SpeedTestService: ObservableObject {
    public static let shared = SpeedTestService()
    
    @Published public var phase: SpeedTestPhase = .idle
    @Published public var downloadMbps: Double = 0.0
    @Published public var uploadMbps: Double = 0.0
    @Published public var pingMs: Double = 0.0
    @Published public var responsivenessRPM: Int = 0
    @Published public var interfaceName: String = "--"
    @Published public var serverHost: String = "--"
    @Published public var dlTransferredMB: Double = 0.0
    @Published public var ulTransferredMB: Double = 0.0
    @Published public var testPowerWatts: Double = 0.0
    @Published public var history: [SpeedTestRecord] = []
    
    private var currentProcess: Process?
    private var isCancelled = false
    private let queue = DispatchQueue(label: "com.batteryscope.speedtest", qos: .userInitiated)
    
    private var historyURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("BatteryScope", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("speedtest_history.json")
    }
    
    private init() {
        loadHistory()
    }
    
    public var isRunning: Bool {
        phase == .download || phase == .upload
    }
    
    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyURL),
              let decoded = try? JSONDecoder().decode([SpeedTestRecord].self, from: data) else { return }
        self.history = decoded
    }
    
    private func saveHistory(_ items: [SpeedTestRecord]) {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }
    
    public func cancelTest() {
        isCancelled = true
        currentProcess?.terminate()
        currentProcess = nil
        DispatchQueue.main.async {
            self.phase = .idle
        }
    }
    
    public func startSpeedTest() {
        guard !isRunning else { return }
        isCancelled = false
        
        DispatchQueue.main.async {
            self.downloadMbps = 0.0
            self.uploadMbps = 0.0
            self.pingMs = 0.0
            self.responsivenessRPM = 0
            self.dlTransferredMB = 0.0
            self.ulTransferredMB = 0.0
            self.testPowerWatts = BatteryService.shared.snapshot.systemPower
            self.phase = .download
        }
        
        queue.async { [weak self] in
            guard let self = self else { return }
            
            // Phase 1: Download + Base RTT (-u skips upload so we measure download cleanly first)
            guard let dlJson = self.runNetworkQuality(args: ["-c", "-u", "-M", "6"]) else {
                if !self.isCancelled {
                    DispatchQueue.main.async {
                        self.phase = .failed(loc("speed_err_network"))
                    }
                }
                return
            }
            if self.isCancelled { return }
            
            let dlBps = dlJson["dl_throughput"] as? Double ?? 0.0
            let dlMbpsVal = dlBps / 1_000_000.0
            let rtt = dlJson["base_rtt"] as? Double ?? 0.0
            let iface = dlJson["interface_name"] as? String ?? "en0"
            let endpoint = dlJson["test_endpoint"] as? String ?? "aaplimg.com"
            let dlBytes = dlJson["dl_bytes_transferred"] as? Double ?? 0.0
            let dlRpm = dlJson["responsiveness"] as? Int ?? 0
            
            DispatchQueue.main.async {
                self.downloadMbps = dlMbpsVal
                self.pingMs = rtt
                self.interfaceName = iface
                self.serverHost = endpoint
                self.dlTransferredMB = dlBytes / 1_048_576.0
                self.responsivenessRPM = dlRpm
                self.testPowerWatts = BatteryService.shared.snapshot.systemPower
                self.phase = .upload
            }
            
            // Phase 2: Upload (-d skips download)
            guard let ulJson = self.runNetworkQuality(args: ["-c", "-d", "-M", "6"]) else {
                if !self.isCancelled {
                    DispatchQueue.main.async {
                        self.phase = .failed(loc("speed_err_network"))
                    }
                }
                return
            }
            if self.isCancelled { return }
            
            let ulBps = ulJson["ul_throughput"] as? Double ?? 0.0
            let ulMbpsVal = ulBps / 1_000_000.0
            let ulBytes = ulJson["ul_bytes_transferred"] as? Double ?? 0.0
            let ulRpm = ulJson["responsiveness"] as? Int ?? 0
            let finalRpm = max(dlRpm, ulRpm)
            let finalWatts = BatteryService.shared.snapshot.systemPower
            
            let record = SpeedTestRecord(
                id: UUID(),
                timestamp: Date(),
                downloadMbps: dlMbpsVal,
                uploadMbps: ulMbpsVal,
                pingMs: rtt,
                responsivenessRPM: finalRpm,
                interfaceName: iface,
                serverHost: endpoint,
                powerWatts: finalWatts
            )
            
            DispatchQueue.main.async {
                self.uploadMbps = ulMbpsVal
                self.ulTransferredMB = ulBytes / 1_048_576.0
                self.responsivenessRPM = finalRpm
                self.testPowerWatts = finalWatts
                self.phase = .completed
                
                var updated = self.history
                updated.insert(record, at: 0)
                if updated.count > 12 {
                    updated = Array(updated.prefix(12))
                }
                self.history = updated
                self.queue.async {
                    self.saveHistory(updated)
                }
            }
        }
    }
    
    private func runNetworkQuality(args: [String]) -> [String: Any]? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        self.currentProcess = task
        
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            self.currentProcess = nil
            
            if isCancelled { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
                return nil
            }
            return json
        } catch {
            self.currentProcess = nil
            return nil
        }
    }
}
