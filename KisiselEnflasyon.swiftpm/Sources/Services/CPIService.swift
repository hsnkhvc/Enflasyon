import Foundation

/// TÜFE verisini repo'daki statik JSON'dan indirir; ilk adres olmazsa sıradakini dener.
enum CPIService {
    static func fetch(from urls: [URL] = CPIDefaults.remoteURLs) async throws -> [CPIReference] {
        var lastError: Error = URLError(.badURL)
        for url in urls {
            do {
                var request = URLRequest(url: url)
                request.cachePolicy = .reloadIgnoringLocalCacheData
                request.timeoutInterval = 15
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                let refs = try JSONDecoder().decode(CPIFile.self, from: data).veriler
                if !refs.isEmpty { return refs }
                throw URLError(.cannotParseResponse)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    struct CPIFile: Decodable {
        var veriler: [CPIReference]
    }
}
