import Foundation
import PDFKit

struct BookMetadata: Equatable, Sendable, Codable {
    let title: String
    let workTitle: String?
    let author: String?
    let isbn: String?
    let publisher: String?
    let publicationYear: Int?
    let editionLabel: String?
    let coverURL: URL?
    let source: BookMetadataSource
    let openLibraryEditionID: String?
    let openLibraryWorkID: String?
    let googleBooksVolumeID: String?

    var displayEditionLabel: String {
        if let editionLabel, !editionLabel.isEmpty {
            return editionLabel
        }

        var parts: [String] = []
        if let publicationYear {
            parts.append(String(publicationYear))
        }
        if let publisher, !publisher.isEmpty {
            parts.append(publisher)
        }
        if parts.isEmpty {
            return source.rawValue
        }
        return parts.joined(separator: " · ")
    }
}

struct BookMetadataQuery: Equatable, Sendable {
    let title: String?
    let author: String?
    let isbn: String?

    var cacheKey: String {
        let isbnKey = isbn?.filter(\.isNumber) ?? ""
        if !isbnKey.isEmpty {
            return "isbn:\(isbnKey)"
        }

        let normalizedTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedAuthor = (author ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "title:\(normalizedTitle)|author:\(normalizedAuthor)"
    }
}

enum BookIdentificationOutcome: Equatable, Sendable {
    case applied(BookMetadata)
    case needsSelection([BookMetadata])
    case none
}

@MainActor
protocol BookMetadataProviding {
    func search(for query: BookMetadataQuery, useCache: Bool) async -> [BookMetadata]
}

extension BookMetadataProviding {
    func search(for query: BookMetadataQuery) async -> [BookMetadata] {
        await search(for: query, useCache: true)
    }

    func identificationOutcome(for query: BookMetadataQuery) async -> BookIdentificationOutcome {
        let candidates = await search(for: query, useCache: true)
        if candidates.isEmpty {
            return .none
        }

        if query.isbn != nil || candidates.count == 1 {
            return .applied(candidates[0])
        }

        return .needsSelection(candidates)
    }
}

@MainActor
final class BookMetadataService: BookMetadataProviding {
    private let providers: [BookMetadataProvider]
    private let cache: BookMetadataCache

    init(
        providers: [BookMetadataProvider] = [
            OpenLibraryMetadataProvider(),
            GoogleBooksMetadataProvider()
        ],
        cache: BookMetadataCache = BookMetadataCache()
    ) {
        self.providers = providers
        self.cache = cache
    }

    func search(for query: BookMetadataQuery, useCache: Bool) async -> [BookMetadata] {
        if useCache, let cached = cache.results(for: query) {
            return cached
        }

        var results: [BookMetadata] = []
        for provider in providers {
            results = await provider.search(query: query)
            if !results.isEmpty {
                break
            }
        }

        cache.store(results, for: query)
        return results
    }
}

@MainActor
protocol BookMetadataProvider {
    func search(query: BookMetadataQuery) async -> [BookMetadata]
}

struct PDFMetadataExtractor {
    func extractQuery(from document: PDFDocument, sourceURL: URL) -> BookMetadataQuery {
        let attributes = document.documentAttributes ?? [:]
        let attributeTitle = normalizedString(attributes[PDFDocumentAttribute.titleAttribute] as? String)
        let attributeAuthor = normalizedString(attributes[PDFDocumentAttribute.authorAttribute] as? String)

        var candidateText = [
            attributeTitle,
            attributeAuthor,
            normalizedString(attributes[PDFDocumentAttribute.subjectAttribute] as? String),
            normalizedString(attributes[PDFDocumentAttribute.creatorAttribute] as? String),
            normalizedString(attributes[PDFDocumentAttribute.keywordsAttribute] as? String)
        ]
        .compactMap { $0 }

        let pageSampleCount = min(document.pageCount, 8)
        if pageSampleCount > 0 {
            let pageText = (0..<pageSampleCount)
                .compactMap { document.page(at: $0)?.string }
                .joined(separator: "\n")
            candidateText.append(pageText)
        }

        let isbn = firstISBN(in: candidateText.joined(separator: "\n"))
        let fallbackTitle = normalizedFilename(sourceURL.deletingPathExtension().lastPathComponent)
        let resolvedTitle = attributeTitle ?? fallbackTitle

        return BookMetadataQuery(
            title: resolvedTitle,
            author: attributeAuthor,
            isbn: isbn
        )
    }

