import Foundation
import UIKit

@MainActor
final class CloudinaryService {
    static let shared = CloudinaryService()

    private let cloudName = "yrd9kv1p"
    private let uploadPreset = "spawne_unsigned"

    private init() {}

    func uploadProfileImage(_ data: Data) async throws -> String {
        guard cloudName != "YOUR_CLOUD_NAME", uploadPreset != "YOUR_UNSIGNED_PRESET",
              let url = URL(string: "https://api.cloudinary.com/v1_1/\(cloudName)/image/upload") else {
            throw UploadError.configuration
        }
        guard let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.8) else {
            throw UploadError.invalidImage
        }
        guard jpeg.count <= 10_000_000 else { throw UploadError.imageTooLarge }

        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"upload_preset\"\r\n\r\n\(uploadPreset)\r\n".utf8))
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"profile.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        let (responseData, response) = try await URLSession.shared.upload(for: request, from: body)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let problem = try? JSONDecoder().decode(UploadProblem.self, from: responseData)
            throw UploadError.rejected(problem?.error.message ?? "Cloudinary rejected the image.")
        }
        let payload = try JSONDecoder().decode(UploadResponse.self, from: responseData)
        guard URL(string: payload.secure_url)?.scheme == "https" else { throw UploadError.invalidURL }
        return payload.secure_url
    }
}

private struct UploadResponse: Decodable {
    let secure_url: String
}

private struct UploadProblem: Decodable {
    struct Detail: Decodable {
        let message: String
    }
    let error: Detail
}

private enum UploadError: LocalizedError {
    case configuration, invalidImage, imageTooLarge, rejected(String), invalidURL

    var errorDescription: String? {
        switch self {
        case .configuration: "Set your Cloudinary cloud name and unsigned upload preset in CloudinaryService.swift."
        case .invalidImage: "Choose a readable photo."
        case .imageTooLarge: "Choose a photo smaller than 10 MB after conversion."
        case .rejected(let message): message
        case .invalidURL: "Cloudinary returned an invalid image URL."
        }
    }
}
