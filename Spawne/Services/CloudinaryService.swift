import Foundation
import UIKit
import UniformTypeIdentifiers

@MainActor
final class CloudinaryService {

    static let shared = CloudinaryService()

    private nonisolated static let cloudName = "yrd9kv1p"

    nonisolated static func imageURL(_ value: String?) -> URL? {
        guard let value, value.utf8.count <= 2048,
              let url = URL(string: value), url.scheme == "https", url.host == "res.cloudinary.com",
              url.user == nil, url.password == nil, url.port == nil,
              url.path.hasPrefix("/\(cloudName)/image/upload/") else { return nil }
        return url
    }
    private let uploadPreset = "spawne_unsigned"

    // Maximum video file size: 100 MB.
    private let maximumVideoSize: Int64 = 100_000_000

    private init() {}

    // MARK: - Profile Image

    func uploadProfileImage(_ data: Data) async throws -> String {
        try await uploadPhoto(data, fileName: "profile.jpg")
    }

    func uploadTournamentCover(_ data: Data) async throws -> String {
        try await uploadPhoto(data, fileName: "tournament-cover.jpg")
    }

    private func uploadPhoto(_ data: Data, fileName: String) async throws -> String {
        guard
            Self.cloudName != "YOUR_CLOUD_NAME",
            uploadPreset != "YOUR_UNSIGNED_PRESET",
            let image = UIImage(data: data),
            let jpeg = image.jpegData(compressionQuality: 0.8)
        else {
            throw UploadError.invalidImage
        }

        guard jpeg.count <= 10_000_000 else {
            throw UploadError.imageTooLarge
        }

        return try await upload(
            data: jpeg,
            resourceType: "image",
            fileName: fileName,
            mimeType: "image/jpeg"
        )
    }

    // MARK: - Post Image

    func uploadPostImage(_ image: UIImage) async throws -> String {

        guard let jpeg = image.jpegData(compressionQuality: 0.85) else {
            throw UploadError.invalidImage
        }

        guard jpeg.count <= 10_000_000 else {
            throw UploadError.imageTooLarge
        }

        return try await upload(
            data: jpeg,
            resourceType: "image",
            fileName: "post.jpg",
            mimeType: "image/jpeg"
        )
    }

    // MARK: - Post Video

    func uploadPostVideo(from fileURL: URL) async throws -> String {

        let hasAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: fileURL.path) else {
            throw UploadError.invalidVideo
        }

        let attributes = try fileManager.attributesOfItem(
            atPath: fileURL.path
        )

        guard let fileSize = attributes[.size] as? NSNumber else {
            throw UploadError.invalidVideo
        }

        guard fileSize.int64Value <= maximumVideoSize else {
            throw UploadError.videoTooLarge
        }

        let fileExtension = fileURL.pathExtension.isEmpty
            ? "mov"
            : fileURL.pathExtension.lowercased()

        let mimeType = mimeTypeForVideoExtension(fileExtension)

