//
//  RAWGService.swift
//  Spawne
//
//  Created by Guest User on 26/12/2026.
//
import Foundation

// MARK: RAWG game model

struct RAWGGame: Codable, Identifiable {

    let id: Int
    let name: String
    let background_image: String?
    let released: String?
    let rating: Double?
    let genres: [RAWGGenre]?
    let platforms: [RAWGPlatformEntry]?
}

struct RAWGGenre: Codable {
    let id: Int
    let name: String
}

struct RAWGPlatformEntry: Codable {
    let platform: RAWGPlatform
}

struct RAWGPlatform: Codable {
    let id: Int
    let name: String
}

struct RAWGResponse: Codable {
    let results: [RAWGGame]
}

// MARK: Detailed game information

struct RAWGGameDetails: Codable, Identifiable {

    let id: Int
    let name: String
    let description_raw: String?
    let background_image: String?
    let background_image_additional: String?
    let released: String?
    let rating: Double?
    let ratings_count: Int?
    let metacritic: Int?
    let website: String?
    let genres: [RAWGGenre]?
    let platforms: [RAWGPlatformEntry]?
    let developers: [RAWGCompany]?
    let publishers: [RAWGCompany]?
    let esrb_rating: RAWGAgeRating?
}

struct RAWGCompany: Codable {
    let id: Int
    let name: String
}

struct RAWGAgeRating: Codable {
    let id: Int
    let name: String
}

// MARK: RAWG API errors

enum RAWGError: LocalizedError {

    case invalidURL
    case invalidResponse
    case requestFailed(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid RAWG API URL."
        case .invalidResponse:
            return "Invalid response from RAWG."
        case .requestFailed(let statusCode):
            return "RAWG request failed: \(statusCode)"
        }
    }
}

// MARK: RAWG API service

final class RAWGService {

    static let shared = RAWGService()

    private let baseURL = "https://api.rawg.io/api"

    private let apiKey = "ef4388c60f8b46a8a04bf45f67fc9a4e"

    private init() {}

    // MARK: Retrieve games from the catalog

    func fetchGames(
        search: String = "",
        page: Int = 1
    ) async throws -> [RAWGGame] {

        guard var components = URLComponents(
            string: "\(baseURL)/games"
        ) else {
            throw RAWGError.invalidURL
        }

        var queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "page", value: String(page))
        ]

        if !search.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty {

            queryItems.append(
                URLQueryItem(name: "search", value: search)
            )

        } else {

            queryItems.append(
                URLQueryItem(name: "ordering", value: "-added")
            )
        }

        components.queryItems = queryItems

        guard let url = components.url else {
            throw RAWGError.invalidURL
        }

        let result: RAWGResponse = try await performRequest(url)

        return result.results
    }

    // MARK: Retrieve individual game details

    func fetchGameDetails(
        gameId: Int
    ) async throws -> RAWGGameDetails {

        guard var components = URLComponents(
            string: "\(baseURL)/games/\(gameId)"
        ) else {
            throw RAWGError.invalidURL
        }

        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey)
        ]

        guard let url = components.url else {
            throw RAWGError.invalidURL
        }

        let details: RAWGGameDetails = try await performRequest(url)

        return details
    }

    // MARK: Shared API request handler

    private func performRequest<T: Decodable>(
        _ url: URL
    ) async throws -> T {

        let (data, response) = try await URLSession.shared
            .data(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw RAWGError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw RAWGError.requestFailed(httpResponse.statusCode)
        }

        return try JSONDecoder().decode(T.self, from: data)
    }
}