    private func normalizedString(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private func normalizedFilename(_ filename: String) -> String {
        filename
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func firstISBN(in text: String) -> String? {
        guard !text.isEmpty else { return nil }
        let pattern = #"\b(?:97[89][-\s]?)?(?:\d[-\s]?){9}[\dXx]\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in regex.matches(in: text, range: range) {
            guard let matchRange = Range(match.range, in: text) else { continue }
            let rawCandidate = String(text[matchRange])
            let digits = rawCandidate.uppercased().filter { $0.isNumber || $0 == "X" }

            if digits.count == 13, isValidISBN13(digits) {
                return digits
            }
            if digits.count == 10, isValidISBN10(digits) {
                return digits
            }
        }

        return nil
    }

    private func isValidISBN10(_ isbn: String) -> Bool {
        guard isbn.count == 10 else { return false }

        let characters = Array(isbn)
        let checksum = characters.enumerated().reduce(0) { partial, entry in
            let (index, character) = entry
            let value: Int
            if character == "X" {
                value = 10
            } else {
                value = Int(String(character)) ?? -1000
            }
            return partial + ((10 - index) * value)
        }

        return checksum % 11 == 0
    }

    private func isValidISBN13(_ isbn: String) -> Bool {
        guard isbn.count == 13 else { return false }

        let digits = isbn.compactMap { Int(String($0)) }
        guard digits.count == 13 else { return false }

        let checksum = digits.dropLast().enumerated().reduce(0) { partial, entry in
            let (index, digit) = entry
            return partial + digit * (index.isMultiple(of: 2) ? 1 : 3)
        }

        let checkDigit = (10 - (checksum % 10)) % 10
        return checkDigit == digits.last
    }
}

final class BookMetadataCache {
    private let fileManager: FileManager
    private let directoryURL: URL
    private let timeToLive: TimeInterval

    init(
        fileManager: FileManager = .default,
        directoryURL: URL? = nil,
        timeToLive: TimeInterval = 60 * 60 * 24 * 30
    ) {
        self.fileManager = fileManager
        self.directoryURL = directoryURL ?? AppDirectories.defaultLive(fileManager: fileManager).metadataCacheURL
        self.timeToLive = timeToLive
    }

    func results(for query: BookMetadataQuery) -> [BookMetadata]? {
        let url = fileURL(for: query)
        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: url)
            let record = try JSONDecoder().decode(CacheRecord.self, from: data)
            guard Date().timeIntervalSince(record.storedAt) < timeToLive else {
                try? fileManager.removeItem(at: url)
                return nil
            }
            return record.results
        } catch {
            return nil
        }
    }

    func store(_ results: [BookMetadata], for query: BookMetadataQuery) {
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let record = CacheRecord(storedAt: .now, results: results)
            let data = try JSONEncoder().encode(record)
            try data.write(to: fileURL(for: query), options: .atomic)
        } catch {
            // Cache misses are recoverable; identification can hit the network again later.
        }
    }

    private func fileURL(for query: BookMetadataQuery) -> URL {
        let digest = query.cacheKey.utf8.reduce(into: 0) { partial, byte in
            partial = (partial &* 31) &+ Int(byte)
        }
        let filename = String(format: "%08x.json", UInt32(truncatingIfNeeded: digest))
        return directoryURL.appendingPathComponent(filename, isDirectory: false)
    }

    private struct CacheRecord: Codable {
        let storedAt: Date
        let results: [BookMetadata]
    }
}

private enum MetadataAPIClient {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = [
            "User-Agent": "BooksAndMe/1.0 (macOS local reading library)"
        ]
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()

