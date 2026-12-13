import Foundation

/// Güncel kurlar (TCMB) ve altın fiyatı (ons × dolar kuru).
enum RateService {
    static let tcmbURL = URL(string: "https://www.tcmb.gov.tr/kurlar/today.xml")!
    static let goldURL = URL(string: "https://api.gold-api.com/price/XAU")!

    struct Output {
        var quotes: [AssetQuote]
        var date: Date
        var goldAvailable: Bool
    }

    enum RateError: Error { case currencies }

    static func fetch() async throws -> Output {
        let session = URLSession(configuration: .ephemeral)
        var request = URLRequest(url: tcmbURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/xml", forHTTPHeaderField: "Accept")
        let (data, _) = try await session.data(for: request)
        let xml = String(decoding: data, as: UTF8.self)
        let currencies = MarketRates.parseTCMB(xml)
        guard currencies["USD"] != nil else { throw RateError.currencies }
        let date = MarketRates.parseTCMBDate(xml) ?? Date()

        var ounce: Double?
        let goldRequest = URLRequest(url: goldURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        if let gold = try? await session.data(for: goldRequest) {
            ounce = MarketRates.parseGoldOunceUSD(gold.0)
        }
        return Output(quotes: MarketRates.quotes(currencies: currencies, goldOunceUSD: ounce, date: Date()),
                      date: date, goldAvailable: ounce != nil)
    }
}
