import Network

/// Есть ли подключение к интернету: без него реклама недоступна, жизнь покупается за очки.
enum Net {
    private static let monitor = NWPathMonitor()
    private static var began = false
    static private(set) var online = true
    static func start() {
        if began { return }
        began = true
        monitor.pathUpdateHandler = { p in DispatchQueue.main.async { online = p.status == .satisfied } }
        monitor.start(queue: DispatchQueue(label: "net"))
    }
}