    static func data(from url: URL) async -> Data? {
        do {
            let (data, response) = try await session.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }
}

private struct OpenLibraryMetadataProvider: BookMetadataProvider {
    func search(query: BookMetadataQuery) async -> [BookMetadata] {
        if let isbn = query.isbn, let edition = await fetchISBNEdition(isbn) {
            return [
                metadata(
                    from: edition,
                    author: query.author,
                    fallbackISBN: isbn,
                    workTitle: query.title
                )
            ].compactMap { $0 }
        }

        guard let searchResponse = await searchWorks(query: query) else {
            return []
        }

        guard let work = searchResponse.docs.first else {
            return []
        }

        let workID = work.workID
        let author = work.authorNames?.first ?? query.author
        if let workID, let editions = await fetchWorkEditions(workID: workID) {
            let mapped = editions.compactMap { edition in
                metadata(
                    from: edition,
                    author: author,
                    fallbackISBN: query.isbn,
                    workTitle: work.title
                )
            }
            if !mapped.isEmpty {
                return Array(deduplicated(mapped).prefix(8))
            }
        }

        return Array(searchResponse.docs.prefix(8).compactMap { document in
            metadata(from: document, query: query)
        })
    }

    private func fetchISBNEdition(_ isbn: String) async -> OpenLibraryEdition? {
        guard let url = URL(string: "https://openlibrary.org/isbn/\(isbn).json") else {
            return nil
        }
        guard let data = await MetadataAPIClient.data(from: url) else {
            return nil
        }
        return try? JSONDecoder().decode(OpenLibraryEdition.self, from: data)
    }

    private func searchWorks(query: BookMetadataQuery) async -> OpenLibrarySearchResponse? {
        guard let url = searchURL(for: query) else {
            return nil
        }
        guard let data = await MetadataAPIClient.data(from: url) else {
            return nil
        }
        return try? JSONDecoder().decode(OpenLibrarySearchResponse.self, from: data)
    }

    private func fetchWorkEditions(workID: String) async -> [OpenLibraryEdition]? {
        var components = URLComponents(string: "https://openlibrary.org/works/\(workID)/editions.json")
        components?.queryItems = [
            URLQueryItem(name: "limit", value: "20")
        ]
        guard let url = components?.url, let data = await MetadataAPIClient.data(from: url) else {
            return nil
        }
        let response = try? JSONDecoder().decode(OpenLibraryEditionsResponse.self, from: data)
        return response?.entries
    }

    private func searchURL(for query: BookMetadataQuery) -> URL? {
        var components = URLComponents(string: "https://openlibrary.org/search.json")
        var items = [
            URLQueryItem(name: "limit", value: "8"),
            URLQueryItem(
                name: "fields",
                value: "key,title,author_name,first_publish_year,isbn,publisher,edition_key,cover_edition_key,cover_i"
            )
        ]

        if let isbn = query.isbn, !isbn.isEmpty {
            items.append(URLQueryItem(name: "isbn", value: isbn))
        } else if let title = query.title, !title.isEmpty {
            items.append(URLQueryItem(name: "title", value: title))
            if let author = query.author, !author.isEmpty {
                items.append(URLQueryItem(name: "author", value: author))
            }
        } else {
            return nil
        }

        components?.queryItems = items
        return components?.url
    }

    private func metadata(
        from edition: OpenLibraryEdition,
        author: String?,
        fallbackISBN: String?,
        workTitle: String?
    ) -> BookMetadata? {
        guard let title = edition.title, !title.isEmpty else {
            return nil
        }

        let isbn = edition.isbn13?.first ?? edition.isbn10?.first ?? fallbackISBN
        let editionID = edition.olid
        let coverURL = coverURL(isbn: isbn, coverID: edition.covers?.first, olid: editionID)
        let year = edition.publishDate.flatMap(parseYear)

        return BookMetadata(
            title: title,
            workTitle: workTitle ?? title,
            author: author,
            isbn: isbn,
            publisher: edition.publishers?.first,
            publicationYear: year,
            editionLabel: editionLabel(year: year, publisher: edition.publishers?.first, pageCount: edition.numberOfPages),
            coverURL: coverURL,
            source: .openLibrary,
            openLibraryEditionID: editionID,
            openLibraryWorkID: edition.workID,
            googleBooksVolumeID: nil
        )
    }