        return try await uploadFile(
            fileURL: fileURL,
            resourceType: "video",
            fileName: "story-video.\(fileExtension)",
            mimeType: mimeType
        )
    }

    // MARK: - Video MIME Type

    private func mimeTypeForVideoExtension(_ fileExtension: String) -> String {

        switch fileExtension.lowercased() {

        case "mp4":
            return "video/mp4"

        case "mov":
            return "video/quicktime"

        case "m4v":
            return "video/x-m4v"

        case "3gp":
            return "video/3gpp"

        case "avi":
            return "video/x-msvideo"

        case "mkv":
            return "video/x-matroska"

        default:
            return UTType(filenameExtension: fileExtension)?.preferredMIMEType
                ?? "application/octet-stream"
        }
    }

    // MARK: - Shared Data Upload

    private func upload(
        data: Data,
        resourceType: String,
        fileName: String,
        mimeType: String
    ) async throws -> String {

        let boundary = UUID().uuidString

        guard let url = makeUploadURL(resourceType: resourceType) else {
            throw UploadError.configuration
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )

        var body = Data()

        body.append(
            Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"upload_preset\"\r\n\r\n\(uploadPreset)\r\n".utf8
            )
        )

        body.append(
            Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\nContent-Type: \(mimeType)\r\n\r\n".utf8
            )
        )

        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        let (responseData, response) = try await URLSession.shared.upload(
            for: request,
            from: body
        )

        return try validateUploadResponse(
            responseData: responseData,
            response: response
        )
    }

    // MARK: - Direct File Upload

    private func uploadFile(
        fileURL: URL,
        resourceType: String,
        fileName: String,
        mimeType: String
    ) async throws -> String {

        guard let url = makeUploadURL(resourceType: resourceType) else {
            throw UploadError.configuration
        }

        let boundary = UUID().uuidString

        var body = Data()

        body.append(
            Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"upload_preset\"\r\n\r\n\(uploadPreset)\r\n".utf8
            )
        )

        body.append(
            Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\nContent-Type: \(mimeType)\r\n\r\n".utf8
            )
        )

        let closingBoundary = Data(
            "\r\n--\(boundary)--\r\n".utf8
        )

        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("upload")

        defer {
            try? FileManager.default.removeItem(at: temporaryURL)
        }

        do {
            let input = try FileHandle(forReadingFrom: fileURL)
            defer {
                try? input.close()
            }

            FileManager.default.createFile(
                atPath: temporaryURL.path,
                contents: nil
            )

            let output = try FileHandle(forWritingTo: temporaryURL)
            defer {
                try? output.close()
            }

            try output.write(contentsOf: body)

            while true {
                let chunk = try input.read(upToCount: 1024 * 1024) ?? Data()

                if chunk.isEmpty {
                    break
                }

                try output.write(contentsOf: chunk)
            }

            try output.write(contentsOf: closingBoundary)

        } catch {
            throw UploadError.invalidVideo
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )

        let (responseData, response) = try await URLSession.shared.upload(
            for: request,
            fromFile: temporaryURL
        )

        return try validateUploadResponse(
            responseData: responseData,
            response: response
        )
    }

    // MARK: - Upload URL

    private func makeUploadURL(resourceType: String) -> URL? {

        guard
            Self.cloudName != "YOUR_CLOUD_NAME",
            uploadPreset != "YOUR_UNSIGNED_PRESET"
        else {
            return nil
        }

        return URL(
            string: "https://api.cloudinary.com/v1_1/\(Self.cloudName)/\(resourceType)/upload"
        )
    }

    // MARK: - Validate Response

    private func validateUploadResponse(
        responseData: Data,
        response: URLResponse
    ) throws -> String {

        guard
            let http = response as? HTTPURLResponse,
            (200...299).contains(http.statusCode)
        else {

            let problem = try? JSONDecoder().decode(
                UploadProblem.self,
                from: responseData
            )

            throw UploadError.rejected(
                problem?.error.message ?? "Cloudinary rejected the upload."
            )
        }

        let payload = try JSONDecoder().decode(
            UploadResponse.self,
            from: responseData
        )

        guard
            let returnedURL = URL(string: payload.secure_url),
            returnedURL.scheme == "https",
            returnedURL.host == "res.cloudinary.com"
        else {
            throw UploadError.invalidURL
        }

        return payload.secure_url
    }
}

// MARK: - Cloudinary Responses

private struct UploadResponse: Decodable {
    let secure_url: String
}

private struct UploadProblem: Decodable {

    struct Detail: Decodable {
        let message: String
    }

    let error: Detail
}

// MARK: - Errors

private enum UploadError: LocalizedError {

    case configuration
    case invalidImage
    case invalidVideo
    case imageTooLarge
    case videoTooLarge
    case rejected(String)
    case invalidURL

    var errorDescription: String? {

        switch self {

        case .configuration:
            return "Check your Cloudinary cloud name and upload preset."

        case .invalidImage:
            return "Couldn't process this photo."

        case .invalidVideo:
            return "Couldn't read this video."

        case .imageTooLarge:
            return "Choose a photo smaller than 10 MB."

        case .videoTooLarge:
            return "Choose a video smaller than 100 MB."

        case .rejected(let message):
            return message

        case .invalidURL:
            return "Cloudinary returned an invalid media URL."
        }
    }
}
