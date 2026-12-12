import Foundation

/// TÜFE verisini GitHub Pages'teki statik JSON'dan indirir.
enum CPIService {
    static func fetch(from url: URL = CPIDefaults.remoteURL) async throws -> [CPIReference] {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(CPIFile.self, from: data).veriler
    }

    struct CPIFile: Decodable {
        var veriler: [CPIReference]
    }
}
