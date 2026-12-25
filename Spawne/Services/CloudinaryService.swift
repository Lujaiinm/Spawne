import Foundation
import UIKit

@MainActor
final class CloudinaryService {
    static let shared = CloudinaryService()

    private let cloudName = "yrd9kv1p"
    private let uploadPreset = "spawne_unsigned"

    private init() {}

    // MARK: - Profile Image
    // Keep the existing profile image upload behavior.

    func uploadProfileImage(_ data: Data) async throws -> String {
        guard
            cloudName != "YOUR_CLOUD_NAME",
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
            fileName: "profile.jpg",
            mimeType: "image/jpeg"
        )
    }

    // MARK: - Post Image

    func uploadPostImage(_ image: UIImage) async throws -> String {
        guard
            let jpeg = image.jpegData(compressionQuality: 0.85)
        else {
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
        let videoData: Data

        do {
            videoData = try Data(contentsOf: fileURL)
        } catch {
            throw UploadError.invalidVideo
        }

        // Maximum upload size: 100 MB.
        guard videoData.count <= 100_000_000 else {
            throw UploadError.videoTooLarge
        }

        return try await upload(
            data: videoData,
            resourceType: "video",
            fileName: "post-video.mov",
            mimeType: "video/quicktime"
        )
    }

    // MARK: - Shared Upload

    private func upload(
        data: Data,
        resourceType: String,
        fileName: String,
        mimeType: String
    ) async throws -> String {

        guard
            cloudName != "YOUR_CLOUD_NAME",
            uploadPreset != "YOUR_UNSIGNED_PRESET",
            let url = URL(
                string: "https://api.cloudinary.com/v1_1/\(cloudName)/\(resourceType)/upload"
            )
        else {
            throw UploadError.configuration
        }

        let boundary = UUID().uuidString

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
