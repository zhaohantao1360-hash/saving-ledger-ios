import Foundation

struct Deposit: Identifiable, Codable {
    var id: UUID = UUID()
    var amount: Double
    var note: String
    var date: Date = Date()
}

struct AppState: Codable {
    var goalName: String = "我的存钱目标"
    var target: Double = 10000
    var deadline: Date = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    var initial: Double = 0
    var records: [Deposit] = []
}

final class Store: ObservableObject {
    @Published var state: AppState {
        didSet { persist() }
    }

    private static let key = "saving-ledger-state-v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: Store.key),
           let decoded = try? JSONDecoder().decode(AppState.self, from: data) {
            state = decoded
        } else {
            state = AppState()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Store.key)
        }
    }

    var saved: Double {
        state.initial + state.records.reduce(0) { $0 + $1.amount }
    }

    func add(amount: Double, note: String) {
        guard amount > 0 else { return }
        state.records.append(Deposit(amount: amount, note: note))
    }

    func delete(_ rec: Deposit) {
        state.records.removeAll { $0.id == rec.id }
    }
}

enum Money {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        return f
    }()

    static func s(_ n: Double) -> String {
        "¥" + (formatter.string(from: NSNumber(value: n)) ?? "0")
    }

    static func plain(_ n: Double) -> String {
        let v = (n * 100).rounded() / 100
        if v == v.rounded() { return String(Int(v)) }
        return String(v)
    }
}