    private func metadata(from document: OpenLibraryDocument, query: BookMetadataQuery) -> BookMetadata? {
        let isbn = document.isbn?.first ?? query.isbn
        let coverURL = coverURL(
            isbn: isbn,
            coverID: document.coverID,
            olid: document.coverEditionKey
        )

        return BookMetadata(
            title: document.title,
            workTitle: document.title,
            author: document.authorNames?.first ?? query.author,
            isbn: isbn,
            publisher: document.publisher?.first,
            publicationYear: document.firstPublishYear,
            editionLabel: editionLabel(
                year: document.firstPublishYear,
                publisher: document.publisher?.first,
                pageCount: nil
            ),
            coverURL: coverURL,
            source: .openLibrary,
            openLibraryEditionID: document.coverEditionKey ?? document.editionKeys?.first,
            openLibraryWorkID: document.workID,
            googleBooksVolumeID: nil
        )
    }

    private func coverURL(isbn: String?, coverID: Int?, olid: String?) -> URL? {
        if let isbn, let url = URL(string: "https://covers.openlibrary.org/b/isbn/\(isbn)-L.jpg?default=false") {
            return url
        }
        if let coverID, let url = URL(string: "https://covers.openlibrary.org/b/id/\(coverID)-L.jpg?default=false") {
            return url
        }
        if let olid, let url = URL(string: "https://covers.openlibrary.org/b/olid/\(olid)-L.jpg?default=false") {
            return url
        }
        return nil
    }

    private func editionLabel(year: Int?, publisher: String?, pageCount: Int?) -> String {
        var parts: [String] = []
        if let year {
            parts.append(String(year))
        }
        if let publisher, !publisher.isEmpty {
            parts.append(publisher)
        }
        if let pageCount {
            parts.append("\(pageCount) pages")
        }
        return parts.joined(separator: " · ")
    }

    private func parseYear(_ value: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"\b(1[5-9]\d{2}|20\d{2})\b"#) else {
            return Int(value.prefix(4))
        }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        guard
            let match = regex.firstMatch(in: value, range: range),
            let matchRange = Range(match.range, in: value)
        else {
            return nil
        }
        return Int(value[matchRange])
    }

    private func deduplicated(_ metadata: [BookMetadata]) -> [BookMetadata] {
        var seen = Set<String>()
        return metadata.filter { item in
            let key = item.isbn ?? item.openLibraryEditionID ?? item.coverURL?.absoluteString ?? item.displayEditionLabel
            return seen.insert(key).inserted
        }
    }
}

private struct GoogleBooksMetadataProvider: BookMetadataProvider {
    func search(query: BookMetadataQuery) async -> [BookMetadata] {
        guard let requestURL = requestURL(for: query) else {
            return []
        }

        guard let data = await MetadataAPIClient.data(from: requestURL) else {
            return []
        }

        guard let result = try? JSONDecoder().decode(GoogleBooksVolumesResponse.self, from: data) else {
            return []
        }

        return Array((result.items ?? []).prefix(8).compactMap { item in
            metadata(from: item, query: query)
        })
    }

    private func metadata(from item: GoogleBooksVolume, query: BookMetadataQuery) -> BookMetadata? {
        let volumeInfo = item.volumeInfo
        let isbn = volumeInfo.industryIdentifiers?
            .first(where: { $0.type == "ISBN_13" })?.identifier
            ?? volumeInfo.industryIdentifiers?.first(where: { $0.type == "ISBN_10" })?.identifier
            ?? query.isbn
        let year = volumeInfo.publishedDate.flatMap(parsePublishedYear)
        let publisher = volumeInfo.publisher

        return BookMetadata(
            title: volumeInfo.title,
            workTitle: query.title ?? volumeInfo.title,
            author: volumeInfo.authors?.first ?? query.author,
            isbn: isbn,
            publisher: publisher,
            publicationYear: year,
            editionLabel: {
                var parts: [String] = []
                if let year { parts.append(String(year)) }
                if let publisher, !publisher.isEmpty { parts.append(publisher) }
                return parts.joined(separator: " · ")
            }(),
            coverURL: volumeInfo.imageLinks?.preferredURL,
            source: .googleBooks,
            openLibraryEditionID: nil,
            openLibraryWorkID: nil,
            googleBooksVolumeID: item.id
        )
    }

