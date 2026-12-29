import OSLog

extension Logger {
    init(category: String) {
        self.init(subsystem: "io.github.msoud2509.pineapplejuiced", category: category)
    }
}