    private func requestURL(for query: BookMetadataQuery) -> URL? {
        var searchTokens: [String] = []

        if let isbn = query.isbn, !isbn.isEmpty {
            searchTokens.append("isbn:\(isbn)")
        } else {
            if let title = query.title, !title.isEmpty {
                searchTokens.append("intitle:\(title)")
            }
            if let author = query.author, !author.isEmpty {
                searchTokens.append("inauthor:\(author)")
            }
        }

        guard !searchTokens.isEmpty else {
            return nil
        }

        var components = URLComponents(string: "https://www.googleapis.com/books/v1/volumes")
        components?.queryItems = [
            URLQueryItem(name: "q", value: searchTokens.joined(separator: " ")),
            URLQueryItem(name: "maxResults", value: "8")
        ]
        return components?.url
    }

    private func parsePublishedYear(_ value: String) -> Int? {
        Int(value.prefix(4))
    }
}

private struct OpenLibrarySearchResponse: Decodable {
    let docs: [OpenLibraryDocument]
}

private struct OpenLibraryDocument: Decodable {
    let key: String
    let title: String
    let authorNames: [String]?
    let firstPublishYear: Int?
    let isbn: [String]?
    let publisher: [String]?
    let editionKeys: [String]?
    let coverEditionKey: String?
    let coverID: Int?

    var workID: String? {
        key.split(separator: "/").last.map(String.init)
    }

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case authorNames = "author_name"
        case firstPublishYear = "first_publish_year"
        case isbn
        case publisher
        case editionKeys = "edition_key"
        case coverEditionKey = "cover_edition_key"
        case coverID = "cover_i"
    }
}

private struct OpenLibraryEditionsResponse: Decodable {
    let entries: [OpenLibraryEdition]?
}

private struct OpenLibraryKeyRef: Decodable {
    let key: String?
}

private struct OpenLibraryEdition: Decodable {
    let key: String?
    let title: String?
    let publishers: [String]?
    let publishDate: String?
    let isbn13: [String]?
    let isbn10: [String]?
    let covers: [Int]?
    let works: [OpenLibraryKeyRef]?
    let numberOfPages: Int?

    var olid: String? {
        key?.split(separator: "/").last.map(String.init)
    }

    var workID: String? {
        works?.first?.key?.split(separator: "/").last.map(String.init)
    }

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case publishers
        case covers
        case works
        case publishDate = "publish_date"
        case isbn13 = "isbn_13"
        case isbn10 = "isbn_10"
        case numberOfPages = "number_of_pages"
    }
}

private struct GoogleBooksVolumesResponse: Decodable {
    let items: [GoogleBooksVolume]?
}

private struct GoogleBooksVolume: Decodable {
    let id: String
    let volumeInfo: GoogleBooksVolumeInfo
}

private struct GoogleBooksVolumeInfo: Decodable {
    let title: String
    let authors: [String]?
    let publisher: String?
    let publishedDate: String?
    let imageLinks: GoogleBooksImageLinks?
    let industryIdentifiers: [GoogleBooksIdentifier]?
}

private struct GoogleBooksImageLinks: Decodable {
    let extraLarge: String?
    let large: String?
    let medium: String?
    let small: String?
    let thumbnail: String?
    let smallThumbnail: String?

    var preferredURL: URL? {
        let raw = extraLarge ?? large ?? medium ?? small ?? thumbnail ?? smallThumbnail
        guard var value = raw, !value.isEmpty else {
            return nil
        }
        if value.hasPrefix("http://") {
            value = "https://" + value.dropFirst("http://".count)
        }
        return URL(string: value)
    }
}

private struct GoogleBooksIdentifier: Decodable {
    let type: String
    let identifier: String
}
